import 'dart:convert';
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/audio_session_coordinator.dart';
import '../../../../core/services/offline_voice_fallback_service.dart';
import '../../../../core/services/tts_voice_service.dart';
import '../../../../core/services/voice_recorder_waveform_service.dart';

sealed class VoiceAssistantEvent extends Equatable {
  const VoiceAssistantEvent();
  @override
  List<Object?> get props => [];
}

class VoiceMicToggled extends VoiceAssistantEvent {
  final bool isOfflineMode;
  final String? targetMedicationId;
  const VoiceMicToggled({
    this.isOfflineMode = false,
    this.targetMedicationId,
  });
  @override
  List<Object?> get props => [isOfflineMode, targetMedicationId];
}

class VoicePromptChipTapped extends VoiceAssistantEvent {
  final String utteranceAr;
  final bool isOfflineMode;
  final String? targetMedicationId;
  const VoicePromptChipTapped(
    this.utteranceAr, {
    this.isOfflineMode = false,
    this.targetMedicationId,
  });
  @override
  List<Object?> get props => [utteranceAr, isOfflineMode, targetMedicationId];
}

class VoiceResetRequested extends VoiceAssistantEvent {
  const VoiceResetRequested();
}

class VoiceAssistantState extends Equatable {
  final bool isListening;
  final bool isProcessing;
  final String? lastTranscriptAr;
  final String? lastSpokenReplyAr;
  final String? detectedIntent; // QUERY_MED_TIME | LOG_GLUCOSE | LOG_BP | CONFIRM_DOSE | SNOOZE_DOSE | TRIGGER_SOS | NAVIGATE_LOCAL | OFFLINE_FALLBACK
  final String? pendingNavigationRoute;
  final int? pendingLoggedGlucoseMgDl;
  final int? pendingLoggedSystolicBp;
  final int? pendingLoggedDiastolicBp;
  final String? pendingDoseConfirmMedId;
  final String? pendingDoseSnoozeMedId;
  final bool cloudActionAlreadyExecuted;
  final int actionNonce;

  const VoiceAssistantState({
    this.isListening = false,
    this.isProcessing = false,
    this.lastTranscriptAr,
    this.lastSpokenReplyAr,
    this.detectedIntent,
    this.pendingNavigationRoute,
    this.pendingLoggedGlucoseMgDl,
    this.pendingLoggedSystolicBp,
    this.pendingLoggedDiastolicBp,
    this.pendingDoseConfirmMedId,
    this.pendingDoseSnoozeMedId,
    this.cloudActionAlreadyExecuted = false,
    this.actionNonce = 0,
  });

  VoiceAssistantState copyWith({
    bool? isListening,
    bool? isProcessing,
    String? lastTranscriptAr,
    String? lastSpokenReplyAr,
    String? detectedIntent,
    String? pendingNavigationRoute,
    int? pendingLoggedGlucoseMgDl,
    int? pendingLoggedSystolicBp,
    int? pendingLoggedDiastolicBp,
    String? pendingDoseConfirmMedId,
    String? pendingDoseSnoozeMedId,
    bool? cloudActionAlreadyExecuted,
    int? actionNonce,
  }) {
    return VoiceAssistantState(
      isListening: isListening ?? this.isListening,
      isProcessing: isProcessing ?? false,
      lastTranscriptAr: lastTranscriptAr ?? this.lastTranscriptAr,
      lastSpokenReplyAr: lastSpokenReplyAr ?? this.lastSpokenReplyAr,
      detectedIntent: detectedIntent ?? this.detectedIntent,
      pendingNavigationRoute: pendingNavigationRoute,
      pendingLoggedGlucoseMgDl: pendingLoggedGlucoseMgDl,
      pendingLoggedSystolicBp: pendingLoggedSystolicBp,
      pendingLoggedDiastolicBp: pendingLoggedDiastolicBp,
      pendingDoseConfirmMedId: pendingDoseConfirmMedId,
      pendingDoseSnoozeMedId: pendingDoseSnoozeMedId,
      cloudActionAlreadyExecuted:
          cloudActionAlreadyExecuted ?? false,
      actionNonce: actionNonce ?? this.actionNonce,
    );
  }

  @override
  List<Object?> get props => [
        isListening,
        isProcessing,
        lastTranscriptAr,
        lastSpokenReplyAr,
        detectedIntent,
        pendingNavigationRoute,
        pendingLoggedGlucoseMgDl,
        pendingLoggedSystolicBp,
        pendingLoggedDiastolicBp,
        pendingDoseConfirmMedId,
        pendingDoseSnoozeMedId,
        cloudActionAlreadyExecuted,
        actionNonce,
      ];
}

/// [Bloc 09] VoiceAssistantBloc — Real Mic capture (`record`), Colab Whisper + JointMARBERTv2 + Piper TTS,
/// plus on-device `OfflineVoiceFallbackService` (`speech_to_text` + 4 critical offline intents).
class VoiceAssistantBloc
    extends Bloc<VoiceAssistantEvent, VoiceAssistantState> {
  final AudioPlayer _piperPlayer = AudioPlayer();
  String? _offlineCapturedTranscript;

  VoiceAssistantBloc() : super(const VoiceAssistantState()) {
    on<VoiceResetRequested>((_, emit) => emit(const VoiceAssistantState()));
    on<VoiceMicToggled>(_onMicToggled, transformer: restartable());
    on<VoicePromptChipTapped>(_onPromptTapped, transformer: restartable());
  }

  String? _patientFirstName() {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return null;
    final full =
        sl<SanadOfflineFirstRepository>().loadCachedUserProfile()?.fullName ?? '';
    final parts = full.trim().split(' ');
    return parts.isNotEmpty && parts.first.isNotEmpty ? parts.first : null;
  }

  Future<void> _speakReply(String text, {String? piperAudioB64}) async {
    if (piperAudioB64 != null && piperAudioB64.isNotEmpty) {
      final hasCoordinator = sl.isRegistered<SanadAudioSessionCoordinator>();
      var acquired = false;
      try {
        if (hasCoordinator) {
          acquired = await sl<SanadAudioSessionCoordinator>()
              .acquireForTtsOrMedicationAlarm();
        }
        final bytes = base64Decode(piperAudioB64);
        final tempDir = await getTemporaryDirectory();
        final wavFile = File('${tempDir.path}/sanad_piper_reply.wav');
        await wavFile.writeAsBytes(bytes, flush: true);
        await _piperPlayer.setFilePath(wavFile.path);
        await _piperPlayer.play();
        if (acquired) {
          await sl<SanadAudioSessionCoordinator>().releaseSession();
        }
        return;
      } catch (_) {
        if (acquired && hasCoordinator) {
          await sl<SanadAudioSessionCoordinator>().releaseSession();
        }
      }
    }
    if (sl.isRegistered<TtsVoiceService>()) {
      try {
        await sl<TtsVoiceService>().speakArabic(text);
      } catch (_) {}
    }
  }

  Future<void> _onMicToggled(
    VoiceMicToggled event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    if (!state.isListening) {
      // START LISTENING
      _offlineCapturedTranscript = null;
      emit(state.copyWith(isListening: true));

      if (event.isOfflineMode && sl.isRegistered<OfflineVoiceFallbackService>()) {
        await sl<OfflineVoiceFallbackService>().startOfflineListening(
          onResult: (text, _) {
            _offlineCapturedTranscript = text;
          },
        );
      } else if (sl.isRegistered<VoiceRecorderWaveformService>()) {
        try {
          await sl<VoiceRecorderWaveformService>().start16kHzMonoRecording();
        } catch (_) {}
      }
      return;
    }

    // STOP LISTENING & PROCESS
    emit(state.copyWith(isListening: false, isProcessing: true));

    if (event.isOfflineMode) {
      if (sl.isRegistered<OfflineVoiceFallbackService>()) {
        await sl<OfflineVoiceFallbackService>().stopListening();
      }
      final spokenText = (_offlineCapturedTranscript ?? '').trim();
      if (spokenText.isEmpty) {
        const reply =
            'لم أسمع الصوت بوضوح؛ يمكنك الضغط مطولاً وقول "خدت الدوا" أو "أجل التذكير" أو "الحقوني".';
        emit(state.copyWith(
          isListening: false,
          lastSpokenReplyAr: reply,
          detectedIntent: 'OFFLINE_FALLBACK',
          actionNonce: state.actionNonce + 1,
        ));
        await _speakReply(reply);
        return;
      }
      add(VoicePromptChipTapped(
        spokenText,
        isOfflineMode: true,
        targetMedicationId: event.targetMedicationId,
      ));
      return;
    }

    File? recordedFile;
    if (sl.isRegistered<VoiceRecorderWaveformService>()) {
      try {
        recordedFile =
            await sl<VoiceRecorderWaveformService>().stopAndExportWav();
      } catch (_) {}
    }

    if (recordedFile == null ||
        !await recordedFile.exists() ||
        !sl.isRegistered<SanadOfflineFirstRepository>() ||
        SanadServiceLocator.currentJwtAccessToken == null) {
      const msg =
          'تعذر تسجيل الصوت أو إرساله الآن؛ يمكنك كتابة طلبك أو تجربة الوضع المحلي.';
      emit(state.copyWith(
        isListening: false,
        lastSpokenReplyAr: msg,
        detectedIntent: 'OFFLINE_FALLBACK',
        actionNonce: state.actionNonce + 1,
      ));
      await _speakReply(msg);
      return;
    }

    try {
      final res = await sl<SanadOfflineFirstRepository>().sendVoiceCommand(
        audioFile: recordedFile,
      );
      await _emitCloudVoiceResponse(
        res,
        fallbackTranscript: '',
        targetMedicationId: event.targetMedicationId,
        emit: emit,
      );
    } catch (_) {
      const msg = 'تعذر تحليل الصوت عبر خادم الذكاء الاصطناعي حالياً.';
      emit(state.copyWith(
        isListening: false,
        lastSpokenReplyAr: msg,
        detectedIntent: 'OFFLINE_FALLBACK',
        actionNonce: state.actionNonce + 1,
      ));
      await _speakReply(msg);
    }
  }

  int? _extractIntSlot(Map<String, dynamic> slots, List<String> keys) {
    for (final k in keys) {
      final raw = slots[k];
      if (raw == null) continue;
      if (raw is num) return raw.toInt();
      final parsed = int.tryParse(raw.toString().trim());
      if (parsed != null) return parsed;
    }
    return null;
  }

  Future<void> _emitCloudVoiceResponse(
    Map<String, dynamic> res, {
    required String fallbackTranscript,
    String? targetMedicationId,
    required Emitter<VoiceAssistantState> emit,
  }) async {
    final transcript = (res['transcript'] ?? fallbackTranscript).toString();
    final intent =
        (res['intent'] ?? 'INQUIRY_NEXT_DOSE').toString().trim().toUpperCase();
    final reply = (res['tts_reply_ar'] ?? res['reply_ar'] ?? '').toString();
    final slots = (res['slots'] as Map?)?.cast<String, dynamic>() ?? const {};
    final executedEffect =
        (res['executed_effect'] as Map?)?.cast<String, dynamic>() ?? const {};
    final ttsB64 = (res['audio_wav_base64'] ??
            res['tts_audio_base64'] ??
            res['audio_base64'])
        ?.toString();

    var glucose = _extractIntSlot(
      slots,
      const ['value_mg_dl', 'glucose_mg_dl', 'blood_sugar', 'sugar'],
    );
    var sysBp = _extractIntSlot(slots, const ['systolic', 'systolic_bp']);
    var diaBp = _extractIntSlot(slots, const ['diastolic', 'diastolic_bp']);

    final rawVitalVal = slots['vital_value']?.toString().trim();
    if (rawVitalVal != null && rawVitalVal.isNotEmpty) {
      final nums = RegExp(r'\d+')
          .allMatches(rawVitalVal)
          .map((m) => int.tryParse(m.group(0)!))
          .whereType<int>()
          .toList();
      if (nums.length >= 2 && sysBp == null && diaBp == null) {
        sysBp = nums[0];
        diaBp = nums[1];
      } else if (nums.length == 1 && glucose == null) {
        glucose = nums[0];
      }
    }

    final isSos = intent == 'TRIGGER_SOS' ||
        intent == 'TRIGGER_EMERGENCY_SOS' ||
        intent == 'EMERGENCY_SOS';
    final isConfirmDose = intent == 'CONFIRM_DOSE' ||
        intent == 'CONFIRM_MEDICATION_TAKEN' ||
        intent == 'TAKE_MEDICATION';
    final isSnoozeDose =
        intent == 'SNOOZE_DOSE' || intent == 'SNOOZE_MEDICATION';

    String? navRoute;
    if (isSos) {
      navRoute = '/sos/hub';
    } else if (intent.contains('NAVIGATE_MED') || intent.contains('OPEN_MED')) {
      navRoute = '/patient/medications';
    } else if (intent.contains('NAVIGATE_VITALS') ||
        intent.contains('NAVIGATE_HEALTH')) {
      navRoute = '/patient/health-record';
    } else if (intent.contains('NAVIGATE_CHAT')) {
      navRoute = '/chat/rooms';
    }

    emit(state.copyWith(
      isListening: false,
      lastTranscriptAr: transcript,
      lastSpokenReplyAr: reply,
      detectedIntent: intent,
      pendingNavigationRoute: navRoute,
      pendingLoggedGlucoseMgDl: glucose,
      pendingLoggedSystolicBp: sysBp,
      pendingLoggedDiastolicBp: diaBp,
      pendingDoseConfirmMedId: isConfirmDose ? targetMedicationId : null,
      pendingDoseSnoozeMedId: isSnoozeDose ? targetMedicationId : null,
      cloudActionAlreadyExecuted: executedEffect.isNotEmpty,
      actionNonce: state.actionNonce + 1,
    ));
    await _speakReply(reply, piperAudioB64: ttsB64);
  }

  Future<void> _onPromptTapped(
    VoicePromptChipTapped event,
    Emitter<VoiceAssistantState> emit,
  ) async {
    final u = event.utteranceAr.trim();
    if (u.isEmpty) return;

    if (event.isOfflineMode ||
        SanadServiceLocator.currentJwtAccessToken == null) {
      final decision = OfflineVoiceFallbackService.evaluateOfflineUtterance(
        u,
        userFirstName: _patientFirstName(),
      );
      if (decision.actionType == OfflineVoiceActionType.confirmCurrentDose &&
          event.targetMedicationId != null &&
          sl.isRegistered<SanadOfflineFirstRepository>()) {
        await sl<SanadOfflineFirstRepository>().confirmDoseTakenOfflineFirst(
          doseLogId: 'dose_${event.targetMedicationId}',
          medicationId: event.targetMedicationId!,
          scheduleId: 'sched_${event.targetMedicationId}',
          confirmedVia: 'VOICE_ASSISTANT',
        );
      }
      emit(state.copyWith(
        isListening: false,
        lastTranscriptAr: u,
        lastSpokenReplyAr: decision.spokenReplyAr,
        detectedIntent: switch (decision.actionType) {
          OfflineVoiceActionType.confirmCurrentDose => 'CONFIRM_DOSE',
          OfflineVoiceActionType.triggerEmergencySos => 'TRIGGER_SOS',
          OfflineVoiceActionType.snoozeReminder15m => 'SNOOZE_DOSE',
          OfflineVoiceActionType.navigateToRoute => 'NAVIGATE_LOCAL',
          OfflineVoiceActionType.serverRequiredFallback => 'OFFLINE_FALLBACK',
        },
        pendingNavigationRoute: decision.targetRoute,
        pendingDoseConfirmMedId:
            decision.actionType == OfflineVoiceActionType.confirmCurrentDose
                ? event.targetMedicationId
                : null,
        pendingDoseSnoozeMedId:
            decision.actionType == OfflineVoiceActionType.snoozeReminder15m
                ? event.targetMedicationId
                : null,
        actionNonce: state.actionNonce + 1,
      ));
      await _speakReply(decision.spokenReplyAr);
      return;
    }

    emit(state.copyWith(isProcessing: true));
    try {
      final res = await sl<SanadOfflineFirstRepository>().sendVoiceCommand(
        transcriptText: u,
      );
      await _emitCloudVoiceResponse(
        res,
        fallbackTranscript: u,
        targetMedicationId: event.targetMedicationId,
        emit: emit,
      );
    } catch (_) {
      final decision = OfflineVoiceFallbackService.evaluateOfflineUtterance(
        u,
        userFirstName: _patientFirstName(),
      );
      emit(state.copyWith(
        isListening: false,
        lastTranscriptAr: u,
        lastSpokenReplyAr: decision.spokenReplyAr,
        detectedIntent: 'OFFLINE_FALLBACK',
        pendingNavigationRoute: decision.targetRoute,
        actionNonce: state.actionNonce + 1,
      ));
      await _speakReply(decision.spokenReplyAr);
    }
  }

  @override
  Future<void> close() {
    _piperPlayer.dispose();
    return super.close();
  }
}
