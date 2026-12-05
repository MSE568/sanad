import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../di/injection_container.dart';
import 'local_notification_alarm_service.dart';

bool _hasConfiguredFirebaseOptions() {
  try {
    final opts = DefaultFirebaseOptions.currentPlatform;
    return opts.apiKey.isNotEmpty && opts.appId.isNotEmpty;
  } catch (_) {
    return false;
  }
}

@pragma('vm:entry-point')
Future<void> sanadFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty && _hasConfiguredFirebaseOptions()) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {}
}

class FirebaseIncomingNotificationEvent {
  final String title;
  final String body;
  final String eventType;
  final Map<String, dynamic> data;

  const FirebaseIncomingNotificationEvent({
    required this.title,
    required this.body,
    required this.eventType,
    this.data = const {},
  });
}

/// Manages Firebase initialization (`sanad-29ff5`), Phone OTP authentication,
/// FCM push token synchronization + foreground/background message routing,
/// and Firebase Storage file uploads.
class FirebaseClientService {
  final Dio _dio;
  final LocalNotificationAlarmService? _localNotifications;

  bool _initialized = false;
  bool _available = false;
  String? _lastVerificationId;
  int? _lastResendToken;
  String? _cachedFcmToken;
  String? _cachedVoipApnsToken;

  final StreamController<FirebaseIncomingNotificationEvent> _pushController =
      StreamController<FirebaseIncomingNotificationEvent>.broadcast();

  Stream<FirebaseIncomingNotificationEvent> get incomingPushStream =>
      _pushController.stream;

  bool get isAvailable => _available;

  FirebaseClientService(
    this._dio, {
    LocalNotificationAlarmService? localNotifications,
  }) : _localNotifications = localNotifications;

  Future<bool> initialize() async {
    if (SanadServiceLocator.kLocalStandaloneMode) {
      _initialized = true;
      _available = false;
      return false;
    }
    if (_initialized) return _available;
    _initialized = true;
    try {
      if (Firebase.apps.isEmpty) {
        if (!_hasConfiguredFirebaseOptions()) {
          // Wait for `flutterfire configure --project=sanad-29ff5` or native google-services.json
          try {
            await Firebase.initializeApp();
          } catch (_) {
            if (!_hasConfiguredFirebaseOptions()) {
              _available = false;
              return false;
            }
            await Firebase.initializeApp(
              options: DefaultFirebaseOptions.currentPlatform,
            );
          }
        } else {
          await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          );
        }
      }
      _available = Firebase.apps.isNotEmpty;
      if (_available && !kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          sanadFirebaseMessagingBackgroundHandler,
        );
        await _configureMessagingListeners();
      } else if (_available && kIsWeb) {
        await _configureMessagingListeners();
      }
      return _available;
    } catch (e) {
      debugPrint('FirebaseClientService init skipped/unavailable: $e');
      _available = false;
      return false;
    }
  }

  Future<void> _configureMessagingListeners() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        criticalAlert: true,
      );

      messaging.onRegistered.listen((newToken) {
        if (newToken.isNotEmpty) {
          _cachedFcmToken = newToken;
          syncFcmTokenWithBackend(newToken);
        }
      });

      await messaging.register();

      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        final notif = message.notification;
        final title = notif?.title ?? message.data['title']?.toString() ?? 'سَنَد';
        final body = notif?.body ?? message.data['body']?.toString() ?? '';
        final type = message.data['event_type']?.toString() ??
            message.data['type']?.toString() ??
            'GENERAL';

        _pushController.add(
          FirebaseIncomingNotificationEvent(
            title: title,
            body: body,
            eventType: type,
            data: Map<String, dynamic>.from(message.data),
          ),
        );

        if (_localNotifications != null && body.isNotEmpty) {
          await _localNotifications.showImmediateAlertNotification(
            title: title,
            body: body,
            payload: message.data['route']?.toString() ?? type,
            isEmergency: type.contains('SOS') || type.contains('MISSED_DOSE'),
          );
        }
      });

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _pushController.add(
          FirebaseIncomingNotificationEvent(
            title: message.notification?.title ?? 'سَنَد',
            body: message.notification?.body ?? '',
            eventType: message.data['event_type']?.toString() ?? 'OPEN_ROUTE',
            data: Map<String, dynamic>.from(message.data),
          ),
        );
      });
    } catch (e) {
      debugPrint('FCM configuration warning: $e');
    }
  }

  Future<void> syncVoipApnsTokenWithBackend(String voipToken) async {
    final trimmed = voipToken.trim();
    if (trimmed.isEmpty) return;
    _cachedVoipApnsToken = trimmed;
    await syncFcmTokenWithBackend();
  }

  Future<void> syncFcmTokenWithBackend([String? explicitToken]) async {
    if (SanadServiceLocator.kLocalStandaloneMode) return;
    try {
      String? token = explicitToken ?? _cachedFcmToken;
      if ((token == null || token.isEmpty) && _available) {
        await FirebaseMessaging.instance.register();
        token = _cachedFcmToken;
      }
      if ((token == null || token.isEmpty) &&
          (_cachedVoipApnsToken == null || _cachedVoipApnsToken!.isEmpty)) {
        return;
      }
      await _dio.post<void>(
        '/api/v1/users/me/fcm-token',
        data: {
          if (token != null && token.isNotEmpty) 'fcm_token': token,
          if (_cachedVoipApnsToken != null &&
              _cachedVoipApnsToken!.isNotEmpty)
            'voip_apns_token': _cachedVoipApnsToken,
          'device_id': 'sanad-mobile-client',
          'platform': kIsWeb
              ? 'WEB'
              : (Platform.isIOS ? 'IOS' : 'ANDROID'),
        },
      );
    } catch (_) {
      // Token may arrive before login; re-synced automatically after login.
    }
  }

  /// Sends a Firebase Phone Auth SMS OTP for [+20XXXXXXXXXX] numbers.
  /// Returns `(success, autoVerifiedIdToken, errorMessageAr)`.
  Future<({bool sent, String? autoIdToken, String? errorAr})> sendPhoneOtp({
    required String e164Phone,
    bool forceResend = false,
  }) async {
    if (!_available) {
      return (
        sent: false,
        autoIdToken: null,
        errorAr: 'لم يتم ربط إعدادات Firebase OTP على هذا الجهاز بعد.',
      );
    }
    final completer =
        Completer<({bool sent, String? autoIdToken, String? errorAr})>();
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: e164Phone,
        forceResendingToken: forceResend ? _lastResendToken : null,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            final cred =
                await FirebaseAuth.instance.signInWithCredential(credential);
            final idToken = await cred.user?.getIdToken();
            if (!completer.isCompleted) {
              completer.complete(
                (sent: true, autoIdToken: idToken, errorAr: null),
              );
            }
          } catch (e) {
            if (!completer.isCompleted) {
              completer.complete(
                (sent: false, autoIdToken: null, errorAr: e.toString()),
              );
            }
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!completer.isCompleted) {
            completer.complete((
              sent: false,
              autoIdToken: null,
              errorAr: e.message ?? 'تعذر إرسال رمز التحقق عبر Firebase.',
            ));
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          _lastVerificationId = verificationId;
          _lastResendToken = resendToken;
          if (!completer.isCompleted) {
            completer.complete((sent: true, autoIdToken: null, errorAr: null));
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _lastVerificationId = verificationId;
        },
      );
      return await completer.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => (
          sent: _lastVerificationId != null,
          autoIdToken: null,
          errorAr: _lastVerificationId == null
              ? 'انتهت مهلة انتظار إرسال رسالة التحقق.'
              : null,
        ),
      );
    } catch (e) {
      return (
        sent: false,
        autoIdToken: null,
        errorAr: 'فشل إرسال رسالة التحقق: $e',
      );
    }
  }

  /// Verifies the SMS OTP code via FirebaseAuth and returns the Firebase ID Token
  /// to exchange with `/api/v1/auth/firebase/exchange`.
  Future<({String? firebaseIdToken, String? errorAr})> verifySmsOtp({
    required String smsCode,
  }) async {
    if (!_available || _lastVerificationId == null) {
      return (
        firebaseIdToken: null,
        errorAr: 'لا توجد جلسة تحقق Firebase نشطة؛ أعد طلب الرمز.',
      );
    }
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _lastVerificationId!,
        smsCode: smsCode.trim(),
      );
      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final token = await userCred.user?.getIdToken(true);
      return (firebaseIdToken: token, errorAr: null);
    } on FirebaseAuthException catch (e) {
      return (
        firebaseIdToken: null,
        errorAr: e.code == 'invalid-verification-code'
            ? 'رمز التحقق غير صحيح أو منتهي الصلاحية.'
            : (e.message ?? 'فشل التحقق من الرمز.'),
      );
    } catch (e) {
      return (firebaseIdToken: null, errorAr: 'تعذر إتمام التحقق: $e');
    }
  }

  Future<String?> uploadAttachment({
    required File file,
    required String folder,
    required String filename,
  }) async {
    if (!_available) return null;
    try {
      final ref = FirebaseStorage.instance.ref().child('$folder/$filename');
      final task = await ref.putFile(file);
      return await task.ref.getDownloadURL();
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    try {
      if (_available) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
  }

  void dispose() {
    _pushController.close();
  }
}
