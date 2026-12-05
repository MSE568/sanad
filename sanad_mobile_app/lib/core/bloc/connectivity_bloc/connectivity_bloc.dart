import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import '../../di/injection_container.dart';
import '../../repositories/sanad_offline_first_repository.dart';

sealed class ConnectivityEvent extends Equatable {
  const ConnectivityEvent();
  @override
  List<Object?> get props => [];
}

class ConnectivityMonitoringStarted extends ConnectivityEvent {
  const ConnectivityMonitoringStarted();
}

class ConnectivityStatusChanged extends ConnectivityEvent {
  final bool isOnline;
  const ConnectivityStatusChanged(this.isOnline);
  @override
  List<Object?> get props => [isOnline];
}

class ConnectivityState extends Equatable {
  final bool isOnline;
  final DateTime? lastOnlineAt;

  const ConnectivityState({
    this.isOnline = true,
    this.lastOnlineAt,
  });

  @override
  List<Object?> get props => [isOnline, lastOnlineAt];
}

/// [Bloc 02] ConnectivityBloc — Monitors online/offline status and triggers OfflineSyncQueue flush.
class ConnectivityBloc extends Bloc<ConnectivityEvent, ConnectivityState> {
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  ConnectivityBloc({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity(),
        super(const ConnectivityState()) {
    on<ConnectivityMonitoringStarted>(
      _onMonitoringStarted,
      transformer: restartable(),
    );
    on<ConnectivityStatusChanged>(_onStatusChanged);
  }

  Future<void> _onMonitoringStarted(
    ConnectivityMonitoringStarted event,
    Emitter<ConnectivityState> emit,
  ) async {
    try {
      final initial = await _connectivity.checkConnectivity();
      final online = !initial.contains(ConnectivityResult.none);
      emit(ConnectivityState(
        isOnline: online,
        lastOnlineAt: online ? DateTime.now() : state.lastOnlineAt,
      ));
    } catch (_) {}

    await _subscription?.cancel();
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      final online = !results.contains(ConnectivityResult.none);
      add(ConnectivityStatusChanged(online));
    });
  }

  Future<void> _onStatusChanged(
    ConnectivityStatusChanged event,
    Emitter<ConnectivityState> emit,
  ) async {
    final reconnected = !state.isOnline && event.isOnline;
    emit(ConnectivityState(
      isOnline: event.isOnline,
      lastOnlineAt: event.isOnline ? DateTime.now() : state.lastOnlineAt,
    ));
    if (reconnected && sl.isRegistered<SanadOfflineFirstRepository>()) {
      await sl<SanadOfflineFirstRepository>().flushSyncQueue();
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
