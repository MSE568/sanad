import 'dart:async';
import 'dart:math' as math;

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';

class LinkedSeniorSummary extends Equatable {
  final String id;
  final String backendUuid;
  final String nameAr;
  final int ageYears;
  final String publicCode;
  final String phone;
  final bool isOnline;
  final String syncLabelAr;
  final int completedDoses;
  final int totalDoses;
  final String latestBpLabel;

  const LinkedSeniorSummary({
    required this.id,
    required this.backendUuid,
    required this.nameAr,
    required this.ageYears,
    required this.publicCode,
    required this.phone,
    required this.isOnline,
    required this.syncLabelAr,
    required this.completedDoses,
    required this.totalDoses,
    required this.latestBpLabel,
  });

  LinkedSeniorSummary copyWith({
    int? completedDoses,
    bool? isOnline,
    String? syncLabelAr,
    String? latestBpLabel,
  }) =>
      LinkedSeniorSummary(
        id: id,
        backendUuid: backendUuid,
        nameAr: nameAr,
        ageYears: ageYears,
        publicCode: publicCode,
        phone: phone,
        isOnline: isOnline ?? this.isOnline,
        syncLabelAr: syncLabelAr ?? this.syncLabelAr,
        completedDoses: completedDoses ?? this.completedDoses,
        totalDoses: totalDoses,
        latestBpLabel: latestBpLabel ?? this.latestBpLabel,
      );

  @override
  List<Object?> get props => [
        id,
        backendUuid,
        nameAr,
        isOnline,
        completedDoses,
        totalDoses,
        latestBpLabel,
      ];
}

sealed class CaregiverPortalEvent extends Equatable {
  const CaregiverPortalEvent();
  @override
  List<Object?> get props => [];
}

class CaregiverHydrationRequested extends CaregiverPortalEvent {
  const CaregiverHydrationRequested();
}

class CaregiverResetRequested extends CaregiverPortalEvent {
  const CaregiverResetRequested();
}

class CaregiverPatientSwitched extends CaregiverPortalEvent {
  final String patientId;
  const CaregiverPatientSwitched(this.patientId);
  @override
  List<Object?> get props => [patientId];
}

class CaregiverMissedDoseModeToggled extends CaregiverPortalEvent {
  const CaregiverMissedDoseModeToggled();
}

class CaregiverRemoteDoseConfirmed extends CaregiverPortalEvent {
  final String? doseLogId;
  final String? medicationId;
  final String? scheduleId;
  const CaregiverRemoteDoseConfirmed({
    this.doseLogId,
    this.medicationId,
    this.scheduleId,
  });
  @override
  List<Object?> get props => [doseLogId, medicationId, scheduleId];
}

class CaregiverSosIncidentLoaded extends CaregiverPortalEvent {
  final String incidentId;
  const CaregiverSosIncidentLoaded(this.incidentId);
  @override
  List<Object?> get props => [incidentId];
}

class CaregiverSosIncidentResolved extends CaregiverPortalEvent {
  final String? incidentId;
  const CaregiverSosIncidentResolved({this.incidentId});
  @override
  List<Object?> get props => [incidentId];
}

class _CaregiverLiveSosLocationArrived extends CaregiverPortalEvent {
  final double latitude;
  final double longitude;
  final String? addressAr;
  const _CaregiverLiveSosLocationArrived(
    this.latitude,
    this.longitude, {
    this.addressAr,
  });
  @override
  List<Object?> get props => [latitude, longitude, addressAr];
}

class CaregiverPortalState extends Equatable {
  final List<LinkedSeniorSummary> linkedSeniors;
  final String activeSeniorId;
  final bool isLoading;
  final bool simulatePatientOfflineOnMissedDose;
  final bool remoteDoseConfirmed;
  final bool activeSosResolved;
  final double? activeSosLatitude;
  final double? activeSosLongitude;
  final String? activeSosAddressAr;
  final String? feedbackAr;
  final int feedbackNonce;

  const CaregiverPortalState({
    required this.linkedSeniors,
    this.activeSeniorId = '',
    this.isLoading = false,
    this.simulatePatientOfflineOnMissedDose = false,
    this.remoteDoseConfirmed = false,
    this.activeSosResolved = false,
    this.activeSosLatitude,
    this.activeSosLongitude,
    this.activeSosAddressAr,
    this.feedbackAr,
    this.feedbackNonce = 0,
  });

  factory CaregiverPortalState.initial() => const CaregiverPortalState(
        linkedSeniors: [],
      );

  LinkedSeniorSummary? get activeSenior {
    if (linkedSeniors.isEmpty) return null;
    return linkedSeniors.firstWhere(
      (s) => s.id == activeSeniorId,
      orElse: () => linkedSeniors.first,
    );
  }

  CaregiverPortalState copyWith({
    List<LinkedSeniorSummary>? linkedSeniors,
    String? activeSeniorId,
    bool? isLoading,
    bool? simulatePatientOfflineOnMissedDose,
    bool? remoteDoseConfirmed,
    bool? activeSosResolved,
    double? activeSosLatitude,
    double? activeSosLongitude,
    String? activeSosAddressAr,
    bool clearSos = false,
    String? feedbackAr,
    int? feedbackNonce,
  }) =>
      CaregiverPortalState(
        linkedSeniors: linkedSeniors ?? this.linkedSeniors,
        activeSeniorId: activeSeniorId ?? this.activeSeniorId,
        isLoading: isLoading ?? false,
        simulatePatientOfflineOnMissedDose:
            simulatePatientOfflineOnMissedDose ??
                this.simulatePatientOfflineOnMissedDose,
        remoteDoseConfirmed: remoteDoseConfirmed ?? this.remoteDoseConfirmed,
        activeSosResolved:
            clearSos ? false : (activeSosResolved ?? this.activeSosResolved),
        activeSosLatitude:
            clearSos ? null : (activeSosLatitude ?? this.activeSosLatitude),
        activeSosLongitude:
            clearSos ? null : (activeSosLongitude ?? this.activeSosLongitude),
        activeSosAddressAr:
            clearSos ? null : (activeSosAddressAr ?? this.activeSosAddressAr),
        feedbackAr: feedbackAr,
        feedbackNonce: feedbackNonce ?? this.feedbackNonce,
      );

  @override
  List<Object?> get props => [
        linkedSeniors,
        activeSeniorId,
        isLoading,
        simulatePatientOfflineOnMissedDose,
        remoteDoseConfirmed,
        activeSosResolved,
        activeSosLatitude,
        activeSosLongitude,
        activeSosAddressAr,
        feedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 15] CaregiverPortalBloc — Covers Screens 43, 44, 45 (`restartable()` + live Caregiver/SOS telemetry).
class CaregiverPortalBloc
    extends Bloc<CaregiverPortalEvent, CaregiverPortalState> {
  StreamSubscription<SanadSocketEvent>? _socketSub;

  CaregiverPortalBloc() : super(CaregiverPortalState.initial()) {
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSub = sl<SanadRealtimeSocketClient>().events.listen((evt) {
        if (isClosed) return;
        if (evt.eventName == 'sos:location_update' ||
            evt.eventName == 'emergency_sos_live_location') {
          final lat = (evt.payload['latitude'] as num?)?.toDouble();
          final lng = (evt.payload['longitude'] as num?)?.toDouble();
          if (lat != null && lng != null) {
            add(_CaregiverLiveSosLocationArrived(
              lat,
              lng,
              addressAr: evt.payload['confirmed_address_ar']?.toString(),
            ));
          }
        } else if (evt.eventName == 'sos:critical_family_alert' ||
            evt.eventName == 'dose:missed_escalation' ||
            evt.eventName == 'vitals:abnormal_doctor_alert' ||
            evt.eventName == 'session:care_link_revoked' ||
            evt.eventName == 'vital_update' ||
            evt.eventName == 'emergency_sos_alert' ||
            evt.eventName == 'caregiver_missed_dose_alert') {
          add(const CaregiverHydrationRequested());
        }
      });
    }

    on<CaregiverHydrationRequested>(_onHydrate, transformer: restartable());
    on<CaregiverResetRequested>((_, emit) => emit(CaregiverPortalState.initial()));
    on<CaregiverPatientSwitched>(_onPatientSwitched, transformer: restartable());
    on<CaregiverMissedDoseModeToggled>(
      (e, emit) => emit(state.copyWith(
        simulatePatientOfflineOnMissedDose:
            !state.simulatePatientOfflineOnMissedDose,
      )),
    );
    on<CaregiverRemoteDoseConfirmed>(_onRemoteDoseConfirmed, transformer: droppable());
    on<CaregiverSosIncidentLoaded>(_onSosLoaded, transformer: restartable());
    on<CaregiverSosIncidentResolved>(_onSosResolved, transformer: droppable());
    on<_CaregiverLiveSosLocationArrived>((e, emit) {
      emit(state.copyWith(
        activeSosLatitude: e.latitude,
        activeSosLongitude: e.longitude,
        activeSosAddressAr: e.addressAr ?? state.activeSosAddressAr,
      ));
    });

    add(const CaregiverHydrationRequested());
  }

  Future<void> _onHydrate(
    CaregiverHydrationRequested event,
    Emitter<CaregiverPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    emit(state.copyWith(isLoading: true));
    try {
      final raw = await repo.fetchLinkedPatientsForMember();
      final seniors = <LinkedSeniorSummary>[];
      for (final p in raw) {
        final pid = (p['patient_id'] ?? p['id'] ?? '').toString();
        if (pid.isEmpty) continue;
        seniors.add(LinkedSeniorSummary(
          id: pid,
          backendUuid: pid,
          nameAr: (p['full_name_ar'] ?? '').toString(),
          ageYears: (p['age_years'] as num?)?.toInt() ?? 0,
          publicCode: (p['public_sanad_code'] ?? '').toString(),
          phone: (p['phone_e164'] ?? '').toString(),
          isOnline: p['is_online'] as bool? ?? false,
          syncLabelAr: (p['last_sync_label_ar'] ??
                  (p['is_online'] == true ? 'متصل الآن' : 'غير متصل حالياً'))
              .toString(),
          completedDoses: (p['completed_doses_today'] as num?)?.toInt() ?? 0,
          totalDoses: (p['total_doses_today'] as num?)?.toInt() ?? 0,
          latestBpLabel: (p['latest_bp_label'] ?? 'لا توجد قراءات بعد').toString(),
        ));
      }
      final stillValid = seniors.any((s) => s.id == state.activeSeniorId);
      final nextActiveId = stillValid
          ? state.activeSeniorId
          : (seniors.isNotEmpty ? seniors.first.id : '');
      if (nextActiveId.isNotEmpty) {
        final targetSenior = seniors.firstWhere((s) => s.id == nextActiveId);
        SanadServiceLocator.currentActivePatientId = targetSenior.backendUuid;
        if (sl.isRegistered<SanadRealtimeSocketClient>()) {
          sl<SanadRealtimeSocketClient>()
              .joinPatientRoom(targetSenior.backendUuid);
        }
      } else {
        SanadServiceLocator.currentActivePatientId = null;
      }
      emit(state.copyWith(
        linkedSeniors: seniors,
        activeSeniorId: nextActiveId,
      ));
    } catch (_) {
      emit(state.copyWith(
        linkedSeniors: state.linkedSeniors,
        feedbackAr: 'تعذر تحديث قائمة المرضى المرتبطين من الخادم.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  void _onPatientSwitched(
    CaregiverPatientSwitched event,
    Emitter<CaregiverPortalState> emit,
  ) {
    final target = state.linkedSeniors.where((s) => s.id == event.patientId).firstOrNull;
    if (target == null) return;
    SanadServiceLocator.currentActivePatientId = target.backendUuid;
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      sl<SanadRealtimeSocketClient>().joinPatientRoom(target.backendUuid);
    }
    emit(state.copyWith(
      activeSeniorId: target.id,
      remoteDoseConfirmed: false,
      clearSos: true,
    ));
  }

  Future<void> _onRemoteDoseConfirmed(
    CaregiverRemoteDoseConfirmed event,
    Emitter<CaregiverPortalState> emit,
  ) async {
    final senior = state.activeSenior;
    if (senior == null) return;
    if (state.remoteDoseConfirmed) {
      emit(state.copyWith(
        feedbackAr: 'تم تأكيد هذه الجرعة بالفعل بنجاح دون خصم مزدوج.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        feedbackAr: 'يجب تسجيل الدخول لتأكيد الجرعة عن بُعد.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    String? doseLogId = event.doseLogId;
    String? medicationId = event.medicationId;
    String? scheduleId = event.scheduleId;
    if ((doseLogId == null || doseLogId.isEmpty || doseLogId == 'latest') ||
        (medicationId == null || medicationId.isEmpty) ||
        (scheduleId == null || scheduleId.isEmpty)) {
      try {
        final timeline = await repo.fetchTodayDoseTimeline();
        for (final d in timeline) {
          final st = (d['status'] ?? '').toString().toUpperCase();
          if (st != 'TAKEN' && st != 'SKIPPED') {
            doseLogId = (d['dose_log_id'] ?? d['id'] ?? '').toString();
            medicationId = (d['medication_id'] ?? '').toString();
            scheduleId = (d['schedule_id'] ?? '').toString();
            break;
          }
        }
      } catch (_) {}
    }

    if (doseLogId == null ||
        doseLogId.isEmpty ||
        medicationId == null ||
        medicationId.isEmpty ||
        scheduleId == null ||
        scheduleId.isEmpty) {
      emit(state.copyWith(
        feedbackAr:
            'لا توجد جرعة معلقة حالياً لهذا المريض للتأكيد عن بُعد.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    try {
      await repo.recordDoseActionOnlineFirst(
        doseLogId: doseLogId,
        medicationId: medicationId,
        scheduleId: scheduleId,
        action: 'TAKEN',
        confirmedVia: 'CAREGIVER_REMOTE',
      );
    } catch (_) {
      emit(state.copyWith(
        feedbackAr:
            'تعذر تأكيد الجرعة عن بُعد؛ تحقق من صلاحية المتابعة والاتصال.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final updatedSeniors = state.linkedSeniors.map((s) {
      if (s.id != senior.id) return s;
      return s.copyWith(
        completedDoses: math.min(s.totalDoses, s.completedDoses + 1),
      );
    }).toList();

    emit(state.copyWith(
      linkedSeniors: updatedSeniors,
      remoteDoseConfirmed: true,
      feedbackAr:
          'تم تأكيد الجرعة نيابة عن ${senior.nameAr} (CAREGIVER_REMOTE) وتحديث سجل الجرعات اليومي.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onSosLoaded(
    CaregiverSosIncidentLoaded event,
    Emitter<CaregiverPortalState> emit,
  ) async {
    if (event.incidentId.isEmpty ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    try {
      if (!repo.localStandaloneMode &&
          sl.isRegistered<SanadRealtimeSocketClient>()) {
        sl<SanadRealtimeSocketClient>().joinEmergencySosRoom(
          event.incidentId,
          patientId: state.activeSenior?.backendUuid,
        );
      }
      final res = await repo.getSosIncident(event.incidentId);
      emit(state.copyWith(
        activeSosLatitude: (res['last_known_latitude'] as num?)?.toDouble() ??
            (res['latitude'] as num?)?.toDouble(),
        activeSosLongitude: (res['last_known_longitude'] as num?)?.toDouble() ??
            (res['longitude'] as num?)?.toDouble(),
        activeSosAddressAr: (res['confirmed_address_ar'] ?? '').toString(),
        activeSosResolved:
            (res['status'] ?? '').toString().toUpperCase() == 'RESOLVED',
      ));
    } catch (_) {
      emit(state.copyWith(
        feedbackAr: 'لا يوجد بلاغ طوارئ نشط حالياً أو تعذر تحميل التفاصيل.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onSosResolved(
    CaregiverSosIncidentResolved event,
    Emitter<CaregiverPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        feedbackAr: 'يجب تسجيل الدخول لإنهاء بلاغ الطوارئ.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    String? incId = event.incidentId;
    if ((incId == null || incId.isEmpty || incId == 'active') &&
        repo.localStandaloneMode) {
      try {
        final active = await repo.getSosIncident('active');
        incId = (active['id'] ?? active['incident_id'])?.toString();
      } catch (_) {}
    }
    if (incId == null || incId.isEmpty || incId == 'active') {
      emit(state.copyWith(
        feedbackAr: 'لا يوجد بلاغ طوارئ نشط حالياً لإنهائه.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    try {
      await repo.resolveSosIncident(incId);
    } catch (_) {
      emit(state.copyWith(
        feedbackAr: 'تعذر إنهاء بلاغ الطوارئ؛ حاول مرة أخرى.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    emit(state.copyWith(
      activeSosResolved: true,
      feedbackAr: 'تم تأكيد وصولك بسلام وإنهاء حالة الطوارئ.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  @override
  Future<void> close() {
    _socketSub?.cancel();
    return super.close();
  }
}
