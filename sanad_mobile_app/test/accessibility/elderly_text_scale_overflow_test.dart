import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/core/bloc/connectivity_bloc/connectivity_bloc.dart';
import 'package:sanad_healthcare/core/theme/accessibility_bloc/accessibility_cubit.dart';
import 'package:sanad_healthcare/core/theme/sanad_theme.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/cubit/splash_onboarding_cubit.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/bloc/otp_and_recovery_bloc.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/caregiver_registration_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/change_password_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/create_new_password_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/doctor_pending_audit_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/doctor_registration_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/forgot_password_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/login_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/otp_verification_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/patient_registration_screen.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/pages/role_selection_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/caregiver_portal_bloc.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/healthcare_chat_bloc.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/care_circle_directory_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/caregiver_home_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/caregiver_missed_dose_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/caregiver_sos_live_map_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/direct_care_chat_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/healthcare_messages_inbox_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/linked_care_member_details_screen.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/pages/smart_qr_scanner_screen.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/bloc/doctor_portal_bloc.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/pages/doctor_appointments_screen.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/pages/doctor_home_screen.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/pages/doctor_patient_clinical_file_screen.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/pages/doctor_patients_screen.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/pages/doctor_settings_screen.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/bloc/emergency_sos_bloc.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/pages/sos_level1_ambulance_screen.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/pages/sos_level2_doctor_call_screen.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/pages/sos_level3_caregiver_call_screen.dart';
import 'package:sanad_healthcare/features/emergency_sos/presentation/pages/sos_selector_hub_screen.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/bloc/ble_medical_device_bloc.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/pages/ble_device_pairing_screen.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/pages/health_record_screen.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/pages/onboarding_step1_screen.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/pages/onboarding_step2_screen.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/pages/onboarding_step3_screen.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/pages/splash_screen.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/bloc/patient_dashboard_bloc.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/bloc/prescription_ocr_bloc.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/pages/add_medication_screen.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/pages/medication_details_screen.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/pages/my_medications_screen.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/pages/patient_home_screen.dart';
import 'package:sanad_healthcare/features/patient_home_and_medications/presentation/pages/prescription_ocr_review_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/about_application_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/book_appointment_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/edit_profile_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/help_support_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/notifications_center_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/patient_profile_screen.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/pages/settings_main_screen.dart';
import 'package:sanad_healthcare/features/voice_assistant_ai/presentation/bloc/voice_assistant_bloc.dart';

Future<void> pumpWithElderlyScale(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(406 * 3, 848 * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ConnectivityBloc()),
        BlocProvider(create: (_) => SplashOnboardingCubit()),
        BlocProvider(create: (_) => AccessibilityCubit()),
        BlocProvider(create: (_) => AuthSessionBloc()),
        BlocProvider(create: (_) => OtpAndRecoveryBloc()),
        BlocProvider(create: (_) => PatientDashboardBloc()),
        BlocProvider(create: (_) => MedicationsBloc()),
        BlocProvider(create: (_) => PrescriptionOcrBloc()),
        BlocProvider(create: (_) => VoiceAssistantBloc()),
        BlocProvider(create: (_) => HealthVitalsBloc()),
        BlocProvider(create: (_) => BleMedicalDeviceBloc()),
        BlocProvider(create: (_) => EmergencySosBloc()),
        BlocProvider(create: (_) => CareCircleQrBloc()),
        BlocProvider(create: (_) => HealthcareChatBloc()),
        BlocProvider(create: (_) => CaregiverPortalBloc()),
        BlocProvider(create: (_) => ProfileSettingsBloc()),
        BlocProvider(create: (_) => DoctorPortalBloc()),
      ],
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(406, 848),
          textScaler: TextScaler.linear(1.45), // EXTRA_LARGE preset
        ),
        child: MaterialApp(
          theme: SanadTheme.buildLightTheme(),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.45),
              ),
              child: child!,
            ),
          ),
          home: screen,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  group(
      '1.45x Elderly TextScaler Zero-Overflow Gate (All 45 Mobile Screens — Modules 1..7)',
      () {
    // ==================== MODULE 1 (4 SCREENS) ====================
    testWidgets('Screen 24: SplashScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        SplashScreen(
          onSplashComplete: () {},
          autoRedirectDelay: Duration.zero,
        ),
      );
      expect(find.text('سَنَد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 23: OnboardingStep1Screen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        OnboardingStep1Screen(onNext: () {}, onSkip: () {}),
      );
      expect(find.text('أدويتك في مواعيدها'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 22: OnboardingStep2Screen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        OnboardingStep2Screen(onNext: () {}, onBack: () {}, onSkip: () {}),
      );
      expect(find.text('أهلك دايمًا معاك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 21: OnboardingStep3Screen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        OnboardingStep3Screen(onGetStarted: () {}),
      );
      expect(find.text('أمانك يهمنا'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 2 (10 SCREENS) ====================
    testWidgets('Screen 20: LoginScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        LoginScreen(
          onForgotPassword: () {},
          onCreateAccount: () {},
          onAuthenticatedPatient: () {},
          onAuthenticatedCaregiver: () {},
          onAuthenticatedDoctor: () {},
        ),
      );
      expect(find.text('أهلاً بعودتك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 19: RoleSelectionScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        RoleSelectionScreen(
          onBack: () {},
          onSignIn: () {},
          onContinueWithRole: (_) {},
        ),
      );
      expect(find.text('كيف ستستخدم تطبيق سَنَد؟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 18: PatientRegistrationScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        PatientRegistrationScreen(
          onBack: () {},
          onSignIn: () {},
          onProceedToOtp: () {},
        ),
      );
      expect(find.text('إنشاء حساب المريض'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 01: CaregiverRegistrationScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        CaregiverRegistrationScreen(
          onBack: () {},
          onSignIn: () {},
          onProceedToOtp: () {},
        ),
      );
      expect(find.text('إنشاء حساب مرافق'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 33: DoctorRegistrationScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        DoctorRegistrationScreen(
          onBack: () {},
          onSignIn: () {},
          onSubmittedPendingAudit: () {},
        ),
      );
      expect(find.text('إنشاء حساب الطبيب'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 42: DoctorPendingAuditScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        DoctorPendingAuditScreen(
          onReturnToLogin: () {},
        ),
      );
      expect(find.text('طلبك قيد التحقق الطبي والأمني'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 08: ForgotPasswordScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        ForgotPasswordScreen(
          onBack: () {},
          onSignIn: () {},
          onCodeSent: () {},
        ),
      );
      expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 07: OtpVerificationScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        OtpVerificationScreen(
          isPasswordResetFlow: true,
          onBack: () {},
          onVerified: () {},
        ),
      );
      expect(find.text('تحقق من حسابك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 02: CreateNewPasswordScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        CreateNewPasswordScreen(onBack: () {}, onPasswordSaved: () {}),
      );
      expect(find.text('أنشئ كلمة مرور جديدة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 13: ChangePasswordScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        ChangePasswordScreen(
          onBack: () {},
          onForgotPassword: () {},
          onPasswordChanged: () {},
        ),
      );
      expect(find.text('تغيير كلمة المرور'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 3 (5 SCREENS) ====================
    testWidgets('Screen 17: PatientHomeScreen', (tester) async {
      await pumpWithElderlyScale(tester, const PatientHomeScreen());
      expect(find.textContaining('مرحبًا'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 16: MyMedicationsScreen', (tester) async {
      await pumpWithElderlyScale(tester, const MyMedicationsScreen());
      expect(find.text('أدويتي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 27: MedicationDetailsScreen', (tester) async {
      await pumpWithElderlyScale(tester, const MedicationDetailsScreen());
      expect(find.text('تفاصيل الدواء'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 28: AddMedicationScreen', (tester) async {
      await pumpWithElderlyScale(tester, const AddMedicationScreen());
      expect(find.text('إضافة دواء جديد'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 32: PrescriptionOcrReviewScreen', (tester) async {
      await pumpWithElderlyScale(tester, const PrescriptionOcrReviewScreen());
      expect(find.text('مراجعة بيانات الروشتة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 4 (2 SCREENS) ====================
    testWidgets('Screen 15: HealthRecordScreen', (tester) async {
      await pumpWithElderlyScale(tester, const HealthRecordScreen());
      expect(find.text('السجل الصحي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 46: BleDevicePairingScreen', (tester) async {
      await pumpWithElderlyScale(tester, const BleDevicePairingScreen());
      expect(find.text('إقران الأجهزة الطبية (BLE)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 5 (4 SCREENS) ====================
    testWidgets('Screen 06: SosSelectorHubScreen', (tester) async {
      await pumpWithElderlyScale(tester, const SosSelectorHubScreen());
      expect(find.text('المستوى الأول — الإسعاف'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 03: SosLevel1AmbulanceScreen', (tester) async {
      await pumpWithElderlyScale(tester, const SosLevel1AmbulanceScreen());
      expect(find.textContaining('جارٍ الاتصال بالإسعاف'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 05: SosLevel2DoctorCallScreen', (tester) async {
      await pumpWithElderlyScale(tester, const SosLevel2DoctorCallScreen());
      expect(find.text('• المستوى الثاني: استشارة عاجلة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 04: SosLevel3CaregiverCallScreen', (tester) async {
      await pumpWithElderlyScale(tester, const SosLevel3CaregiverCallScreen());
      expect(find.text('الاتصال بالمرافق'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 6 (15 SCREENS) ====================
    testWidgets('Screen 26: CareCircleDirectoryScreen', (tester) async {
      await pumpWithElderlyScale(tester, const CareCircleDirectoryScreen());
      expect(find.text('إضافة شخص'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 30: SmartQrScannerScreen', (tester) async {
      await pumpWithElderlyScale(tester, const SmartQrScannerScreen());
      expect(find.text('مسح رمز QR'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 25: LinkedCareMemberDetailsScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        const LinkedCareMemberDetailsScreen(),
      );
      expect(find.text('تفاصيل الشخص المرتبط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 29: HealthcareMessagesInboxScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        const HealthcareMessagesInboxScreen(),
      );
      expect(find.text('رسائل الرعاية الصحية'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 31: DirectCareChatScreen', (tester) async {
      await pumpWithElderlyScale(tester, const DirectCareChatScreen());
      expect(find.text('طوارئ SOS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 09: PatientProfileScreen + QR', (tester) async {
      await pumpWithElderlyScale(tester, const PatientProfileScreen());
      expect(find.text('الملف الشخصي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 10: EditProfileScreen', (tester) async {
      await pumpWithElderlyScale(tester, const EditProfileScreen());
      expect(find.text('تعديل الملف الشخصي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 14: SettingsMainScreen + Accessibility',
        (tester) async {
      await pumpWithElderlyScale(tester, const SettingsMainScreen());
      expect(find.text('الإعدادات'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 11: HelpSupportScreen', (tester) async {
      await pumpWithElderlyScale(tester, const HelpSupportScreen());
      expect(find.text('المساعدة والدعم'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 12: AboutApplicationScreen', (tester) async {
      await pumpWithElderlyScale(tester, const AboutApplicationScreen());
      expect(find.text('حول التطبيق'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 38: NotificationsCenterScreen', (tester) async {
      await pumpWithElderlyScale(tester, const NotificationsCenterScreen());
      expect(find.text('مركز الإشعارات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 39: BookAppointmentScreen', (tester) async {
      await pumpWithElderlyScale(tester, const BookAppointmentScreen());
      expect(find.text('حجز موعد طبي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 43: CaregiverHomeScreen', (tester) async {
      await pumpWithElderlyScale(tester, const CaregiverHomeScreen());
      expect(find.text('بوابة المرافق العائلي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 44: CaregiverSosLiveMapScreen', (tester) async {
      await pumpWithElderlyScale(tester, const CaregiverSosLiveMapScreen());
      expect(find.textContaining('استغاثة طوارئ نشطة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 45: CaregiverMissedDoseScreen', (tester) async {
      await pumpWithElderlyScale(tester, const CaregiverMissedDoseScreen());
      expect(find.text('متابعة الجرعة الفائتة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== MODULE 7 (5 SCREENS) ====================
    testWidgets('Screen 37: DoctorHomeScreen', (tester) async {
      await pumpWithElderlyScale(tester, const DoctorHomeScreen());
      expect(find.textContaining('تنبيهات المرضى'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 35: DoctorPatientsScreen', (tester) async {
      await pumpWithElderlyScale(tester, const DoctorPatientsScreen());
      expect(find.text('مرضاي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 34: DoctorPatientClinicalFileScreen', (tester) async {
      await pumpWithElderlyScale(
        tester,
        const DoctorPatientClinicalFileScreen(),
      );
      expect(find.text('ملف المريض السريري'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 36: DoctorAppointmentsScreen', (tester) async {
      await pumpWithElderlyScale(tester, const DoctorAppointmentsScreen());
      expect(find.text('المواعيد'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Screen 40: DoctorSettingsScreen + Clinic QR', (tester) async {
      await pumpWithElderlyScale(tester, const DoctorSettingsScreen());
      expect(find.text('إعدادات العيادة الرقمية'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // ==================== CLINICAL INVARIANTS & ASSETS ====================
    test(
        'Clinical Safety Invariants: Gate 1 ATC N02BE01 overlap & CSS v2.5 Bradycardia Cap',
        () async {
      final medsBloc = MedicationsBloc();
      medsBloc.add(
        const MedicationAddedRequested(
          PatientMedicationItem(
            id: 'med_banadol_500',
            tradeNameAr: 'بنادول 500',
            tradeNameEn: 'Panadol Advance',
            scientificName: 'Paracetamol',
            concentrationAr: '500 ملجم',
            frequencyAr: 'عند اللزوم',
            mealTimingAr: 'بعد الأكل',
            scheduledTimeAr: '٠٨:٠٠ ص',
            doseStatus: 'UPCOMING',
            atcCodes: ['N02BE01'],
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      medsBloc.add(
        const MedicationAddedRequested(
          PatientMedicationItem(
            id: 'med_panadol_extra',
            tradeNameAr: 'بنادول إكسترا',
            tradeNameEn: 'Panadol Extra',
            scientificName: 'Paracetamol + Caffeine',
            concentrationAr: '500 ملجم',
            frequencyAr: 'مرتان يومياً',
            mealTimingAr: 'بعد الأكل',
            scheduledTimeAr: '٠٩:٠٠ ص',
            doseStatus: 'UPCOMING',
            atcCodes: ['N02BE01'],
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(medsBloc.state.ddiConflictWarningAr, contains('N02BE01'));
      await medsBloc.close();

      final vitalsBloc = HealthVitalsBloc();
      final originalDocNote = vitalsBloc.state.doctorNoteTextAr;
      vitalsBloc.add(const PatientHealthNoteAdded('أشعر بصداع خفيف اليوم'));
      vitalsBloc.add(
        const VitalReadingAdded(
          systolicBp: 120,
          diastolicBp: 80,
          heartRateBpm: 42, // Beta-Blocker severe bradycardia (< 45 bpm)
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(vitalsBloc.state.cssStabilityPercent, lessThanOrEqualTo(25));
      expect(vitalsBloc.state.doctorNoteTextAr, equals(originalDocNote));
      expect(vitalsBloc.state.patientNoteTextAr, equals('أشعر بصداع خفيف اليوم'));
      await vitalsBloc.close();

      // BLE RACP syncEventNonce invariant: Scan & unpaired Sync NEVER inject phantom vitals
      final bleBloc = BleMedicalDeviceBloc();
      bleBloc.add(const BleScanStarted());
      bleBloc.add(const BleSimulateRacpSyncRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bleBloc.state.syncEventNonce, equals(0));
      expect(bleBloc.state.lastDecodedBpReading, isNull);
      await bleBloc.close();

      // Per-member ABAC isolation & Room-scoped Chat isolation
      final careBloc = CareCircleQrBloc();
      careBloc.add(
        const LinkedMemberPermissionToggled(
          'SOS_ALERTS',
          memberId: 'member_doc_1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(careBloc.state.permissionsFor('member_doc_1').allowSosAlerts, isFalse);
      expect(careBloc.state.permissionsFor('member_cg_1').allowSosAlerts, isTrue);
      await careBloc.close();

      final chatBloc = HealthcareChatBloc();
      chatBloc.add(const ChatMessageSent('رسالة خاصة للطبيب', roomId: 'room_1'));
      chatBloc.add(const ChatMessageSent('رسالة خاصة للمرافق', roomId: 'room_2'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(chatBloc.state.messagesForRoom('room_1').length, equals(1));
      expect(chatBloc.state.messagesForRoom('room_2').length, equals(1));
      expect(
        chatBloc.state.messagesForRoom('room_1').first.textAr,
        isNot(equals(chatBloc.state.messagesForRoom('room_2').first.textAr)),
      );
      await chatBloc.close();
    });

    test('All local Figma static assets referenced in code exist and are > 0 bytes',
        () {
      final libDir = Directory('lib');
      final assetRegex =
          RegExp(r"'(assets/illustrations/m[123]/[^']+\.(?:svg|png))'");
      int verifiedCount = 0;
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final content = entity.readAsStringSync();
          for (final m in assetRegex.allMatches(content)) {
            final assetRelPath = m.group(1)!;
            final file = File(assetRelPath);
            expect(
              file.existsSync(),
              isTrue,
              reason: 'Missing asset file: $assetRelPath in ${entity.path}',
            );
            expect(
              file.lengthSync(),
              greaterThan(0),
              reason: 'Empty asset file: $assetRelPath',
            );
            verifiedCount++;
          }
        }
      }
      expect(verifiedCount, greaterThan(45));
    });
  });
}
