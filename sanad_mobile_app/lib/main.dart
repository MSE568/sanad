import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/bloc/app_bloc_observer.dart';
import 'core/di/injection_container.dart';
import 'core/routing/route_names.dart';
import 'core/services/firebase_client_service.dart';
import 'core/services/hardware_biometric_channel.dart';
import 'core/services/local_notification_alarm_service.dart';
import 'core/storage/hive/hive_initializer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Bloc.observer = AppBlocObserver();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  await SanadServiceLocator.init();

  // Direct-Boot safe encrypted Hive CE initialization across all 13 boxes (0..11 + localStore)
  HiveInitResult hiveResult = HiveInitResult.lockedBackgroundMode;
  try {
    hiveResult = await SanadHiveInitializer.init();
  } catch (_) {}

  if (sl.isRegistered<LocalNotificationAlarmService>()) {
    await sl<LocalNotificationAlarmService>().initializeNotifications();
  }

  if (sl.isRegistered<FirebaseClientService>()) {
    await sl<FirebaseClientService>().initialize();
  }

  // Consume any pending Android Lock-Screen SOS Widget launch route
  final widgetRoute = sl.isRegistered<HardwareBiometricAndSosChannel>()
      ? await sl<HardwareBiometricAndSosChannel>()
          .consumeInitialLockScreenWidgetRoute()
      : null;

  final initialRoute = (widgetRoute != null && widgetRoute.startsWith('/sos'))
      ? widgetRoute
      : RouteNames.splash;

  runApp(
    SanadHealthcareApp(
      initialLocation: initialRoute,
      directBootLockedMode: hiveResult == HiveInitResult.lockedBackgroundMode,
    ),
  );
}
