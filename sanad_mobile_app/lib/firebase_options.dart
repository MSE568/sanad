// Structured Firebase configuration for project `sanad-29ff5`.
// Run `flutterfire configure --project=sanad-29ff5` after `firebase login` to
// write live platform-specific API keys and App IDs into this file.
// Values can also be injected via `--dart-define=FIREBASE_*` at build time.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static const String projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'sanad-29ff5',
  );

  static const String messagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '',
  );

  static const String storageBucket = String.fromEnvironment(
    'FIREBASE_STORAGE_BUCKET',
    defaultValue: 'sanad-29ff5.firebasestorage.app',
  );

  static bool get isConfiguredForCurrentPlatform {
    final opts = currentPlatformOrNull;
    if (opts == null) return false;
    return opts.apiKey.isNotEmpty && opts.appId.isNotEmpty;
  }

  static FirebaseOptions get currentPlatform {
    final opts = currentPlatformOrNull;
    if (opts == null) {
      throw UnsupportedError(
        'DefaultFirebaseOptions are not supported for this platform.',
      );
    }
    return opts;
  }

  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return web;
      default:
        return null;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY', defaultValue: ''),
    appId: String.fromEnvironment('FIREBASE_WEB_APP_ID', defaultValue: ''),
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    authDomain: 'sanad-29ff5.firebaseapp.com',
    storageBucket: storageBucket,
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyA-X8wJeFCocnXZlvevJuaHUunI_ahZMRY',
    appId: '1:438042437218:android:fed4718f7cfa96f4b8533b',
    messagingSenderId: '438042437218',
    projectId: 'sanad-29ff5',
    storageBucket: 'sanad-29ff5.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBiKspPu2XLUsiwVW1GiPRk2Ff7VBv6EOI',
    appId: '1:438042437218:ios:50723727bb133c2cb8533b',
    messagingSenderId: '438042437218',
    projectId: 'sanad-29ff5',
    storageBucket: 'sanad-29ff5.firebasestorage.app',
    iosBundleId: 'eg.gov.sanad.sanadHealthcare',
  );
}
