import 'dart:async';
import 'dart:math' as math;

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../../../core/storage/hive/hive_box_names.dart';
import '../../../../core/storage/hive/hive_initializer.dart';

class HistoricalVitalLog extends Equatable {
  final String timestampLabelAr;
  final int systolicBp;
  final int diastolicBp;
  final int? heartRateBpm;
  final int? spo2Percent;
  final double? tempCelsius;
  final int? glucoseMgDl;
  final String summaryLineAr;

  const HistoricalVitalLog({
    required this.timestampLabelAr,
    required this.systolicBp,
    required this.diastolicBp,
    this.heartRateBpm,
    this.spo2Percent,
    this.tempCelsius,
    this.glucoseMgDl,
    required this.summaryLineAr,
  });

  @override
  List<Object?> get props => [
        timestampLabelAr,
        systolicBp,
        diastolicBp,
        heartRateBpm,
        spo2Percent,
        tempCelsius,
        glucoseMgDl,
        summaryLineAr,
      ];
}

sealed class HealthVitalsEvent extends Equatable {
  const HealthVitalsEvent();
  @override
  List<Object?> get props => [];
}

class HealthVitalsHydrationRequested extends HealthVitalsEvent {
  const HealthVitalsHydrationRequested();
}

class HealthVitalsResetRequested extends HealthVitalsEvent {
  const HealthVitalsResetRequested();
}

class VitalReadingAdded extends HealthVitalsEvent {
  final int? systolicBp;
  final int? diastolicBp;
  final int? heartRateBpm;
  final int? spo2Percent;
  final double? tempCelsius;
  final int? glucoseMgDl;
  final String sourceLabelAr;
  final String sourceTypeCode;

  const VitalReadingAdded({
    this.systolicBp,
    this.diastolicBp,
    this.heartRateBpm,
    this.spo2Percent,
    this.tempCelsius,
    this.glucoseMgDl,
    this.sourceLabelAr = 'إدخال يدوي',
    this.sourceTypeCode = 'MANUAL_INPUT',
  });

  @override
  List<Object?> get props => [
        systolicBp,
        diastolicBp,
        heartRateBpm,
        spo2Percent,
        tempCelsius,
        glucoseMgDl,
        sourceLabelAr,
      ];
}

class PatientHealthNoteAdded extends HealthVitalsEvent {
  final String noteTextAr;
  const PatientHealthNoteAdded(this.noteTextAr);
  @override
  List<Object?> get props => [noteTextAr];
}

class HealthVitalsState extends Equatable {
  final bool hasReadings;
  final bool isLoading;
  final int latestSystolic;
  final int latestDiastolic;
  final int latestHeartRate;
  final int latestSpo2;
  final double latestTemp;
  final int latestGlucoseMgDl;
  final int cssStabilityPercent; // CSS v2.5
  final String generalStatusLabelAr;
  final List<double> weeklySystolicSeries;
  final List<String> weeklyDayLabelsAr;
  final List<HistoricalVitalLog> previousLogs;
  final String doctorNoteTextAr;
  final String doctorAuthorAr;
  final String? patientNoteTextAr;

  const HealthVitalsState({
    this.hasReadings = false,
    this.isLoading = false,
    this.latestSystolic = 0,
    this.latestDiastolic = 0,
    this.latestHeartRate = 0,
    this.latestSpo2 = 0,
    this.latestTemp = 0.0,
    this.latestGlucoseMgDl = 0,
    this.cssStabilityPercent = 0,
    this.generalStatusLabelAr = 'لا توجد قياسات مسجلة بعد',
    this.weeklySystolicSeries = const [],
    this.weeklyDayLabelsAr = const [],
    this.previousLogs = const [],
    this.doctorNoteTextAr = '',
    this.doctorAuthorAr = '',
    this.patientNoteTextAr,
  });

  HealthVitalsState copyWith({
    bool? hasReadings,
    bool? isLoading,
    int? latestSystolic,
    int? latestDiastolic,
    int? latestHeartRate,
    int? latestSpo2,
    double? latestTemp,
    int? latestGlucoseMgDl,
    int? cssStabilityPercent,
    String? generalStatusLabelAr,
    List<double>? weeklySystolicSeries,
    List<String>? weeklyDayLabelsAr,
    List<HistoricalVitalLog>? previousLogs,
    String? doctorNoteTextAr,
    String? doctorAuthorAr,
    String? patientNoteTextAr,
  }) {
    return HealthVitalsState(
      hasReadings: hasReadings ?? this.hasReadings,
      isLoading: isLoading ?? false,
      latestSystolic: latestSystolic ?? this.latestSystolic,
      latestDiastolic: latestDiastolic ?? this.latestDiastolic,
      latestHeartRate: latestHeartRate ?? this.latestHeartRate,
      latestSpo2: latestSpo2 ?? this.latestSpo2,
      latestTemp: latestTemp ?? this.latestTemp,
      latestGlucoseMgDl: latestGlucoseMgDl ?? this.latestGlucoseMgDl,
      cssStabilityPercent: cssStabilityPercent ?? this.cssStabilityPercent,
      generalStatusLabelAr: generalStatusLabelAr ?? this.generalStatusLabelAr,
      weeklySystolicSeries: weeklySystolicSeries ?? this.weeklySystolicSeries,
      weeklyDayLabelsAr: weeklyDayLabelsAr ?? this.weeklyDayLabelsAr,
      previousLogs: previousLogs ?? this.previousLogs,
      doctorNoteTextAr: doctorNoteTextAr ?? this.doctorNoteTextAr,
      doctorAuthorAr: doctorAuthorAr ?? this.doctorAuthorAr,
      patientNoteTextAr: patientNoteTextAr ?? this.patientNoteTextAr,
    );
  }

  @override
  List<Object?> get props => [
        hasReadings,
        isLoading,
        latestSystolic,
        latestDiastolic,
        latestHeartRate,
        latestSpo2,
        latestTemp,
        latestGlucoseMgDl,
        cssStabilityPercent,
        generalStatusLabelAr,
        weeklySystolicSeries,
        weeklyDayLabelsAr,
        previousLogs,
        doctorNoteTextAr,
        doctorAuthorAr,
        patientNoteTextAr,
      ];
}

/// [Bloc 10] HealthVitalsBloc — Covers Screen 15 (`sequential()` + continuous piecewise-linear CSS v2.5 + PG/Hive/WebSocket).
class HealthVitalsBloc extends Bloc<HealthVitalsEvent, HealthVitalsState> {
  StreamSubscription<SanadSocketEvent>? _socketSub;

  HealthVitalsBloc() : super(const HealthVitalsState()) {
    on<HealthVitalsHydrationRequested>(_onHydrate, transformer: restartable());
    on<HealthVitalsResetRequested>((_, emit) => emit(const HealthVitalsState()));
    on<VitalReadingAdded>(_onReadingAdded, transformer: sequential());
    on<PatientHealthNoteAdded>(_onNoteAdded, transformer: sequential());

    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSub = sl<SanadRealtimeSocketClient>().events.listen((evt) {
        if ((evt.eventName == 'vital_update' ||
                evt.eventName == 'vitals:abnormal_doctor_alert') &&
            !isClosed) {
          add(const HealthVitalsHydrationRequested());
        }
      });
    }

    add(const HealthVitalsHydrationRequested());
  }

  static double _piecewisePenalty(double x, List<(double, double)> knots) {
    if (x <= knots.first.$1) return knots.first.$2;
    if (x >= knots.last.$1) return knots.last.$2;
    for (var i = 0; i < knots.length - 1; i++) {
      final (x0, y0) = knots[i];
      final (x1, y1) = knots[i + 1];
      if (x >= x0 && x <= x1) {
        final t = (x - x0) / (x1 - x0);
        return y0 + t * (y1 - y0);
      }
    }
    return 0.0;
  }

  /// Continuous CSS v2.5 algorithm aligned 1:1 with backend `clinical_stability_calculator.py` (zero cliffs).
  static (int, String) computeCssV25({
    required int systolicBp,
    required int diastolicBp,
    required int heartRateBpm,
    required int spo2Percent,
    required double tempCelsius,
    int? glucoseMgDl,
  }) {
    double penalty = 0.0;
    int hardCap = 100;

    penalty += _piecewisePenalty(systolicBp.toDouble(), const [
      (70, 55),
      (85, 35),
      (95, 14),
      (100, 0),
      (135, 0),
      (140, 12),
      (160, 34),
      (180, 62),
      (220, 80),
    ]);

    penalty += _piecewisePenalty(diastolicBp.toDouble(), const [
      (40, 35),
      (55, 12),
      (60, 0),
      (85, 0),
      (90, 12),
      (105, 34),
      (120, 60),
      (140, 75),
    ]);

    penalty += _piecewisePenalty(heartRateBpm.toDouble(), const [
      (35, 65),
      (45, 38),
      (55, 10),
      (60, 0),
      (100, 0),
      (115, 18),
      (130, 42),
      (160, 65),
    ]);

    penalty += _piecewisePenalty(spo2Percent.toDouble(), const [
      (80, 75),
      (88, 52),
      (90, 36),
      (94, 12),
      (95, 0),
      (100, 0),
    ]);

    penalty += _piecewisePenalty(tempCelsius, const [
      (34.5, 50),
      (35.5, 18),
      (36.0, 0),
      (37.4, 0),
      (38.2, 16),
      (39.5, 45),
      (41.0, 65),
    ]);

    if (glucoseMgDl != null) {
      penalty += _piecewisePenalty(glucoseMgDl.toDouble(), const [
        (45, 70),
        (60, 45),
        (70, 14),
        (80, 0),
        (160, 0),
        (220, 18),
        (300, 40),
        (350, 62),
        (450, 80),
      ]);
    }

    if (systolicBp >= 180 || diastolicBp >= 120 || systolicBp < 85) {
      hardCap = math.min(hardCap, 20);
    }
    if (heartRateBpm < 45 || heartRateBpm > 130) {
      hardCap = math.min(hardCap, 25);
    }
    if (spo2Percent < 90) {
      hardCap = math.min(hardCap, 20);
    }
    if (tempCelsius >= 39.5 || tempCelsius < 35.0) {
      hardCap = math.min(hardCap, 25);
    }
    if (glucoseMgDl != null && (glucoseMgDl < 60 || glucoseMgDl >= 350)) {
      hardCap = math.min(hardCap, 20);
    }

    final score = (100.0 - penalty).round().clamp(0, hardCap);
    final statusAr = score >= 80
        ? 'الحالة العامة: مستقرة ومطمئنة'
        : (score >= 50
            ? 'الحالة العامة: تحتاج متابعة دورية'
            : 'تنبيه سريري حرج: تم إخطار الطبيب المعالج');
    return (score, statusAr);
  }

  Future<void> _onHydrate(
    HealthVitalsHydrationRequested event,
    Emitter<HealthVitalsState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    emit(state.copyWith(isLoading: true));

    int? serverCss;
    if (SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        await repo.fetchVitalsHistory();
      } catch (_) {}
      try {
        final analytics = await repo.fetchClinicalStabilityAnalytics();
        serverCss = (analytics['css_score'] as num?)?.toInt() ??
            (analytics['stability_score_percent'] as num?)?.toInt();
      } catch (_) {}
      try {
        await repo.fetchDoctorNotes();
      } catch (_) {}
    }

    final notes = repo.loadCachedDoctorNotes();
    DoctorNoteHiveModel? patientSelfNote;
    DoctorNoteHiveModel? latestClinicianNote;
    for (final n in notes) {
      if (n.id == 'patient_self_note') {
        patientSelfNote = n;
      } else {
        latestClinicianNote ??= n;
      }
    }
    final latestDocNote = latestClinicianNote?.noteTextAr ?? '';
    final docAuthor = latestClinicianNote?.authorNameAr ?? '';

    final cached = repo.loadCachedVitals();
    if (cached.isEmpty) {
      emit(state.copyWith(
        hasReadings: false,
        doctorNoteTextAr: latestDocNote,
        doctorAuthorAr: docAuthor,
        patientNoteTextAr: patientSelfNote?.noteTextAr,
      ));
      return;
    }

    cached.sort((a, b) => b.recordedAtIso.compareTo(a.recordedAtIso));
    int sys = 0;
    int dia = 0;
    int hr = 0;
    int spo2 = 0;
    double temp = 0.0;
    int glu = 0;
    for (final v in cached) {
      if (sys == 0 && v.systolicBp != null && v.systolicBp! > 0) {
        sys = v.systolicBp!;
      }
      if (dia == 0 && v.diastolicBp != null && v.diastolicBp! > 0) {
        dia = v.diastolicBp!;
      }
      if (hr == 0 && v.heartRateBpm != null && v.heartRateBpm! > 0) {
        hr = v.heartRateBpm!;
      }
      if (spo2 == 0 && v.spo2Percent != null && v.spo2Percent! > 0) {
        spo2 = v.spo2Percent!;
      }
      if (temp == 0.0 &&
          v.temperatureCelsius != null &&
          v.temperatureCelsius! > 0) {
        temp = v.temperatureCelsius!;
      }
      if (glu == 0 && v.glucoseMgDl != null && v.glucoseMgDl! > 0) {
        glu = v.glucoseMgDl!;
      }
    }

    final (computedCss, computedLabel) = computeCssV25(
      systolicBp: sys > 0 ? sys : 120,
      diastolicBp: dia > 0 ? dia : 80,
      heartRateBpm: hr > 0 ? hr : 72,
      spo2Percent: spo2 > 0 ? spo2 : 98,
      tempCelsius: temp > 0 ? temp : 36.6,
      glucoseMgDl: glu > 0 ? glu : null,
    );
    final css = serverCss ?? computedCss;

    final (chartValues, dayLabels) = _buildWeeklySystolicSeries(cached);

    final logs = cached.take(15).map((v) {
      final parts = <String>[
        if (v.systolicBp != null && v.diastolicBp != null)
          'ضغط الدم: ${v.systolicBp}/${v.diastolicBp}',
        if (v.heartRateBpm != null && v.heartRateBpm! > 0)
          'نبض: ${v.heartRateBpm}',
        if (v.spo2Percent != null && v.spo2Percent! > 0)
          'أكسجين: ${v.spo2Percent}%',
        if (v.temperatureCelsius != null && v.temperatureCelsius! > 0)
          'حرارة: ${v.temperatureCelsius!.toStringAsFixed(1)}°',
        if (v.glucoseMgDl != null && v.glucoseMgDl! > 0)
          'سكر: ${v.glucoseMgDl}',
      ];
      final localDt = DateTime.tryParse(v.recordedAtIso)?.toLocal();
      final datePart = localDt != null
          ? '${localDt.month.toString().padLeft(2, '0')}-${localDt.day.toString().padLeft(2, '0')} • ${localDt.hour.toString().padLeft(2, '0')}:${localDt.minute.toString().padLeft(2, '0')}'
          : (v.recordedAtIso.length >= 16
              ? v.recordedAtIso.substring(5, 16).replaceAll('T', ' • ')
              : v.recordedAtIso);
      return HistoricalVitalLog(
        timestampLabelAr: '$datePart • ${v.sourceType}',
        systolicBp: v.systolicBp ?? 0,
        diastolicBp: v.diastolicBp ?? 0,
        heartRateBpm: v.heartRateBpm,
        spo2Percent: v.spo2Percent,
        tempCelsius: v.temperatureCelsius,
        glucoseMgDl: v.glucoseMgDl,
        summaryLineAr: parts.join(' | '),
      );
    }).toList();

    emit(state.copyWith(
      hasReadings: true,
      latestSystolic: sys,
      latestDiastolic: dia,
      latestHeartRate: hr,
      latestSpo2: spo2,
      latestTemp: temp,
      latestGlucoseMgDl: glu,
      cssStabilityPercent: css,
      generalStatusLabelAr: computedLabel,
      weeklySystolicSeries: chartValues,
      weeklyDayLabelsAr: dayLabels,
      previousLogs: logs,
      doctorNoteTextAr: latestDocNote,
      doctorAuthorAr: docAuthor,
      patientNoteTextAr: patientSelfNote?.noteTextAr ?? state.patientNoteTextAr,
    ));
  }

  static (List<double>, List<String>) _buildWeeklySystolicSeries(
    List<VitalReadingHiveModel> sortedDesc,
  ) {
    const weekdayNames = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterdayDate = todayDate.subtract(const Duration(days: 1));
    final byDay = <DateTime, double>{};
    for (final v in sortedDesc) {
      if (v.systolicBp == null || v.systolicBp! <= 0) continue;
      final dt = DateTime.tryParse(v.recordedAtIso)?.toLocal() ?? today;
      final dayKey = DateTime(dt.year, dt.month, dt.day);
      byDay.putIfAbsent(dayKey, () => v.systolicBp!.toDouble());
    }
    final daysSorted = byDay.keys.toList()..sort();
    final recentDays = daysSorted.length > 7
        ? daysSorted.sublist(daysSorted.length - 7)
        : daysSorted;
    final values = recentDays.map((d) => byDay[d]!).toList();
    final labels = recentDays.map((d) {
      if (d == todayDate) return 'اليوم';
      if (d == yesterdayDate) return 'أمس';
      return weekdayNames[(d.weekday - 1) % 7];
    }).toList();
    return (values, labels);
  }

  Future<void> _onReadingAdded(
    VitalReadingAdded e,
    Emitter<HealthVitalsState> emit,
  ) async {
    if (e.systolicBp == null &&
        e.diastolicBp == null &&
        e.heartRateBpm == null &&
        e.spo2Percent == null &&
        e.tempCelsius == null &&
        e.glucoseMgDl == null) {
      return;
    }

    final sys = e.systolicBp ?? state.latestSystolic;
    final dia = e.diastolicBp ?? state.latestDiastolic;
    final hr = e.heartRateBpm ?? state.latestHeartRate;
    final spo2 = e.spo2Percent ?? state.latestSpo2;
    final temp = e.tempCelsius ?? state.latestTemp;
    final glu = e.glucoseMgDl ??
        (state.latestGlucoseMgDl > 0 ? state.latestGlucoseMgDl : null);

    final (rawCss, statusAr) = computeCssV25(
      systolicBp: sys > 0 ? sys : 120,
      diastolicBp: dia > 0 ? dia : 80,
      heartRateBpm: hr > 0 ? hr : 72,
      spo2Percent: spo2 > 0 ? spo2 : 98,
      tempCelsius: temp > 0 ? temp : 36.6,
      glucoseMgDl: glu,
    );

    final List<double> updatedSeries;
    final List<String> updatedLabels;
    if (e.systolicBp != null && e.systolicBp! > 0) {
      if (state.weeklyDayLabelsAr.isNotEmpty &&
          state.weeklyDayLabelsAr.last == 'اليوم' &&
          state.weeklySystolicSeries.length == state.weeklyDayLabelsAr.length) {
        updatedSeries = [
          ...state.weeklySystolicSeries.sublist(
            0,
            state.weeklySystolicSeries.length - 1,
          ),
          e.systolicBp!.toDouble(),
        ];
        updatedLabels = state.weeklyDayLabelsAr;
      } else {
        updatedSeries = [
          ...state.weeklySystolicSeries.skip(
            state.weeklySystolicSeries.length >= 7 ? 1 : 0,
          ),
          e.systolicBp!.toDouble(),
        ];
        updatedLabels = [
          ...state.weeklyDayLabelsAr.skip(
            state.weeklyDayLabelsAr.length >= 7 ? 1 : 0,
          ),
          'اليوم',
        ];
      }
    } else {
      updatedSeries = state.weeklySystolicSeries;
      updatedLabels = state.weeklyDayLabelsAr;
    }

    final summaryParts = <String>[
      if (e.systolicBp != null && e.diastolicBp != null)
        'ضغط الدم: ${e.systolicBp}/${e.diastolicBp}',
      if (e.heartRateBpm != null && e.heartRateBpm! > 0)
        'نبض: ${e.heartRateBpm}',
      if (e.spo2Percent != null && e.spo2Percent! > 0)
        'أكسجين: ${e.spo2Percent}%',
      if (e.tempCelsius != null && e.tempCelsius! > 0)
        'حرارة: ${e.tempCelsius!.toStringAsFixed(1)}°',
      if (e.glucoseMgDl != null && e.glucoseMgDl! > 0)
        'سكر: ${e.glucoseMgDl}',
    ];

    final newLog = HistoricalVitalLog(
      timestampLabelAr: 'الآن • ${e.sourceLabelAr}',
      systolicBp: e.systolicBp ?? 0,
      diastolicBp: e.diastolicBp ?? 0,
      heartRateBpm: e.heartRateBpm,
      spo2Percent: e.spo2Percent,
      tempCelsius: e.tempCelsius,
      glucoseMgDl: e.glucoseMgDl,
      summaryLineAr: summaryParts.join(' | '),
    );

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final model = VitalReadingHiveModel(
        id: 'vital_${DateTime.now().millisecondsSinceEpoch}',
        recordedAtIso: DateTime.now().toUtc().toIso8601String(),
        systolicBp: e.systolicBp,
        diastolicBp: e.diastolicBp,
        heartRateBpm: e.heartRateBpm,
        spo2Percent: e.spo2Percent,
        temperatureCelsius: e.tempCelsius,
        glucoseMgDl: e.glucoseMgDl,
        sourceType: e.sourceTypeCode,
      );
      if (SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          await sl<SanadOfflineFirstRepository>()
              .recordVitalReadingOnlineFirst(model);
        } catch (_) {
          await sl<SanadOfflineFirstRepository>()
              .recordVitalReadingOfflineFirst(model);
        }
      } else {
        await sl<SanadOfflineFirstRepository>()
            .recordVitalReadingOfflineFirst(model);
      }
    }

    emit(state.copyWith(
      hasReadings: true,
      latestSystolic: sys,
      latestDiastolic: dia,
      latestHeartRate: hr,
      latestSpo2: spo2,
      latestTemp: temp,
      latestGlucoseMgDl: glu ?? state.latestGlucoseMgDl,
      cssStabilityPercent: rawCss,
      generalStatusLabelAr: statusAr,
      weeklySystolicSeries: updatedSeries,
      weeklyDayLabelsAr: updatedLabels,
      previousLogs: [newLog, ...state.previousLogs],
    ));
  }

  Future<void> _onNoteAdded(
    PatientHealthNoteAdded event,
    Emitter<HealthVitalsState> emit,
  ) async {
    final note = event.noteTextAr.trim();
    if (note.isEmpty) return;
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      await Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes).put(
        'patient_self_note',
        DoctorNoteHiveModel(
          id: 'patient_self_note',
          authorNameAr: 'ملاحظات المريض',
          noteTextAr: note,
          createdAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    emit(state.copyWith(patientNoteTextAr: note));
  }

  @override
  Future<void> close() {
    _socketSub?.cancel();
    return super.close();
  }
}
