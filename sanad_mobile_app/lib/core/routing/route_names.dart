/// Complete 45-Mobile-Screen GoRouter Route Registry (aligned 100% with SANAD_09 Traceability Matrix).
/// Note: Screens 41 (/admin/verifications) and 47 (/pharmacy/orders) belong to `sanad_web_portals`.
abstract final class RouteNames {
  // Module 1: Splash & Onboarding (Screens 24, 23, 22, 21)
  static const String splash = '/splash'; // Screen 24
  static const String onboardingStep1 = '/onboarding/step-1'; // Screen 23
  static const String onboardingStep2 = '/onboarding/step-2'; // Screen 22
  static const String onboardingStep3 = '/onboarding/step-3'; // Screen 21

  // Module 2: Auth, Role Selection, Registration & Recovery (Screens 20, 19, 18, 01, 33, 42, 08, 07, 02, 13)
  static const String login = '/auth/login'; // Screen 20
  static const String roleSelection = '/auth/role-selection'; // Screen 19
  static const String registerPatient = '/auth/register/patient'; // Screen 18
  static const String registerCaregiver = '/auth/register/caregiver'; // Screen 01
  static const String registerDoctor = '/auth/register/doctor'; // Screen 33
  static const String doctorPendingAudit = '/doctor/pending-audit'; // Screen 42
  static const String forgotPassword = '/auth/forgot-password'; // Screen 08
  static const String otpVerify = '/auth/otp/verify'; // Screen 07
  static const String resetPassword = '/auth/otp/success'; // Screen 02 (Master 01 canonical)
  static const String changePassword = '/auth/reset-password'; // Screen 13 (Master 01 canonical)
  static const String settingsChangePasswordAlias = '/settings/change-password';

  // Module 3: Patient Home, Medications & AI OCR (Screens 17, 16, 27, 28, 32)
  static const String patientHome = '/patient/home'; // Screen 17
  static const String patientMedications = '/patient/medications'; // Screen 16
  static const String medicationDetails = '/patient/medications/:id'; // Screen 27
  static const String addMedication = '/patient/medications/add'; // Screen 28
  static const String ocrReview = '/patient/ocr/review/:job_id'; // Screen 32
  static const String voiceAssistant = '/patient/voice-assistant'; // Voice AI Drawer/Screen

  // Module 4: Health Record, Vitals & BLE Pairing (Screens 15, 46)
  static const String patientHealthRecord = '/patient/health-record'; // Screen 15
  static const String bleDevicePairing = '/patient/vitals/ble-pairing'; // Screen 46

  // Module 5: 3-Tier Emergency SOS (Screens 06, 03, 05, 04)
  static const String sosHub = '/sos/hub'; // Screen 06
  static const String sosLevel1Ambulance = '/sos/level-1-ambulance'; // Screen 03
  static const String sosLevel2DoctorCall = '/sos/level-2-doctor-call'; // Screen 05
  static const String sosLevel3Family = '/sos/level-3-family'; // Screen 04

  // Module 6: Care Circle, QR, Chat, Profile, Settings & Caregiver Portal (Screens 26, 30, 25, 29, 31, 09, 10, 14, 11, 12, 38, 39, 43, 44, 45)
  static const String careCircleList = '/care-circle/list'; // Screen 26
  static const String careCircleQrScan = '/care-circle/qr-scan'; // Screen 30
  static const String careCircleMember = '/care-circle/member/:id'; // Screen 25
  static const String chatRooms = '/chat/rooms'; // Screen 29
  static const String chatDirect = '/chat/rooms/:room_id'; // Screen 31
  static const String patientProfile = '/patient/profile'; // Screen 09
  static const String editProfile = '/patient/profile/edit'; // Screen 10
  static const String settingsMain = '/settings/main'; // Screen 14
  static const String helpSupport = '/settings/help-support'; // Screen 11
  static const String aboutLegal = '/settings/about-legal'; // Screen 12
  static const String notifications = '/notifications'; // Screen 38
  static const String bookAppointment = '/patient/appointments/book'; // Screen 39
  static const String caregiverHome = '/caregiver/home'; // Screen 43
  static const String caregiverSosMap = '/caregiver/sos-live-map/:id'; // Screen 44
  static const String caregiverMissedDose =
      '/caregiver/missed-dose-alert/:dose_log_id'; // Screen 45 (Master 01 & 06 canonical)
  static const String caregiverMissedDoseLegacyAlias = '/caregiver/missed-dose/:id';

  // Module 7: Doctor Clinical Portal (Screens 37, 35, 34, 36, 40)
  static const String doctorHome = '/doctor/home'; // Screen 37
  static const String doctorPatients = '/doctor/patients'; // Screen 35
  static const String doctorPatientFile = '/doctor/patients/:id'; // Screen 34
  static const String doctorAppointments = '/doctor/appointments'; // Screen 36
  static const String doctorSettings = '/doctor/settings'; // Screen 40
}
