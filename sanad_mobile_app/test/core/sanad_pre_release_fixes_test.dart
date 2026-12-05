import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sanad_healthcare/core/di/injection_container.dart';
import 'package:sanad_healthcare/core/repositories/sanad_offline_first_repository.dart';
import 'package:sanad_healthcare/core/services/ble_gatt_medical_service.dart';
import 'package:sanad_healthcare/core/services/drug_interaction_checker_service.dart';
import 'package:sanad_healthcare/core/services/location_gps_service.dart';
import 'package:sanad_healthcare/core/storage/hive/adapters/sanad_hive_models.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_box_names.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_initializer.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/bloc/doctor_portal_bloc.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/bloc/emergency_sos_bloc.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';

class _MockDrugCatalogService extends Mock implements OfflineDrugCatalogService {}

class _MockLocationService extends Mock
    implements LocationGpsAndEmergencyFallbackService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SANAD Pre-Release Fixes Regression Suite', () {
    late Directory tempDir;
    late SanadOfflineFirstRepository repo;

    setUp(() async {
      await sl.reset();
      tempDir = await Directory.systemTemp.createTemp('sanad_fixes_test_');
      Hive.init(tempDir.path);
      SanadHiveInitializer.registerAdaptersOnce();
      await Hive.openBox<UserProfileHiveModel>(HiveBoxNames.userProfile);
      await Hive.openBox<MedicationHiveModel>(HiveBoxNames.medications);
      await Hive.openBox<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
      await Hive.openBox<DoseLogHiveModel>(HiveBoxNames.doseLogs);
      await Hive.openBox<VitalReadingHiveModel>(HiveBoxNames.vitals);
      await Hive.openBox<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes);
      await Hive.openBox<CareMemberHiveModel>(HiveBoxNames.careCircle);
      await Hive.openBox<ChatMessageHiveModel>(HiveBoxNames.chatMessages);
      await Hive.openBox<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine);
      await Hive.openBox<OfflineSyncActionHiveModel>(
        HiveBoxNames.offlineSyncQueue,
      );
      await Hive.openBox<DoctorPortalCacheHiveModel>(
        HiveBoxNames.doctorPortalCache,
      );
      await Hive.openBox<DeadLetterSyncHiveModel>(HiveBoxNames.deadLetters);
      await Hive.openBox<String>(HiveBoxNames.localStore);

      SanadServiceLocator.currentJwtAccessToken = null;
      SanadServiceLocator.currentRefreshToken = null;
      SanadServiceLocator.currentActivePatientId = null;

      final dio = Dio(BaseOptions(baseUrl: 'http://unreachable.invalid'));
      repo = SanadOfflineFirstRepository(
        dio,
        refreshDio: dio,
        localStandaloneMode: true,
      );
      sl.registerSingleton<SanadOfflineFirstRepository>(repo);
    });

    tearDown(() async {
      await Hive.close();
      await sl.reset();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Standalone auth scrubs secrets, enforces password hash, and isolates patient data', () async {
      final regA = await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'المريض الأول',
        phoneE164: '+201001112233',
        password: 'StrongPass1',
        birthYear: 1955,
      );
      final userA = Map<String, dynamic>.from(regA['user'] as Map);
      expect(userA.containsKey('password_hash'), isFalse);
      expect(userA.containsKey('password_salt'), isFalse);
      expect(userA.containsKey('password'), isFalse);

      // Wrong password fails 401
      await expectLater(
        () => repo.loginWithPassword(
          identifier: '+201001112233',
          password: 'WrongPassword1',
        ),
        throwsA(
          isA<DioException>().having((e) => e.response?.statusCode, 'code', 401),
        ),
      );

      // Patient A adds a medication
      await repo.createMedicationOnlineFirst(
        medication: MedicationHiveModel(
          id: 'med-a',
          tradeNameAr: 'دواء المريض الأول',
          concentrationText: '5 ملجم',
          dosageForm: 'TABLETS',
          doseQuantityPerIntake: 1,
          frequencyLabelAr: 'مرة يومياً',
          mealTiming: 'AFTER_MEAL',
          remainingStockUnits: 10,
          isChronicContinuous: true,
          status: 'ACTIVE',
          atcCodes: const ['C07AB07'],
        ),
        schedules: [
          DoseScheduleHiveModel(
            id: 'sch-a',
            medicationId: 'med-a',
            scheduledLocalTime: '08:00',
            periodLabelAr: 'صباحاً',
            isEnabled: true,
          ),
        ],
      );

      // Register Patient B -> automatically switches active clinical user with empty Hive boxes
      await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'المريض الثاني',
        phoneE164: '+201009998877',
        password: 'StrongPass2',
        birthYear: 1958,
      );
      expect(await repo.fetchMedications(), isEmpty);
      expect(await repo.fetchVitalsHistory(), isEmpty);

      // Switching back to Patient A restores Patient A's medication cleanly
      await repo.loginWithPassword(
        identifier: '+201001112233',
        password: 'StrongPass1',
      );
      final medsA = await repo.fetchMedications();
      expect(medsA.length, 1);
      expect(medsA.first.tradeNameAr, 'دواء المريض الأول');
    });

    test('MedicationsBloc runs Gate 1, Gate 2 (even with replaceConflicting), Gate 3, and pauses', () async {
      final mockCatalog = _MockDrugCatalogService();
      when(() => mockCatalog.isInitialized).thenReturn(true);
      when(
        () => mockCatalog.checkLocalDrugInteractions(
          activeAtcCodes: any(named: 'activeAtcCodes'),
          candidateAtcCodes: any(named: 'candidateAtcCodes'),
        ),
      ).thenAnswer((inv) async {
        final active = inv.namedArguments[#activeAtcCodes] as List<String>;
        final cand = inv.namedArguments[#candidateAtcCodes] as List<String>;
        if (active.contains('B01AA03') && cand.contains('B01AC06')) {
          return [
            {
              'severity': 'CONTRAINDICATED',
              'warning_message_ar': 'خطر نزيف حاد بين الوارفارين والأسبرين',
            }
          ];
        }
        return const [];
      });
      when(
        () => mockCatalog.checkGeriatricCeiling(
          candidateAtcCodes: any(named: 'candidateAtcCodes'),
          candidateDailyMg: any(named: 'candidateDailyMg'),
        ),
      ).thenAnswer((inv) async {
        final mg = inv.namedArguments[#candidateDailyMg] as double;
        if (mg > 2000) {
          return {
            'geriatric_max_daily_mg': 2000,
            'ingredient_name_ar': 'باراسيتامول',
          };
        }
        return null;
      });
      sl.registerSingleton<OfflineDrugCatalogService>(mockCatalog);

      final medUser = await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'كبير سن',
        phoneE164: '+201223344556',
        password: 'StrongPass1',
      );
      await repo.verifyOtpCode(
        userId: medUser['user_id'].toString(),
        otpCode: '654321',
      );

      final bloc = MedicationsBloc();
      await bloc.stream
          .firstWhere((s) => !s.isLoading)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);

      const warfarin = PatientMedicationItem(
        id: 'med-w',
        tradeNameAr: 'ماريفان',
        tradeNameEn: 'Marevan',
        scientificName: 'Warfarin',
        concentrationAr: '5 ملجم',
        frequencyAr: 'مرة واحدة يومياً',
        mealTimingAr: 'بعد الأكل',
        scheduledTimeAr: '٠٦:٠٠ م',
        doseStatus: 'PENDING_CONFIRMATION',
        atcCodes: ['B01AA03'],
      );
      var prevFb = bloc.state.feedbackNonce;
      bloc.add(const MedicationAddedRequested(warfarin));
      await bloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(
        bloc.state.items.length,
        1,
        reason:
            'After warfarin: fb=${bloc.state.lastFeedbackAr} ddi=${bloc.state.ddiConflictWarningAr}',
      );

      const statin = PatientMedicationItem(
        id: 'med-st',
        tradeNameAr: 'ليبيتور',
        tradeNameEn: 'Lipitor',
        scientificName: 'Atorvastatin',
        concentrationAr: '20 ملجم',
        frequencyAr: 'مرة واحدة يومياً',
        mealTimingAr: 'بعد الأكل',
        scheduledTimeAr: '٠٩:٠٠ م',
        doseStatus: 'PENDING_CONFIRMATION',
        atcCodes: ['C10AA05'],
      );
      prevFb = bloc.state.feedbackNonce;
      bloc.add(const MedicationAddedRequested(statin));
      await bloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.items.length, 2);

      const duplicateAtcMed = PatientMedicationItem(
        id: 'med-dup',
        tradeNameAr: 'كومادين',
        tradeNameEn: 'Coumadin',
        scientificName: 'Warfarin',
        concentrationAr: '5 ملجم',
        frequencyAr: 'مرة واحدة يومياً',
        mealTimingAr: 'بعد الأكل',
        scheduledTimeAr: '٠٦:٠٠ م',
        doseStatus: 'PENDING_CONFIRMATION',
        atcCodes: ['B01AA03'],
      );
      // Gate 1 blocks ATC duplicate before replacing
      var prevDdi = bloc.state.ddiWarningNonce;
      bloc.add(const MedicationAddedRequested(duplicateAtcMed));
      await bloc.stream
          .firstWhere((s) => s.ddiWarningNonce != prevDdi)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.ddiConflictIsDuplicateAtc, isTrue);
      expect(bloc.state.ddiConflictWarningAr, isNotNull);

      // Candidate replaces statin (C10AA05) AND includes Aspirin (B01AC06) -> Gate 2 MUST STILL BLOCK against non-replaced Warfarin!
      const doubleDdiCandidate = PatientMedicationItem(
        id: 'med-ddi',
        tradeNameAr: 'أسبرين مركب',
        tradeNameEn: 'Aspirin Combo',
        scientificName: 'Acetylsalicylic Acid',
        concentrationAr: '100 ملجم',
        frequencyAr: 'مرة واحدة يومياً',
        mealTimingAr: 'بعد الأكل',
        scheduledTimeAr: '٠٨:٠٠ ص',
        doseStatus: 'PENDING_CONFIRMATION',
        atcCodes: ['B01AC06', 'C10AA05'],
      );
      prevDdi = bloc.state.ddiWarningNonce;
      bloc.add(
        const MedicationAddedRequested(
          doubleDdiCandidate,
          replaceConflicting: true,
        ),
      );
      await bloc.stream
          .firstWhere((s) => s.ddiWarningNonce != prevDdi)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.ddiConflictIsFatal, isTrue);
      expect(bloc.state.items.any((m) => m.id == 'med-ddi'), isFalse);

      // Gate 3: Updating existing safe med with excessive geriatric ceiling blocks
      const safePanadol = PatientMedicationItem(
        id: 'med-p',
        tradeNameAr: 'بنادول',
        tradeNameEn: 'Panadol',
        scientificName: 'Paracetamol',
        concentrationAr: '500 ملجم',
        frequencyAr: 'عند اللزوم',
        mealTimingAr: 'بعد الأكل',
        scheduledTimeAr: 'عند اللزوم',
        doseStatus: 'PENDING_CONFIRMATION',
        atcCodes: ['N02BE01'],
      );
      prevFb = bloc.state.feedbackNonce;
      bloc.add(const MedicationAddedRequested(safePanadol, dailyTotalMg: 1000));
      await bloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb || s.ddiWarningNonce != prevDdi)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(
        bloc.state.items.length,
        3,
        reason:
            'After panadol: fb=${bloc.state.lastFeedbackAr} ddi=${bloc.state.ddiConflictWarningAr}',
      );

      prevDdi = bloc.state.ddiWarningNonce;
      bloc.add(
        const MedicationUpdatedRequested(
          safePanadol,
          dailyTotalMg: 5000,
        ),
      );
      await bloc.stream
          .firstWhere((s) => s.ddiWarningNonce != prevDdi)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.ddiConflictIsFatal, isTrue);
      expect(
        bloc.state.ddiConflictWarningAr,
        contains('تجاوز الحد الأقصى لكبار السن'),
      );

      // Pause exclusion from dose totals
      prevFb = bloc.state.feedbackNonce;
      bloc.add(const MedicationPauseToggled('med-p'));
      await bloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.totalDosesCount, 2);

      await bloc.close();
    });

    test('HealthVitalsBloc avoids synthetic defaults on partial readings and preserves non-null vitals', () async {
      final bloc = HealthVitalsBloc();
      await bloc.stream
          .firstWhere((s) => !s.isLoading)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.hasReadings, isFalse);

      // Partial reading 1: BP only -> must NOT fabricate heartRate=72, spo2=98, temp=36.6
      bloc.add(const VitalReadingAdded(systolicBp: 132, diastolicBp: 84));
      await bloc.stream
          .firstWhere((s) => s.hasReadings && s.latestSystolic == 132)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);

      expect(bloc.state.hasReadings, isTrue);
      expect(bloc.state.weeklyDayLabelsAr, equals(const ['اليوم']));
      expect(bloc.state.latestSystolic, 132);
      expect(bloc.state.latestDiastolic, 84);
      expect(bloc.state.latestHeartRate, 0);
      expect(bloc.state.latestSpo2, 0);
      expect(bloc.state.latestGlucoseMgDl, 0);

      final boxReadings =
          Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals).values.toList();
      expect(boxReadings.length, 1);
      expect(boxReadings.first.heartRateBpm, isNull);
      expect(boxReadings.first.spo2Percent, isNull);
      expect(boxReadings.first.temperatureCelsius, isNull);
      expect(boxReadings.first.glucoseMgDl, isNull);

      // Partial reading 2: Heart rate only -> carries forward latest BP cleanly
      bloc.add(const VitalReadingAdded(heartRateBpm: 76));
      await bloc.stream
          .firstWhere((s) => s.latestHeartRate == 76)
          .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      expect(bloc.state.latestSystolic, 132);
      expect(bloc.state.latestHeartRate, 76);

      await bloc.close();
    });

    test('EmergencySosBloc generation guard prevents cancelled dispatch from committing stale incident/GPS', () async {
      final mockLoc = _MockLocationService();
      final completer = Completer<EmergencyLocationSnapshot>();
      when(
        () => mockLoc.placeDirectPhoneCall(any()),
      ).thenAnswer((_) async => PhoneCallDispatchOutcome.dialerOpened);
      when(
        () => mockLoc.resolveActiveSosCoordinates(
          registeredAddressAr: any(named: 'registeredAddressAr'),
        ),
      ).thenAnswer((_) => completer.future);
      when(
        () => mockLoc.watchSosLivePositions(),
      ).thenAnswer((_) => const Stream.empty());
      when(
        () => mockLoc.stopActiveSosTelemetry(),
      ).thenAnswer((_) async {});
      sl.registerSingleton<LocationGpsAndEmergencyFallbackService>(mockLoc);

      final sosBloc = EmergencySosBloc();
      sosBloc.add(const SosLevelDispatched(1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sosBloc.state.activeLevel, 1);

      // Cancel/reset while resolveActiveSosCoordinates is still pending
      sosBloc.add(const SosResetRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sosBloc.state.activeLevel, isNull);

      // Resolve delayed GPS response -> stale dispatch MUST drop without emitting coordinates or incident
      completer.complete(
        const EmergencyLocationSnapshot(
          latitude: 30.0444,
          longitude: 31.2357,
          locationSource: 'LIVE_GPS',
          confirmedAddressAr: 'القاهرة',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(sosBloc.state.activeLevel, isNull);
      expect(sosBloc.state.latitude, isNull);
      expect(sosBloc.state.activeIncidentId, isNull);

      await sosBloc.close();
    });

    test('BleGattMedicalService rejects out-of-range readings while decoding valid medical GATT packets', () {
      final ble = BleGattMedicalService();
      // Valid BP 125/82 HR 74
      final validBp = ble.parseCharacteristicEvent(
        deviceName: 'Omron',
        deviceId: 'AA:BB:CC:DD:EE:FF',
        charUuidLower: '00002a35-0000-1000-8000-00805f9b34fb',
        raw: Uint8List.fromList([0x04, 0x7D, 0x00, 0x52, 0x00, 0x60, 0x00, 0x4A, 0x00]),
      );
      expect(validBp, isNotNull);
      expect(validBp!.systolicBp, 125);
      expect(validBp.diastolicBp, 82);
      expect(validBp.heartRateBpm, 74);

      // Inverted/corrupted BP 70/120 -> rejected
      final badBp = ble.parseCharacteristicEvent(
        deviceName: 'Omron',
        deviceId: 'AA:BB:CC:DD:EE:FF',
        charUuidLower: '00002a35-0000-1000-8000-00805f9b34fb',
        raw: Uint8List.fromList([0x00, 0x46, 0x00, 0x78, 0x00, 0x50, 0x00]),
      );
      expect(badBp, isNull);

      // Unrealistic SpO2 105% -> rejected
      final badSpo2 = ble.parseCharacteristicEvent(
        deviceName: 'Oximeter',
        deviceId: '11:22:33:44:55:66',
        charUuidLower: '00002a5f-0000-1000-8000-00805f9b34fb',
        raw: Uint8List.fromList([0x00, 0x69, 0x00, 0x48, 0x00]),
      );
      expect(badSpo2, isNull);

      // Unrealistic HR 255 bpm -> rejected
      final badHr = ble.parseCharacteristicEvent(
        deviceName: 'Strap',
        deviceId: '11:22:33:44:55:77',
        charUuidLower: '00002a37-0000-1000-8000-00805f9b34fb',
        raw: Uint8List.fromList([0x00, 0xFF]),
      );
      expect(badHr, isNull);
    });

    test('ProfileSettingsBloc & DoctorPortalBloc standalone saves, clinic settings & exact ID lookup work', () async {
      final pReg = await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'فاطمة حسن',
        phoneE164: '+201551112233',
        password: 'StrongPass1',
      );
      await repo.verifyOtpCode(
        userId: pReg['user_id'].toString(),
        otpCode: '654321',
      );

      final profBloc = ProfileSettingsBloc();
      await profBloc.stream
          .firstWhere((s) => !s.isLoading)
          .timeout(const Duration(seconds: 2), onTimeout: () => profBloc.state);
      var prevFb = profBloc.state.feedbackNonce;
      profBloc.add(
        const ProfileInfoSaved(
          fullNameAr: 'فاطمة حسن علي',
          phone: '+201551112233',
          email: '',
          bloodType: 'O+',
          addressAr: 'المعادي',
          emergencyContactName: 'سارة حسن',
          emergencyContactPhone: '+201001234567',
        ),
      );
      await profBloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb && !s.isLoading)
          .timeout(const Duration(seconds: 2), onTimeout: () => profBloc.state);
      expect(
        profBloc.state.emergencyContactName,
        'سارة حسن',
        reason: 'fb=${profBloc.state.lastFeedbackAr}',
      );
      expect(profBloc.state.emergencyContactPhone, '+201001234567');
      expect(repo.loadCachedUserProfile()?.emergencyContactPhone, '+201001234567');

      // Clearing emergency contact works with empty string ''
      prevFb = profBloc.state.feedbackNonce;
      profBloc.add(
        const ProfileInfoSaved(
          fullNameAr: 'فاطمة حسن علي',
          phone: '+201551112233',
          email: '',
          bloodType: '',
          addressAr: '',
          emergencyContactName: '',
          emergencyContactPhone: '',
        ),
      );
      await profBloc.stream
          .firstWhere((s) => s.feedbackNonce != prevFb && !s.isLoading)
          .timeout(const Duration(seconds: 2), onTimeout: () => profBloc.state);
      expect(profBloc.state.emergencyContactName, isEmpty);
      expect(profBloc.state.bloodType, isEmpty);
      await profBloc.close();

      // DoctorPortal exact ID lookup + clinic settings
      const p1 = DoctorPatientEntry(
        id: 'pat-1',
        nameAr: 'مريض 1',
        ageYears: 70,
        genderAr: 'ذكر',
        publicCode: 'SND-100001',
        needsFollowUp: false,
        lastFollowUpAr: 'اليوم',
        latestBpMmHg: '120/80',
        latestPulseBpm: 72,
      );
      const docState = DoctorPortalState(
        patients: [p1],
        clinicalAlerts: [],
        appointments: [],
      );
      expect(docState.patientById('missing'), isNull);
      expect(docState.patientById('pat-1'), p1);

      await repo.registerUser(
        role: 'DOCTOR',
        fullNameAr: 'د. محمد نبيل',
        phoneE164: '+201119998877',
        password: 'DoctorPass1',
        specialtyTitle: 'باطنة',
      );
      final docBloc = DoctorPortalBloc();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      docBloc.add(
        const DoctorClinicSettingsUpdated(
          clinicNameAr: 'عيادة النيل التخصصية',
          backupDoctorNameAr: 'د. هدى سالم',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(docBloc.state.clinicNameAr, 'عيادة النيل التخصصية');
      expect(docBloc.state.backupDoctorNameAr, 'د. هدى سالم');
      await docBloc.close();
    });

    test('SVG icon orientation guards (RTL arrows, upright badges & shields)', () {
      // Forward RTL arrows must point left (shaft right tail > tip left X)
      for (final rel in const [
        'assets/illustrations/m1/s22_onb2_imgVariant60_7601b.svg',
        'assets/illustrations/m1/s23_onb1_imgVariant6_eb491.svg',
        'assets/illustrations/m1/s21_onb3_imgVariant13_484a9.svg',
        'assets/illustrations/m2/s18_patreg_imgVariant78_fb3dc.svg',
        'assets/illustrations/m2/s01_cgreg_imgVariant32_677e4.svg',
        'assets/illustrations/m2/s20_login_imgVariant32_677e4.svg',
        'assets/illustrations/m2/s33_docreg_imgVariant32_677e4.svg',
        'assets/illustrations/m2/s19_role_imgVariant67_3c8b9.svg',
      ]) {
        final content = File(rel).readAsStringSync();
        expect(content, isNot(contains('H3.33333')), reason: '$rel points right');
        expect(content, isNot(contains('H4.23046')), reason: '$rel points right');
        expect(
          content.contains('L3.3333') ||
              content.contains('L4.2305') ||
              content.contains('L4.23222') ||
              content.contains('L3.77778'),
          isTrue,
          reason: '$rel must point left in RTL',
        );
      }

      // Onboarding step 2 no longer rotates its forward arrow by pi
      final onb2 = File(
        'lib/features/onboarding_splash/presentation/pages/onboarding_step2_screen.dart',
      ).readAsStringSync();
      expect(onb2, isNot(contains('Transform.rotate')));

      // Upright shields & seals point down instead of up
      final onb3Shield = File(
        'assets/illustrations/m1/s21_onb3_imgVariant9_af75c.svg',
      ).readAsStringSync();
      expect(onb3Shield, contains('13.55556'));
      expect(onb3Shield, isNot(contains('M7.01 2.44444')));

      final docSeal = File(
        'assets/illustrations/m2/s33_docreg_imgVariant47_3e5c7.svg',
      ).readAsStringSync();
      expect(docSeal, isNot(contains('L9.125 9.04167L13.8333 13.75')));
    });
  });
}
