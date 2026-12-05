import 'dart:async';

import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:uuid/uuid.dart';

class SanadIdempotencyAndAbacInterceptor extends Interceptor {
  final String? Function() _getAccessToken;
  final String? Function() _getActivePatientId;
  final Future<String?> Function()? _refreshAccessToken;
  final Dio? _retryDio;
  final Uuid _uuid = const Uuid();
  Completer<String?>? _refreshCompleter;

  SanadIdempotencyAndAbacInterceptor(
    this._getAccessToken,
    this._getActivePatientId, {
    Future<String?> Function()? refreshAccessToken,
    Dio? retryDio,
  })  : _refreshAccessToken = refreshAccessToken,
        _retryDio = retryDio;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    final activePatientId = _getActivePatientId();
    if (activePatientId != null && activePatientId.isNotEmpty) {
      options.headers['X-Active-Patient-Id'] = activePatientId;
    }
    if (const {'POST', 'PATCH', 'PUT', 'DELETE'}
        .contains(options.method.toUpperCase())) {
      options.headers.putIfAbsent('X-Idempotency-Key', () => _uuid.v7());
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final path = err.requestOptions.path;
    final alreadyRetried = err.requestOptions.extra['_sanad_retried'] == true;
    final skipRefreshPaths =
        path.contains('/auth/login') ||
        path.contains('/auth/token/refresh') ||
        path.contains('/auth/refresh') ||
        path.contains('/auth/register') ||
        path.contains('/auth/firebase');

    if (statusCode == 401 &&
        !alreadyRetried &&
        !skipRefreshPaths &&
        _refreshAccessToken != null &&
        _retryDio != null) {
      try {
        String? freshToken;
        if (_refreshCompleter != null) {
          freshToken = await _refreshCompleter!.future;
        } else {
          _refreshCompleter = Completer<String?>();
          try {
            freshToken = await _refreshAccessToken();
            _refreshCompleter!.complete(freshToken);
          } catch (e) {
            _refreshCompleter!.complete(null);
          } finally {
            _refreshCompleter = null;
          }
        }
        if (freshToken != null && freshToken.isNotEmpty) {
          final opts = err.requestOptions;
          opts.extra['_sanad_retried'] = true;
          opts.headers['Authorization'] = 'Bearer $freshToken';
          final retried = await _retryDio.fetch<dynamic>(opts);
          return handler.resolve(retried);
        }
      } catch (_) {}
    }
    handler.next(err);
  }
}

class SanadSocketEvent {
  final String eventName;
  final Map<String, dynamic> payload;

  const SanadSocketEvent({required this.eventName, required this.payload});
}

class SanadRealtimeSocketClient {
  io.Socket? _socket;
  String? _activePatientRoomId;
  String? _activeEmergencyIncidentId;
  final Set<String> _joinedChatRooms = <String>{};

  final StreamController<SanadSocketEvent> _eventController =
      StreamController<SanadSocketEvent>.broadcast();

  Stream<SanadSocketEvent> get events => _eventController.stream;
  bool get isConnected => _socket?.connected ?? false;

  static const List<String> canonicalEvents = [
    'sos:location_update',
    'sos:critical_family_alert',
    'dose:missed_escalation',
    'session:care_link_revoked',
    'vitals:abnormal_doctor_alert',
    'chat:message_received',
  ];

  void connect({required String baseUrl, required String jwtAccessToken}) {
    _socket?.dispose();
    _socket = io.io(
      baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': jwtAccessToken})
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(2000)
          .build(),
    );

    _socket!.onConnect((_) {
      if (_activePatientRoomId != null && _activePatientRoomId!.isNotEmpty) {
        joinPatientRoom(_activePatientRoomId!);
      }
      if (_activeEmergencyIncidentId != null &&
          _activeEmergencyIncidentId!.isNotEmpty) {
        joinEmergencySosRoom(_activeEmergencyIncidentId!);
      }
      for (final roomId in _joinedChatRooms) {
        _socket?.emit('join_chat_room', {'room_id': roomId});
      }
    });

    for (final evtName in canonicalEvents) {
      _socket!.on(evtName, (data) {
        final map = data is Map
            ? Map<String, dynamic>.from(data)
            : <String, dynamic>{'raw': data};
        _eventController.add(
          SanadSocketEvent(eventName: evtName, payload: map),
        );
      });
    }

    _socket!.connect();
  }

  void joinPatientRoom(
    String patientId, {
    String requiredFlag = 'can_view_daily_vitals',
  }) {
    _activePatientRoomId = patientId;
    if (_socket?.connected ?? false) {
      _socket!.emit('join_patient_telemetry_room', {
        'patient_id': patientId,
        'required_flag': requiredFlag,
      });
    }
  }

  void joinChatRoom(String roomId) {
    _joinedChatRooms.add(roomId);
    if (_socket?.connected ?? false) {
      _socket!.emit('join_chat_room', {'room_id': roomId});
    }
  }

  void joinEmergencySosRoom(String patientIdOrIncidentId, {String? patientId}) {
    final targetPid = patientId ?? _activePatientRoomId ?? patientIdOrIncidentId;
    _activeEmergencyIncidentId = targetPid;
    if ((_socket?.connected ?? false) && targetPid.isNotEmpty) {
      _socket!.emit('join_patient_telemetry_room', {
        'patient_id': targetPid,
        'required_flag': 'can_receive_sos_alerts',
      });
    }
  }

  void emitPatientSosLiveLocation({
    required String incidentId,
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  }) {
    if (_socket?.connected ?? false) {
      _socket!.emit('patient_sos_live_location', {
        'incident_id': incidentId,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_meters': accuracyMeters,
      });
    }
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
    _activePatientRoomId = null;
    _activeEmergencyIncidentId = null;
    _joinedChatRooms.clear();
  }
}
