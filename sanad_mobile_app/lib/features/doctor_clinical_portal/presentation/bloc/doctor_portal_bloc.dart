import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';

class DoctorPatientEntry extends Equatable {
  final String id;
  final String nameAr;
  final int ageYears;
  final String genderAr;
  final String publicCode;
  final String phone;
  final bool needsFollowUp;
  final String lastFollowUpAr;
  final String latestBpMmHg;
  final int latestPulseBpm;

  const DoctorPatientEntry({
    required this.id,
    required this.nameAr,
    required this.ageYears,
    required this.genderAr,
    required this.publicCode,
    this.phone = '',
    required this.needsFollowUp,
    required this.lastFollowUpAr,
    required this.latestBpMmHg,
    required this.latestPulseBpm,
  });

  @override
  List<Object?> get props => [id, nameAr, publicCode, needsFollowUp];
}

class DoctorClinicalAlert extends Equatable {
  final String id;
  final String patientId;
  final String patientTitleAr;
  final String descriptionAr;
  final bool isHighPriority;
  final bool reminderSent;

  const DoctorClinicalAlert({
    required this.id,
    required this.patientId,
    required this.patientTitleAr,
    required this.descriptionAr,
    required this.isHighPriority,
    this.reminderSent = false,
  });

  DoctorClinicalAlert copyWith({bool? reminderSent}) => DoctorClinicalAlert(
        id: id,
        patientId: patientId,
        patientTitleAr: patientTitleAr,
        descriptionAr: descriptionAr,
        isHighPriority: isHighPriority,
        reminderSent: reminderSent ?? this.reminderSent,
      );

  @override
  List<Object?> get props => [id, patientId, isHighPriority, reminderSent];
}

class DoctorAppointmentItem extends Equatable {
  final String id;
  final String patientId;
  final String patientNameAr;
  final int ageYears;
  final String reasonAr;
  final String timeAr;
  final String dayNumber;
  final String dateIso;
  final String status; // UPCOMING | COMPLETED | CANCELLED
  final String badgeAr;

  const DoctorAppointmentItem({
    required this.id,
    required this.patientId,
    required this.patientNameAr,
    required this.ageYears,
    required this.reasonAr,
    required this.timeAr,
    this.dayNumber = '',
    this.dateIso = '',
    required this.status,
    required this.badgeAr,
  });

  DoctorAppointmentItem copyWith({
    String? status,
    String? badgeAr,
  }) =>
      DoctorAppointmentItem(
        id: id,
        patientId: patientId,
        patientNameAr: patientNameAr,
        ageYears: ageYears,
        reasonAr: reasonAr,
        timeAr: timeAr,
        dayNumber: dayNumber,
        dateIso: dateIso,
        status: status ?? this.status,
        badgeAr: badgeAr ?? this.badgeAr,
      );

  @override
  List<Object?> get props => [id, patientNameAr, timeAr, dayNumber, dateIso, status];
}

sealed class DoctorPortalEvent extends Equatable {
  const DoctorPortalEvent();
  @override
  List<Object?> get props => [];
}

class DoctorHydrationRequested extends DoctorPortalEvent {
  const DoctorHydrationRequested();
}

class DoctorResetRequested extends DoctorPortalEvent {
  const DoctorResetRequested();
}

class DoctorPatientFileOpened extends DoctorPortalEvent {
  final String patientId;
  const DoctorPatientFileOpened(this.patientId);
  @override
  List<Object?> get props => [patientId];
}

class DoctorPatientFilterChanged extends DoctorPortalEvent {
  final String filter; // ALL | FOLLOW_UP | STABLE
  const DoctorPatientFilterChanged(this.filter);
  @override
  List<Object?> get props => [filter];
}

class DoctorPatientSearchChanged extends DoctorPortalEvent {
  final String query;
  const DoctorPatientSearchChanged(this.query);
  @override
  List<Object?> get props => [query];
}

class DoctorAppointmentFilterChanged extends DoctorPortalEvent {
  final String filter; // ALL | UPCOMING | COMPLETED | CANCELLED
  const DoctorAppointmentFilterChanged(this.filter);
  @override
  List<Object?> get props => [filter];
}

class DoctorCalendarDaySelected extends DoctorPortalEvent {
  final String dayNumber;
  const DoctorCalendarDaySelected(this.dayNumber);
  @override
  List<Object?> get props => [dayNumber];
}

class DoctorAppointmentStatusUpdated extends DoctorPortalEvent {
  final String appointmentId;
  final String newStatus; // COMPLETED | CANCELLED | UPCOMING
  const DoctorAppointmentStatusUpdated({
    required this.appointmentId,
    required this.newStatus,
  });
  @override
  List<Object?> get props => [appointmentId, newStatus];
}

class DoctorAppointmentAdded extends DoctorPortalEvent {
  final DoctorAppointmentItem appointment;
  const DoctorAppointmentAdded(this.appointment);
  @override
  List<Object?> get props => [appointment];
}

class DoctorClinicalNoteUpdated extends DoctorPortalEvent {
  final String noteTextAr;
  final String? patientId;
  const DoctorClinicalNoteUpdated(this.noteTextAr, {this.patientId});
  @override
  List<Object?> get props => [noteTextAr, patientId];
}

class DoctorAlertReminderSent extends DoctorPortalEvent {
  final String alertId;
  const DoctorAlertReminderSent(this.alertId);
  @override
  List<Object?> get props => [alertId];
}

class DoctorOnCallToggled extends DoctorPortalEvent {
  const DoctorOnCallToggled();
}

class DoctorClinicSettingsUpdated extends DoctorPortalEvent {
  final String clinicNameAr;
  final String backupDoctorNameAr;
  const DoctorClinicSettingsUpdated({
    required this.clinicNameAr,
    required this.backupDoctorNameAr,
  });
  @override
  List<Object?> get props => [clinicNameAr, backupDoctorNameAr];
}

class DoctorPortalState extends Equatable {
  final String patientFilter;
  final String patientSearchQuery;
  final String appointmentFilter;
  final String selectedCalendarDay;
  final List<DoctorPatientEntry> patients;
  final List<DoctorClinicalAlert> clinicalAlerts;
  final List<DoctorAppointmentItem> appointments;
  final Map<String, String> clinicalNotesByPatientId;
  final bool onCallBackupEnabled;
  final String backupDoctorNameAr;
  final String clinicNameAr;
  final bool isLoading;
  final String? lastFeedbackAr;
  final int feedbackNonce;

  const DoctorPortalState({
    this.patientFilter = 'ALL',
    this.patientSearchQuery = '',
    this.appointmentFilter = 'ALL',
    this.selectedCalendarDay = '',
    required this.patients,
    required this.clinicalAlerts,
    required this.appointments,
    this.clinicalNotesByPatientId = const {},
    this.onCallBackupEnabled = false,
    this.backupDoctorNameAr = '',
    this.clinicNameAr = '',
    this.isLoading = false,
    this.lastFeedbackAr,
    this.feedbackNonce = 0,
  });

  factory DoctorPortalState.initial() => const DoctorPortalState(
        patients: [],
        clinicalAlerts: [],
        appointments: [],
      );

  List<DoctorPatientEntry> get filteredPatients {
    return patients.where((p) {
      final matchesFilter = patientFilter == 'ALL' ||
          (patientFilter == 'FOLLOW_UP' && p.needsFollowUp) ||
          (patientFilter == 'STABLE' && !p.needsFollowUp);
      final q = patientSearchQuery.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          p.nameAr.toLowerCase().contains(q) ||
          p.publicCode.toLowerCase().contains(q);
      return matchesFilter && matchesSearch;
    }).toList();
  }

  List<DoctorAppointmentItem> get filteredAppointments {
    return appointments.where((a) {
      final matchesDay = selectedCalendarDay.isEmpty ||
          selectedCalendarDay == 'ALL' ||
          a.dayNumber == selectedCalendarDay;
      final matchesStatus =
          appointmentFilter == 'ALL' || a.status == appointmentFilter;
      return matchesDay && matchesStatus;
    }).toList();
  }

  int get upcomingAppointmentsCount =>
      appointments.where((a) => a.status == 'UPCOMING').length;

  int get completedAppointmentsCount =>
      appointments.where((a) => a.status == 'COMPLETED').length;

  String noteForPatient(String patientId) =>
      clinicalNotesByPatientId[patientId] ??
      'لا توجد ملاحظات سريرية مسجلة لهذا المريض بعد.';

  DoctorPatientEntry? patientById(String id) {
    if (patients.isEmpty) return null;
    if (id.isEmpty) return patients.firstOrNull;
    return patients.where((p) => p.id == id).firstOrNull;
  }

  DoctorPortalState copyWith({
    String? patientFilter,
    String? patientSearchQuery,
    String? appointmentFilter,
    String? selectedCalendarDay,
    List<DoctorPatientEntry>? patients,
    List<DoctorClinicalAlert>? clinicalAlerts,
    List<DoctorAppointmentItem>? appointments,
    Map<String, String>? clinicalNotesByPatientId,
    bool? onCallBackupEnabled,
    String? backupDoctorNameAr,
    String? clinicNameAr,
    bool? isLoading,
    String? lastFeedbackAr,
    int? feedbackNonce,
  }) =>
      DoctorPortalState(
        patientFilter: patientFilter ?? this.patientFilter,
        patientSearchQuery: patientSearchQuery ?? this.patientSearchQuery,
        appointmentFilter: appointmentFilter ?? this.appointmentFilter,
        selectedCalendarDay: selectedCalendarDay ?? this.selectedCalendarDay,
        patients: patients ?? this.patients,
        clinicalAlerts: clinicalAlerts ?? this.clinicalAlerts,
        appointments: appointments ?? this.appointments,
        clinicalNotesByPatientId:
            clinicalNotesByPatientId ?? this.clinicalNotesByPatientId,
        onCallBackupEnabled: onCallBackupEnabled ?? this.onCallBackupEnabled,
        backupDoctorNameAr: backupDoctorNameAr ?? this.backupDoctorNameAr,
        clinicNameAr: clinicNameAr ?? this.clinicNameAr,
        isLoading: isLoading ?? false,
        lastFeedbackAr: lastFeedbackAr,
        feedbackNonce: feedbackNonce ?? this.feedbackNonce,
      );

  @override
  List<Object?> get props => [
        patientFilter,
        patientSearchQuery,
        appointmentFilter,
        selectedCalendarDay,
        patients,
        clinicalAlerts,
        appointments,
        clinicalNotesByPatientId,
        onCallBackupEnabled,
        backupDoctorNameAr,
        clinicNameAr,
        isLoading,
        lastFeedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 17] DoctorPortalBloc — Covers Screens 37, 35, 34, 36, 40 (`restartable()` + live backend doctor endpoints).
class DoctorPortalBloc extends Bloc<DoctorPortalEvent, DoctorPortalState> {
  StreamSubscription<SanadSocketEvent>? _socketSub;

  DoctorPortalBloc() : super(DoctorPortalState.initial()) {
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSub = sl<SanadRealtimeSocketClient>().events.listen((evt) {
        if (isClosed) return;
        if (evt.eventName == 'vitals:abnormal_doctor_alert' ||
            evt.eventName == 'sos:critical_family_alert' ||
            evt.eventName == 'session:care_link_revoked') {
          add(const DoctorHydrationRequested());
        }
      });
    }
    on<DoctorHydrationRequested>(_onHydrate, transformer: restartable());
    on<DoctorResetRequested>((_, emit) => emit(DoctorPortalState.initial()));
    on<DoctorPatientFileOpened>(_onOpenPatientFile, transformer: restartable());
    on<DoctorPatientFilterChanged>(
      (e, emit) => emit(state.copyWith(patientFilter: e.filter)),
      transformer: restartable(),
    );
    on<DoctorPatientSearchChanged>(
      (e, emit) => emit(state.copyWith(patientSearchQuery: e.query)),
      transformer: restartable(),
    );
    on<DoctorAppointmentFilterChanged>(
      (e, emit) => emit(state.copyWith(appointmentFilter: e.filter)),
      transformer: restartable(),
    );
    on<DoctorCalendarDaySelected>(
      (e, emit) => emit(state.copyWith(selectedCalendarDay: e.dayNumber)),
    );
    on<DoctorAppointmentStatusUpdated>(_onUpdateAppointmentStatus, transformer: droppable());
    on<DoctorAppointmentAdded>(_onAddAppointment, transformer: droppable());
    on<DoctorClinicalNoteUpdated>(_onSaveClinicalNote, transformer: droppable());
    on<DoctorAlertReminderSent>(_onSendAlertReminder, transformer: droppable());
    on<DoctorOnCallToggled>(_onToggleOnCall, transformer: droppable());
    on<DoctorClinicSettingsUpdated>(
      _onUpdateClinicSettings,
      transformer: droppable(),
    );

    add(const DoctorHydrationRequested());
  }

  Future<void> _onHydrate(
    DoctorHydrationRequested event,
    Emitter<DoctorPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    emit(state.copyWith(isLoading: true));

    final patients = <DoctorPatientEntry>[];
    final alerts = <DoctorClinicalAlert>[];
    try {
      final rawPatients = await repo.fetchLinkedPatientsForMember();
      for (final p in rawPatients) {
        final pid = (p['patient_id'] ?? p['id'] ?? '').toString();
        if (pid.isEmpty) continue;
        final needsFollowUp = p['needs_follow_up'] as bool? ?? false;
        final entry = DoctorPatientEntry(
          id: pid,
          nameAr: (p['full_name_ar'] ?? '').toString(),
          ageYears: (p['age_years'] as num?)?.toInt() ?? 0,
          genderAr: (p['gender'] ?? 'MALE').toString().toUpperCase() == 'FEMALE'
              ? 'أنثى'
              : 'ذكر',
          publicCode: (p['public_sanad_code'] ?? '').toString(),
          phone: (p['phone_e164'] ?? '').toString(),
          needsFollowUp: needsFollowUp,
          lastFollowUpAr: (p['last_sync_label_ar'] ?? 'متصل').toString(),
          latestBpMmHg: (p['latest_bp_label'] ?? '--/--').toString(),
          latestPulseBpm: (p['latest_pulse_bpm'] as num?)?.toInt() ?? 0,
        );
        patients.add(entry);
        if (needsFollowUp) {
          alerts.add(DoctorClinicalAlert(
            id: 'al_$pid',
            patientId: pid,
            patientTitleAr: '${entry.nameAr} (${entry.publicCode})',
            descriptionAr:
                'يحتاج مراجعة قراءات الضغط أو التنبيهات السريرية المسجلة.',
            isHighPriority: true,
          ));
        }
      }
    } catch (_) {}

    final appts = <DoctorAppointmentItem>[];
    try {
      final rawAppts = await repo.fetchAppointments();
      for (final a in rawAppts) {
        final rawDt = (a['scheduled_start_utc'] ?? '').toString();
        final parsedLocal = DateTime.tryParse(rawDt)?.toLocal();
        final timeLabel = parsedLocal != null
            ? '${parsedLocal.hour.toString().padLeft(2, '0')}:${parsedLocal.minute.toString().padLeft(2, '0')}'
            : (rawDt.length >= 16 ? rawDt.substring(11, 16) : rawDt);
        final dayLabel = parsedLocal != null
            ? parsedLocal.day.toString().padLeft(2, '0')
            : (rawDt.length >= 10 ? rawDt.substring(8, 10) : '');
        final dateIso = parsedLocal != null
            ? '${parsedLocal.year}-${parsedLocal.month.toString().padLeft(2, '0')}-${parsedLocal.day.toString().padLeft(2, '0')}'
            : (rawDt.length >= 10 ? rawDt.substring(0, 10) : '');
        final rawVisit = (a['visit_mode'] ?? 'عيادة حضورية').toString();
        final visitBadge = switch (rawVisit.toUpperCase()) {
          'TELEMEDICINE' => 'استشارة عن بُعد',
          'CLINIC_VISIT' => 'عيادة حضورية',
          _ => rawVisit,
        };
        final st = (a['status'] ?? 'UPCOMING').toString().toUpperCase();
        appts.add(DoctorAppointmentItem(
          id: (a['id'] ?? '').toString(),
          patientId: (a['patient_id'] ?? '').toString(),
          patientNameAr: (a['patient_name_ar'] ?? 'مريض مرتبط').toString(),
          ageYears: (a['patient_age_years'] as num?)?.toInt() ?? 0,
          reasonAr: (a['appointment_type_ar'] ?? 'متابعة').toString(),
          timeAr: timeLabel,
          dayNumber: dayLabel,
          dateIso: dateIso,
          status: st,
          badgeAr: st == 'COMPLETED'
              ? 'تمت الزيارة'
              : (st == 'CANCELLED' ? 'ملغي' : visitBadge),
        ));
      }
    } catch (_) {}

    bool onCall = false;
    String clinicName = '';
    String backupDoctorName = '';
    try {
      final cfg = await repo.getDoctorClinicSettings();
      onCall = cfg['on_call_enabled'] as bool? ?? false;
      clinicName = (cfg['clinic_or_hospital_name'] ?? '').toString();
      backupDoctorName = (cfg['backup_doctor_name_ar'] ?? '').toString();
    } catch (_) {}

    emit(state.copyWith(
      patients: patients,
      clinicalAlerts: alerts,
      appointments: appts,
      onCallBackupEnabled: onCall,
      backupDoctorNameAr: backupDoctorName,
      clinicNameAr: clinicName,
    ));
  }

  Future<void> _onOpenPatientFile(
    DoctorPatientFileOpened event,
    Emitter<DoctorPortalState> emit,
  ) async {
    if (event.patientId.isEmpty ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      return;
    }
    SanadServiceLocator.currentActivePatientId = event.patientId;
    try {
      final notes = await sl<SanadOfflineFirstRepository>().fetchDoctorNotes();
      if (notes.isNotEmpty) {
        final next =
            Map<String, String>.from(state.clinicalNotesByPatientId)
              ..[event.patientId] = notes.first.noteTextAr;
        emit(state.copyWith(clinicalNotesByPatientId: next));
      }
    } catch (_) {}
  }

  Future<void> _onUpdateAppointmentStatus(
    DoctorAppointmentStatusUpdated event,
    Emitter<DoctorPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        lastFeedbackAr: 'يجب تسجيل الدخول لتحديث حالة الموعد.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    try {
      await repo.updateAppointmentStatus(
        appointmentId: event.appointmentId,
        status: event.newStatus,
      );
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر تحديث حالة الموعد على الخادم؛ حاول مرة أخرى.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final updated = state.appointments.map((a) {
      if (a.id != event.appointmentId) return a;
      final badge = event.newStatus == 'COMPLETED'
          ? 'تمت الزيارة بنجاح'
          : (event.newStatus == 'CANCELLED' ? 'ملغي' : a.badgeAr);
      return a.copyWith(status: event.newStatus, badgeAr: badge);
    }).toList();
    emit(state.copyWith(
      appointments: updated,
      lastFeedbackAr: event.newStatus == 'COMPLETED'
          ? 'تم تأكيد إتمام الموعد بنجاح.'
          : 'تم تحديث حالة الموعد.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  void _onAddAppointment(
    DoctorAppointmentAdded event,
    Emitter<DoctorPortalState> emit,
  ) {
    emit(state.copyWith(
      appointments: [event.appointment, ...state.appointments],
      lastFeedbackAr: 'تمت إضافة الموعد الجديد إلى جدول العيادة.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onSaveClinicalNote(
    DoctorClinicalNoteUpdated event,
    Emitter<DoctorPortalState> emit,
  ) async {
    final pid = event.patientId ?? state.patients.firstOrNull?.id;
    if (pid == null ||
        pid.isEmpty ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر حفظ الملاحظة: تأكد من تحديد المريض.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        lastFeedbackAr: 'يجب تسجيل الدخول لحفظ الملاحظة السريرية.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    SanadServiceLocator.currentActivePatientId = pid;

    try {
      await repo.createDoctorNote(
        noteTextAr: event.noteTextAr.trim(),
        isPinnedClinicalRecommendation: true,
      );
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر حفظ الملاحظة السريرية على الخادم؛ تحقق من الاتصال.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final nextNotes = Map<String, String>.from(state.clinicalNotesByPatientId)
      ..[pid] = event.noteTextAr.trim();
    emit(state.copyWith(
      clinicalNotesByPatientId: nextNotes,
      lastFeedbackAr: 'تم حفظ الملاحظة السريرية ومزامنتها في ملف المريض.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onSendAlertReminder(
    DoctorAlertReminderSent event,
    Emitter<DoctorPortalState> emit,
  ) async {
    final alert =
        state.clinicalAlerts.where((a) => a.id == event.alertId).firstOrNull;
    if (alert == null || !sl.isRegistered<SanadOfflineFirstRepository>()) {
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    SanadServiceLocator.currentActivePatientId = alert.patientId;
    try {
      await repo.createDoctorNote(
        noteTextAr: 'تذكير من الطبيب بمتابعة قياس الضغط وتسجيل الجرعة.',
      );
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر إرسال التذكير الطبي حالياً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final updated = state.clinicalAlerts.map((a) {
      return a.id == event.alertId ? a.copyWith(reminderSent: true) : a;
    }).toList();
    emit(state.copyWith(
      clinicalAlerts: updated,
      lastFeedbackAr: 'تم إرسال تذكير إلى المريض والمرافق العائلي.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onToggleOnCall(
    DoctorOnCallToggled event,
    Emitter<DoctorPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        lastFeedbackAr: 'يجب تسجيل الدخول لتعديل إعدادات المناوبة.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final nextVal = !state.onCallBackupEnabled;
    try {
      await repo.updateDoctorClinicSettings({
        'on_call_enabled': nextVal,
      });
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر تحديث حالة الطبيب المناوب.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    emit(state.copyWith(
      onCallBackupEnabled: nextVal,
      lastFeedbackAr: nextVal
          ? 'تم تفعيل تحويل الطوارئ للطبيب المناوب البديل.'
          : 'تم إيقاف التحويل التلقائي للطبيب المناوب.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onUpdateClinicSettings(
    DoctorClinicSettingsUpdated event,
    Emitter<DoctorPortalState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    final clinic = event.clinicNameAr.trim();
    final backup = event.backupDoctorNameAr.trim();
    try {
      await repo.updateDoctorClinicSettings({
        'clinic_or_hospital_name': clinic,
        'backup_doctor_name_ar': backup,
      });
      emit(state.copyWith(
        clinicNameAr: clinic,
        backupDoctorNameAr: backup,
        lastFeedbackAr: 'تم حفظ بيانات العيادة والطبيب البديل بنجاح.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      emit(state.copyWith(
        lastFeedbackAr: 'تعذر حفظ بيانات العيادة؛ حاول مرة أخرى.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  @override
  Future<void> close() {
    _socketSub?.cancel();
    return super.close();
  }
}
