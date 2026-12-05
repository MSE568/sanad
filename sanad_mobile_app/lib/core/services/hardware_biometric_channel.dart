import 'package:flutter/services.dart';

/// Bridges Dart to native AndroidKeyStore (`BiometricKeystoreHelper.kt`) & Apple Secure Enclave
/// (`SecureEnclaveBiometricSigner.swift`) ECDSA P-256 hardware biometric challenge signing,
/// plus the Android 14+ active-SOS-only `SosForegroundLocationService` and Lock-Screen SOS Widget.
///
/// SECURITY: Strictly fails closed (empty map) when platform hardware keystore is unavailable —
/// NEVER fabricates dummy signatures!
class HardwareBiometricAndSosChannel {
  static const MethodChannel _bioChannel =
      MethodChannel('eg.gov.sanad/biometric_keystore');
  static const MethodChannel _sosChannel =
      MethodChannel('eg.gov.sanad/sos_foreground_service');
  static const MethodChannel _alarmBootChannel =
      MethodChannel('eg.gov.sanad/alarm_boot_state');

  Future<bool> isHardwareBiometricAvailable() async {
    try {
      final supported =
          await _bioChannel.invokeMethod<bool>('isHardwareBiometricAvailable');
      return supported ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<String, String>> enrollBiometricPublicKey() async {
    try {
      final raw = await _bioChannel
          .invokeMapMethod<String, String>('enrollBiometricPublicKey');
      return raw ?? const {};
    } catch (_) {
      return const {};
    }
  }

  Future<Map<String, String>> signChallengeNonceDetailed(String nonce) async {
    if (nonce.trim().isEmpty) return const {};
    try {
      final raw = await _bioChannel.invokeMapMethod<String, String>(
        'signChallengeNonceDetailed',
        {'nonce': nonce},
      );
      return raw ?? const {};
    } catch (_) {
      return const {};
    }
  }

  Future<bool> startSosForegroundLocationService() async {
    try {
      return await _sosChannel
              .invokeMethod<bool>('startSosLocationForegroundService') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopSosForegroundLocationService() async {
    try {
      await _sosChannel.invokeMethod<bool>('stopSosLocationForegroundService');
    } catch (_) {}
  }

  Future<Map<String, double>?> getLastNativeSosLocation() async {
    try {
      final raw = await _sosChannel
          .invokeMapMethod<String, dynamic>('getLastNativeSosLocation');
      if (raw == null) return null;
      final lat = (raw['latitude'] as num?)?.toDouble();
      final lng = (raw['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return {'latitude': lat, 'longitude': lng};
    } catch (_) {
      return null;
    }
  }

  Future<String?> consumeInitialLockScreenWidgetRoute() async {
    try {
      return await _sosChannel.invokeMethod<String>('consumeInitialSosRoute');
    } catch (_) {
      return null;
    }
  }

  /// Places an immediate cellular call via Android `Intent.ACTION_CALL` when
  /// `CALL_PHONE` permission is granted, falling back to `Intent.ACTION_DIAL`.
  Future<String?> placeDirectPhoneCall(String phoneNumber) async {
    try {
      return await _sosChannel.invokeMethod<String>(
        'placeDirectPhoneCall',
        {'phoneNumber': phoneNumber},
      );
    } catch (_) {
      return null;
    }
  }

  void setWidgetSosRouteHandler(void Function(String route) onRoute) {
    _sosChannel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetSosRoute' && call.arguments is String) {
        final route = (call.arguments as String).trim();
        if (route.isNotEmpty) {
          onRoute(route);
        }
      }
    });
  }

  Future<Map<String, dynamic>?> getPendingBootReschedule() async {
    try {
      final raw = await _alarmBootChannel
          .invokeMapMethod<String, dynamic>('getPendingBootReschedule');
      return raw;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingBootReschedule() async {
    try {
      await _alarmBootChannel.invokeMethod<bool>('clearPendingBootReschedule');
    } catch (_) {}
  }
}
