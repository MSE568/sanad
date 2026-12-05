import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../core/constants/sanad_app_constants.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/audio_session_coordinator.dart';
import '../../../../core/services/livekit_webrtc_call_service.dart';
import '../../../../core/services/location_gps_service.dart';

sealed class EmergencySosEvent extends Equatable {
  const EmergencySosEvent();
  @override
  List<Object?> get props => [];
}

class SosLevelDispatched extends EmergencySosEvent {
  final int level; // 1: Ambulance 123, 2: Doctor Call, 3: Family Caregiver
  final String? targetPhoneNumber;
  final String? targetNameAr;

  const SosLevelDispatched(
    this.level, {
    this.targetPhoneNumber,
    this.targetNameAr,
  });

  @override
  List<Object?> get props => [level, targetPhoneNumber, targetNameAr];
}

class SosSpeakerToggled extends EmergencySosEvent {
  const SosSpeakerToggled();
}

class SosMuteToggled extends EmergencySosEvent {
  const SosMuteToggled();
}

class SosRecordSharedToggled extends EmergencySosEvent {
  const SosRecordSharedToggled();
}

class SosRecordingConsentToggled extends EmergencySosEvent {
  const SosRecordingConsentToggled();
}

class SosFallbackSmsSent extends EmergencySosEvent {
  const SosFallbackSmsSent();
}

class SosOpenMapsRequested extends EmergencySosEvent {
  const SosOpenMapsRequested();
}

class SosDialDirectRequested extends EmergencySosEvent {
  final String phoneNumber;
  final String? targetNameAr;

  const SosDialDirectRequested(this.phoneNumber, {this.targetNameAr});

  @override
  List<Object?> get props => [phoneNumber, targetNameAr];
}

class _SosTimerTicked extends EmergencySosEvent {
  const _SosTimerTicked();
}

class _SosAutoEscalateToFamily extends EmergencySosEvent {
  const _SosAutoEscalateToFamily();
}

class _SosLivePositionUpdated extends EmergencySosEvent {
  final double latitude;
  final double longitude;
  final double accuracy;
  const _SosLivePositionUpdated(this.latitude, this.longitude, this.accuracy);
  @override
  List<Object?> get props => [latitude, longitude, accuracy];
}

class SosCallEnded extends EmergencySosEvent {
  final bool cancelFalseAlarm;
  const SosCallEnded({this.cancelFalseAlarm = false});
  @override
  List<Object?> get props => [cancelFalseAlarm];
}

class SosResetRequested extends EmergencySosEvent {
  const SosResetRequested();
}

class EmergencySosState extends Equatable {
  final String? activeIncidentId;
  final int? activeLevel;
  final bool speakerEnabled;
  final bool micMuted;
  final bool medicalRecordShared;
  final bool recordingConsentGranted; // Law 151/2020 explicit consent
  final bool liveKitConnected;
  final bool fallbackSmsDispatched;
  final bool doctorAutoEscalatedToFamily;
  final int elapsedSeconds;
  final double? latitude;
  final double? longitude;
  final String confirmedAddressAr;
  final String locationSource; // LIVE_GPS | REGISTERED_HOME_ADDRESS | UNAVAILABLE
  final String? lastStatusMessageAr;
  final String? targetContactNameAr;
  final String? targetContactPhone;

  const EmergencySosState({
    this.activeIncidentId,
    this.activeLevel,
    this.speakerEnabled = true,
    this.micMuted = false,
    this.medicalRecordShared = true,
    this.recordingConsentGranted = false,
    this.liveKitConnected = false,
    this.fallbackSmsDispatched = false,
    this.doctorAutoEscalatedToFamily = false,
    this.elapsedSeconds = 0,
    this.latitude,
    this.longitude,
    this.confirmedAddressAr = 'جاري تحديد الموقع عبر GPS...',
    this.locationSource = 'UNAVAILABLE',
    this.lastStatusMessageAr,
    this.targetContactNameAr,
    this.targetContactPhone,
  });

  bool get hasCoordinates => latitude != null && longitude != null;

  String get formattedCallDuration {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  int get doctorEscalationRemainingSeconds =>
      (30 - elapsedSeconds).clamp(0, 30);

  EmergencySosState copyWith({
    String? activeIncidentId,
    int? activeLevel,
    bool? speakerEnabled,
    bool? micMuted,
    bool? medicalRecordShared,
    bool? recordingConsentGranted,
    bool? liveKitConnected,
    bool? fallbackSmsDispatched,
    bool? doctorAutoEscalatedToFamily,
    int? elapsedSeconds,
    double? latitude,
    double? longitude,
    String? confirmedAddressAr,
    String? locationSource,
    String? lastStatusMessageAr,
    String? targetContactNameAr,
    String? targetContactPhone,
    bool clearActive = false,
  }) {
    return EmergencySosState(
      activeIncidentId:
          clearActive ? null : (activeIncidentId ?? this.activeIncidentId),
      activeLevel: clearActive ? null : (activeLevel ?? this.activeLevel),
      speakerEnabled: speakerEnabled ?? this.speakerEnabled,
      micMuted: micMuted ?? this.micMuted,
      medicalRecordShared: medicalRecordShared ?? this.medicalRecordShared,
      recordingConsentGranted:
          recordingConsentGranted ?? this.recordingConsentGranted,
      liveKitConnected:
          clearActive ? false : (liveKitConnected ?? this.liveKitConnected),
      fallbackSmsDispatched:
          fallbackSmsDispatched ?? this.fallbackSmsDispatched,
      doctorAutoEscalatedToFamily:
          doctorAutoEscalatedToFamily ?? this.doctorAutoEscalatedToFamily,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      latitude: clearActive ? null : (latitude ?? this.latitude),
      longitude: clearActive ? null : (longitude ?? this.longitude),
      confirmedAddressAr: clearActive
          ? 'جاري تحديد الموقع عبر GPS...'
          : (confirmedAddressAr ?? this.confirmedAddressAr),
      locationSource:
          clearActive ? 'UNAVAILABLE' : (locationSource ?? this.locationSource),
      lastStatusMessageAr: lastStatusMessageAr,
      targetContactNameAr:
          clearActive ? null : (targetContactNameAr ?? this.targetContactNameAr),
      targetContactPhone:
          clearActive ? null : (targetContactPhone ?? this.targetContactPhone),
    );
  }

  @override
  List<Object?> get props => [
        activeIncidentId,
        activeLevel,
        speakerEnabled,
        micMuted,
        medicalRecordShared,
        recordingConsentGranted,
        liveKitConnected,
        fallbackSmsDispatched,
        doctorAutoEscalatedToFamily,
        elapsedSeconds,
        latitude,
        longitude,
        confirmedAddressAr,
        locationSource,
        lastStatusMessageAr,
        targetContactNameAr,
        targetContactPhone,
      ];
}

/// [Bloc 12] EmergencySosBloc — Covers Screens 06, 03, 05, 04 (`droppable()` highest priority).
/// Connects real Geolocator GPS, LiveKit SFU WebRTC, backend SOS alerts, Socket.IO live breadcrumbs,
/// 30-second doctor timeout escalation, Law 151/2020 recording consent, and direct 123/Caregiver SMS/tel.
class EmergencySosBloc extends Bloc<EmergencySosEvent, EmergencySosState> {
  Timer? _callTimer;
  StreamSubscription<Position>? _gpsSub;
  int _dispatchGeneration = 0;
  bool _level2HadDialableTarget = false;

  EmergencySosBloc() : super(const EmergencySosState()) {
    on<SosLevelDispatched>(_onLevelDispatched, transformer: restartable());
    on<SosSpeakerToggled>(_onSpeakerToggled);
    on<SosMuteToggled>(_onMuteToggled);
    on<SosRecordSharedToggled>(_onRecordSharedToggled);
    on<SosRecordingConsentToggled>(_onConsentToggled);
    on<SosFallbackSmsSent>(_onFallbackSmsSent);
    on<SosOpenMapsRequested>(_onOpenMaps);
    on<SosDialDirectRequested>(_onDialDirect);
    on<_SosTimerTicked>(_onTimerTicked);
    on<_SosAutoEscalateToFamily>(_onAutoEscalateToFamily,
        transformer: droppable());
    on<_SosLivePositionUpdated>(_onLivePositionUpdated);
    on<SosCallEnded>(_onCallEnded);
    on<SosResetRequested>((_, emit) {
      _dispatchGeneration++;
      _level2HadDialableTarget = false;
      _callTimer?.cancel();
      _callTimer = null;
      _gpsSub?.cancel();
      _gpsSub = null;
      emit(const EmergencySosState());
    });
  }

  void _startCallTimer() {
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isClosed) add(const _SosTimerTicked());
    });
  }

  void _startLiveGpsStream(LocationGpsAndEmergencyFallbackService svc) {
    _gpsSub?.cancel();
    try {
      _gpsSub = svc.watchSosLivePositions().listen((pos) {
        if (!isClosed) {
          add(_SosLivePositionUpdated(
            pos.latitude,
            pos.longitude,
            pos.accuracy,
          ));
        }
      });
    } catch (_) {}
  }

  static bool _looksLikePhone(String? raw) {
    if (raw == null) return false;
    return raw.replaceAll(RegExp(r'[^0-9+*#]'), '').length >= 3;
  }

  Future<({String? name, String? phone})> _resolveRoleTarget({
    required String role,
    String? explicitPhone,
    String? explicitName,
  }) async {
    if (_looksLikePhone(explicitPhone)) {
      return (name: explicitName, phone: explicitPhone!.trim());
    }
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) {
      return (name: explicitName, phone: null);
    }
    final repo = sl<SanadOfflineFirstRepository>();

    final members = repo.loadCachedCareMembers();
    for (final m in members) {
      if (m.role.toUpperCase() != role) continue;
      if (role == 'CAREGIVER' && !m.canReceiveSosAlerts) continue;
      final candidate = _looksLikePhone(m.phone) ? m.phone : '';
      if (_looksLikePhone(candidate)) {
        return (
          name: (explicitName != null && explicitName.isNotEmpty)
              ? explicitName
              : m.fullNameAr,
          phone: candidate.trim(),
        );
      }
    }

    try {
      final rawMembers =
          await repo.fetchCareCircleMemberMaps(updateHiveCache: false);
      for (final m in rawMembers) {
        final memberRole =
            (m['role'] ?? m['member_role'] ?? '').toString().toUpperCase();
        if (memberRole != role) continue;
        if (role == 'CAREGIVER' && m['can_receive_sos_alerts'] == false) {
          continue;
        }
        final phone = (m['phone_e164'] ?? '').toString().trim();
        if (_looksLikePhone(phone)) {
          final resolvedName =
              (m['member_name_ar'] ?? m['full_name_ar'] ?? '').toString();
          return (
            name: (explicitName != null && explicitName.isNotEmpty)
                ? explicitName
                : (resolvedName.isNotEmpty ? resolvedName : null),
            phone: phone,
          );
        }
      }
    } catch (_) {}

    if (role == 'DOCTOR') {
      try {
        final docs = await repo.fetchApprovedDoctorsDirectory();
        for (final d in docs) {
          final phone = (d['phone_e164'] ?? '').toString().trim();
          if (_looksLikePhone(phone)) {
            final resolvedName = (d['full_name_ar'] ?? '').toString();
            return (
              name: (explicitName != null && explicitName.isNotEmpty)
                  ? explicitName
                  : (resolvedName.isNotEmpty ? resolvedName : null),
              phone: phone,
            );
          }
        }
      } catch (_) {}
    }

    if (role == 'CAREGIVER') {
      final profile = repo.loadCachedUserProfile();
      if (_looksLikePhone(profile?.emergencyContactPhone)) {
        return (
          name: (explicitName != null && explicitName.isNotEmpty)
              ? explicitName
              : profile?.emergencyContactName,
          phone: profile!.emergencyContactPhone!.trim(),
        );
      }
    }

    return (name: explicitName, phone: null);
  }

  Future<String?> _resolvePrimaryCaregiverPhone() async {
    final target = await _resolveRoleTarget(role: 'CAREGIVER');
    return target.phone;
  }

  Future<void> _onLevelDispatched(
    SosLevelDispatched event,
    Emitter<EmergencySosState> emit,
  ) async {
    final gen = ++_dispatchGeneration;
    _level2HadDialableTarget = false;
    String? targetName = event.targetNameAr;
    String? targetPhone = event.targetPhoneNumber;

    if (event.level == 1) {
      targetName = 'الإسعاف المصري (123)';
      targetPhone = SanadAppConstants.nationalAmbulanceNumber;
    } else if (event.level == 2) {
      final doc = await _resolveRoleTarget(
        role: 'DOCTOR',
        explicitPhone: event.targetPhoneNumber,
        explicitName: event.targetNameAr,
      );
      if (gen != _dispatchGeneration || isClosed) return;
      targetName = doc.name ?? 'الطبيب المعالج';
      targetPhone = doc.phone;
      _level2HadDialableTarget = _looksLikePhone(targetPhone);
    } else if (event.level == 3) {
      final cg = await _resolveRoleTarget(
        role: 'CAREGIVER',
        explicitPhone: event.targetPhoneNumber,
        explicitName: event.targetNameAr,
      );
      if (gen != _dispatchGeneration || isClosed) return;
      targetName = cg.name ?? 'المرافق العائلي';
      targetPhone = cg.phone;
    }

    String? statusMsg;
    if (_looksLikePhone(targetPhone) &&
        sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      final outcome = await sl<LocationGpsAndEmergencyFallbackService>()
          .placeDirectPhoneCall(targetPhone!);
      if (gen != _dispatchGeneration || isClosed) return;
      if (outcome == PhoneCallDispatchOutcome.directCallStarted) {
        statusMsg = 'جارٍ الرنين المباشر على ${targetName ?? targetPhone}...';
      } else if (outcome == PhoneCallDispatchOutcome.dialerOpened) {
        statusMsg = 'تم فتح الاتصال بـ ${targetName ?? targetPhone}.';
      } else {
        statusMsg = 'تعذر الاتصال بالرقم $targetPhone — يرجى المحاولة يدوياً.';
      }
    } else if (event.level == 2) {
      statusMsg = 'لا يوجد رقم هاتف مسجل للطبيب — اختر الطبيب للاتصال المباشر.';
    } else if (event.level == 3) {
      statusMsg = 'لا يوجد رقم هاتف مسجل للمرافق العائلي أو جهة الطوارئ.';
    }

    double? lat = state.latitude;
    double? lng = state.longitude;
    String addr = state.confirmedAddressAr;
    String src = state.locationSource;

    emit(state.copyWith(
      activeLevel: event.level,
      speakerEnabled: true,
      micMuted: false,
      liveKitConnected: false,
      fallbackSmsDispatched: false,
      doctorAutoEscalatedToFamily: false,
      elapsedSeconds: 0,
      latitude: lat,
      longitude: lng,
      confirmedAddressAr: addr,
      locationSource: src,
      targetContactNameAr: targetName,
      targetContactPhone: targetPhone,
      lastStatusMessageAr: statusMsg,
    ));
    _startCallTimer();

    final registeredAddress = sl.isRegistered<SanadOfflineFirstRepository>()
        ? sl<SanadOfflineFirstRepository>().loadCachedUserProfile()?.addressAr
        : null;

    if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      final svc = sl<LocationGpsAndEmergencyFallbackService>();
      try {
        final snap = await svc.resolveActiveSosCoordinates(
          registeredAddressAr: registeredAddress,
        );
        if (gen != _dispatchGeneration || isClosed) return;
        lat = snap.latitude;
        lng = snap.longitude;
        addr = snap.confirmedAddressAr;
        src = snap.locationSource;
        _startLiveGpsStream(svc);
      } catch (_) {}
    }

    if (gen != _dispatchGeneration || isClosed) return;
    String? incidentId = state.activeIncidentId;
    if (sl.isRegistered<SanadOfflineFirstRepository>() &&
        (sl<SanadOfflineFirstRepository>().localStandaloneMode ||
            SanadServiceLocator.currentJwtAccessToken != null)) {
      try {
        final res = await sl<SanadOfflineFirstRepository>().triggerSos(
          sosLevel: event.level,
          latitude: lat,
          longitude: lng,
          addressAr: addr,
        );
        if (gen != _dispatchGeneration || isClosed) return;
        incidentId =
            (res['incident_id'] ?? res['id'] ?? incidentId)?.toString();
        if (incidentId != null &&
            incidentId.isNotEmpty &&
            !sl<SanadOfflineFirstRepository>().localStandaloneMode &&
            sl.isRegistered<SanadRealtimeSocketClient>()) {
          sl<SanadRealtimeSocketClient>().joinEmergencySosRoom(
            incidentId,
            patientId: SanadServiceLocator.currentActivePatientId,
          );
        }
      } catch (_) {}
    }

    bool lkConnected = false;
    if (event.level == 2 &&
        state.recordingConsentGranted &&
        incidentId != null &&
        incidentId.isNotEmpty &&
        !SanadServiceLocator.kLocalStandaloneMode &&
        sl.isRegistered<LiveKitWebRtcCallService>()) {
      try {
        await sl<LiveKitWebRtcCallService>().startUrgentDoctorCall(
          incidentId: incidentId,
          patientRecordingConsent: true,
        );
        if (gen != _dispatchGeneration || isClosed) return;
        lkConnected = true;
      } catch (_) {}
    }

    if (gen == _dispatchGeneration && !emit.isDone && !isClosed) {
      emit(state.copyWith(
        activeIncidentId: incidentId,
        liveKitConnected: lkConnected,
        latitude: lat,
        longitude: lng,
        confirmedAddressAr: addr,
        locationSource: src,
        lastStatusMessageAr: lkConnected
            ? 'تم الاتصال الصوتي الآمن بالطبيب المعالج.'
            : null,
      ));
    }
  }

  Future<void> _onConsentToggled(
    SosRecordingConsentToggled event,
    Emitter<EmergencySosState> emit,
  ) async {
    final nextConsent = !state.recordingConsentGranted;
    emit(state.copyWith(recordingConsentGranted: nextConsent));
    if (nextConsent &&
        state.activeLevel == 2 &&
        state.activeIncidentId != null &&
        state.activeIncidentId!.isNotEmpty &&
        !state.liveKitConnected &&
        sl.isRegistered<LiveKitWebRtcCallService>()) {
      try {
        await sl<LiveKitWebRtcCallService>().startUrgentDoctorCall(
          incidentId: state.activeIncidentId!,
          patientRecordingConsent: true,
        );
        emit(state.copyWith(
          liveKitConnected: true,
          lastStatusMessageAr: 'تم ربط القناة الصوتية الحية مع الطبيب.',
        ));
      } catch (_) {
        emit(state.copyWith(
          lastStatusMessageAr:
              'بانتظار موافقة الطبيب المعالج على تسجيل المكالمة (قانون 151/2020) أو غرفة الانتظار.',
        ));
      }
    }
  }

  Future<void> _onSpeakerToggled(
    SosSpeakerToggled event,
    Emitter<EmergencySosState> emit,
  ) async {
    final nextSpeaker = !state.speakerEnabled;
    if (sl.isRegistered<SanadAudioSessionCoordinator>()) {
      try {
        await sl<SanadAudioSessionCoordinator>()
            .acquireForEmergencyVoipCall(enableSpeakerphone: nextSpeaker);
      } catch (_) {}
    }
    emit(state.copyWith(speakerEnabled: nextSpeaker));
  }

  void _onRecordSharedToggled(
    SosRecordSharedToggled event,
    Emitter<EmergencySosState> emit,
  ) {
    final nextShared = !state.medicalRecordShared;
    emit(state.copyWith(
      medicalRecordShared: nextShared,
      lastStatusMessageAr: nextShared
          ? 'تم تفعيل مشاركة ملخص سجلك الطبي مع فريق الطوارئ.'
          : 'تم إيقاف مشاركة السجل الطبي لهذا النداء.',
    ));
  }

  Future<void> _onMuteToggled(
    SosMuteToggled event,
    Emitter<EmergencySosState> emit,
  ) async {
    if (sl.isRegistered<LiveKitWebRtcCallService>() && state.liveKitConnected) {
      await sl<LiveKitWebRtcCallService>().toggleMicrophone();
    }
    emit(state.copyWith(micMuted: !state.micMuted));
  }

  Future<void> _onLivePositionUpdated(
    _SosLivePositionUpdated event,
    Emitter<EmergencySosState> emit,
  ) async {
    emit(state.copyWith(
      latitude: event.latitude,
      longitude: event.longitude,
      locationSource: 'LIVE_GPS',
      confirmedAddressAr:
          'إحداثيات GPS الحية: ${event.latitude.toStringAsFixed(5)}, ${event.longitude.toStringAsFixed(5)}',
    ));

    final incId = state.activeIncidentId;
    if (incId != null && incId.isNotEmpty) {
      if (sl.isRegistered<SanadRealtimeSocketClient>()) {
        sl<SanadRealtimeSocketClient>().emitPatientSosLiveLocation(
          incidentId: incId,
          latitude: event.latitude,
          longitude: event.longitude,
          accuracyMeters: event.accuracy,
        );
      }
      if (sl.isRegistered<SanadOfflineFirstRepository>() &&
          SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          await sl<SanadOfflineFirstRepository>().appendSosLocationBreadcrumb(
            incidentId: incId,
            latitude: event.latitude,
            longitude: event.longitude,
            accuracyMeters: event.accuracy,
          );
        } catch (_) {}
      }
    }
  }

  void _onTimerTicked(
    _SosTimerTicked event,
    Emitter<EmergencySosState> emit,
  ) {
    if (state.activeLevel == null) {
      _callTimer?.cancel();
      return;
    }
    final nextSec = state.elapsedSeconds + 1;
    if (state.activeLevel == 2 &&
        nextSec >= 30 &&
        !state.liveKitConnected &&
        !_level2HadDialableTarget &&
        !state.doctorAutoEscalatedToFamily) {
      emit(state.copyWith(
        elapsedSeconds: nextSec,
        activeLevel: 3,
        doctorAutoEscalatedToFamily: true,
        lastStatusMessageAr:
            'انقضت ٣٠ ثانية دون رد الطبيب — تم التصعيد التلقائي للمرافق العائلي فوراً.',
      ));
      add(const _SosAutoEscalateToFamily());
      return;
    }
    emit(state.copyWith(elapsedSeconds: nextSec));
  }

  Future<void> _onAutoEscalateToFamily(
    _SosAutoEscalateToFamily event,
    Emitter<EmergencySosState> emit,
  ) async {
    final cg = await _resolveRoleTarget(role: 'CAREGIVER');
    if (_looksLikePhone(cg.phone) &&
        sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      try {
        await sl<LocationGpsAndEmergencyFallbackService>()
            .placeDirectPhoneCall(cg.phone!);
      } catch (_) {}
    }
    if (!emit.isDone && !isClosed && _looksLikePhone(cg.phone)) {
      emit(state.copyWith(
        targetContactNameAr: cg.name ?? 'المرافق العائلي',
        targetContactPhone: cg.phone,
      ));
    }
    if (sl.isRegistered<SanadOfflineFirstRepository>() &&
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        await sl<SanadOfflineFirstRepository>().triggerSos(
          sosLevel: 3,
          latitude: state.latitude,
          longitude: state.longitude,
          addressAr: state.confirmedAddressAr,
        );
      } catch (_) {}
    }
  }

  Future<void> _onFallbackSmsSent(
    SosFallbackSmsSent event,
    Emitter<EmergencySosState> emit,
  ) async {
    final caregiverPhone = await _resolvePrimaryCaregiverPhone();
    if (caregiverPhone == null || caregiverPhone.trim().isEmpty) {
      emit(state.copyWith(
        fallbackSmsDispatched: false,
        lastStatusMessageAr:
            'لم يتم ربط رقم هاتف للمرافق العائلي؛ اضغط للاتصال المباشر بالإسعاف 123.',
      ));
      return;
    }

    final patientName = sl.isRegistered<SanadOfflineFirstRepository>()
        ? (sl<SanadOfflineFirstRepository>()
                .loadCachedUserProfile()
                ?.fullName ??
            'مريض سَنَد')
        : 'مريض سَنَد';

    bool sent = false;
    if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      try {
        sent = await sl<LocationGpsAndEmergencyFallbackService>()
            .sendOfflineEmergencySms(
          caregiverPhoneE164: caregiverPhone,
          patientNameAr: patientName,
          location: EmergencyLocationSnapshot(
            latitude: state.latitude,
            longitude: state.longitude,
            locationSource: state.locationSource,
            confirmedAddressAr: state.confirmedAddressAr,
          ),
        );
      } catch (_) {}
    }
    emit(state.copyWith(
      fallbackSmsDispatched: sent,
      lastStatusMessageAr: sent
          ? 'تم فتح تطبيق الرسائل مع إرفاق إحداثيات الاستغاثة للمرافق العائلي.'
          : 'تعذر فتح تطبيق الرسائل القصيرة SMS على هذا الجهاز.',
    ));
  }

  Future<void> _onOpenMaps(
    SosOpenMapsRequested event,
    Emitter<EmergencySosState> emit,
  ) async {
    if (!state.hasCoordinates) {
      emit(state.copyWith(
        lastStatusMessageAr: 'لم يتم تحديد إحداثيات GPS بعد — تأكد من تفعيل الموقع.',
      ));
      return;
    }
    bool opened = false;
    if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      try {
        opened = await sl<LocationGpsAndEmergencyFallbackService>()
            .openGoogleMapsCoordinates(state.latitude!, state.longitude!);
      } catch (_) {}
    }
    emit(state.copyWith(
      lastStatusMessageAr: opened
          ? 'تم فتح الموقع المباشر: ${state.latitude!.toStringAsFixed(4)}, ${state.longitude!.toStringAsFixed(4)}'
          : 'الإحداثيات الحالية: ${state.latitude!.toStringAsFixed(4)}, ${state.longitude!.toStringAsFixed(4)} (تعذر فتح الخرائط خارجياً).',
    ));
  }

  Future<void> _onDialDirect(
    SosDialDirectRequested event,
    Emitter<EmergencySosState> emit,
  ) async {
    if (!sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) return;
    try {
      final outcome = await sl<LocationGpsAndEmergencyFallbackService>()
          .placeDirectPhoneCall(event.phoneNumber);
      if (outcome == PhoneCallDispatchOutcome.failed) {
        emit(state.copyWith(
          lastStatusMessageAr:
              'تعذر إجراء الاتصال بالرقم ${event.phoneNumber} — تأكد من الرقم وصلاحية الهاتف.',
        ));
      } else {
        emit(state.copyWith(
          targetContactNameAr: event.targetNameAr ?? state.targetContactNameAr,
          targetContactPhone: event.phoneNumber,
          lastStatusMessageAr: outcome == PhoneCallDispatchOutcome.directCallStarted
              ? 'جارٍ الرنين المباشر على ${event.targetNameAr ?? event.phoneNumber}...'
              : 'تم فتح شاشة الاتصال بـ ${event.targetNameAr ?? event.phoneNumber}.',
        ));
      }
    } catch (_) {}
  }

  Future<void> _onCallEnded(
    SosCallEnded event,
    Emitter<EmergencySosState> emit,
  ) async {
    _dispatchGeneration++;
    _level2HadDialableTarget = false;
    _callTimer?.cancel();
    _callTimer = null;
    await _gpsSub?.cancel();
    _gpsSub = null;

    if (sl.isRegistered<LiveKitWebRtcCallService>()) {
      await sl<LiveKitWebRtcCallService>().endCall();
    }
    if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
      await sl<LocationGpsAndEmergencyFallbackService>()
          .stopActiveSosTelemetry();
    }
    final incId = state.activeIncidentId;
    if (incId != null &&
        incId.isNotEmpty &&
        sl.isRegistered<SanadOfflineFirstRepository>() &&
        (sl<SanadOfflineFirstRepository>().localStandaloneMode ||
            SanadServiceLocator.currentJwtAccessToken != null)) {
      try {
        if (event.cancelFalseAlarm) {
          await sl<SanadOfflineFirstRepository>().cancelSosFalseAlarm(incId);
        } else {
          await sl<SanadOfflineFirstRepository>().resolveSosIncident(incId);
        }
      } catch (_) {}
    }

    emit(state.copyWith(
      clearActive: true,
      elapsedSeconds: 0,
      fallbackSmsDispatched: false,
      doctorAutoEscalatedToFamily: false,
      recordingConsentGranted: false,
    ));
  }

  @override
  Future<void> close() {
    _callTimer?.cancel();
    _gpsSub?.cancel();
    return super.close();
  }
}
