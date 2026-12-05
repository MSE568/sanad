import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sanad_healthcare/core/di/injection_container.dart';
import 'package:sanad_healthcare/core/repositories/sanad_offline_first_repository.dart';
import 'package:sanad_healthcare/core/storage/hive/adapters/sanad_hive_models.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_box_names.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_initializer.dart';

void main() {
  group('SANAD Pure Hive Standalone Mode (Zero Mock Data)', () {
    late Directory tempDir;
    late SanadOfflineFirstRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sanad_hive_test_');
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
    });

    tearDown(() async {
      await Hive.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Fresh Hive database starts completely empty with zero mock data', () async {
      expect(SanadServiceLocator.kLocalStandaloneMode, isFalse);
      expect(repo.localStandaloneMode, isTrue);
      expect(await repo.fetchMedications(), isEmpty);
      expect(await repo.fetchTodayDoseTimeline(), isEmpty);
      expect(await repo.fetchVitalsHistory(), isEmpty);
      expect(await repo.fetchClinicalStabilityAnalytics(), isEmpty);
      expect(await repo.fetchApprovedDoctorsDirectory(), isEmpty);
      expect(await repo.fetchApprovedPharmaciesDirectory(), isEmpty);
      expect(await repo.fetchCareCircleMemberMaps(), isEmpty);
      expect(await repo.fetchChatRooms(), isEmpty);
      expect(await repo.fetchAppointments(), isEmpty);
      expect(await repo.fetchDoctorNotes(), isEmpty);
      expect(await repo.fetchNotifications(), isEmpty);

      final ocr = await repo.scanPrescriptionOcr(File('rx.jpg'));
      expect((ocr['items'] as List), isEmpty);
    });

    test('Unregistered login is strictly rejected and registered Hive accounts persist across sessions', () async {
      // Unregistered login fails 401 — zero auto-provisioned mock users
      await expectLater(
        () => repo.loginWithPassword(
          identifier: '+201012345678',
          password: 'Password123',
        ),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );

      // Register real Doctor
      final docReg = await repo.registerUser(
        role: 'DOCTOR',
        fullNameAr: 'د. كريم علي',
        phoneE164: '+201112233445',
        password: 'DoctorPass99',
        specialtyTitle: 'أمراض الباطنة',
      );
      expect(docReg['verification_status'], 'PENDING_AUDIT');
      final docCode = docReg['public_sanad_code'].toString();

      // Register real Patient
      final patReg = await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'محمود سعيد',
        phoneE164: '+201012345678',
        password: 'Password123',
        email: 'patient@sanad.local',
        birthYear: 1954,
        gender: 'MALE',
      );
      final patId = patReg['user_id'].toString();
      await repo.verifyOtpCode(userId: patId, otpCode: '654321');
      SanadServiceLocator.currentActivePatientId = patId;

      // Only the real registered Doctor appears in directory
      final docs = await repo.fetchApprovedDoctorsDirectory();
      expect(docs.length, 1);
      expect(docs.first['full_name_ar'], 'د. كريم علي');

      // Unknown Care Circle code is rejected cleanly (404), real code links
      await expectLater(
        () => repo.joinCareCircle(publicSanadCode: 'SND-000000'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            404,
          ),
        ),
      );
      final linked = await repo.joinCareCircle(publicSanadCode: docCode);
      expect(linked['member_name_ar'], 'د. كريم علي');

      // Save real medication & vital reading into Hive
      await repo.createMedicationOnlineFirst(
        medication: MedicationHiveModel(
          id: 'med-1',
          tradeNameAr: 'بنادول إكسترا',
          concentrationText: '500 ملجم',
          dosageForm: 'TABLETS',
          doseQuantityPerIntake: 1,
          frequencyLabelAr: 'عند اللزوم',
          mealTiming: 'AFTER_MEAL',
          remainingStockUnits: 20,
          isChronicContinuous: false,
          status: 'ACTIVE',
          atcCodes: const ['N02BE01'],
        ),
        schedules: [
          DoseScheduleHiveModel(
            id: 'sched-1',
            medicationId: 'med-1',
            scheduledLocalTime: '09:00',
            periodLabelAr: 'صباحاً',
            isEnabled: true,
          ),
        ],
      );
      await repo.recordVitalReadingOnlineFirst(
        VitalReadingHiveModel(
          id: 'vit-1',
          recordedAtIso: DateTime.now().toUtc().toIso8601String(),
          systolicBp: 120,
          diastolicBp: 80,
          heartRateBpm: 72,
          spo2Percent: 98,
          temperatureCelsius: 36.6,
          sourceType: 'MANUAL_INPUT',
        ),
      );

      // Logout clears session Hive boxes while preserving real snapshot in localStore
      await repo.clearAllSessionCaches(destroyEncryptionKey: false);
      expect(await repo.fetchMedications(), isEmpty);

      // Login as real Doctor sees linked Patient
      final docLogin = await repo.loginWithPassword(
        identifier: '+201112233445',
        password: 'DoctorPass99',
      );
      SanadServiceLocator.currentActivePatientId = docLogin['user_id'].toString();
      final linkedPatients = await repo.fetchLinkedPatientsForMember();
      expect(linkedPatients.length, 1);
      expect(linkedPatients.first['full_name_ar'], 'محمود سعيد');

      // Login back as Patient restores their real Hive medication & vitals
      await repo.loginWithPassword(
        identifier: 'patient@sanad.local',
        password: 'Password123',
      );
      final restoredMeds = await repo.fetchMedications();
      expect(restoredMeds.length, 1);
      expect(restoredMeds.first.tradeNameAr, 'بنادول إكسترا');
      final restoredVitals = await repo.fetchVitalsHistory();
      expect(restoredVitals.length, 1);
    });
  });
}
