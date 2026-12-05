import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../../../core/storage/hive/hive_box_names.dart';
import '../../../../core/storage/hive/hive_initializer.dart';

sealed class PatientDashboardEvent extends Equatable {
  const PatientDashboardEvent();
  @override
  List<Object?> get props => [];
}

class DashboardHydrationRequested extends PatientDashboardEvent {
  const DashboardHydrationRequested();
}

class DashboardResetRequested extends PatientDashboardEvent {
  const DashboardResetRequested();
}

class DashboardNextDoseConfirmed extends PatientDashboardEvent {
  const DashboardNextDoseConfirmed();
}

class DashboardNextDoseSnoozed extends PatientDashboardEvent {
  const DashboardNextDoseSnoozed();
}

class DashboardRoutineHabitToggled extends PatientDashboardEvent {
  final String habitCode; // WATER | MOVEMENT | REST
  const DashboardRoutineHabitToggled(this.habitCode);
  @override
  List<Object?> get props => [habitCode];
}

class PatientDashboardState extends Equatable {
  final String? nextDoseId;
  final String? nextDoseMedicationId;
  final String? nextDoseScheduleId;
  final String nextDoseTitleAr;
  final String nextDoseInstructionsAr;
  final String nextDoseTimeAr;
  final String nextDoseStatus; // NONE | PENDING | TAKEN | SNOOZED
  final bool waterCompleted;
  final bool movementCompleted;
  final bool restCompleted;
  final int pendingSyncCount;
  final int deadLetterCount;
  final bool isLoading;

  const PatientDashboardState({
    this.nextDoseId,
    this.nextDoseMedicationId,
    this.nextDoseScheduleId,
    this.nextDoseTitleAr = '',
    this.nextDoseInstructionsAr = '',
    this.nextDoseTimeAr = '',
    this.nextDoseStatus = 'NONE',
    this.waterCompleted = false,
    this.movementCompleted = false,
    this.restCompleted = false,
    this.pendingSyncCount = 0,
    this.deadLetterCount = 0,
    this.isLoading = false,
  });

  double get routineCompletionRatio {
    int done = 0;
    if (waterCompleted) done++;
    if (movementCompleted) done++;
    if (restCompleted) done++;
    return done / 3.0;
  }

  PatientDashboardState copyWith({
    String? nextDoseId,
    String? nextDoseMedicationId,
    String? nextDoseScheduleId,
    String? nextDoseTitleAr,
    String? nextDoseInstructionsAr,
    String? nextDoseTimeAr,
    String? nextDoseStatus,
    bool? waterCompleted,
    bool? movementCompleted,
    bool? restCompleted,
    int? pendingSyncCount,
    int? deadLetterCount,
    bool? isLoading,
  }) {
    return PatientDashboardState(
      nextDoseId: nextDoseId ?? this.nextDoseId,
      nextDoseMedicationId: nextDoseMedicationId ?? this.nextDoseMedicationId,
      nextDoseScheduleId: nextDoseScheduleId ?? this.nextDoseScheduleId,
      nextDoseTitleAr: nextDoseTitleAr ?? this.nextDoseTitleAr,
      nextDoseInstructionsAr:
          nextDoseInstructionsAr ?? this.nextDoseInstructionsAr,
      nextDoseTimeAr: nextDoseTimeAr ?? this.nextDoseTimeAr,
      nextDoseStatus: nextDoseStatus ?? this.nextDoseStatus,
      waterCompleted: waterCompleted ?? this.waterCompleted,
      movementCompleted: movementCompleted ?? this.movementCompleted,
      restCompleted: restCompleted ?? this.restCompleted,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      deadLetterCount: deadLetterCount ?? this.deadLetterCount,
      isLoading: isLoading ?? false,
    );
  }

  @override
  List<Object?> get props => [
        nextDoseId,
        nextDoseMedicationId,
        nextDoseScheduleId,
        nextDoseTitleAr,
        nextDoseInstructionsAr,
        nextDoseTimeAr,
        nextDoseStatus,
        waterCompleted,
        movementCompleted,
        restCompleted,
        pendingSyncCount,
        deadLetterCount,
        isLoading,
      ];
}

/// [Bloc 06] PatientDashboardBloc — Covers Screen 17 (`concurrent()` + live routine & next-dose persistence).
class PatientDashboardBloc
    extends Bloc<PatientDashboardEvent, PatientDashboardState> {
  PatientDashboardBloc() : super(const PatientDashboardState()) {
    on<DashboardHydrationRequested>(_onHydrate, transformer: restartable());
    on<DashboardResetRequested>((_, emit) => emit(const PatientDashboardState()));
    on<DashboardNextDoseConfirmed>(_onNextDoseConfirmed, transformer: concurrent());
    on<DashboardNextDoseSnoozed>(_onNextDoseSnoozed, transformer: concurrent());
    on<DashboardRoutineHabitToggled>(_onHabitToggled, transformer: sequential());

    add(const DashboardHydrationRequested());
  }

  String _todayKey() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> _onHydrate(
    DashboardHydrationRequested event,
    Emitter<PatientDashboardState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();

    // 1. Instant Hive hydration
    final habits = repo.loadCachedRoutineHabits();
    final key = _todayKey();
    bool water = false;
    bool move = false;
    bool rest = false;
    for (final h in habits) {
      if (h.routineDateLocal == key) {
        water = h.waterCompleted;
        move = h.movementCompleted;
        rest = h.restCompleted;
        break;
      }
    }
    emit(state.copyWith(
      waterCompleted: water,
      movementCompleted: move,
      restCompleted: rest,
      pendingSyncCount: repo.pendingOfflineQueueCount,
      deadLetterCount: repo.loadDeadLetters().length,
      isLoading: true,
    ));

    // 2. Refresh from backend PostgreSQL if signed in
    if (SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        final routine = await repo.fetchTodayRoutineChecklist();
        water = routine.waterCompleted;
        move = routine.movementCompleted;
        rest = routine.restCompleted;
      } catch (_) {}

      try {
        final doses = await repo.fetchTodayDoseTimeline();
        Map<String, dynamic>? candidate;
        for (final d in doses) {
          final st = (d['status'] ?? '').toString().toUpperCase();
          if (st == 'PENDING_CONFIRMATION' || st == 'SNOOZED_15M') {
            candidate = d;
            break;
          }
        }
        candidate ??= doses.isNotEmpty ? doses.first : null;
        if (candidate != null) {
          emit(state.copyWith(
            nextDoseId: (candidate['id'] ?? candidate['dose_log_id'])?.toString(),
            nextDoseMedicationId: candidate['medication_id']?.toString(),
            nextDoseScheduleId: candidate['schedule_id']?.toString(),
            nextDoseTitleAr:
                (candidate['trade_name_ar'] ?? candidate['custom_name_ar'] ?? '')
                    .toString(),
            nextDoseInstructionsAr:
                (candidate['dosage_text_ar'] ?? candidate['meal_instructions_ar'] ?? '')
                    .toString(),
            nextDoseTimeAr:
                (candidate['scheduled_time_ar'] ?? candidate['scheduled_time'] ?? '')
                    .toString(),
            nextDoseStatus:
                (candidate['status'] ?? 'PENDING').toString() == 'TAKEN'
                    ? 'TAKEN'
                    : ((candidate['status'] ?? '').toString() == 'SNOOZED_15M'
                        ? 'SNOOZED'
                        : 'PENDING'),
            waterCompleted: water,
            movementCompleted: move,
            restCompleted: rest,
            pendingSyncCount: repo.pendingOfflineQueueCount,
            deadLetterCount: repo.loadDeadLetters().length,
          ));
          return;
        }
      } catch (_) {}
    }

    // Fallback to cached Hive medications if offline
    final todayKey = _todayKey();
    final cachedMeds = repo.loadCachedMedications();
    final cachedSchedules = repo.loadCachedSchedules();
    final cachedLogs = repo.loadCachedDoseLogs().where((l) {
      final d = l.scheduledDateLocal ?? '';
      if (d.isNotEmpty) return d == todayKey;
      return (l.takenAtIso ?? '').startsWith(todayKey);
    }).toList();
    final takenSchedIds = cachedLogs
        .where((l) => l.status == 'TAKEN' || l.status == 'SKIPPED')
        .map((l) => l.scheduleId)
        .toSet();
    final takenMedIds = cachedLogs
        .where((l) => l.status == 'TAKEN' || l.status == 'SKIPPED')
        .map((l) => l.medicationId)
        .toSet();
    final pendingMed = cachedMeds
        .where((m) => m.status == 'ACTIVE')
        .where((m) {
          final medScheds =
              cachedSchedules.where((s) => s.medicationId == m.id && s.isEnabled).toList();
          if (medScheds.isEmpty) return !takenMedIds.contains(m.id);
          return medScheds.any((s) => !takenSchedIds.contains(s.id));
        })
        .firstOrNull;
    if (pendingMed != null) {
      final medScheds = cachedSchedules
          .where((s) => s.medicationId == pendingMed.id && s.isEnabled)
          .toList();
      final nextSched = medScheds
          .where((s) => !takenSchedIds.contains(s.id))
          .firstOrNull;
      final schedId = nextSched?.id ?? 'sched_${pendingMed.id}';
      emit(state.copyWith(
        nextDoseId: '${schedId}_$todayKey',
        nextDoseMedicationId: pendingMed.id,
        nextDoseScheduleId: schedId,
        nextDoseTitleAr: '${pendingMed.tradeNameAr} ${pendingMed.concentrationText}',
        nextDoseInstructionsAr:
            'الجرعة: ${pendingMed.doseQuantityPerIntake} — ${pendingMed.frequencyLabelAr}',
        nextDoseTimeAr: nextSched?.scheduledLocalTime ?? 'الجرعة التالية المجدولة',
        nextDoseStatus: 'PENDING',
        waterCompleted: water,
        movementCompleted: move,
        restCompleted: rest,
        pendingSyncCount: repo.pendingOfflineQueueCount,
        deadLetterCount: repo.loadDeadLetters().length,
      ));
    } else {
      emit(state.copyWith(
        nextDoseTitleAr: '',
        nextDoseInstructionsAr: '',
        nextDoseTimeAr: '',
        nextDoseStatus: cachedMeds.isEmpty ? 'NONE' : 'TAKEN',
        waterCompleted: water,
        movementCompleted: move,
        restCompleted: rest,
        pendingSyncCount: repo.pendingOfflineQueueCount,
        deadLetterCount: repo.loadDeadLetters().length,
      ));
    }
  }

  Future<void> _onNextDoseConfirmed(
    DashboardNextDoseConfirmed event,
    Emitter<PatientDashboardState> emit,
  ) async {
    emit(state.copyWith(nextDoseStatus: 'TAKEN'));
    if (sl.isRegistered<SanadOfflineFirstRepository>() &&
        state.nextDoseMedicationId != null &&
        state.nextDoseScheduleId != null) {
      final repo = sl<SanadOfflineFirstRepository>();
      try {
        await repo.recordDoseActionOnlineFirst(
          doseLogId: state.nextDoseId ?? 'dose_${state.nextDoseMedicationId}',
          medicationId: state.nextDoseMedicationId!,
          scheduleId: state.nextDoseScheduleId!,
          action: 'TAKEN',
        );
      } catch (_) {}
      add(const DashboardHydrationRequested());
    }
  }

  Future<void> _onNextDoseSnoozed(
    DashboardNextDoseSnoozed event,
    Emitter<PatientDashboardState> emit,
  ) async {
    emit(state.copyWith(
      nextDoseStatus: 'SNOOZED',
      nextDoseTimeAr: '${state.nextDoseTimeAr} (مؤجل ١٥ دقيقة)',
    ));
    if (sl.isRegistered<SanadOfflineFirstRepository>() &&
        state.nextDoseMedicationId != null &&
        state.nextDoseScheduleId != null) {
      final repo = sl<SanadOfflineFirstRepository>();
      try {
        await repo.recordDoseActionOnlineFirst(
          doseLogId: state.nextDoseId ?? 'dose_${state.nextDoseMedicationId}',
          medicationId: state.nextDoseMedicationId!,
          scheduleId: state.nextDoseScheduleId!,
          action: 'SNOOZE',
        );
      } catch (_) {}
      emit(state.copyWith(
        pendingSyncCount: repo.pendingOfflineQueueCount,
        deadLetterCount: repo.loadDeadLetters().length,
      ));
    }
  }

  Future<void> _onHabitToggled(
    DashboardRoutineHabitToggled event,
    Emitter<PatientDashboardState> emit,
  ) async {
    late final PatientDashboardState next;
    bool newVal = false;
    switch (event.habitCode) {
      case 'WATER':
        newVal = !state.waterCompleted;
        next = state.copyWith(waterCompleted: newVal);
      case 'MOVEMENT':
        newVal = !state.movementCompleted;
        next = state.copyWith(movementCompleted: newVal);
      case 'REST':
        newVal = !state.restCompleted;
        next = state.copyWith(restCompleted: newVal);
      default:
        return;
    }
    emit(next);
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().logRoutineHabit(
          habitType: event.habitCode,
          completed: newVal,
        );
      } catch (_) {}
    } else if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      final key = _todayKey();
      await Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine).put(
        key,
        DailyRoutineHabitHiveModel(
          routineDateLocal: key,
          waterCompleted: next.waterCompleted,
          movementCompleted: next.movementCompleted,
          restCompleted: next.restCompleted,
        ),
      );
    }
  }
}
