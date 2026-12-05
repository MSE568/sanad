import 'dart:math' as math;

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/drug_interaction_checker_service.dart';
import '../../../../core/services/local_notification_alarm_service.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../../../core/storage/hive/hive_box_names.dart';
import '../../../../core/storage/hive/hive_initializer.dart';
import 'package:hive_ce/hive.dart';

class PatientMedicationItem extends Equatable {
  final String id;
  final String tradeNameAr;
  final String tradeNameEn;
  final String scientificName;
  final String concentrationAr;
  final String dosageFormAr;
  final int doseQty;
  final String frequencyAr;
  final String mealTimingAr;
  final String scheduledTimeAr;
  final List<String> extraScheduleTimesAr;
  final String doseStatus; // PENDING_CONFIRMATION | TAKEN | UPCOMING | SNOOZED_15M
  final int remainingStockPills;
  final bool isChronic;
  final bool isPaused;
  final List<String> atcCodes;
  final String notesAr;
  final String? scheduleId;
  final String? doseLogId;

  const PatientMedicationItem({
    required this.id,
    required this.tradeNameAr,
    required this.tradeNameEn,
    required this.scientificName,
    required this.concentrationAr,
    this.dosageFormAr = 'أقراص مغلفة',
    this.doseQty = 1,
    required this.frequencyAr,
    required this.mealTimingAr,
    required this.scheduledTimeAr,
    this.extraScheduleTimesAr = const [],
    required this.doseStatus,
    this.remainingStockPills = 30,
    this.isChronic = true,
    this.isPaused = false,
    this.atcCodes = const [],
    this.notesAr = '',
    this.scheduleId,
    this.doseLogId,
  });

  PatientMedicationItem copyWith({
    String? tradeNameAr,
    String? tradeNameEn,
    String? scientificName,
    String? concentrationAr,
    String? dosageFormAr,
    int? doseQty,
    String? frequencyAr,
    String? mealTimingAr,
    String? scheduledTimeAr,
    List<String>? extraScheduleTimesAr,
    String? doseStatus,
    int? remainingStockPills,
    bool? isChronic,
    bool? isPaused,
    List<String>? atcCodes,
    String? notesAr,
    String? scheduleId,
    String? doseLogId,
  }) {
    return PatientMedicationItem(
      id: id,
      tradeNameAr: tradeNameAr ?? this.tradeNameAr,
      tradeNameEn: tradeNameEn ?? this.tradeNameEn,
      scientificName: scientificName ?? this.scientificName,
      concentrationAr: concentrationAr ?? this.concentrationAr,
      dosageFormAr: dosageFormAr ?? this.dosageFormAr,
      doseQty: doseQty ?? this.doseQty,
      frequencyAr: frequencyAr ?? this.frequencyAr,
      mealTimingAr: mealTimingAr ?? this.mealTimingAr,
      scheduledTimeAr: scheduledTimeAr ?? this.scheduledTimeAr,
      extraScheduleTimesAr: extraScheduleTimesAr ?? this.extraScheduleTimesAr,
      doseStatus: doseStatus ?? this.doseStatus,
      remainingStockPills: remainingStockPills ?? this.remainingStockPills,
      isChronic: isChronic ?? this.isChronic,
      isPaused: isPaused ?? this.isPaused,
      atcCodes: atcCodes ?? this.atcCodes,
      notesAr: notesAr ?? this.notesAr,
      scheduleId: scheduleId ?? this.scheduleId,
      doseLogId: doseLogId ?? this.doseLogId,
    );
  }

  @override
  List<Object?> get props => [
        id,
        tradeNameAr,
        tradeNameEn,
        scientificName,
        concentrationAr,
        dosageFormAr,
        doseQty,
        frequencyAr,
        mealTimingAr,
        scheduledTimeAr,
        extraScheduleTimesAr,
        doseStatus,
        remainingStockPills,
        isChronic,
        isPaused,
        atcCodes,
        notesAr,
        scheduleId,
        doseLogId,
      ];
}

sealed class MedicationsEvent extends Equatable {
  const MedicationsEvent();
  @override
  List<Object?> get props => [];
}

class MedicationsHydrationRequested extends MedicationsEvent {
  const MedicationsHydrationRequested();
}

class MedicationsResetRequested extends MedicationsEvent {
  const MedicationsResetRequested();
}

class MedicationDoseTaken extends MedicationsEvent {
  final String medicationId;
  const MedicationDoseTaken(this.medicationId);
  @override
  List<Object?> get props => [medicationId];
}

class MedicationDoseSnoozed extends MedicationsEvent {
  final String medicationId;
  const MedicationDoseSnoozed(this.medicationId);
  @override
  List<Object?> get props => [medicationId];
}

class MedicationDoseSkipped extends MedicationsEvent {
  final String medicationId;
  const MedicationDoseSkipped(this.medicationId);
  @override
  List<Object?> get props => [medicationId];
}

class MedicationAddedRequested extends MedicationsEvent {
  final PatientMedicationItem newMedication;
  final bool replaceConflicting;
  final bool acknowledgeDdiCaution;
  final double? dailyTotalMg;
  const MedicationAddedRequested(
    this.newMedication, {
    this.replaceConflicting = false,
    this.acknowledgeDdiCaution = false,
    this.dailyTotalMg,
  });
  @override
  List<Object?> get props => [
        newMedication,
        replaceConflicting,
        acknowledgeDdiCaution,
        dailyTotalMg,
      ];
}

class MedicationUpdatedRequested extends MedicationsEvent {
  final PatientMedicationItem updatedMedication;
  final double? dailyTotalMg;
  const MedicationUpdatedRequested(
    this.updatedMedication, {
    this.dailyTotalMg,
  });
  @override
  List<Object?> get props => [updatedMedication, dailyTotalMg];
}

class MedicationScheduleTimeAdded extends MedicationsEvent {
  final String medicationId;
  final String scheduledTimeAr;
  const MedicationScheduleTimeAdded({
    required this.medicationId,
    required this.scheduledTimeAr,
  });
  @override
  List<Object?> get props => [medicationId, scheduledTimeAr];
}

class MedicationDdiWarningCleared extends MedicationsEvent {
  const MedicationDdiWarningCleared();
}

class MedicationPauseToggled extends MedicationsEvent {
  final String medicationId;
  const MedicationPauseToggled(this.medicationId);
  @override
  List<Object?> get props => [medicationId];
}

class MedicationDeleted extends MedicationsEvent {
  final String medicationId;
  const MedicationDeleted(this.medicationId);
  @override
  List<Object?> get props => [medicationId];
}

class MedicationRefillOrdered extends MedicationsEvent {
  final String medicationId;
  final String? pharmacyId;
  final String? pharmacyNameAr;
  final int quantityBoxes;
  const MedicationRefillOrdered(
    this.medicationId, {
    this.pharmacyId,
    this.pharmacyNameAr,
    this.quantityBoxes = 1,
  });
  @override
  List<Object?> get props => [
        medicationId,
        pharmacyId,
        pharmacyNameAr,
        quantityBoxes,
      ];
}

class MedicationsState extends Equatable {
  final List<PatientMedicationItem> items;
  final bool isLoading;
  final String? ddiConflictWarningAr;
  final bool ddiConflictIsDuplicateAtc;
  final bool ddiConflictIsFatal;
  final PatientMedicationItem? pendingConflictingMedication;
  final int ddiWarningNonce;
  final String? lastFeedbackAr;
  final int feedbackNonce;

  const MedicationsState({
    required this.items,
    this.isLoading = false,
    this.ddiConflictWarningAr,
    this.ddiConflictIsDuplicateAtc = true,
    this.ddiConflictIsFatal = false,
    this.pendingConflictingMedication,
    this.ddiWarningNonce = 0,
    this.lastFeedbackAr,
    this.feedbackNonce = 0,
  });

  factory MedicationsState.initial() => const MedicationsState(items: []);

  int get completedDosesCount =>
      items.where((m) => !m.isPaused && m.doseStatus == 'TAKEN').length;

  int get totalDosesCount => items.where((m) => !m.isPaused).length;

  PatientMedicationItem? get nextActionableDose {
    for (final item in items) {
      if (!item.isPaused &&
          (item.doseStatus == 'PENDING_CONFIRMATION' ||
              item.doseStatus == 'SNOOZED_15M')) {
        return item;
      }
    }
    for (final item in items) {
      if (!item.isPaused && item.doseStatus == 'UPCOMING') {
        return item;
      }
    }
    return null;
  }

  MedicationsState copyWith({
    List<PatientMedicationItem>? items,
    bool? isLoading,
    String? ddiConflictWarningAr,
    bool? ddiConflictIsDuplicateAtc,
    bool? ddiConflictIsFatal,
    PatientMedicationItem? pendingConflictingMedication,
    int? ddiWarningNonce,
    String? lastFeedbackAr,
    int? feedbackNonce,
  }) {
    return MedicationsState(
      items: items ?? this.items,
      isLoading: isLoading ?? false,
      ddiConflictWarningAr: ddiConflictWarningAr,
      ddiConflictIsDuplicateAtc:
          ddiConflictIsDuplicateAtc ?? this.ddiConflictIsDuplicateAtc,
      ddiConflictIsFatal: ddiConflictIsFatal ?? false,
      pendingConflictingMedication: pendingConflictingMedication,
      ddiWarningNonce: ddiWarningNonce ?? this.ddiWarningNonce,
      lastFeedbackAr: lastFeedbackAr,
      feedbackNonce: feedbackNonce ?? this.feedbackNonce,
    );
  }

  @override
  List<Object?> get props => [
        items,
        isLoading,
        ddiConflictWarningAr,
        ddiConflictIsDuplicateAtc,
        ddiConflictIsFatal,
        pendingConflictingMedication,
        ddiWarningNonce,
        lastFeedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 07] MedicationsBloc — Covers Screens 16, 27, 28 (`droppable()` + 3-Gate DDI + live DB/Hive + alarms).
class MedicationsBloc extends Bloc<MedicationsEvent, MedicationsState> {
  final Map<String, String> _pendingCreateActionByMedId = {};
  int _mutationGeneration = 0;

  MedicationsBloc() : super(MedicationsState.initial()) {
    on<MedicationsHydrationRequested>(_onHydrate, transformer: restartable());
    on<MedicationsResetRequested>((_, emit) {
      _pendingCreateActionByMedId.clear();
      emit(MedicationsState.initial());
    });
    on<MedicationDoseTaken>(_onDoseTaken, transformer: droppable());
    on<MedicationDoseSnoozed>(_onDoseSnoozed, transformer: droppable());
    on<MedicationDoseSkipped>(_onDoseSkipped, transformer: droppable());
    on<MedicationAddedRequested>(_onMedAdded, transformer: droppable());
    on<MedicationUpdatedRequested>(_onMedUpdated, transformer: droppable());
    on<MedicationScheduleTimeAdded>(_onScheduleAdded, transformer: droppable());
    on<MedicationDdiWarningCleared>(_onDdiCleared);
    on<MedicationPauseToggled>(_onPauseToggled, transformer: droppable());
    on<MedicationDeleted>(_onDeleted, transformer: droppable());
    on<MedicationRefillOrdered>(_onRefillOrdered, transformer: droppable());

    add(const MedicationsHydrationRequested());
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  double? _inferDailyMg(PatientMedicationItem med, double? explicitMg) {
    if (explicitMg != null && explicitMg > 0) return explicitMg;
    final norm = med.concentrationAr
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(norm);
    if (m == null) return null;
    var perUnit = double.tryParse(m.group(1)!);
    if (perUnit == null || perUnit <= 0) return null;
    if (norm.contains('ميكرو') || norm.toLowerCase().contains('mcg')) {
      perUnit = perUnit / 1000.0;
    }
    final slots =
        med.frequencyAr.contains('لزوم') ? 1 : (1 + med.extraScheduleTimesAr.length);
    return perUnit * med.doseQty * slots;
  }

  String _extract24HourTime(String rawTimeAr) {
    final digits = rawTimeAr
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(digits);
    if (m != null) {
      var h = int.tryParse(m.group(1)!) ?? 8;
      final min = int.tryParse(m.group(2)!) ?? 0;
      if ((digits.contains('م') || digits.toLowerCase().contains('pm')) &&
          h < 12) {
        h += 12;
      } else if ((digits.contains('ص') || digits.toLowerCase().contains('am')) &&
          h == 12) {
        h = 0;
      }
      return '${h.clamp(0, 23).toString().padLeft(2, '0')}:${min.clamp(0, 59).toString().padLeft(2, '0')}';
    }
    return '08:00';
  }

  Future<void> _cancelAllMedAlarms(PatientMedicationItem med) async {
    if (!sl.isRegistered<LocalNotificationAlarmService>()) return;
    final alarmService = sl<LocalNotificationAlarmService>();
    final primaryId = med.scheduleId ?? 'sched_${med.id}';
    await alarmService.cancelMedicationAlarm(primaryId);
    await alarmService.cancelMedicationAlarm('sched_${med.id}');
    final maxSlots = math.max(5, med.extraScheduleTimesAr.length + 2);
    for (int i = 0; i < maxSlots; i++) {
      await alarmService.cancelMedicationAlarm('${primaryId}_extra_$i');
      await alarmService.cancelMedicationAlarm('sched_${med.id}_extra_$i');
    }
  }

  Future<void> _scheduleMedAlarm(PatientMedicationItem med) async {
    if (!sl.isRegistered<LocalNotificationAlarmService>()) return;
    final alarmService = sl<LocalNotificationAlarmService>();
    final primaryId = med.scheduleId ?? 'sched_${med.id}';
    await _cancelAllMedAlarms(med);
    if (med.isPaused || med.frequencyAr.contains('لزوم')) {
      return;
    }
    await alarmService.scheduleDailyMedicationAlarm(
      scheduleId: primaryId,
      medicationNameAr: '${med.tradeNameAr} ${med.concentrationAr}'.trim(),
      localTimeHhMm: _extract24HourTime(med.scheduledTimeAr),
      medicationId: med.id,
    );
    for (int i = 0; i < med.extraScheduleTimesAr.length; i++) {
      await alarmService.scheduleDailyMedicationAlarm(
        scheduleId: '${primaryId}_extra_$i',
        medicationNameAr: '${med.tradeNameAr} ${med.concentrationAr}'.trim(),
        localTimeHhMm: _extract24HourTime(med.extraScheduleTimesAr[i]),
        medicationId: med.id,
      );
    }
  }

  List<DoseScheduleHiveModel> _buildScheduleModels(PatientMedicationItem med) {
    final primaryId = med.scheduleId ?? 'sched_${med.id}';
    final prn = med.frequencyAr.contains('لزوم');
    return [
      DoseScheduleHiveModel(
        id: primaryId,
        medicationId: med.id,
        scheduledLocalTime: _extract24HourTime(med.scheduledTimeAr),
        periodLabelAr: med.scheduledTimeAr,
        isEnabled: !med.isPaused && !prn,
      ),
      for (int i = 0; i < med.extraScheduleTimesAr.length; i++)
        DoseScheduleHiveModel(
          id: '${primaryId}_extra_$i',
          medicationId: med.id,
          scheduledLocalTime: _extract24HourTime(med.extraScheduleTimesAr[i]),
          periodLabelAr: med.extraScheduleTimesAr[i],
          isEnabled: !med.isPaused && !prn,
        ),
    ];
  }

  MedicationHiveModel _toHiveModel(PatientMedicationItem med) =>
      MedicationHiveModel(
        id: med.id,
        tradeNameAr: med.tradeNameAr,
        tradeNameEn: med.tradeNameEn,
        concentrationText: med.concentrationAr,
        dosageForm: med.dosageFormAr,
        doseQuantityPerIntake: med.doseQty,
        frequencyLabelAr: med.frequencyAr,
        mealTiming: med.mealTimingAr,
        remainingStockUnits: med.remainingStockPills,
        isChronicContinuous: med.isChronic,
        status: med.isPaused ? 'PAUSED_TEMPORARILY' : 'ACTIVE',
        atcCodes: med.atcCodes,
        activeIngredientsAr: med.scientificName,
        notesAr: med.notesAr.trim().isEmpty ? null : med.notesAr.trim(),
      );

  List<PatientMedicationItem> _buildHydratedItems(
    SanadOfflineFirstRepository repo,
  ) {
    final todayKey = _todayKey();
    final cachedMeds = repo.loadCachedMedications();
    final cachedLogs = repo.loadCachedDoseLogs().where((l) {
      final d = l.scheduledDateLocal ?? '';
      if (d.isNotEmpty) return d == todayKey;
      return (l.takenAtIso ?? '').startsWith(todayKey);
    }).toList();
    final cachedSchedules = repo.loadCachedSchedules();

    final logByScheduleId = <String, DoseLogHiveModel>{};
    final logsByMedId = <String, List<DoseLogHiveModel>>{};
    for (final l in cachedLogs) {
      logByScheduleId[l.scheduleId] = l;
      logsByMedId.putIfAbsent(l.medicationId, () => []).add(l);
    }
    final schedsByMedId = <String, List<DoseScheduleHiveModel>>{};
    for (final s in cachedSchedules) {
      schedsByMedId.putIfAbsent(s.medicationId, () => []).add(s);
    }

    final loaded = <PatientMedicationItem>[];
    for (final hiveMed in cachedMeds) {
      if (hiveMed.status == 'DELETED' || hiveMed.status == 'DISCONTINUED') {
        continue;
      }
      final medScheds = schedsByMedId[hiveMed.id] ?? const [];
      DoseScheduleHiveModel? activeSched;
      DoseLogHiveModel? activeLog;

      if (medScheds.isNotEmpty) {
        for (final s in medScheds) {
          final log = logByScheduleId[s.id];
          if (log == null || (log.status != 'TAKEN' && log.status != 'SKIPPED')) {
            activeSched = s;
            activeLog = log;
            break;
          }
        }
        activeSched ??= medScheds.first;
        activeLog ??= logByScheduleId[activeSched.id];
      } else {
        final medLogs = logsByMedId[hiveMed.id];
        if (medLogs != null && medLogs.isNotEmpty) {
          activeLog = medLogs.last;
        }
      }

      final firstSched = medScheds.isNotEmpty ? medScheds.first : null;
      final item = PatientMedicationItem(
        id: hiveMed.id,
        tradeNameAr: hiveMed.tradeNameAr,
        tradeNameEn: hiveMed.tradeNameEn ?? hiveMed.tradeNameAr,
        scientificName: hiveMed.activeIngredientsAr ?? hiveMed.tradeNameEn ?? '',
        concentrationAr: hiveMed.concentrationText,
        dosageFormAr: hiveMed.dosageForm,
        doseQty: hiveMed.doseQuantityPerIntake,
        frequencyAr: hiveMed.frequencyLabelAr,
        mealTimingAr: hiveMed.mealTiming,
        scheduledTimeAr:
            activeSched?.scheduledLocalTime ?? firstSched?.scheduledLocalTime ?? '08:00',
        extraScheduleTimesAr:
            medScheds.skip(1).map((s) => s.scheduledLocalTime).toList(),
        doseStatus: activeLog?.status ?? 'PENDING_CONFIRMATION',
        remainingStockPills: hiveMed.remainingStockUnits,
        isChronic: hiveMed.isChronicContinuous,
        isPaused: hiveMed.status == 'PAUSED' ||
            hiveMed.status == 'PAUSED_TEMPORARILY',
        atcCodes: hiveMed.atcCodes,
        notesAr: hiveMed.notesAr ?? '',
        scheduleId: activeSched?.id ?? firstSched?.id,
        doseLogId: activeLog?.id ??
            '${activeSched?.id ?? firstSched?.id ?? 'sched_${hiveMed.id}'}_$todayKey',
      );
      loaded.add(item);
    }
    return loaded;
  }

  Future<void> _onHydrate(
    MedicationsHydrationRequested event,
    Emitter<MedicationsState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    final startMutationGen = _mutationGeneration;

    emit(state.copyWith(isLoading: true));
    if (repo.localStandaloneMode ||
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        await repo.fetchMedications();
        await repo.fetchTodayDoseTimeline();
      } catch (_) {}
    }

    if (startMutationGen != _mutationGeneration) {
      emit(state.copyWith(isLoading: false));
      return;
    }

    final loaded = _buildHydratedItems(repo);
    for (final item in loaded) {
      await _scheduleMedAlarm(item);
    }

    if (startMutationGen != _mutationGeneration) {
      emit(state.copyWith(isLoading: false));
      return;
    }

    emit(state.copyWith(items: loaded));
  }

  Future<void> _onDoseTaken(
    MedicationDoseTaken event,
    Emitter<MedicationsState> emit,
  ) async {
    final targetIdx = state.items.indexWhere((m) => m.id == event.medicationId);
    if (targetIdx < 0) return;
    final current = state.items[targetIdx];
    if (current.doseStatus == 'TAKEN') {
      emit(state.copyWith(
        lastFeedbackAr: 'تم تأكيد هذه الجرعة بالفعل مسبقاً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final todayKey = _todayKey();
    final schedId = current.scheduleId ?? 'sched_${event.medicationId}';
    final doseLogId = current.doseLogId ?? '${schedId}_$todayKey';

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      try {
        await repo.recordDoseActionOnlineFirst(
          doseLogId: doseLogId,
          medicationId: event.medicationId,
          scheduleId: schedId,
          action: 'TAKEN',
        );
      } catch (e) {
        emit(state.copyWith(
          lastFeedbackAr:
              'تعذر تسجيل الجرعة: ${e is DioException ? (e.response?.data?['detail'] ?? 'خطأ شبكة') : e}',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }
      final hydrated = _buildHydratedItems(repo);
      if (hydrated.isNotEmpty) {
        emit(state.copyWith(
          items: hydrated,
          lastFeedbackAr: 'تم تسجيل تناول الجرعة بنجاح وتحديث المخزون الدوائي.',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }
    }

    final updated = state.items.map((item) {
      if (item.id != event.medicationId) return item;
      final nextStock = math.max(0, item.remainingStockPills - item.doseQty);
      return item.copyWith(
        doseStatus: 'TAKEN',
        remainingStockPills: nextStock,
      );
    }).toList();

    emit(state.copyWith(
      items: updated,
      lastFeedbackAr: 'تم تسجيل تناول الجرعة بنجاح وتحديث المخزون الدوائي.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onDoseSnoozed(
    MedicationDoseSnoozed event,
    Emitter<MedicationsState> emit,
  ) async {
    final target = state.items
        .where((m) =>
            m.id == event.medicationId &&
            m.doseStatus != 'TAKEN' &&
            m.doseStatus != 'SKIPPED')
        .firstOrNull;
    if (target == null) return;

    final todayKey = _todayKey();
    final schedId = target.scheduleId ?? 'sched_${event.medicationId}';
    final doseLogId = target.doseLogId ?? '${schedId}_$todayKey';
    if (sl.isRegistered<LocalNotificationAlarmService>()) {
      sl<LocalNotificationAlarmService>().snooze15Minutes(schedId);
    }
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().recordDoseActionOnlineFirst(
          doseLogId: doseLogId,
          medicationId: event.medicationId,
          scheduleId: schedId,
          action: 'SNOOZE',
        );
      } catch (_) {}
    }

    final updated = state.items.map((item) {
      if (item.id != event.medicationId || item.doseStatus == 'TAKEN') {
        return item;
      }
      return item.copyWith(doseStatus: 'SNOOZED_15M');
    }).toList();

    emit(state.copyWith(
      items: updated,
      lastFeedbackAr: 'تم تأجيل التذكير لمدة ١٥ دقيقة.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onDoseSkipped(
    MedicationDoseSkipped event,
    Emitter<MedicationsState> emit,
  ) async {
    final target = state.items
        .where((m) => m.id == event.medicationId && m.doseStatus != 'TAKEN')
        .firstOrNull;
    if (target == null) return;

    final todayKey = _todayKey();
    final schedId = target.scheduleId ?? 'sched_${event.medicationId}';
    final doseLogId = target.doseLogId ?? '${schedId}_$todayKey';
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      try {
        await repo.recordDoseActionOnlineFirst(
          doseLogId: doseLogId,
          medicationId: event.medicationId,
          scheduleId: schedId,
          action: 'SKIP',
        );
        final hydrated = _buildHydratedItems(repo);
        if (hydrated.isNotEmpty) {
          emit(state.copyWith(
            items: hydrated,
            lastFeedbackAr: 'تم تسجيل تخطي هذه الجرعة.',
            feedbackNonce: state.feedbackNonce + 1,
          ));
          return;
        }
      } catch (_) {}
    }

    final updated = state.items.map((item) {
      if (item.id != event.medicationId || item.doseStatus == 'TAKEN') {
        return item;
      }
      return item.copyWith(doseStatus: 'SKIPPED');
    }).toList();
    emit(state.copyWith(
      items: updated,
      lastFeedbackAr: 'تم تسجيل تخطي هذه الجرعة.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<bool> _checkSafetyGates({
    required PatientMedicationItem candidate,
    required List<PatientMedicationItem> otherActiveMeds,
    required Emitter<MedicationsState> emit,
    double? dailyTotalMg,
    bool replaceConflicting = false,
    bool acknowledgeDdiCaution = false,
  }) async {
    // Gate 1: Multi-Ingredient ATC Duplicate Detection (409 Conflict)
    if (!replaceConflicting && candidate.atcCodes.isNotEmpty) {
      for (final active in otherActiveMeds) {
        final overlap =
            active.atcCodes.toSet().intersection(candidate.atcCodes.toSet());
        if (overlap.isNotEmpty) {
          emit(state.copyWith(
            ddiConflictWarningAr:
                'تنبيه سلامة دوائية (409 Conflict): الدواء (${candidate.tradeNameAr}) يشترك في المادة الفعالة (${overlap.first}) مع دوائك النشط (${active.tradeNameAr}).',
            ddiConflictIsDuplicateAtc: true,
            ddiConflictIsFatal: false,
            pendingConflictingMedication: candidate,
            ddiWarningNonce: state.ddiWarningNonce + 1,
          ));
          return false;
        }
      }
    }

    // Gate 2: Local SQLite DDInter 2.0 Drug-Drug Interaction Check
    // Always checks against non-replaced active meds even when replacing ATC duplicates.
    final nonReplacedActive = replaceConflicting
        ? otherActiveMeds
            .where((m) =>
                m.atcCodes.toSet().intersection(candidate.atcCodes.toSet()).isEmpty)
            .toList()
        : otherActiveMeds;

    if (candidate.atcCodes.isNotEmpty &&
        sl.isRegistered<OfflineDrugCatalogService>() &&
        sl<OfflineDrugCatalogService>().isInitialized) {
      final activeAtcs =
          nonReplacedActive.expand((m) => m.atcCodes).toSet().toList();
      if (activeAtcs.isNotEmpty) {
        final ddiHits =
            await sl<OfflineDrugCatalogService>().checkLocalDrugInteractions(
          activeAtcCodes: activeAtcs,
          candidateAtcCodes: candidate.atcCodes,
        );
        if (ddiHits.isNotEmpty) {
          Map<String, Object?> worstHit = ddiHits.first;
          bool isFatal = false;
          for (final hit in ddiHits) {
            final sev = (hit['severity'] ?? 'HIGH').toString().toUpperCase();
            if (sev == 'CONTRAINDICATED' || sev == 'FATAL') {
              worstHit = hit;
              isFatal = true;
              break;
            }
          }
          final sev = (worstHit['severity'] ?? 'HIGH').toString().toUpperCase();
          if (isFatal || !acknowledgeDdiCaution) {
            final msg = (worstHit['warning_message_ar'] ??
                    'يوجد تداخل دوائي محتمل مع أحد أدويتك النشطة، يُنصح بمراجعة الطبيب قبل الإضافة.')
                .toString();
            emit(state.copyWith(
              ddiConflictWarningAr: isFatal
                  ? 'حظر طبي صارم ($sev): $msg لا يمكن إضافة الدواء إلا بموافقة صريحة من الطبيب المعالج.'
                  : 'تنبيه تداخل دوائي سريري ($sev): $msg',
              ddiConflictIsDuplicateAtc: false,
              ddiConflictIsFatal: isFatal,
              pendingConflictingMedication: candidate,
              ddiWarningNonce: state.ddiWarningNonce + 1,
            ));
            return false;
          }
        }
      }

      // Gate 3: Offline Geriatric Maximum Daily Dose Ceiling Check
      final effectiveMg = _inferDailyMg(candidate, dailyTotalMg);
      if (effectiveMg != null && effectiveMg > 0) {
        final violation =
            await sl<OfflineDrugCatalogService>().checkGeriatricCeiling(
          candidateAtcCodes: candidate.atcCodes,
          candidateDailyMg: effectiveMg,
        );
        if (violation != null) {
          final maxMg = violation['geriatric_max_daily_mg'];
          final ingredientAr =
              (violation['ingredient_name_ar'] ?? candidate.scientificName)
                  .toString();
          emit(state.copyWith(
            ddiConflictWarningAr:
                'حظر طبي صارم (تجاوز الحد الأقصى لكبار السن): إجمالي الجرعة اليومية المحسوبة ($effectiveMg مجم) للمادة الفعالة ($ingredientAr) يتجاوز الحد الآمن ($maxMg مجم/يوم).',
            ddiConflictIsDuplicateAtc: false,
            ddiConflictIsFatal: true,
            pendingConflictingMedication: candidate,
            ddiWarningNonce: state.ddiWarningNonce + 1,
          ));
          return false;
        }
      }
    }
    return true;
  }

  Future<void> _onMedAdded(
    MedicationAddedRequested event,
    Emitter<MedicationsState> emit,
  ) async {
    _mutationGeneration++;
    final activeMeds = state.items.where((m) => !m.isPaused).toList();
    final safe = await _checkSafetyGates(
      candidate: event.newMedication,
      otherActiveMeds: activeMeds,
      emit: emit,
      dailyTotalMg: event.dailyTotalMg,
      replaceConflicting: event.replaceConflicting,
      acknowledgeDdiCaution: event.acknowledgeDdiCaution,
    );
    if (!safe) return;

    // Discontinue replaced conflicting medications persistently when replacing
    final replacedMeds = event.replaceConflicting
        ? state.items
            .where((m) => m.atcCodes
                .toSet()
                .intersection(event.newMedication.atcCodes.toSet())
                .isNotEmpty)
            .toList()
        : const <PatientMedicationItem>[];

    // Persistence + Server Verification
    var savedMed = event.newMedication;
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      final med = event.newMedication;
      final hiveMed = _toHiveModel(med);
      final schedModels = _buildScheduleModels(med);
      final effectiveMg = _inferDailyMg(med, event.dailyTotalMg);
      try {
        if (SanadServiceLocator.currentJwtAccessToken != null) {
          final resData = await repo.createMedicationOnlineFirst(
            medication: hiveMed,
            schedules: schedModels,
            dailyTotalMg: effectiveMg,
            overrideDdiWarning: event.acknowledgeDdiCaution,
          );
          final serverMedMap = (resData['medication'] is Map)
              ? Map<String, dynamic>.from(resData['medication'] as Map)
              : resData;
          final serverId = (serverMedMap['id'] ?? med.id).toString();
          final rawServerScheds = (resData['schedules'] as List?) ??
              (serverMedMap['schedules'] as List?);
          final firstServerSchedId = (rawServerScheds != null &&
                  rawServerScheds.isNotEmpty &&
                  rawServerScheds.first is Map)
              ? rawServerScheds.first['id']?.toString()
              : med.scheduleId;
          savedMed = PatientMedicationItem(
            id: serverId,
            tradeNameAr: med.tradeNameAr,
            tradeNameEn: med.tradeNameEn,
            scientificName: med.scientificName,
            concentrationAr: med.concentrationAr,
            dosageFormAr: med.dosageFormAr,
            doseQty: med.doseQty,
            frequencyAr: med.frequencyAr,
            mealTimingAr: med.mealTimingAr,
            scheduledTimeAr: med.scheduledTimeAr,
            extraScheduleTimesAr: med.extraScheduleTimesAr,
            doseStatus: med.doseStatus,
            remainingStockPills: med.remainingStockPills,
            isChronic: med.isChronic,
            isPaused: med.isPaused,
            atcCodes: med.atcCodes,
            notesAr: med.notesAr,
            scheduleId: firstServerSchedId ?? 'sched_$serverId',
            doseLogId: med.doseLogId,
          );
        } else {
          final actionId = await repo.saveMedicationOfflineFirst(
            medication: hiveMed,
            schedules: schedModels,
            dailyTotalMg: effectiveMg,
          );
          _pendingCreateActionByMedId[med.id] = actionId;
        }
        for (final r in replacedMeds) {
          await _cancelAllMedAlarms(r);
          try {
            await repo.discontinueMedication(r.id);
          } catch (_) {}
        }
      } on DioException catch (e) {
        final data = e.response?.data;
        final msg = data is Map
            ? (data['detail'] ??
                    data['warning_message_ar'] ??
                    'تعارض دوائي أو تجاوز الجرعة الآمنة لكبار السن.')
                .toString()
            : 'تعارض دوائي أو خطأ في حفظ الدواء.';
        final isFatal = e.response?.statusCode == 409 ||
            e.response?.statusCode == 422 ||
            (data is Map &&
                (data['severity']?.toString().toUpperCase() ==
                    'CONTRAINDICATED'));
        emit(state.copyWith(
          ddiConflictWarningAr: msg,
          ddiConflictIsDuplicateAtc: e.response?.statusCode == 409,
          ddiConflictIsFatal: isFatal,
          pendingConflictingMedication: event.newMedication,
          ddiWarningNonce: state.ddiWarningNonce + 1,
        ));
        return;
      }
    } else {
      for (final r in replacedMeds) {
        await _cancelAllMedAlarms(r);
      }
    }

    final replacedIds = replacedMeds.map((r) => r.id).toSet();
    final filtered = replacedIds.isNotEmpty
        ? state.items.where((m) => !replacedIds.contains(m.id)).toList()
        : List<PatientMedicationItem>.from(state.items);

    filtered.insert(0, savedMed);
    await _scheduleMedAlarm(savedMed);

    emit(state.copyWith(
      items: filtered,
      ddiConflictWarningAr: null,
      pendingConflictingMedication: null,
      lastFeedbackAr:
          'تم فحص التداخلات الدوائية وحفظ دواء (${savedMed.tradeNameAr}) بأمان.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onMedUpdated(
    MedicationUpdatedRequested event,
    Emitter<MedicationsState> emit,
  ) async {
    final med = event.updatedMedication;
    final oldMed = state.items.where((m) => m.id == med.id).firstOrNull;
    final otherActiveMeds =
        state.items.where((m) => m.id != med.id && !m.isPaused).toList();
    if (!med.isPaused) {
      final safe = await _checkSafetyGates(
        candidate: med,
        otherActiveMeds: otherActiveMeds,
        emit: emit,
        dailyTotalMg: event.dailyTotalMg,
      );
      if (!safe) return;
    }

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().updateMedicationOnlineFirst(
          medication: _toHiveModel(med),
          schedules: _buildScheduleModels(med),
          dailyTotalMg: _inferDailyMg(med, event.dailyTotalMg),
        );
      } catch (e) {
        emit(state.copyWith(
          lastFeedbackAr:
              'تعذر تحديث الدواء: ${e is DioException ? (e.response?.data?['detail'] ?? 'تحقق من البيانات') : e}',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }
    }
    if (oldMed != null) {
      await _cancelAllMedAlarms(oldMed);
    }
    await _scheduleMedAlarm(med);

    final updated = state.items.map((item) {
      return item.id == med.id ? med : item;
    }).toList();

    emit(state.copyWith(
      items: updated,
      ddiConflictWarningAr: null,
      lastFeedbackAr: 'تم حفظ تعديلات (${med.tradeNameAr}) بنجاح.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onScheduleAdded(
    MedicationScheduleTimeAdded event,
    Emitter<MedicationsState> emit,
  ) async {
    PatientMedicationItem? updatedItem;
    final updated = state.items.map((item) {
      if (item.id != event.medicationId) return item;
      if (item.extraScheduleTimesAr.contains(event.scheduledTimeAr) ||
          item.scheduledTimeAr == event.scheduledTimeAr) {
        return item;
      }
      final nextExtras = [...item.extraScheduleTimesAr, event.scheduledTimeAr];
      final totalSlots = 1 + nextExtras.length;
      final freq = totalSlots == 2
          ? 'مرتان يومياً'
          : (totalSlots >= 3 ? 'ثلاث مرات يومياً' : item.frequencyAr);
      updatedItem = item.copyWith(
        extraScheduleTimesAr: nextExtras,
        frequencyAr: freq,
      );
      return updatedItem!;
    }).toList();

    if (updatedItem != null) {
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        try {
          await sl<SanadOfflineFirstRepository>().updateMedicationOnlineFirst(
            medication: _toHiveModel(updatedItem!),
            schedules: _buildScheduleModels(updatedItem!),
          );
        } catch (_) {}
      }
      await _scheduleMedAlarm(updatedItem!);
    }

    emit(state.copyWith(
      items: updated,
      lastFeedbackAr:
          'تمت إضافة موعد تذكير جديد (${event.scheduledTimeAr}) بنجاح.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  void _onDdiCleared(
    MedicationDdiWarningCleared event,
    Emitter<MedicationsState> emit,
  ) {
    emit(state.copyWith(
      ddiConflictWarningAr: null,
      pendingConflictingMedication: null,
    ));
  }

  Future<void> _onPauseToggled(
    MedicationPauseToggled event,
    Emitter<MedicationsState> emit,
  ) async {
    PatientMedicationItem? changed;
    final updated = state.items.map((item) {
      if (item.id != event.medicationId) return item;
      changed = item.copyWith(isPaused: !item.isPaused);
      return changed!;
    }).toList();

    if (changed != null) {
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        try {
          await sl<SanadOfflineFirstRepository>().updateMedicationOnlineFirst(
            medication: _toHiveModel(changed!),
            schedules: _buildScheduleModels(changed!),
          );
        } catch (_) {}
      }
      await _scheduleMedAlarm(changed!);
    }

    emit(state.copyWith(
      items: updated,
      lastFeedbackAr: changed?.isPaused == true
          ? 'تم إيقاف تذكيرات الدواء مؤقتاً.'
          : 'تم استئناف تذكيرات الدواء بنجاح.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onDeleted(
    MedicationDeleted event,
    Emitter<MedicationsState> emit,
  ) async {
    final removed = state.items
        .where((m) => m.id == event.medicationId)
        .firstOrNull;
    if (removed != null) {
      await _cancelAllMedAlarms(removed);
    }
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      if (repo.localStandaloneMode ||
          SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          await repo.discontinueMedication(event.medicationId);
        } catch (_) {}
      }
    }
    if (SanadHiveInitializer.isReady) {
      if (Hive.isBoxOpen(HiveBoxNames.medications)) {
        await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
            .delete(event.medicationId);
      }
      if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
        final sBox =
            Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
        final sIds = sBox.values
            .where((s) => s.medicationId == event.medicationId)
            .map((s) => s.id)
            .toList();
        for (final sid in sIds) {
          await sBox.delete(sid);
        }
      }
      if (Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
        final lBox = Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs);
        final lIds = lBox.values
            .where((l) => l.medicationId == event.medicationId)
            .map((l) => l.id)
            .toList();
        for (final lid in lIds) {
          await lBox.delete(lid);
        }
      }
    }
    final updated =
        state.items.where((m) => m.id != event.medicationId).toList();
    emit(state.copyWith(
      items: updated,
      lastFeedbackAr: 'تم إيقاف الدواء وإلغاء منبهاته المستقبلية.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onRefillOrdered(
    MedicationRefillOrdered event,
    Emitter<MedicationsState> emit,
  ) async {
    final med = state.items
        .where((m) => m.id == event.medicationId)
        .firstOrNull;
    if (med == null) return;
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;

    final repo = sl<SanadOfflineFirstRepository>();
    try {
      String? targetPharmacyId = event.pharmacyId;
      String? targetPharmacyName = event.pharmacyNameAr;
      if (targetPharmacyId == null || targetPharmacyId.isEmpty) {
        final pharmacies = await repo.fetchApprovedPharmaciesDirectory();
        if (pharmacies.isNotEmpty) {
          targetPharmacyId = pharmacies.first['id']?.toString();
          targetPharmacyName =
              (pharmacies.first['pharmacy_name_ar'] ??
                      pharmacies.first['full_name_ar'] ??
                      'الصيدلية المعتمدة')
                  .toString();
        }
      }
      if (targetPharmacyId == null || targetPharmacyId.isEmpty) {
        emit(state.copyWith(
          lastFeedbackAr: 'لا توجد صيدليات معتمدة متاحة حالياً في منطقتك.',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }

      await repo.createPharmacyRefillOrder(
        medicationId: med.id,
        medicationNameAr: '${med.tradeNameAr} ${med.concentrationAr}'.trim(),
        pharmacyId: targetPharmacyId,
        requestedQuantityBoxes: event.quantityBoxes,
      );
      emit(state.copyWith(
        lastFeedbackAr:
            'تم إرسال طلب إعادة الصرف إلى ${targetPharmacyName ?? "الصيدلية المعتمدة"} بنجاح.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر إرسال طلب الصرف الآن؛ تأكد من اتصال الإنترنت.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }
}
