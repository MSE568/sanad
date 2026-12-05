import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'core/bloc/connectivity_bloc/connectivity_bloc.dart';
import 'core/constants/app_dimensions.dart';
import 'core/di/injection_container.dart';
import 'core/network/sanad_network_clients.dart';
import 'core/repositories/sanad_offline_first_repository.dart';
import 'core/responsive/elderly_text_scaler.dart';
import 'core/routing/app_router.dart';
import 'core/routing/route_names.dart';
import 'core/services/callkit_voip_signaling_service.dart';
import 'core/services/firebase_client_service.dart';
import 'core/services/hardware_biometric_channel.dart';
import 'core/services/local_notification_alarm_service.dart';
import 'core/storage/hive/hive_initializer.dart';
import 'core/theme/accessibility_bloc/accessibility_cubit.dart';
import 'core/theme/sanad_theme.dart';
import 'features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import 'features/auth_and_registration/presentation/bloc/otp_and_recovery_bloc.dart';
import 'features/care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import 'features/care_circle_qr_and_chat/presentation/bloc/caregiver_portal_bloc.dart';
import 'features/care_circle_qr_and_chat/presentation/bloc/healthcare_chat_bloc.dart';
import 'features/doctor_clinical_portal/presentation/bloc/doctor_portal_bloc.dart';
import 'features/emergency_sos/presentation/bloc/emergency_sos_bloc.dart';
import 'features/health_record_and_vitals/presentation/bloc/ble_medical_device_bloc.dart';
import 'features/health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import 'features/onboarding_splash/presentation/cubit/splash_onboarding_cubit.dart';
import 'features/patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import 'features/patient_home_and_medications/presentation/bloc/patient_dashboard_bloc.dart';
import 'features/patient_home_and_medications/presentation/bloc/prescription_ocr_bloc.dart';
import 'features/profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';
import 'features/voice_assistant_ai/presentation/bloc/voice_assistant_bloc.dart';
import 'l10n/app_localizations.dart';

class SanadHealthcareApp extends StatefulWidget {
  final GoRouter? router;
  final String initialLocation;
  final bool directBootLockedMode;

  const SanadHealthcareApp({
    super.key,
    this.router,
    this.initialLocation = RouteNames.splash,
    this.directBootLockedMode = false,
  });

  @override
  State<SanadHealthcareApp> createState() => _SanadHealthcareAppState();
}

class _SanadHealthcareAppState extends State<SanadHealthcareApp>
    with WidgetsBindingObserver {
  late final AuthSessionBloc _authSessionBloc = AuthSessionBloc()
    ..add(const AuthSessionRestoreRequested());
  late final GoRouter _router = widget.router ??
      SanadAppRouter.createRouter(
        initialLocation: widget.initialLocation,
        authBloc: _authSessionBloc,
      );
  StreamSubscription<FirebaseIncomingNotificationEvent>? _pushSub;
  StreamSubscription<String>? _voipRouteSub;
  StreamSubscription<({String actionId, String? payload})>? _localNotifSub;
  StreamSubscription<SanadSocketEvent>? _socketSecuritySub;
  late bool _needsDirectBootHiveRetry = widget.directBootLockedMode;
  BuildContext? _providerContext;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (sl.isRegistered<HardwareBiometricAndSosChannel>()) {
      final channel = sl<HardwareBiometricAndSosChannel>();
      channel.setWidgetSosRouteHandler((route) {
        if (mounted) {
          _router.go(route);
        }
      });
      unawaited(
        channel.consumeInitialLockScreenWidgetRoute().then((route) {
          if (mounted && route != null && route.isNotEmpty) {
            _router.go(route);
          }
        }),
      );
      unawaited(_rescheduleAlarmsIfBootPending());
    }
    if (sl.isRegistered<CallKitVoipSignalingService>()) {
      final callkit = sl<CallKitVoipSignalingService>();
      callkit.initializeVoipCallbacks(
        onVoipTokenUpdated: (token) async {
          if (sl.isRegistered<FirebaseClientService>()) {
            await sl<FirebaseClientService>().syncVoipApnsTokenWithBackend(token);
          }
        },
      );
      _voipRouteSub = callkit.voipRouteStream.listen((route) {
        if (mounted && route.isNotEmpty) {
          _router.push(route);
        }
      });
      unawaited(callkit.consumePendingColdStartRoute().then((route) {
        if (mounted && route != null && route.isNotEmpty) {
          _router.push(route);
        }
      }));
    }
    if (sl.isRegistered<LocalNotificationAlarmService>()) {
      final alarmSvc = sl<LocalNotificationAlarmService>();
      _localNotifSub =
          alarmSvc.notificationActions.listen(_handleLocalNotificationAction);
      unawaited(
        alarmSvc.consumePendingBackgroundAction().then((pending) {
          if (pending != null && mounted) {
            _handleLocalNotificationAction(pending);
          }
        }),
      );
    }
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSecuritySub = sl<SanadRealtimeSocketClient>()
          .events
          .where((e) => e.eventName == 'session:care_link_revoked')
          .listen(_handleCareLinkRevokedSocketEvent);
    }
    if (sl.isRegistered<FirebaseClientService>()) {
      _pushSub = sl<FirebaseClientService>().incomingPushStream.listen((evt) {
        if (!mounted) return;
        _navigateFromPushEvent(evt);
      });
    }
  }

  void _navigateFromPushEvent(FirebaseIncomingNotificationEvent evt) {
    final route = evt.data['route']?.toString();
    if (route != null && route.isNotEmpty) {
      _router.push(route);
      return;
    }
    if (evt.eventType.contains('SOS')) {
      final incId = evt.data['incident_id']?.toString();
      if (incId != null && incId.isNotEmpty) {
        _router.push(RouteNames.caregiverSosMap.replaceFirst(':id', incId));
      } else {
        _router.push(RouteNames.caregiverHome);
      }
    } else if (evt.eventType.contains('MISSED_DOSE')) {
      final doseId = evt.data['dose_log_id']?.toString();
      if (doseId != null && doseId.isNotEmpty) {
        _router.push(
          RouteNames.caregiverMissedDose.replaceFirst(':dose_log_id', doseId),
        );
      }
    } else if (evt.eventType.contains('CHAT')) {
      final roomId = evt.data['room_id']?.toString();
      if (roomId != null && roomId.isNotEmpty) {
        _router.push(RouteNames.chatDirect.replaceFirst(':room_id', roomId));
      } else {
        _router.push(RouteNames.chatRooms);
      }
    } else if (evt.eventType.contains('APPOINTMENT')) {
      if (_authSessionBloc.state.selectedRole == SanadUserRole.doctor) {
        _router.push(RouteNames.doctorAppointments);
      } else {
        _router.push(RouteNames.notifications);
      }
    }
  }

  Future<void> _handleLocalNotificationAction(
    ({String actionId, String? payload}) action,
  ) async {
    final payload = action.payload?.trim();
    if (payload != null && payload.startsWith('/')) {
      if (mounted) _router.push(payload);
      return;
    }
    if (payload != null && payload.startsWith('DOSE:')) {
      final parts = payload.split(':');
      final scheduleId = parts.length > 1 ? parts[1] : '';
      final medId = parts.length > 2 ? parts[2] : '';
      if (action.actionId == 'SNOOZE' || action.actionId == 'SNOOZE_15M') {
        if (scheduleId.isNotEmpty &&
            sl.isRegistered<LocalNotificationAlarmService>()) {
          sl<LocalNotificationAlarmService>().snooze15Minutes(scheduleId);
        }
        return;
      }
      if (action.actionId == 'TAKEN' &&
          medId.isNotEmpty &&
          scheduleId.isNotEmpty &&
          sl.isRegistered<SanadOfflineFirstRepository>()) {
        try {
          await sl<SanadOfflineFirstRepository>().recordDoseActionOnlineFirst(
            doseLogId: 'dose_$medId',
            medicationId: medId,
            scheduleId: scheduleId,
            action: 'TAKEN',
            confirmedVia: 'NOTIFICATION_ACTION',
          );
          final pCtx = _providerContext;
          if (pCtx != null && pCtx.mounted) {
            pCtx
                .read<MedicationsBloc>()
                .add(const MedicationsHydrationRequested());
            pCtx
                .read<PatientDashboardBloc>()
                .add(const DashboardHydrationRequested());
          }
        } catch (_) {}
        return;
      }
    }
    if (mounted) {
      _router.push(RouteNames.patientMedications);
    }
  }

  void _handleCareLinkRevokedSocketEvent(SanadSocketEvent evt) {
    final revokedPatientId = evt.payload['patient_id']?.toString();
    if (revokedPatientId != null &&
        revokedPatientId == SanadServiceLocator.currentActivePatientId) {
      SanadServiceLocator.currentActivePatientId = null;
    }
    if (_authSessionBloc.state.status == AuthStatus.authenticated) {
      _authSessionBloc.add(const AuthSessionRestoreRequested());
    }
  }

  Future<void> _rescheduleAlarmsIfBootPending() async {
    if (!sl.isRegistered<HardwareBiometricAndSosChannel>() ||
        !sl.isRegistered<SanadOfflineFirstRepository>() ||
        !sl.isRegistered<LocalNotificationAlarmService>()) {
      return;
    }
    final pending =
        await sl<HardwareBiometricAndSosChannel>().getPendingBootReschedule();
    if (pending == null || !SanadHiveInitializer.isReady) return;
    final repo = sl<SanadOfflineFirstRepository>();
    final meds = repo.loadCachedMedications();
    final medNames = <String, String>{
      for (final m in meds) m.id: m.tradeNameAr,
    };
    final schedules = repo.loadCachedSchedules();
    final alarmService = sl<LocalNotificationAlarmService>();
    for (final s in schedules.where((s) => s.isEnabled)) {
      await alarmService.scheduleDailyMedicationAlarm(
        scheduleId: s.id,
        medicationNameAr: medNames[s.medicationId] ?? 'جرعة الدواء',
        localTimeHhMm: s.scheduledLocalTime,
        medicationId: s.medicationId,
      );
    }
    await sl<HardwareBiometricAndSosChannel>().clearPendingBootReschedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _needsDirectBootHiveRetry) {
      unawaited(() async {
        final res = await SanadHiveInitializer.init();
        if (!mounted) return;
        if (res == HiveInitResult.ready) {
          _needsDirectBootHiveRetry = false;
          _authSessionBloc.add(const AuthSessionRestoreRequested());
          await _rescheduleAlarmsIfBootPending();
        }
      }());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pushSub?.cancel();
    _voipRouteSub?.cancel();
    _localNotifSub?.cancel();
    _socketSecuritySub?.cancel();
    if (widget.router == null) {
      _router.dispose();
    }
    _authSessionBloc.close();
    super.dispose();
  }

  void _syncFeatureBlocsWithAuth(BuildContext context, AuthSessionState state) {
    if (state.status == AuthStatus.authenticated) {
      context.read<ProfileSettingsBloc>().add(const ProfileSettingsHydrationRequested());
      context.read<CareCircleQrBloc>().add(const CareCircleHydrationRequested());
      context.read<HealthcareChatBloc>().add(const ChatInboxHydrationRequested());
      if (state.selectedRole == SanadUserRole.patient) {
        context.read<PatientDashboardBloc>().add(const DashboardHydrationRequested());
        context.read<MedicationsBloc>().add(const MedicationsHydrationRequested());
        context.read<HealthVitalsBloc>().add(const HealthVitalsHydrationRequested());
        context.read<BleMedicalDeviceBloc>().add(const BleHydrationRequested());
      } else if (state.selectedRole == SanadUserRole.caregiver) {
        context.read<CaregiverPortalBloc>().add(const CaregiverHydrationRequested());
      } else if (state.selectedRole == SanadUserRole.doctor) {
        context.read<DoctorPortalBloc>().add(const DoctorHydrationRequested());
      }
    } else if (state.status == AuthStatus.unauthenticated) {
      context.read<OtpAndRecoveryBloc>().add(const OtpRecoveryResetRequested());
      context.read<PatientDashboardBloc>().add(const DashboardResetRequested());
      context.read<MedicationsBloc>().add(const MedicationsResetRequested());
      context.read<PrescriptionOcrBloc>().add(const OcrResetRequested());
      context.read<VoiceAssistantBloc>().add(const VoiceResetRequested());
      context.read<HealthVitalsBloc>().add(const HealthVitalsResetRequested());
      context.read<BleMedicalDeviceBloc>().add(const BleResetRequested());
      context.read<EmergencySosBloc>().add(const SosResetRequested());
      context.read<CareCircleQrBloc>().add(const CareCircleResetRequested());
      context.read<CaregiverPortalBloc>().add(const CaregiverResetRequested());
      context.read<HealthcareChatBloc>().add(const ChatResetRequested());
      context.read<DoctorPortalBloc>().add(const DoctorResetRequested());
      context.read<ProfileSettingsBloc>().add(const ProfileSettingsResetRequested());
      if (sl.isRegistered<LocalNotificationAlarmService>()) {
        unawaited(sl<LocalNotificationAlarmService>().cancelAllAlarms());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => AccessibilityCubit()),
        BlocProvider(
          create: (_) =>
              ConnectivityBloc()..add(const ConnectivityMonitoringStarted()),
        ),
        BlocProvider(create: (_) => SplashOnboardingCubit()),
        BlocProvider.value(value: _authSessionBloc),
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
      child: BlocListener<AuthSessionBloc, AuthSessionState>(
        listenWhen: (p, c) => p.status != c.status || p.userId != c.userId,
        listener: _syncFeatureBlocsWithAuth,
        child: ScreenUtilInit(
          designSize: const Size(
            AppDimensions.designWidth,
            AppDimensions.designHeight,
          ),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (context, _) {
            _providerContext = context;
            return BlocBuilder<AccessibilityCubit, AccessibilityState>(
              builder: (context, accState) {
                return MaterialApp.router(
                  title: 'سَنَد — معك في كل خطوة',
                  debugShowCheckedModeBanner: false,
                  locale: const Locale('ar', 'EG'),
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates: AppLocalizations.localizationsDelegates,
                  theme: SanadTheme.buildLightTheme(
                    highContrast: accState.highContrastEnabled,
                  ),
                  routerConfig: _router,
                  builder: (context, child) {
                    final resolvedScaler = ElderlyTextScaler.resolve(
                      context,
                      accState.fontScalePreset,
                    );
                    return Directionality(
                      textDirection: TextDirection.rtl,
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: resolvedScaler,
                          disableAnimations:
                              MediaQuery.of(context).disableAnimations ||
                                  accState.reduceMotionEnabled,
                        ),
                        child: child ?? const SizedBox.shrink(),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}
