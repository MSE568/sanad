import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sanad_healthcare/core/constants/sanad_app_constants.dart';
import 'package:sanad_healthcare/core/di/injection_container.dart';
import 'package:sanad_healthcare/core/repositories/sanad_offline_first_repository.dart';
import 'package:sanad_healthcare/core/services/location_gps_service.dart';
import 'package:sanad_healthcare/core/storage/hive/adapters/sanad_hive_models.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_box_names.dart';
import 'package:sanad_healthcare/core/storage/hive/hive_initializer.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/bloc/emergency_sos_bloc.dart';

class _MockLocationGpsService extends Mock
    implements LocationGpsAndEmergencyFallbackService {}

void main() {
  group('3-Level Emergency SOS Real Direct Calling Tests', () {
    late Directory tempDir;
    late SanadOfflineFirstRepository repo;
    late _MockLocationGpsService mockLocationSvc;
    late String docCode;
    late String caregiverCode;

    setUp(() async {
      await sl.reset();
      tempDir = await Directory.systemTemp.createTemp('sanad_sos_call_test_');
      Hive.init(tempDir.path);
      SanadHiveInitializer.registerAdaptersOnce();
      await Hive.openBox<UserProfileHiveModel>(HiveBoxNames.userProfile);
      await Hive.openBox<CareMemberHiveModel>(HiveBoxNames.careCircle);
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

      mockLocationSvc = _MockLocationGpsService();
      when(() => mockLocationSvc.placeDirectPhoneCall(any()))
          .thenAnswer((_) async => PhoneCallDispatchOutcome.directCallStarted);
      when(
        () => mockLocationSvc.resolveActiveSosCoordinates(
          registeredAddressAr: any(named: 'registeredAddressAr'),
        ),
      ).thenAnswer(
        (_) async => const EmergencyLocationSnapshot(
          latitude: 30.0444,
          longitude: 31.2357,
          locationSource: 'LIVE_GPS',
          confirmedAddressAr: 'القاهرة، مصر',
        ),
      );
      when(() => mockLocationSvc.watchSosLivePositions())
          .thenAnswer((_) => const Stream.empty());
      when(() => mockLocationSvc.stopActiveSosTelemetry())
          .thenAnswer((_) async {});

      sl.registerSingleton<SanadOfflineFirstRepository>(repo);
      sl.registerSingleton<LocationGpsAndEmergencyFallbackService>(
        mockLocationSvc,
      );

      final docReg = await repo.registerUser(
        role: 'DOCTOR',
        fullNameAr: 'د. كريم علي',
        phoneE164: '+201112233445',
        password: 'DoctorPass99',
        specialtyTitle: 'أمراض الباطنة',
      );
      docCode = docReg['public_sanad_code'].toString();

      final cgReg = await repo.registerUser(
        role: 'CAREGIVER',
        fullNameAr: 'منى سعيد',
        phoneE164: '+201234567890',
        password: 'CaregiverPass99',
        caregiverKinship: 'الابنة',
      );
      caregiverCode = cgReg['public_sanad_code'].toString();

      final patReg = await repo.registerUser(
        role: 'PATIENT',
        fullNameAr: 'محمود سعيد',
        phoneE164: '+201012345678',
        password: 'Password123',
        birthYear: 1954,
        gender: 'MALE',
      );
      final patId = patReg['user_id'].toString();
      await repo.verifyOtpCode(userId: patId, otpCode: '654321');
      SanadServiceLocator.currentActivePatientId = patId;

      await repo.joinCareCircle(publicSanadCode: docCode);
      await repo.joinCareCircle(publicSanadCode: caregiverCode);
    });

    tearDown(() async {
      await sl.reset();
      await Hive.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('CareMemberHiveModelAdapter persists and restores phone_e164 cleanly',
        () async {
      final box = Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle);
      await box.put(
        'm1',
        const CareMemberHiveModel(
          id: 'm1',
          publicCode: 'SND-111111',
          fullNameAr: 'د. أحمد حسن',
          role: 'DOCTOR',
          subtitleAr: 'القلب والأوعية',
          phone: '+201099887766',
        ),
      );
      final restored = box.get('m1');
      expect(restored, isNotNull);
      expect(restored!.phone, '+201099887766');
    });

    test('Level 1 immediately places direct phone call to 123 ambulance',
        () async {
      final bloc = EmergencySosBloc();
      addTearDown(bloc.close);

      bloc.add(const SosLevelDispatched(1));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      verify(
        () => mockLocationSvc.placeDirectPhoneCall(
          SanadAppConstants.nationalAmbulanceNumber,
        ),
      ).called(1);
      expect(bloc.state.activeLevel, 1);
      expect(bloc.state.targetContactPhone, '123');
    });

    test(
      'Level 2 calls linked Doctor or explicitly selected target Doctor phone',
      () async {
        final bloc = EmergencySosBloc();
        addTearDown(bloc.close);

        // Auto-resolved linked Doctor from Hive care_links
        bloc.add(const SosLevelDispatched(2));
        await Future<void>.delayed(const Duration(milliseconds: 80));

        verify(() => mockLocationSvc.placeDirectPhoneCall('+201112233445'))
            .called(1);
        expect(bloc.state.activeLevel, 2);
        expect(bloc.state.targetContactNameAr, 'د. كريم علي');
        expect(bloc.state.targetContactPhone, '+201112233445');

        // Explicit doctor switch via SosDialDirectRequested
        bloc.add(
          const SosDialDirectRequested(
            '+201055544433',
            targetNameAr: 'د. سارة محمد',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 60));

        verify(() => mockLocationSvc.placeDirectPhoneCall('+201055544433'))
            .called(1);
        expect(bloc.state.targetContactNameAr, 'د. سارة محمد');
        expect(bloc.state.targetContactPhone, '+201055544433');
      },
    );

    test('Level 3 immediately places direct phone call to linked Family Caregiver',
        () async {
      final bloc = EmergencySosBloc();
      addTearDown(bloc.close);

      bloc.add(const SosLevelDispatched(3));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      verify(() => mockLocationSvc.placeDirectPhoneCall('+201234567890'))
          .called(1);
      expect(bloc.state.activeLevel, 3);
      expect(bloc.state.targetContactNameAr, 'منى سعيد');
      expect(bloc.state.targetContactPhone, '+201234567890');
    });
  });
}
