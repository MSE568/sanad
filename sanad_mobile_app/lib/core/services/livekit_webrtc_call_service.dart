import 'dart:async';

import 'package:dio/dio.dart';
import 'package:livekit_client/livekit_client.dart';

import '../di/injection_container.dart';
import 'audio_session_coordinator.dart';

enum UrgentDoctorCallPhase {
  idle,
  awaitingDualConsent,
  ringingPrimaryDoctor,
  escalatedToBackupAndCaregiver,
  connectedRecordingActive,
  ended,
}

/// Level-2 Emergency Doctor WebRTC SFU + Law 151/2020 Dual-Consent Egress Service (`SANAD_02 & SANAD_04`).
/// Connects to the real LiveKit SFU room using `livekit_client` with a server-issued JWT room token.
class LiveKitWebRtcCallService {
  static const Duration primaryDoctorRingTimeout = Duration(seconds: 30);

  final Dio _dio;
  final SanadAudioSessionCoordinator _audioCoordinator;
  UrgentDoctorCallPhase _phase = UrgentDoctorCallPhase.idle;
  Timer? _timeoutTimer;
  Room? _room;
  bool _isMicMuted = false;

  LiveKitWebRtcCallService(this._dio, this._audioCoordinator);

  UrgentDoctorCallPhase get phase => _phase;
  Room? get activeRoom => _room;
  bool get isConnected => _room?.connectionState == ConnectionState.connected;
  bool get isMicMuted => _isMicMuted;

  Future<Map<String, dynamic>> startUrgentDoctorCall({
    required String incidentId,
    required bool patientRecordingConsent,
    Duration? overrideRingTimeout,
    void Function()? on30sTimeoutEscalation,
  }) async {
    if (!patientRecordingConsent) {
      _phase = UrgentDoctorCallPhase.awaitingDualConsent;
      throw StateError('LAW_151_2020_PATIENT_RECORDING_CONSENT_REQUIRED');
    }

    await _audioCoordinator.acquireForEmergencyVoipCall(enableSpeakerphone: true);
    _phase = UrgentDoctorCallPhase.ringingPrimaryDoctor;

    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(overrideRingTimeout ?? primaryDoctorRingTimeout, () {
      if (_phase == UrgentDoctorCallPhase.ringingPrimaryDoctor) {
        _phase = UrgentDoctorCallPhase.escalatedToBackupAndCaregiver;
        on30sTimeoutEscalation?.call();
      }
    });

    if (SanadServiceLocator.kLocalStandaloneMode) {
      _timeoutTimer?.cancel();
      _isMicMuted = false;
      _phase = UrgentDoctorCallPhase.connectedRecordingActive;
      return {
        'incident_id': incidentId,
        'local_standalone_call': true,
      };
    }

    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '/api/v1/sos/$incidentId/webrtc-token',
        queryParameters: {'patient_consent': true, 'join_waiting_room': true},
      );
      final data = resp.data ?? const <String, dynamic>{};
      final wsUrl = data['livekit_ws_url']?.toString() ?? '';
      final token = (data['webrtc_access_token'] ??
              data['webrtc_token'] ??
              data['token'] ??
              '')
          .toString();
      if (wsUrl.isEmpty || token.isEmpty) {
        throw StateError('LIVEKIT_ROOM_TOKEN_UNAVAILABLE');
      }

      await _room?.disconnect();
      final room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
        ),
      );
      await room.connect(wsUrl, token);
      await room.localParticipant?.setMicrophoneEnabled(true);
      _room = room;
      _isMicMuted = false;

      _phase = UrgentDoctorCallPhase.connectedRecordingActive;
      _timeoutTimer?.cancel();
      return data;
    } catch (_) {
      _timeoutTimer?.cancel();
      if (_phase == UrgentDoctorCallPhase.ringingPrimaryDoctor) {
        _phase = UrgentDoctorCallPhase.idle;
      }
      rethrow;
    }
  }

  Future<void> toggleMicrophone() async {
    final local = _room?.localParticipant;
    if (local == null) return;
    _isMicMuted = !_isMicMuted;
    await local.setMicrophoneEnabled(!_isMicMuted);
  }

  Future<void> endCall() async {
    _timeoutTimer?.cancel();
    try {
      await _room?.disconnect();
      await _room?.dispose();
    } catch (_) {}
    _room = null;
    _isMicMuted = false;
    _phase = UrgentDoctorCallPhase.ended;
    await _audioCoordinator.releaseSession();
  }
}
