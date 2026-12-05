import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/local_notification_alarm_service.dart';
import '../../../../core/storage/hive/hive_box_names.dart';

String normalizeSanadNotificationCategory(String rawCategory) {
  final upper = rawCategory.trim().toUpperCase();
  return switch (upper) {
    'MEDICATION' || 'MEDS' || 'DOSE' => 'MEDS',
    'VITALS_DOCTOR' || 'VITALS' || 'APPOINTMENT' || 'CLINICAL' => 'VITALS',
    'SOS_FAMILY' || 'SOS' || 'EMERGENCY' || 'CARE_CIRCLE' => 'SOS',
    'SYSTEM' => 'SYSTEM',
    _ => upper.isEmpty ? 'MEDS' : upper,
  };
}

class SanadNotificationItem extends Equatable {
  final String id;
  final String category; // MEDS | VITALS | SOS
  final String titleAr;
  final String bodyAr;
  final String timeAr;
  final bool isUnread;

  const SanadNotificationItem({
    required this.id,
    required this.category,
    required this.titleAr,
    required this.bodyAr,
    required this.timeAr,
    this.isUnread = false,
  });

  SanadNotificationItem copyWith({bool? isUnread}) => SanadNotificationItem(
        id: id,
        category: category,
        titleAr: titleAr,
        bodyAr: bodyAr,
        timeAr: timeAr,
        isUnread: isUnread ?? this.isUnread,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'title_ar': titleAr,
        'body_ar': bodyAr,
        'time_ar': timeAr,
        'is_unread': isUnread,
      };

  factory SanadNotificationItem.fromJson(Map<String, dynamic> m) =>
      SanadNotificationItem(
        id: (m['id'] ?? '').toString(),
        category: normalizeSanadNotificationCategory(
          (m['category'] ?? 'MEDS').toString(),
        ),
        titleAr: (m['title_ar'] ?? '').toString(),
        bodyAr: (m['body_ar'] ?? '').toString(),
        timeAr: (m['time_ar'] ?? '').toString(),
        isUnread: m['is_unread'] as bool? ?? false,
      );

  @override
  List<Object?> get props => [id, category, titleAr, bodyAr, timeAr, isUnread];
}

class VerifiedDoctorOption extends Equatable {
  final String id;
  final String fullNameAr;
  final String specialtyAr;
  final String hospitalNameAr;

  const VerifiedDoctorOption({
    required this.id,
    required this.fullNameAr,
    required this.specialtyAr,
    required this.hospitalNameAr,
  });

  @override
  List<Object?> get props => [id, fullNameAr, specialtyAr, hospitalNameAr];
}

class BookedPatientAppointment extends Equatable {
  final String id;
  final String doctorNameAr;
  final String visitTypeAr;
  final String slotLabelAr;

  const BookedPatientAppointment({
    required this.id,
    required this.doctorNameAr,
    required this.visitTypeAr,
    required this.slotLabelAr,
  });

  @override
  List<Object?> get props => [id, doctorNameAr, visitTypeAr, slotLabelAr];
}

sealed class ProfileSettingsEvent extends Equatable {
  const ProfileSettingsEvent();
  @override
  List<Object?> get props => [];
}

class ProfileSettingsHydrationRequested extends ProfileSettingsEvent {
  const ProfileSettingsHydrationRequested();
}

class ProfileSettingsResetRequested extends ProfileSettingsEvent {
  const ProfileSettingsResetRequested();
}

class ProfileInfoSaved extends ProfileSettingsEvent {
  final String fullNameAr;
  final String phone;
  final String email;
  final String? bloodType;
  final String? addressAr;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final int? avatarColorIndex;
  const ProfileInfoSaved({
    required this.fullNameAr,
    required this.phone,
    required this.email,
    this.bloodType,
    this.addressAr,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.avatarColorIndex,
  });
  @override
  List<Object?> get props => [
        fullNameAr,
        phone,
        email,
        bloodType,
        addressAr,
        emergencyContactName,
        emergencyContactPhone,
        avatarColorIndex,
      ];
}

class AlertToggleChanged extends ProfileSettingsEvent {
  final String toggleKey; // MED_REMINDERS | APPOINTMENT_ALERTS | LOUD_SOS
  const AlertToggleChanged(this.toggleKey);
  @override
  List<Object?> get props => [toggleKey];
}

class NotificationFilterChanged extends ProfileSettingsEvent {
  final String category; // ALL | MEDS | VITALS | SOS
  const NotificationFilterChanged(this.category);
  @override
  List<Object?> get props => [category];
}

class NotificationMarkedRead extends ProfileSettingsEvent {
  final String notificationId;
  const NotificationMarkedRead(this.notificationId);
  @override
  List<Object?> get props => [notificationId];
}

class PatientAppointmentBooked extends ProfileSettingsEvent {
  final String? doctorId;
  final String? doctorNameAr;
  final String visitTypeAr; // عيادة حضورية | استشارة صوتية/فيديو عن بُعد
  final String slotLabelAr;
  final String? scheduledStartUtcIso;
  const PatientAppointmentBooked({
    this.doctorId,
    this.doctorNameAr,
    required this.visitTypeAr,
    required this.slotLabelAr,
    this.scheduledStartUtcIso,
  });
  @override
  List<Object?> get props => [
        doctorId,
        doctorNameAr,
        visitTypeAr,
        slotLabelAr,
        scheduledStartUtcIso,
      ];
}

class SupportTicketSubmitted extends ProfileSettingsEvent {
  final String subjectAr;
  final String descriptionAr;
  final String ticketType;
  const SupportTicketSubmitted({
    required this.subjectAr,
    required this.descriptionAr,
    this.ticketType = 'TECHNICAL',
  });
  @override
  List<Object?> get props => [subjectAr, descriptionAr, ticketType];
}

class ProfileSettingsState extends Equatable {
  final String publicSanadCode;
  final String fullNameAr;
  final String phone;
  final String email;
  final String birthDateAr;
  final int ageYears;
  final String bloodType;
  final String addressAr;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final List<String> chronicConditionsAr;
  final int avatarColorIndex;
  final bool medRemindersEnabled;
  final bool appointmentAlertsEnabled;
  final bool loudSosEnabled;
  final String notificationFilter;
  final List<SanadNotificationItem> notifications;
  final List<VerifiedDoctorOption> doctorsDirectory;
  final List<BookedPatientAppointment> bookedAppointments;
  final bool isLoading;
  final String? lastFeedbackAr;
  final int feedbackNonce;

  const ProfileSettingsState({
    this.publicSanadCode = '',
    this.fullNameAr = '',
    this.phone = '',
    this.email = '',
    this.birthDateAr = '',
    this.ageYears = 0,
    this.bloodType = '',
    this.addressAr = '',
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.chronicConditionsAr = const [],
    this.avatarColorIndex = 0,
    this.medRemindersEnabled = true,
    this.appointmentAlertsEnabled = true,
    this.loudSosEnabled = true,
    this.notificationFilter = 'ALL',
    required this.notifications,
    this.doctorsDirectory = const [],
    this.bookedAppointments = const [],
    this.isLoading = false,
    this.lastFeedbackAr,
    this.feedbackNonce = 0,
  });

  factory ProfileSettingsState.initial() =>
      const ProfileSettingsState(notifications: []);

  List<SanadNotificationItem> get filteredNotifications {
    if (notificationFilter == 'ALL') return notifications;
    return notifications
        .where((n) => n.category == notificationFilter)
        .toList();
  }

  ProfileSettingsState copyWith({
    String? publicSanadCode,
    String? fullNameAr,
    String? phone,
    String? email,
    String? birthDateAr,
    int? ageYears,
    String? bloodType,
    String? addressAr,
    String? emergencyContactName,
    String? emergencyContactPhone,
    List<String>? chronicConditionsAr,
    int? avatarColorIndex,
    bool? medRemindersEnabled,
    bool? appointmentAlertsEnabled,
    bool? loudSosEnabled,
    String? notificationFilter,
    List<SanadNotificationItem>? notifications,
    List<VerifiedDoctorOption>? doctorsDirectory,
    List<BookedPatientAppointment>? bookedAppointments,
    bool? isLoading,
    String? lastFeedbackAr,
    int? feedbackNonce,
  }) =>
      ProfileSettingsState(
        publicSanadCode: publicSanadCode ?? this.publicSanadCode,
        fullNameAr: fullNameAr ?? this.fullNameAr,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        birthDateAr: birthDateAr ?? this.birthDateAr,
        ageYears: ageYears ?? this.ageYears,
        bloodType: bloodType ?? this.bloodType,
        addressAr: addressAr ?? this.addressAr,
        emergencyContactName: emergencyContactName ?? this.emergencyContactName,
        emergencyContactPhone:
            emergencyContactPhone ?? this.emergencyContactPhone,
        chronicConditionsAr: chronicConditionsAr ?? this.chronicConditionsAr,
        avatarColorIndex: avatarColorIndex ?? this.avatarColorIndex,
        medRemindersEnabled: medRemindersEnabled ?? this.medRemindersEnabled,
        appointmentAlertsEnabled:
            appointmentAlertsEnabled ?? this.appointmentAlertsEnabled,
        loudSosEnabled: loudSosEnabled ?? this.loudSosEnabled,
        notificationFilter: notificationFilter ?? this.notificationFilter,
        notifications: notifications ?? this.notifications,
        doctorsDirectory: doctorsDirectory ?? this.doctorsDirectory,
        bookedAppointments: bookedAppointments ?? this.bookedAppointments,
        isLoading: isLoading ?? this.isLoading,
        lastFeedbackAr: lastFeedbackAr,
        feedbackNonce: feedbackNonce ?? this.feedbackNonce,
      );

  @override
  List<Object?> get props => [
        publicSanadCode,
        fullNameAr,
        phone,
        email,
        birthDateAr,
        ageYears,
        bloodType,
        addressAr,
        emergencyContactName,
        emergencyContactPhone,
        chronicConditionsAr,
        avatarColorIndex,
        medRemindersEnabled,
        appointmentAlertsEnabled,
        loudSosEnabled,
        notificationFilter,
        notifications,
        doctorsDirectory,
        bookedAppointments,
        isLoading,
        lastFeedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 16] ProfileSettingsBloc — Covers Screens 09, 10, 11, 12, 14, 38, 39 (live profile/appts/notifications/tickets).
class ProfileSettingsBloc
    extends Bloc<ProfileSettingsEvent, ProfileSettingsState> {
  static const _storage = FlutterSecureStorage(
    aOptions:
        AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
    iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
  );
  int _saveGeneration = 0;
  int _sessionGeneration = 0;

  ProfileSettingsBloc() : super(ProfileSettingsState.initial()) {
    on<ProfileSettingsHydrationRequested>(_onHydrate,
        transformer: restartable());
    on<ProfileSettingsResetRequested>(_onReset);
    on<ProfileInfoSaved>(_onProfileSaved, transformer: sequential());
    on<AlertToggleChanged>(_onAlertToggleChanged, transformer: sequential());
    on<NotificationFilterChanged>(
      (e, emit) => emit(state.copyWith(notificationFilter: e.category)),
    );
    on<NotificationMarkedRead>(_onMarkRead, transformer: sequential());
    on<PatientAppointmentBooked>(_onBookAppointment, transformer: droppable());
    on<SupportTicketSubmitted>(_onSupportSubmitted, transformer: droppable());

    add(const ProfileSettingsHydrationRequested());
  }

  void _onReset(
    ProfileSettingsResetRequested event,
    Emitter<ProfileSettingsState> emit,
  ) {
    _sessionGeneration++;
    emit(ProfileSettingsState.initial());
  }

  Future<void> _onHydrate(
    ProfileSettingsHydrationRequested event,
    Emitter<ProfileSettingsState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    final startSessionGen = _sessionGeneration;
    final startSaveGen = _saveGeneration;
    emit(state.copyWith(isLoading: true));

    var cachedProfile = repo.loadCachedUserProfile();
    if (repo.localStandaloneMode ||
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        cachedProfile = await repo.fetchMyProfile() ?? cachedProfile;
      } catch (_) {}
    }
    if (startSessionGen != _sessionGeneration) return;

    final uid =
        (cachedProfile?.id.isNotEmpty ?? false) ? cachedProfile!.id : 'default';

    bool medRem = state.medRemindersEnabled;
    bool apptRem = state.appointmentAlertsEnabled;
    bool loudSos = state.loudSosEnabled;
    int avatarIdx = state.avatarColorIndex;
    try {
      final vMed = await _storage.read(key: 'sanad_pref_med_rem');
      if (vMed != null) medRem = vMed == 'true';
      final vAppt = await _storage.read(key: 'sanad_pref_appt_rem');
      if (vAppt != null) apptRem = vAppt == 'true';
      final vSos = await _storage.read(key: 'sanad_pref_loud_sos');
      if (vSos != null) loudSos = vSos == 'true';
      final vAvatar = await _storage.read(key: 'sanad_pref_avatar_color');
      if (vAvatar != null) {
        avatarIdx = int.tryParse(vAvatar) ?? avatarIdx;
      }
    } catch (_) {}
    if (startSessionGen != _sessionGeneration) return;

    var notifs = _loadCachedNotifications(uid);
    final docs = <VerifiedDoctorOption>[];
    final booked = <BookedPatientAppointment>[];

    if (repo.localStandaloneMode ||
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        final rawNotifs = await repo.fetchNotifications();
        final fetched = <SanadNotificationItem>[];
        for (final n in rawNotifs) {
          final createdAt = (n['created_at'] ?? '').toString();
          final timeStr =
              createdAt.length >= 10 ? createdAt.substring(0, 10) : createdAt;
          fetched.add(SanadNotificationItem(
            id: (n['id'] ?? '').toString(),
            category: normalizeSanadNotificationCategory(
              (n['category'] ?? 'MEDS').toString(),
            ),
            titleAr: (n['title_ar'] ?? '').toString(),
            bodyAr: (n['body_ar'] ?? '').toString(),
            timeAr: timeStr,
            isUnread: !(n['is_read'] as bool? ?? false),
          ));
        }
        notifs = fetched;
        await _saveCachedNotifications(uid, notifs);
      } catch (_) {}

      try {
        final rawDocs = await repo.fetchApprovedDoctorsDirectory();
        for (final d in rawDocs) {
          docs.add(VerifiedDoctorOption(
            id: (d['id'] ?? '').toString(),
            fullNameAr: (d['full_name_ar'] ?? '').toString(),
            specialtyAr: (d['specialty_title'] ?? 'طبيب معتمد').toString(),
            hospitalNameAr: (d['clinic_or_hospital_name'] ?? '').toString(),
          ));
        }
      } catch (_) {}

      try {
        final rawAppts = await repo.fetchAppointments();
        for (final a in rawAppts) {
          booked.add(BookedPatientAppointment(
            id: (a['id'] ?? '').toString(),
            doctorNameAr: (a['doctor_name_ar'] ?? 'الطبيب المعالج').toString(),
            visitTypeAr: (a['appointment_type_ar'] ?? 'متابعة').toString(),
            slotLabelAr: (a['scheduled_start_utc'] ?? '').toString(),
          ));
        }
      } catch (_) {}
    }
    if (startSessionGen != _sessionGeneration) return;

    if (startSaveGen != _saveGeneration) {
      cachedProfile = repo.loadCachedUserProfile() ?? cachedProfile;
    }
    final age = (cachedProfile != null && cachedProfile.birthYear > 1900)
        ? (DateTime.now().year - cachedProfile.birthYear)
        : 0;
    final birthDisplay = (cachedProfile != null && cachedProfile.birthYear > 1900)
        ? '${cachedProfile.birthYear}'
        : '';

    final useLiveState =
        startSaveGen != _saveGeneration && cachedProfile == null;
    emit(state.copyWith(
      publicSanadCode: cachedProfile?.publicSanadCode ?? state.publicSanadCode,
      fullNameAr: useLiveState && state.fullNameAr.isNotEmpty
          ? state.fullNameAr
          : (cachedProfile?.fullName ?? ''),
      phone: useLiveState && state.phone.isNotEmpty
          ? state.phone
          : (cachedProfile?.phoneNumber ?? ''),
      email: useLiveState ? state.email : (cachedProfile?.email ?? ''),
      birthDateAr: birthDisplay,
      ageYears: age,
      bloodType:
          useLiveState ? state.bloodType : (cachedProfile?.bloodType ?? ''),
      addressAr:
          useLiveState ? state.addressAr : (cachedProfile?.addressAr ?? ''),
      emergencyContactName: useLiveState
          ? state.emergencyContactName
          : (cachedProfile?.emergencyContactName ?? ''),
      emergencyContactPhone: useLiveState
          ? state.emergencyContactPhone
          : (cachedProfile?.emergencyContactPhone ?? ''),
      chronicConditionsAr: cachedProfile?.chronicConditionsAr ?? const [],
      avatarColorIndex: avatarIdx,
      medRemindersEnabled: medRem,
      appointmentAlertsEnabled: apptRem,
      loudSosEnabled: loudSos,
      notifications: notifs,
      doctorsDirectory: docs,
      bookedAppointments: booked,
      isLoading: false,
    ));
  }

  String _currentNotificationUserKey() {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return 'default';
    final profile = sl<SanadOfflineFirstRepository>().loadCachedUserProfile();
    return (profile?.id.isNotEmpty ?? false) ? profile!.id : 'default';
  }

  List<SanadNotificationItem> _loadCachedNotifications(String uid) {
    try {
      if (!Hive.isBoxOpen(HiveBoxNames.localStore)) return const [];
      final raw =
          Hive.box<String>(HiveBoxNames.localStore).get('sanad_notifs_$uid');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) =>
              SanadNotificationItem.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveCachedNotifications(
    String uid,
    List<SanadNotificationItem> list,
  ) async {
    try {
      if (!Hive.isBoxOpen(HiveBoxNames.localStore)) return;
      await Hive.box<String>(HiveBoxNames.localStore).put(
        'sanad_notifs_$uid',
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _onProfileSaved(
    ProfileInfoSaved e,
    Emitter<ProfileSettingsState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'يجب تسجيل الدخول لحفظ تعديلات الملف الشخصي.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'يجب تسجيل الدخول لحفظ تعديلات الملف الشخصي.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final startSessionGen = _sessionGeneration;
    _saveGeneration++;
    final trimmedName = e.fullNameAr.trim();
    final trimmedPhone = e.phone.trim();
    final trimmedEmail = e.email.trim();
    final trimmedBlood = e.bloodType?.trim();
    final trimmedAddress = e.addressAr?.trim();
    final trimmedEmergencyName = e.emergencyContactName?.trim();
    final trimmedEmergencyPhone = e.emergencyContactPhone?.trim();
    emit(state.copyWith(isLoading: true));
    try {
      await repo.updateMyProfile({
        'full_name_ar': trimmedName,
        if (trimmedPhone.isNotEmpty) 'phone_e164': trimmedPhone,
        'email': trimmedEmail,
        if (e.bloodType != null) 'blood_type': trimmedBlood ?? '',
        if (e.addressAr != null) 'home_address_ar': trimmedAddress ?? '',
        if (e.emergencyContactName != null)
          'emergency_contact_name': trimmedEmergencyName ?? '',
        if (e.emergencyContactPhone != null)
          'emergency_contact_phone': trimmedEmergencyPhone ?? '',
      });
      if (e.avatarColorIndex != null) {
        try {
          await _storage.write(
            key: 'sanad_pref_avatar_color',
            value: e.avatarColorIndex.toString(),
          );
        } catch (_) {}
      }
    } catch (_) {
      if (startSessionGen != _sessionGeneration) return;
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr:
            'تعذر حفظ تعديلات الملف الشخصي على الخادم؛ تحقق من الاتصال والبيانات.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    if (startSessionGen != _sessionGeneration) return;
    emit(state.copyWith(
      fullNameAr: trimmedName,
      phone: trimmedPhone.isNotEmpty ? trimmedPhone : state.phone,
      email: trimmedEmail,
      bloodType: trimmedBlood ?? state.bloodType,
      addressAr: trimmedAddress ?? state.addressAr,
      emergencyContactName: trimmedEmergencyName ?? state.emergencyContactName,
      emergencyContactPhone:
          trimmedEmergencyPhone ?? state.emergencyContactPhone,
      avatarColorIndex: e.avatarColorIndex ?? state.avatarColorIndex,
      isLoading: false,
      lastFeedbackAr: 'تم حفظ تعديلات الملف الشخصي ومزامنتها بأمان.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onAlertToggleChanged(
    AlertToggleChanged e,
    Emitter<ProfileSettingsState> emit,
  ) async {
    final startSessionGen = _sessionGeneration;
    switch (e.toggleKey) {
      case 'MED_REMINDERS':
        final v = !state.medRemindersEnabled;
        emit(state.copyWith(medRemindersEnabled: v));
        try {
          await _storage.write(key: 'sanad_pref_med_rem', value: v.toString());
        } catch (_) {}
        if (startSessionGen != _sessionGeneration) return;
        if (!v && sl.isRegistered<LocalNotificationAlarmService>()) {
          await sl<LocalNotificationAlarmService>().cancelAllAlarms();
        }
      case 'APPOINTMENT_ALERTS':
        final v = !state.appointmentAlertsEnabled;
        emit(state.copyWith(appointmentAlertsEnabled: v));
        try {
          await _storage.write(key: 'sanad_pref_appt_rem', value: v.toString());
        } catch (_) {}
      case 'LOUD_SOS':
        final v = !state.loudSosEnabled;
        emit(state.copyWith(loudSosEnabled: v));
        try {
          await _storage.write(key: 'sanad_pref_loud_sos', value: v.toString());
        } catch (_) {}
    }
  }

  Future<void> _onMarkRead(
    NotificationMarkedRead e,
    Emitter<ProfileSettingsState> emit,
  ) async {
    final startSessionGen = _sessionGeneration;
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      if (repo.localStandaloneMode ||
          SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          await repo.markNotificationRead(e.notificationId);
        } catch (_) {}
      }
    }
    if (startSessionGen != _sessionGeneration) return;
    final updated = state.notifications.map((n) {
      return n.id == e.notificationId ? n.copyWith(isUnread: false) : n;
    }).toList();
    await _saveCachedNotifications(_currentNotificationUserKey(), updated);
    if (startSessionGen != _sessionGeneration) return;
    emit(state.copyWith(notifications: updated));
  }

  Future<void> _onBookAppointment(
    PatientAppointmentBooked e,
    Emitter<ProfileSettingsState> emit,
  ) async {
    final chosenDoc = e.doctorId != null && e.doctorId!.isNotEmpty
        ? state.doctorsDirectory.where((d) => d.id == e.doctorId).firstOrNull
        : state.doctorsDirectory.firstOrNull;
    final docId = chosenDoc?.id ?? e.doctorId;
    final docName = (e.doctorNameAr?.trim().isNotEmpty ?? false)
        ? e.doctorNameAr!.trim()
        : (chosenDoc?.fullNameAr ?? 'الطبيب الموثق المختار');

    if (docId == null ||
        docId.isEmpty ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'يرجى اختيار طبيب معتمد لإتمام الحجز.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'يرجى اختيار طبيب معتمد وتسجيل الدخول لإتمام الحجز.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final startSessionGen = _sessionGeneration;
    emit(state.copyWith(isLoading: true));
    late String apptId;
    try {
      final created = await repo.bookAppointment(
        doctorId: docId,
        scheduledStartUtcIso: e.scheduledStartUtcIso ??
            DateTime.now()
                .toUtc()
                .add(const Duration(days: 1))
                .toIso8601String(),
        visitMode:
            e.visitTypeAr.contains('عن بُعد') ? 'TELEMEDICINE' : 'CLINIC_VISIT',
        appointmentTypeAr: e.visitTypeAr,
      );
      apptId = (created['id'] ?? 'bk_${DateTime.now().millisecondsSinceEpoch}')
          .toString();
    } catch (_) {
      if (startSessionGen != _sessionGeneration) return;
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'تعذر حجز الموعد الآن؛ قد يكون الموعد محجوزاً مسبقاً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    if (startSessionGen != _sessionGeneration) return;

    final booking = BookedPatientAppointment(
      id: apptId,
      doctorNameAr: docName,
      visitTypeAr: e.visitTypeAr,
      slotLabelAr: e.slotLabelAr,
    );
    emit(state.copyWith(
      bookedAppointments: [booking, ...state.bookedAppointments],
      isLoading: false,
      lastFeedbackAr:
          'تم تأكيد حجز موعد (${e.visitTypeAr}) يوم ${e.slotLabelAr} مع $docName.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  Future<void> _onSupportSubmitted(
    SupportTicketSubmitted e,
    Emitter<ProfileSettingsState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr:
            'يرجى تسجيل الدخول لإرسال تذكرة دعم أو الاتصال بالخط الساخن 19800.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr:
            'يرجى تسجيل الدخول لإرسال تذكرة دعم أو الاتصال بالخط الساخن 19800.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final startSessionGen = _sessionGeneration;
    emit(state.copyWith(isLoading: true));
    try {
      await repo.submitSupportTicket(
        subjectAr: e.subjectAr,
        descriptionAr: e.descriptionAr,
        ticketType: e.ticketType,
      );
      if (startSessionGen != _sessionGeneration) return;
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr: 'تم إرسال طلب الدعم الفني بنجاح وسنتواصل معك قريباً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      if (startSessionGen != _sessionGeneration) return;
      emit(state.copyWith(
        isLoading: false,
        lastFeedbackAr:
            'تعذر إرسال طلب الدعم حالياً؛ يمكنك الاتصال بالخط الساخن 19800.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }
}
