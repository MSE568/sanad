import 'package:speech_to_text/speech_to_text.dart';
import '../constants/sanad_app_constants.dart';
import '../routing/route_names.dart';

enum OfflineVoiceActionType {
  confirmCurrentDose,
  snoozeReminder15m,
  triggerEmergencySos,
  navigateToRoute,
  serverRequiredFallback,
}

class OfflineVoiceDecision {
  final OfflineVoiceActionType actionType;
  final String normalizedTranscriptAr;
  final String spokenReplyAr;
  final String? targetRoute;

  const OfflineVoiceDecision({
    required this.actionType,
    required this.normalizedTranscriptAr,
    required this.spokenReplyAr,
    this.targetRoute,
  });
}

/// Offline Voice Fallback Engine (`SANAD Master 04 Section 1.2`).
/// Handles critical local voice commands when offline via on-device `speech_to_text`.
class OfflineVoiceFallbackService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;

  static const String offlineServerRequiredReplyAr =
      'أنا حالياً بدون إنترنت، تقدر تسجل جرعتك أو تطلب الطوارئ فوراً بالصوت أو باللمس.';

  static String _normalize(String raw) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    var out = raw.trim();
    for (var i = 0; i < arabicDigits.length; i++) {
      out = out.replaceAll(arabicDigits[i], '$i');
    }
    return out
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll(RegExp(r'[أإآ]'), 'ا')
        .replaceAll(RegExp(r'ة(?=\s|$)'), 'ه')
        .replaceAll(RegExp(r'ى(?=\s|$)'), 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Deterministic classifier for critical offline senior commands (`< 1ms`).
  static OfflineVoiceDecision evaluateOfflineUtterance(
    String rawUtteranceAr, {
    String? userFirstName,
  }) {
    final norm = _normalize(rawUtteranceAr);
    final greetingPrefix = (userFirstName != null && userFirstName.trim().isNotEmpty)
        ? 'يا ${userFirstName.trim()}، '
        : '';

    // 1. Emergency SOS reflex keywords (highest clinical priority)
    if (const [
      'الحقوني',
      'اسعاف',
      'قلبي واجعني',
      'قلبي',
      'وقعت',
      'طوارئ',
      'نجده',
    ].any(norm.contains)) {
      return OfflineVoiceDecision(
        actionType: OfflineVoiceActionType.triggerEmergencySos,
        normalizedTranscriptAr: norm,
        spokenReplyAr:
            'سلامتك${greetingPrefix.isEmpty ? "" : " يا ${userFirstName!.trim()}"}، جاري فتح شاشة الطوارئ والاتصال بالإسعاف ${SanadAppConstants.nationalAmbulanceNumber} وإرسال رسالة نصية لعائلتك فوراً.',
        targetRoute: RouteNames.sosHub,
      );
    }

    // 2. Confirm current medication dose locally in Hive CE + UUIDv7 Sync Queue
    if (const [
      'خدت الدواء',
      'اخدت الدواء',
      'اخدت برشامه',
      'خدت برشامه',
      'سجل دواء',
      'تناولت',
    ].any(norm.contains)) {
      return OfflineVoiceDecision(
        actionType: OfflineVoiceActionType.confirmCurrentDose,
        normalizedTranscriptAr: norm,
        spokenReplyAr:
            'تم تأكيد تناول جرعتك محلياً في هاتفك، وستتم مزامنتها تلقائياً فور عودة الإنترنت.',
      );
    }

    // 3. Snooze reminder 15 minutes locally
    if (const ['اجل التذكير', 'اجل', 'بعد شويه', 'ذكرني بعد']
        .any(norm.contains)) {
      return OfflineVoiceDecision(
        actionType: OfflineVoiceActionType.snoozeReminder15m,
        normalizedTranscriptAr: norm,
        spokenReplyAr:
            'حاضر${greetingPrefix.isEmpty ? "" : " يا ${userFirstName!.trim()}"}، تم تأجيل التذكير لمدة خمس عشرة دقيقة.',
      );
    }

    // 4. Local screen navigation
    if (norm.contains('ادويتي') || norm.contains('الادويه')) {
      return OfflineVoiceDecision(
        actionType: OfflineVoiceActionType.navigateToRoute,
        normalizedTranscriptAr: norm,
        spokenReplyAr: 'جاري فتح قائمة أدويتك المحفوظة على الهاتف.',
        targetRoute: RouteNames.patientMedications,
      );
    }
    if (norm.contains('السجل الصحي') || norm.contains('قياسات')) {
      return OfflineVoiceDecision(
        actionType: OfflineVoiceActionType.navigateToRoute,
        normalizedTranscriptAr: norm,
        spokenReplyAr: 'جاري فتح سجلك الصحي المحفوظ على الهاتف.',
        targetRoute: RouteNames.patientHealthRecord,
      );
    }

    return OfflineVoiceDecision(
      actionType: OfflineVoiceActionType.serverRequiredFallback,
      normalizedTranscriptAr: norm,
      spokenReplyAr: offlineServerRequiredReplyAr,
    );
  }

  Future<bool> ensureSpeechInitialized() async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize();
      return _initialized;
    } catch (_) {
      return false;
    }
  }

  Future<void> startOfflineListening({
    required void Function(String partialTranscript, bool isFinal) onResult,
  }) async {
    final ready = await ensureSpeechInitialized();
    if (!ready) return;
    await _speech.listen(
      onResult: (res) => onResult(res.recognizedWords, res.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: 'ar_EG',
        listenFor: const Duration(seconds: 12),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }
}
