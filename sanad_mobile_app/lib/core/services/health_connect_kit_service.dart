import 'package:flutter/services.dart';

/// Android Health Connect & Apple HealthKit Read-Only Vital Aggregator (`SANAD_03`).
/// Strictly fails closed when native Health Connect / HealthKit is absent on the device —
/// never fabricates synthetic heart rate or SpO2 readings.
class HealthConnectKitService {
  static const MethodChannel _channel =
      MethodChannel('eg.gov.sanad/health_connect');

  static const List<String> requestedHealthPermissions = [
    'android.permission.health.READ_BLOOD_PRESSURE',
    'android.permission.health.READ_HEART_RATE',
    'android.permission.health.READ_OXYGEN_SATURATION',
    'android.permission.health.READ_BLOOD_GLUCOSE',
  ];

  bool _isAuthorized = false;
  bool get isAuthorized => _isAuthorized;

  Future<bool> isHealthPlatformAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isHealthPlatformAvailable') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestReadPermissions() async {
    try {
      final granted = await _channel.invokeMethod<bool>(
        'requestReadPermissions',
        {'permissions': requestedHealthPermissions},
      );
      _isAuthorized = granted ?? false;
      return _isAuthorized;
    } catch (_) {
      _isAuthorized = false;
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchRecentWearableVitals() async {
    if (!_isAuthorized) return const [];
    try {
      final raw = await _channel
          .invokeListMethod<dynamic>('fetchRecentWearableVitals');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
