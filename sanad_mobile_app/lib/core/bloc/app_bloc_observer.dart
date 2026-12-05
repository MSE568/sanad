import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';

/// Privacy-Safe Bloc Lifecycle & Transition Observer (`SANAD Master 02`).
/// Logs event names and state runtimeTypes ONLY (never raw PHI/vitals/passwords).
class AppBlocObserver extends BlocObserver {
  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    if (kDebugMode) {
      debugPrint('[SANAD BlocEvent] ${bloc.runtimeType} <- ${event.runtimeType}');
    }
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    if (kDebugMode) {
      debugPrint('[SANAD BlocError] ${bloc.runtimeType}: ${error.runtimeType}');
    }
    super.onError(bloc, error, stackTrace);
  }
}
