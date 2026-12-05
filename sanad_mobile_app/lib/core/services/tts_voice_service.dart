import 'package:flutter_tts/flutter_tts.dart';
import 'audio_session_coordinator.dart';

/// Elderly-Friendly Egyptian Arabic Text-to-Speech Service (`flutter_tts ar-EG` — `SANAD_05`).
/// Shares the single `FlutterTts` instance managed by `SanadAudioSessionCoordinator` and awaits
/// full speech completion BEFORE releasing audio focus!
class TtsVoiceService {
  final SanadAudioSessionCoordinator _audioCoordinator;
  final FlutterTts _tts;
  bool _configured = false;

  TtsVoiceService(this._audioCoordinator, [FlutterTts? sharedTts])
      : _tts = sharedTts ?? FlutterTts();

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    try {
      await _tts.setLanguage('ar-EG');
      await _tts.setSpeechRate(0.44); // Clear, calm cadence for seniors
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      _configured = true;
    } catch (_) {
      // Safe no-op in headless widget tests without platform TTS plugin
    }
  }

  Future<void> speakArabic(String textAr) async {
    if (textAr.trim().isEmpty) return;
    final allowed = await _audioCoordinator.acquireForTtsOrMedicationAlarm();
    if (!allowed) return;
    try {
      await _ensureConfigured();
      await _tts.speak(textAr);
    } catch (_) {
      // Safe no-op in headless widget tests
    } finally {
      await _audioCoordinator.releaseSession(
        expectedMode: SanadAudioMode.ttsOrAlarmPlayback,
      );
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    await _audioCoordinator.releaseSession(
      expectedMode: SanadAudioMode.ttsOrAlarmPlayback,
    );
  }
}
