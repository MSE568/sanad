import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/sanad_app_constants.dart';
import 'hardware_biometric_channel.dart';

enum PhoneCallDispatchOutcome {
  directCallStarted,
  dialerOpened,
  failed,
}

class EmergencyLocationSnapshot {
  final double? latitude;
  final double? longitude;
  final String locationSource; // LIVE_GPS | LAST_KNOWN_CACHE | REGISTERED_HOME_ADDRESS | UNAVAILABLE
  final String confirmedAddressAr;

  const EmergencyLocationSnapshot({
    required this.latitude,
    required this.longitude,
    required this.locationSource,
    required this.confirmedAddressAr,
  });

  bool get hasCoordinates => latitude != null && longitude != null;
}

/// Active-SOS-Only Real GPS, Direct Telephony & Offline GSM/SMS Emergency Service (`SANAD_02 & SANAD_10`).
class LocationGpsAndEmergencyFallbackService {
  final HardwareBiometricAndSosChannel _nativeSosChannel;

  LocationGpsAndEmergencyFallbackService(this._nativeSosChannel);

  Future<bool> ensureLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// Resolves live GPS coordinates during an active SOS incident via `Geolocator`,
  /// then Android foreground location channel, and only falls back to the signed-in
  /// patient's registered home address when GPS cannot obtain a fix.
  Future<EmergencyLocationSnapshot> resolveActiveSosCoordinates({
    double? liveLatitude,
    double? liveLongitude,
    String? registeredAddressAr,
    double? registeredLatitude,
    double? registeredLongitude,
  }) async {
    double? lat = liveLatitude;
    double? lng = liveLongitude;
    final hasPerm = await ensureLocationPermission();
    if (hasPerm) {
      await _nativeSosChannel.startSosForegroundLocationService();
    }

    if ((lat == null || lng == null) && hasPerm) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            timeLimit: Duration(seconds: 7),
          ),
        );
        lat = pos.latitude;
        lng = pos.longitude;
      } catch (_) {
        try {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null) {
            lat = lastKnown.latitude;
            lng = lastKnown.longitude;
          }
        } catch (_) {}
      }
    }

    if ((lat == null || lng == null) && hasPerm) {
      final nativeLoc = await _nativeSosChannel.getLastNativeSosLocation();
      lat = nativeLoc?['latitude'];
      lng = nativeLoc?['longitude'];
    }

    if (lat != null && lng != null) {
      return EmergencyLocationSnapshot(
        latitude: lat,
        longitude: lng,
        locationSource: 'LIVE_GPS',
        confirmedAddressAr: registeredAddressAr != null &&
                registeredAddressAr.trim().isNotEmpty
            ? '$registeredAddressAr (إحداثيات GPS: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})'
            : 'إحداثيات GPS الحية: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
      );
    }

    if (registeredLatitude != null && registeredLongitude != null) {
      return EmergencyLocationSnapshot(
        latitude: registeredLatitude,
        longitude: registeredLongitude,
        locationSource: 'REGISTERED_HOME_ADDRESS',
        confirmedAddressAr: registeredAddressAr ?? 'العنوان المسجل في ملف المريض',
      );
    }

    return EmergencyLocationSnapshot(
      latitude: null,
      longitude: null,
      locationSource: 'UNAVAILABLE',
      confirmedAddressAr: (registeredAddressAr != null &&
              registeredAddressAr.trim().isNotEmpty)
          ? '$registeredAddressAr (تعذر التقاط إشارة GPS الحالية)'
          : 'تعذر تحديد الموقع الجغرافي الحالي — يرجى تفعيل GPS',
    );
  }

  Stream<Position> watchSosLivePositions() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 10,
      ),
    );
  }

  Future<void> stopActiveSosTelemetry() async {
    await _nativeSosChannel.stopSosForegroundLocationService();
  }

  /// Places a real phone call immediately using Android `ACTION_CALL` once
  /// `CALL_PHONE` permission is granted, falling back cleanly to `tel:` dialer.
  Future<PhoneCallDispatchOutcome> placeDirectPhoneCall(
    String phoneNumber,
  ) async {
    final cleaned = phoneNumber.replaceAll(RegExp(r'[^0-9+*#]'), '');
    if (cleaned.isEmpty) return PhoneCallDispatchOutcome.failed;

    if (Platform.isAndroid) {
      try {
        final status = await Permission.phone.status;
        if (!status.isGranted && !status.isPermanentlyDenied) {
          await Permission.phone.request();
        }
      } catch (_) {}

      final nativeOutcome =
          await _nativeSosChannel.placeDirectPhoneCall(cleaned);
      if (nativeOutcome == 'CALL_PLACED') {
        return PhoneCallDispatchOutcome.directCallStarted;
      }
      if (nativeOutcome == 'DIAL_OPENED') {
        return PhoneCallDispatchOutcome.dialerOpened;
      }
    }

    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      final launched = await launchUrl(uri);
      return launched
          ? PhoneCallDispatchOutcome.dialerOpened
          : PhoneCallDispatchOutcome.failed;
    } catch (_) {
      return PhoneCallDispatchOutcome.failed;
    }
  }

  Future<bool> dialPhoneNumber(String phoneNumber) async {
    final outcome = await placeDirectPhoneCall(phoneNumber);
    return outcome != PhoneCallDispatchOutcome.failed;
  }

  Future<bool> dialEgyptianAmbulance123() =>
      dialPhoneNumber(SanadAppConstants.nationalAmbulanceNumber);

  Future<bool> dialElderlySupport19800() =>
      dialPhoneNumber(SanadAppConstants.sanadSupportHotline);

  Future<bool> openGoogleMapsCoordinates(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<bool> sendOfflineEmergencySms({
    required String caregiverPhoneE164,
    required EmergencyLocationSnapshot location,
    required String patientNameAr,
  }) async {
    final cleanedPhone = caregiverPhoneE164.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanedPhone.isEmpty) return false;
    final senderLabel = patientNameAr.trim().isEmpty ? 'مريض سَنَد' : patientNameAr.trim();
    final mapLink = location.hasCoordinates
        ? ' (https://maps.google.com/?q=${location.latitude},${location.longitude})'
        : '';
    final plainBody =
        'استغاثة طوارئ سَنَد من $senderLabel — الموقع: ${location.confirmedAddressAr}$mapLink';
    final uri = Uri(
      scheme: 'sms',
      path: cleanedPhone,
      queryParameters: {'body': plainBody},
    );
    try {
      return await launchUrl(uri);
    } catch (_) {
      try {
        final fallback = Uri.parse(
          'smsto:$cleanedPhone?body=${Uri.encodeComponent(plainBody)}',
        );
        return await launchUrl(fallback);
      } catch (_) {
        return false;
      }
    }
  }
}
