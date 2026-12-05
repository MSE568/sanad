import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../../features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../features/onboarding_splash/presentation/cubit/splash_onboarding_cubit.dart';
import '../../features/auth_and_registration/presentation/pages/caregiver_registration_screen.dart';
import '../../features/auth_and_registration/presentation/pages/change_password_screen.dart';
import '../../features/auth_and_registration/presentation/pages/create_new_password_screen.dart';
import '../../features/auth_and_registration/presentation/pages/doctor_pending_audit_screen.dart';
import '../../features/auth_and_registration/presentation/pages/doctor_registration_screen.dart';
import '../../features/auth_and_registration/presentation/pages/forgot_password_screen.dart';
import '../../features/auth_and_registration/presentation/pages/login_screen.dart';
import '../../features/auth_and_registration/presentation/pages/otp_verification_screen.dart';
import '../../features/auth_and_registration/presentation/pages/patient_registration_screen.dart';
import '../../features/auth_and_registration/presentation/pages/role_selection_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/care_circle_directory_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/caregiver_home_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/caregiver_missed_dose_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/caregiver_sos_live_map_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/direct_care_chat_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/healthcare_messages_inbox_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/linked_care_member_details_screen.dart';
import '../../features/care_circle_qr_and_chat/presentation/pages/smart_qr_scanner_screen.dart';
import '../../features/doctor_clinical_portal/presentation/pages/doctor_appointments_screen.dart';
import '../../features/doctor_clinical_portal/presentation/pages/doctor_home_screen.dart';
import '../../features/doctor_clinical_portal/presentation/pages/doctor_patient_clinical_file_screen.dart';
import '../../features/doctor_clinical_portal/presentation/pages/doctor_patients_screen.dart';
import '../../features/doctor_clinical_portal/presentation/pages/doctor_settings_screen.dart';
import '../../features/emergency_sos/presentation/pages/sos_level1_ambulance_screen.dart';
import '../../features/emergency_sos/presentation/pages/sos_level2_doctor_call_screen.dart';
import '../../features/emergency_sos/presentation/pages/sos_level3_caregiver_call_screen.dart';
import '../../features/emergency_sos/presentation/pages/sos_selector_hub_screen.dart';
import '../../features/health_record_and_vitals/presentation/pages/ble_device_pairing_screen.dart';
import '../../features/health_record_and_vitals/presentation/pages/health_record_screen.dart';
import '../../features/onboarding_splash/presentation/pages/onboarding_step1_screen.dart';
import '../../features/onboarding_splash/presentation/pages/onboarding_step2_screen.dart';
import '../../features/onboarding_splash/presentation/pages/onboarding_step3_screen.dart';
import '../../features/onboarding_splash/presentation/pages/splash_screen.dart';
import '../../features/patient_home_and_medications/presentation/pages/add_medication_screen.dart';
import '../../features/patient_home_and_medications/presentation/pages/medication_details_screen.dart';
import '../../features/patient_home_and_medications/presentation/pages/my_medications_screen.dart';
import '../../features/patient_home_and_medications/presentation/pages/patient_home_screen.dart';
import '../../features/patient_home_and_medications/presentation/pages/prescription_ocr_review_screen.dart';
import '../../features/voice_assistant_ai/presentation/pages/voice_assistant_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/about_application_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/book_appointment_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/edit_profile_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/help_support_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/notifications_center_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/patient_profile_screen.dart';
import '../../features/profile_settings_and_support/presentation/pages/settings_main_screen.dart';
import '../theme/sanad_motion.dart';
import 'role_navigation_guard.dart';
import 'route_names.dart';

class _GoRouterRefreshStream extends ChangeNotifier {
  late final StreamSubscription<dynamic> _sub;

  _GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Production GoRouter wiring all 45 SANAD Mobile Screens (Modules 1..7)
/// with live `RoleNavigationGuard` RBAC & Syndicate Audit enforcement.
class SanadAppRouter {
  static GoRoute _tabRoute({
    required String path,
    required Widget Function(BuildContext context, GoRouterState state) builder,
  }) {
    return GoRoute(
      path: path,
      pageBuilder: (context, state) => SanadRouteTransitions.tabFadePage(
        context: context,
        key: state.pageKey,
        child: builder(context, state),
      ),
    );
  }

  static GoRoute _pushRoute({
    required String path,
    required Widget Function(BuildContext context, GoRouterState state) builder,
  }) {
    return GoRoute(
      path: path,
      pageBuilder: (context, state) => SanadRouteTransitions.slideFadePage(
        context: context,
        key: state.pageKey,
        child: builder(context, state),
      ),
    );
  }

  static GoRouter createRouter({
    String initialLocation = RouteNames.splash,
    AuthSessionBloc? authBloc,
  }) {
    final refreshListenable =
        authBloc != null ? _GoRouterRefreshStream(authBloc.stream) : null;

    return GoRouter(
      initialLocation: initialLocation,
      refreshListenable: refreshListenable,
      redirect: authBloc == null
          ? null
          : (context, state) => RoleNavigationGuard.evaluateRedirect(
                targetLocation: state.uri.toString(),
                authState: authBloc.state,
              ),
      errorBuilder: (context, state) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.alt_route_rounded,
                      size: 48,
                      color: AppColors.primaryBrandNavy,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'تعذر فتح الصفحة المطلوبة',
                      textAlign: TextAlign.center,
                      style: AppTypography.headlineScreenLg.copyWith(
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'الرابط غير متاح حالياً، يمكنك العودة للشاشة الرئيسية بأمان.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyDefaultMd,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () {
                        final target = authBloc?.state.status ==
                                AuthStatus.authenticated
                            ? RoleNavigationGuard.homeForRole(
                                authBloc!.state.selectedRole,
                              )
                            : RouteNames.login;
                        context.go(target);
                      },
                      icon: const Icon(Icons.home_rounded),
                      label: const Text('العودة للرئيسية'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      routes: [
        GoRoute(
          path: '/',
          redirect: (_, __) => RouteNames.splash,
        ),
        // ==================== MODULE 1: SPLASH & ONBOARDING (4 SCREENS) ====================
        _tabRoute(
          path: RouteNames.splash,
          builder: (context, state) => SplashScreen(
            onSplashComplete: () => context.go(RouteNames.onboardingStep1),
            onOnboardingAlreadySeen: () => context.go(RouteNames.login),
          ),
        ),
        _tabRoute(
          path: RouteNames.onboardingStep1,
          builder: (context, state) => OnboardingStep1Screen(
            onNext: () => context.push(RouteNames.onboardingStep2),
            onSkip: () {
              try {
                context.read<SplashOnboardingCubit>().completeOnboarding();
              } catch (_) {}
              context.go(RouteNames.login);
            },
          ),
        ),
        _pushRoute(
          path: RouteNames.onboardingStep2,
          builder: (context, state) => OnboardingStep2Screen(
            onNext: () => context.push(RouteNames.onboardingStep3),
            onBack: () => context.pop(),
            onSkip: () {
              try {
                context.read<SplashOnboardingCubit>().completeOnboarding();
              } catch (_) {}
              context.go(RouteNames.login);
            },
          ),
        ),
        _pushRoute(
          path: RouteNames.onboardingStep3,
          builder: (context, state) => OnboardingStep3Screen(
            onGetStarted: () => context.go(RouteNames.login),
          ),
        ),

        // ==================== MODULE 2: AUTH & REGISTRATION (10 SCREENS) ====================
        _tabRoute(
          path: RouteNames.login,
          builder: (context, state) => LoginScreen(
            onForgotPassword: () => context.push(RouteNames.forgotPassword),
            onCreateAccount: () => context.push(RouteNames.roleSelection),
            onAuthenticatedPatient: () => context.go(RouteNames.patientHome),
            onAuthenticatedCaregiver: () =>
                context.go(RouteNames.caregiverHome),
            onAuthenticatedDoctor: () => context.go(RouteNames.doctorHome),
          ),
        ),
        _pushRoute(
          path: RouteNames.roleSelection,
          builder: (context, state) => RoleSelectionScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.login),
            onSignIn: () => context.go(RouteNames.login),
            onContinueWithRole: (role) {
              switch (role) {
                case SanadUserRole.patient:
                  context.push(RouteNames.registerPatient);
                case SanadUserRole.caregiver:
                  context.push(RouteNames.registerCaregiver);
                case SanadUserRole.doctor:
                  context.push(RouteNames.registerDoctor);
              }
            },
          ),
        ),
        _pushRoute(
          path: RouteNames.registerPatient,
          builder: (context, state) => PatientRegistrationScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.roleSelection),
            onSignIn: () => context.go(RouteNames.login),
            onProceedToOtp: () =>
                context.push('${RouteNames.otpVerify}?flow=reg'),
          ),
        ),
        _pushRoute(
          path: RouteNames.registerCaregiver,
          builder: (context, state) => CaregiverRegistrationScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.roleSelection),
            onSignIn: () => context.go(RouteNames.login),
            onProceedToOtp: () =>
                context.push('${RouteNames.otpVerify}?flow=caregiver'),
          ),
        ),
        _pushRoute(
          path: RouteNames.registerDoctor,
          builder: (context, state) => DoctorRegistrationScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.roleSelection),
            onSignIn: () => context.go(RouteNames.login),
            onSubmittedPendingAudit: () =>
                context.go(RouteNames.doctorPendingAudit),
          ),
        ),
        _pushRoute(
          path: RouteNames.doctorPendingAudit,
          builder: (context, state) => DoctorPendingAuditScreen(
            onReturnToLogin: () => context.go(RouteNames.login),
          ),
        ),
        _pushRoute(
          path: RouteNames.forgotPassword,
          builder: (context, state) => ForgotPasswordScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.login),
            onSignIn: () => context.go(RouteNames.login),
            onCodeSent: () =>
                context.push('${RouteNames.otpVerify}?flow=reset'),
          ),
        ),
        _pushRoute(
          path: RouteNames.otpVerify,
          builder: (context, state) {
            final flow = state.uri.queryParameters['flow'] ?? 'reg';
            final isReset = flow == 'reset';
            final roleParam = state.uri.queryParameters['role'];
            final resolvedRole = roleParam != null && roleParam.isNotEmpty
                ? SanadUserRole.values.firstWhere(
                    (r) => r.name == roleParam,
                    orElse: () =>
                        authBloc?.state.selectedRole ?? SanadUserRole.patient,
                  )
                : (flow == 'caregiver'
                    ? SanadUserRole.caregiver
                    : (authBloc?.state.selectedRole ?? SanadUserRole.patient));
            return OtpVerificationScreen(
              isPasswordResetFlow: isReset,
              registrationRole: resolvedRole,
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(RouteNames.login),
              onVerified: () {
                if (isReset) {
                  context.push(RouteNames.resetPassword);
                } else if (authBloc?.state.status ==
                    AuthStatus.doctorPendingAudit) {
                  context.go(RouteNames.doctorPendingAudit);
                } else {
                  final effectiveRole =
                      authBloc?.state.selectedRole ?? resolvedRole;
                  context.go(RoleNavigationGuard.homeForRole(effectiveRole));
                }
              },
            );
          },
        ),
        _pushRoute(
          path: RouteNames.resetPassword,
          builder: (context, state) => CreateNewPasswordScreen(
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(RouteNames.login),
            onPasswordSaved: () => context.go(RouteNames.login),
          ),
        ),
        _pushRoute(
          path: RouteNames.changePassword,
          builder: (context, state) {
            final role = authBloc?.state.selectedRole ?? SanadUserRole.patient;
            final fallbackHome = role == SanadUserRole.doctor
                ? RouteNames.doctorSettings
                : (role == SanadUserRole.caregiver
                    ? RouteNames.caregiverHome
                    : RouteNames.settingsMain);
            return ChangePasswordScreen(
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(fallbackHome),
              onForgotPassword: () => context.push(RouteNames.forgotPassword),
              onPasswordChanged: () => context.canPop()
                  ? context.pop()
                  : context.go(fallbackHome),
            );
          },
        ),
        _pushRoute(
          path: RouteNames.settingsChangePasswordAlias,
          builder: (context, state) {
            final role = authBloc?.state.selectedRole ?? SanadUserRole.patient;
            final fallbackHome = role == SanadUserRole.doctor
                ? RouteNames.doctorSettings
                : (role == SanadUserRole.caregiver
                    ? RouteNames.caregiverHome
                    : RouteNames.settingsMain);
            return ChangePasswordScreen(
              onBack: () => context.canPop()
                  ? context.pop()
                  : context.go(fallbackHome),
              onForgotPassword: () => context.push(RouteNames.forgotPassword),
              onPasswordChanged: () => context.canPop()
                  ? context.pop()
                  : context.go(fallbackHome),
            );
          },
        ),

        // ==================== MODULE 3: PATIENT HOME, MEDS & AI OCR (5 SCREENS) ====================
        _tabRoute(
          path: RouteNames.patientHome,
          builder: (context, state) => const PatientHomeScreen(),
        ),
        _tabRoute(
          path: RouteNames.patientMedications,
          builder: (context, state) => const MyMedicationsScreen(),
        ),
        _pushRoute(
          path: RouteNames.addMedication,
          builder: (context, state) => AddMedicationScreen(
            editingMedicationId: state.uri.queryParameters['editId'],
          ),
        ),
        _pushRoute(
          path: RouteNames.medicationDetails,
          builder: (context, state) => MedicationDetailsScreen(
            medicationId: state.pathParameters['id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.ocrReview,
          builder: (context, state) => PrescriptionOcrReviewScreen(
            jobId: state.pathParameters['job_id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.voiceAssistant,
          builder: (context, state) => const VoiceAssistantScreen(),
        ),

        // ==================== MODULE 4: HEALTH RECORD & BLE PAIRING (2 SCREENS) ====================
        _tabRoute(
          path: RouteNames.patientHealthRecord,
          builder: (context, state) => const HealthRecordScreen(),
        ),
        _pushRoute(
          path: RouteNames.bleDevicePairing,
          builder: (context, state) => const BleDevicePairingScreen(),
        ),

        // ==================== MODULE 5: 3-TIER EMERGENCY SOS (4 SCREENS) ====================
        _pushRoute(
          path: RouteNames.sosHub,
          builder: (context, state) => const SosSelectorHubScreen(),
        ),
        _pushRoute(
          path: RouteNames.sosLevel1Ambulance,
          builder: (context, state) => const SosLevel1AmbulanceScreen(),
        ),
        _pushRoute(
          path: RouteNames.sosLevel2DoctorCall,
          builder: (context, state) => const SosLevel2DoctorCallScreen(),
        ),
        _pushRoute(
          path: RouteNames.sosLevel3Family,
          builder: (context, state) => const SosLevel3CaregiverCallScreen(),
        ),

        // ==================== MODULE 6: CARE CIRCLE, CHAT, PROFILE, SETTINGS & CAREGIVER (15 SCREENS) ====================
        _pushRoute(
          path: RouteNames.careCircleList,
          builder: (context, state) => const CareCircleDirectoryScreen(),
        ),
        _pushRoute(
          path: RouteNames.careCircleQrScan,
          builder: (context, state) => const SmartQrScannerScreen(),
        ),
        _pushRoute(
          path: RouteNames.careCircleMember,
          builder: (context, state) => LinkedCareMemberDetailsScreen(
            memberId: state.pathParameters['id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.chatRooms,
          builder: (context, state) => const HealthcareMessagesInboxScreen(),
        ),
        _pushRoute(
          path: RouteNames.chatDirect,
          builder: (context, state) => DirectCareChatScreen(
            roomId: state.pathParameters['room_id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.editProfile,
          builder: (context, state) => const EditProfileScreen(),
        ),
        _pushRoute(
          path: RouteNames.patientProfile,
          builder: (context, state) => const PatientProfileScreen(),
        ),
        _tabRoute(
          path: RouteNames.settingsMain,
          builder: (context, state) => const SettingsMainScreen(),
        ),
        _pushRoute(
          path: RouteNames.helpSupport,
          builder: (context, state) => const HelpSupportScreen(),
        ),
        _pushRoute(
          path: RouteNames.aboutLegal,
          builder: (context, state) => const AboutApplicationScreen(),
        ),
        _pushRoute(
          path: RouteNames.notifications,
          builder: (context, state) => const NotificationsCenterScreen(),
        ),
        _pushRoute(
          path: RouteNames.bookAppointment,
          builder: (context, state) => const BookAppointmentScreen(),
        ),
        _tabRoute(
          path: RouteNames.caregiverHome,
          builder: (context, state) => const CaregiverHomeScreen(),
        ),
        _pushRoute(
          path: RouteNames.caregiverSosMap,
          builder: (context, state) => CaregiverSosLiveMapScreen(
            incidentId: state.pathParameters['id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.caregiverMissedDose,
          builder: (context, state) => CaregiverMissedDoseScreen(
            doseLogId: state.pathParameters['dose_log_id'] ?? '',
          ),
        ),
        _pushRoute(
          path: RouteNames.caregiverMissedDoseLegacyAlias,
          builder: (context, state) => CaregiverMissedDoseScreen(
            doseLogId: state.pathParameters['id'] ?? '',
          ),
        ),

        // ==================== MODULE 7: DOCTOR CLINICAL PORTAL (5 SCREENS) ====================
        _tabRoute(
          path: RouteNames.doctorHome,
          builder: (context, state) => const DoctorHomeScreen(),
        ),
        _tabRoute(
          path: RouteNames.doctorPatients,
          builder: (context, state) => const DoctorPatientsScreen(),
        ),
        _pushRoute(
          path: RouteNames.doctorPatientFile,
          builder: (context, state) => DoctorPatientClinicalFileScreen(
            patientId: state.pathParameters['id'] ?? '',
          ),
        ),
        _tabRoute(
          path: RouteNames.doctorAppointments,
          builder: (context, state) => const DoctorAppointmentsScreen(),
        ),
        _tabRoute(
          path: RouteNames.doctorSettings,
          builder: (context, state) => const DoctorSettingsScreen(),
        ),
      ],
    );
  }
}
