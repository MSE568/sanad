import 'package:dio/dio.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:get_it/get_it.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import '../network/sanad_network_clients.dart';
import '../repositories/sanad_offline_first_repository.dart';
import '../services/audio_session_coordinator.dart';
import '../services/ble_gatt_medical_service.dart';
import '../services/callkit_voip_signaling_service.dart';
import '../services/drug_interaction_checker_service.dart';
import '../services/firebase_client_service.dart';
import '../services/hardware_biometric_channel.dart';
import '../services/health_connect_kit_service.dart';
import '../services/livekit_webrtc_call_service.dart';
import '../services/local_notification_alarm_service.dart';
import '../services/location_gps_service.dart';
import '../services/offline_voice_fallback_service.dart';
import '../services/pdf_report_generator.dart';
import '../services/tts_voice_service.dart';
import '../services/voice_recorder_waveform_service.dart';

final GetIt sl = GetIt.instance;

/// Centralized `GetIt` Dependency Injection Container (`SANAD Master 02`).
abstract final class SanadServiceLocator {
  /// Connects directly to the live SANAD cloud backend (`16.171.141.220`)
  /// with encrypted Hive offline-first cache & sync fallback.
  static const bool kLocalStandaloneMode = false;

  /// Temporarily disables mandatory SMS OTP verification during registration/recovery
  /// while paid SMS gateway credentials are paused.
  static const bool kOtpVerificationEnabled = false;

  static String? currentJwtAccessToken;
  static String? currentRefreshToken;
  static String? currentActivePatientId;
  static String configuredApiBaseUrl = resolveDefaultApiBaseUrl();

  static String resolveDefaultApiBaseUrl() {
    const defined = String.fromEnvironment('SANAD_API_BASE_URL');
    if (defined.isNotEmpty) return defined;
    return 'http://16.171.141.220';
  }

  static Future<void> init({String? apiBaseUrl}) async {
    if (sl.isRegistered<SanadOfflineFirstRepository>()) return;

    configuredApiBaseUrl = (apiBaseUrl != null && apiBaseUrl.trim().isNotEmpty)
        ? apiBaseUrl.trim()
        : resolveDefaultApiBaseUrl();

    final dio = Dio(
      BaseOptions(
        baseUrl: configuredApiBaseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    final refreshDio = Dio(
      BaseOptions(
        baseUrl: configuredApiBaseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );

    final repository = SanadOfflineFirstRepository(
      dio,
      refreshDio: refreshDio,
      localStandaloneMode: kLocalStandaloneMode,
    );

    dio.interceptors.add(
      SanadIdempotencyAndAbacInterceptor(
        () => currentJwtAccessToken,
        () => currentActivePatientId,
        refreshAccessToken: repository.refreshAccessToken,
        retryDio: refreshDio,
      ),
    );

    final tts = FlutterTts();
    final player = AudioPlayer();
    final recorder = AudioRecorder();
    final audioCoordinator = SanadAudioSessionCoordinator(tts, player, recorder);

    sl.registerSingleton<Dio>(dio);
    sl.registerSingleton<SanadOfflineFirstRepository>(repository);
    sl.registerLazySingleton<SanadRealtimeSocketClient>(
      SanadRealtimeSocketClient.new,
    );
    sl.registerSingleton<SanadAudioSessionCoordinator>(audioCoordinator);
    sl.registerLazySingleton<TtsVoiceService>(
      () => TtsVoiceService(sl<SanadAudioSessionCoordinator>(), tts),
    );
    sl.registerLazySingleton<VoiceRecorderWaveformService>(
      () => VoiceRecorderWaveformService(
        recorder,
        sl<SanadAudioSessionCoordinator>(),
      ),
    );
    sl.registerLazySingleton<OfflineVoiceFallbackService>(
      OfflineVoiceFallbackService.new,
    );
    sl.registerLazySingleton<OfflineDrugCatalogService>(
      OfflineDrugCatalogService.new,
    );
    sl.registerLazySingleton<HardwareBiometricAndSosChannel>(
      HardwareBiometricAndSosChannel.new,
    );
    sl.registerLazySingleton<LocationGpsAndEmergencyFallbackService>(
      () => LocationGpsAndEmergencyFallbackService(
        sl<HardwareBiometricAndSosChannel>(),
      ),
    );
    sl.registerLazySingleton<LocalNotificationAlarmService>(
      () => LocalNotificationAlarmService(
        player,
        sl<TtsVoiceService>(),
        sl<SanadAudioSessionCoordinator>(),
      ),
    );
    sl.registerLazySingleton<FirebaseClientService>(
      () => FirebaseClientService(
        sl<Dio>(),
        localNotifications: sl<LocalNotificationAlarmService>(),
      ),
    );
    sl.registerLazySingleton<BleGattMedicalService>(BleGattMedicalService.new);
    sl.registerLazySingleton<HealthConnectKitService>(
      HealthConnectKitService.new,
    );
    sl.registerLazySingleton<LiveKitWebRtcCallService>(
      () => LiveKitWebRtcCallService(
        sl<Dio>(),
        sl<SanadAudioSessionCoordinator>(),
      ),
    );
    sl.registerLazySingleton<CallKitVoipSignalingService>(
      CallKitVoipSignalingService.new,
    );
    sl.registerLazySingleton<PdfClinicalReportGenerator>(
      PdfClinicalReportGenerator.new,
    );

    try {
      await audioCoordinator.initInterruptionListener();
    } catch (_) {}
    try {
      await sl<OfflineDrugCatalogService>().initialize();
    } catch (_) {}
  }

  static void connectRealtimeSocketIfAuthenticated() {
    if (kLocalStandaloneMode) return;
    final token = currentJwtAccessToken;
    if (token == null || token.isEmpty) return;
    if (!sl.isRegistered<SanadRealtimeSocketClient>()) return;
    final socket = sl<SanadRealtimeSocketClient>();
    socket.connect(baseUrl: configuredApiBaseUrl, jwtAccessToken: token);
    if (currentActivePatientId != null && currentActivePatientId!.isNotEmpty) {
      socket.joinPatientRoom(currentActivePatientId!);
    }
  }

  static Future<void> clearSessionTokens({
    bool destroyEncryptionKey = false,
  }) async {
    currentJwtAccessToken = null;
    currentRefreshToken = null;
    currentActivePatientId = null;
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      sl<SanadRealtimeSocketClient>().dispose();
    }
    if (sl.isRegistered<FirebaseClientService>()) {
      await sl<FirebaseClientService>().signOut();
    }
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      await sl<SanadOfflineFirstRepository>().clearAllSessionCaches(
        destroyEncryptionKey: destroyEncryptionKey,
      );
    }
  }
}
