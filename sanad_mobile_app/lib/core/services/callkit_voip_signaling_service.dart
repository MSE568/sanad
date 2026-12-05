import 'dart:async';

import 'package:flutter/services.dart';
import '../routing/route_names.dart';

enum IncomingEmergencyCallState {
  idle,
  ringingFullScreenBypassDnd,
  acceptedNavigatingToLiveMap,
  declinedEscalatedToNextCaregiver,
}

/// CallKit (iOS PushKit VoIP) & Android Full-Screen Intent Emergency Signaling Coordinator (`SANAD_15`).
class CallKitVoipSignalingService {
  static const MethodChannel _voipChannel =
      MethodChannel('eg.gov.sanad/voip_pushkit');

  IncomingEmergencyCallState _state = IncomingEmergencyCallState.idle;
  String? _activeIncidentId;
  String? _cachedVoipToken;
  final StreamController<String> _voipRouteController =
      StreamController<String>.broadcast();
  bool _initialized = false;

  IncomingEmergencyCallState get state => _state;
  String? get activeIncidentId => _activeIncidentId;
  String? get cachedVoipToken => _cachedVoipToken;
  Stream<String> get voipRouteStream => _voipRouteController.stream;

  void initializeVoipCallbacks({
    Future<void> Function(String token)? onVoipTokenUpdated,
  }) {
    if (_initialized) return;
    _initialized = true;
    _voipChannel.setMethodCallHandler((call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? const {};
      switch (call.method) {
        case 'onVoipTokenUpdated':
          final token = (args['voip_token'] ?? '').toString().trim();
          if (token.isNotEmpty) {
            _cachedVoipToken = token;
            if (onVoipTokenUpdated != null) {
              await onVoipTokenUpdated(token);
            }
          }
          break;
        case 'onCallKitAnswered':
          final incidentId = (args['incident_id'] ?? '').toString().trim();
          if (incidentId.isNotEmpty) {
            onIncomingEmergencySosVoipPush(incidentId: incidentId);
            _voipRouteController.add(acceptAndResolveTargetRoute());
          }
          break;
        case 'onCallKitEnded':
          declineCall();
          break;
      }
    });
  }

  Future<String?> consumePendingColdStartRoute() async {
    try {
      final pending =
          await _voipChannel.invokeMapMethod<String, dynamic>('getPendingVoipAction');
      if (pending == null) return null;
      final action = (pending['action'] ?? '').toString();
      final incidentId = (pending['incident_id'] ?? '').toString().trim();
      if (action == 'ANSWERED' && incidentId.isNotEmpty) {
        onIncomingEmergencySosVoipPush(incidentId: incidentId);
        return acceptAndResolveTargetRoute();
      }
    } catch (_) {}
    return null;
  }

  Future<String?> fetchIosVoipPushToken() async {
    try {
      final token = await _voipChannel.invokeMethod<String>('getVoipPushToken');
      if (token != null && token.trim().isNotEmpty) {
        _cachedVoipToken = token.trim();
      }
      return token;
    } catch (_) {
      return null;
    }
  }

  void onIncomingEmergencySosVoipPush({required String incidentId}) {
    _activeIncidentId = incidentId;
    _state = IncomingEmergencyCallState.ringingFullScreenBypassDnd;
  }

  String acceptAndResolveTargetRoute() {
    _state = IncomingEmergencyCallState.acceptedNavigatingToLiveMap;
    final id = _activeIncidentId;
    if (id == null || id.isEmpty) {
      return RouteNames.caregiverHome;
    }
    return RouteNames.caregiverSosMap.replaceFirst(':id', id);
  }

  void declineCall() {
    _state = IncomingEmergencyCallState.declinedEscalatedToNextCaregiver;
  }

  void reset() {
    _state = IncomingEmergencyCallState.idle;
    _activeIncidentId = null;
  }
}
