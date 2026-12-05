import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/core/routing/role_navigation_guard.dart';
import 'package:sanad_healthcare/core/routing/route_names.dart';
import 'package:sanad_healthcare/core/services/ble_gatt_medical_service.dart';
import 'package:sanad_healthcare/core/services/callkit_voip_signaling_service.dart';
import 'package:sanad_healthcare/core/services/drug_interaction_checker_service.dart';
import 'package:sanad_healthcare/core/services/offline_voice_fallback_service.dart';
import 'package:sanad_healthcare/core/services/pdf_report_generator.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';

void main() {
  group('SANAD Core Production Services & Security Guards (v2.5.0-Audited)', () {
    test('OfflineVoiceFallbackService classifies all 4 offline senior commands + fallback', () {
      final sos = OfflineVoiceFallbackService.evaluateOfflineUtterance('الحقوني قلبي واجعني');
      expect(sos.actionType, OfflineVoiceActionType.triggerEmergencySos);
      expect(sos.targetRoute, RouteNames.sosHub);

      final taken = OfflineVoiceFallbackService.evaluateOfflineUtterance('يا سند أخدت برشامة الصبح');
      expect(taken.actionType, OfflineVoiceActionType.confirmCurrentDose);

      final snooze = OfflineVoiceFallbackService.evaluateOfflineUtterance('أجّل التذكير بعد شوية');
      expect(snooze.actionType, OfflineVoiceActionType.snoozeReminder15m);

      final nav = OfflineVoiceFallbackService.evaluateOfflineUtterance('افتح أدويتي');
      expect(nav.actionType, OfflineVoiceActionType.navigateToRoute);
      expect(nav.targetRoute, RouteNames.patientMedications);

      final cloudOnly = OfflineVoiceFallbackService.evaluateOfflineUtterance('حلل صورة الروشتة دي');
      expect(cloudOnly.actionType, OfflineVoiceActionType.serverRequiredFallback);
      expect(cloudOnly.spokenReplyAr, OfflineVoiceFallbackService.offlineServerRequiredReplyAr);
    });

    test('PdfClinicalReportGenerator handles Arabic text safely and produces valid %PDF-1.4', () {
      final pdfBytes = PdfClinicalReportGenerator.buildClinicalSummaryPdfBytes(
        patientCode: 'SND-84920',
        patientNameEn: 'أحمد عبد الرحمن المنشاوي',
        cssScorePercent: 92,
        latestBp: '122/78',
        latestGlucose: '115',
        latestHeartRate: 72,
        latestSpo2: 98,
        latestTempCelsius: 36.6,
        doctorRecommendation: 'الاستمرار على كونكور 5 ملجم صباحاً بعد الأكل',
        activeMedicationsEn: const ['كونكور 5 ملجم - قرص واحد صباحاً بعد الأكل'],
      );
      final text = ascii.decode(pdfBytes);
      expect(text.startsWith('%PDF-1.4\n'), isTrue);
      expect(text.contains('SND-84920'), isTrue);
      expect(text.contains('Concor'), isTrue);
      expect(text.contains(r'92% \(STABLE\)'), isTrue);
      expect(text.trimRight().endsWith('%%EOF'), isTrue);
    });

    test('RoleNavigationGuard enforces unauthenticated, pending-doctor, cross-role & SOS rules', () {
      // Unauthenticated user blocked from protected routes -> /login
      const unauth = AuthSessionState(status: AuthStatus.unauthenticated);
      expect(
        RoleNavigationGuard.evaluateRedirect(
          targetLocation: RouteNames.patientHome,
          authState: unauth,
        ),
        RouteNames.login,
      );
      // SOS routes are ALWAYS accessible even unauthenticated
      expect(
        RoleNavigationGuard.evaluateRedirect(
          targetLocation: RouteNames.sosHub,
          authState: unauth,
        ),
        isNull,
      );

      const pendingDoctor = AuthSessionState(
        selectedRole: SanadUserRole.doctor,
        status: AuthStatus.doctorPendingAudit,
      );
      expect(
        RoleNavigationGuard.evaluateRedirect(
          targetLocation: RouteNames.doctorHome,
          authState: pendingDoctor,
        ),
        RouteNames.doctorPendingAudit,
      );

      // Patient blocked from Doctor portal -> redirected to patientHome
      const patient = AuthSessionState(
        selectedRole: SanadUserRole.patient,
        status: AuthStatus.authenticated,
      );
      expect(
        RoleNavigationGuard.evaluateRedirect(
          targetLocation: RouteNames.doctorHome,
          authState: patient,
        ),
        RouteNames.patientHome,
      );

      const verifiedDoctor = AuthSessionState(
        selectedRole: SanadUserRole.doctor,
        status: AuthStatus.authenticated,
      );
      expect(
        RoleNavigationGuard.evaluateRedirect(
          targetLocation: RouteNames.doctorHome,
          authState: verifiedDoctor,
        ),
        isNull,
      );
    });

    test('CSS v2.5 piecewise-linear calculator is continuous (zero cliffs) and enforces hard caps', () {
      final (s100, _) = HealthVitalsBloc.computeCssV25(
        systolicBp: 100,
        diastolicBp: 70,
        heartRateBpm: 72,
        spo2Percent: 98,
        tempCelsius: 36.6,
      );
      final (s99, _) = HealthVitalsBloc.computeCssV25(
        systolicBp: 99,
        diastolicBp: 70,
        heartRateBpm: 72,
        spo2Percent: 98,
        tempCelsius: 36.6,
      );
      expect((s100 - s99).abs(), lessThanOrEqualTo(5));

      final (hypoGlu, _) = HealthVitalsBloc.computeCssV25(
        systolicBp: 120,
        diastolicBp: 80,
        heartRateBpm: 72,
        spo2Percent: 98,
        tempCelsius: 36.6,
        glucoseMgDl: 52,
      );
      expect(hypoGlu, lessThanOrEqualTo(20));
    });

    test('OfflineDrugCatalogService.sanitizeFtsQuery neutralizes FTS5 syntax crash characters', () {
      final q = OfflineDrugCatalogService.sanitizeFtsQuery('concor (5mg) + زنك - *');
      expect(q, '"concor"* "5mg"* "زنك"*');
    });

    test('BleGattMedicalService & CallKitVoipSignalingService follow medical GATT & SOS contracts', () {
      final ble = BleGattMedicalService();
      expect(ble.buildGlucometerFetchStoredRecordsCommand(), Uint8List.fromList([0x01, 0x01]));
      final bp = ble.decodeBloodPressureNotification(
        Uint8List.fromList([0x04, 0x7D, 0x00, 0x52, 0x00, 0x60, 0x00, 0x4A, 0x00]),
      );
      expect(bp?.systolicMmHg, 125.0);

      final callkit = CallKitVoipSignalingService()
        ..onIncomingEmergencySosVoipPush(incidentId: 'inc-991');
      expect(callkit.acceptAndResolveTargetRoute(), '/caregiver/sos-live-map/inc-991');
    });
  });
}
