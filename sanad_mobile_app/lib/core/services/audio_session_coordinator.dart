import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

enum SanadAudioMode {
  idle,
  ttsOrAlarmPlayback,
  voiceAssistantRecording,
  emergencyVoipCall,
}

class SanadAudioSessionCoordinator {
  final FlutterTts _tts;
  final AudioPlayer _player;
  final AudioRecorder _recorder;
  SanadAudioMode _currentMode = SanadAudioMode.idle;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  SanadAudioSessionCoordinator(this._tts, this._player, this._recorder);

  SanadAudioMode get currentMode => _currentMode;

  Future<void> initInterruptionListener() async {
    final session = await AudioSession.instance;
    _interruptionSub ??= session.interruptionEventStream.listen((event) async {
      if (event.begin) {
        if (await _recorder.isRecording()) await _recorder.cancel();
        await _tts.stop();
        await _player.pause();
        if (_currentMode != SanadAudioMode.emergencyVoipCall) {
          _currentMode = SanadAudioMode.idle;
        }
      } else if (event.type == AudioInterruptionType.pause &&
          _currentMode == SanadAudioMode.idle) {
        await session.setActive(false);
      }
    });
  }

  Future<void> acquireForEmergencyVoipCall({bool enableSpeakerphone = true}) async {
    _currentMode = SanadAudioMode.emergencyVoipCall;
    if (await _recorder.isRecording()) await _recorder.cancel();
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions: enableSpeakerphone
          ? AVAudioSessionCategoryOptions.defaultToSpeaker
          : AVAudioSessionCategoryOptions.allowBluetooth,
      avAudioSessionMode: AVAudioSessionMode.voiceChat,
      androidAudioAttributes: const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.voiceCommunication,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    await session.setActive(true);
  }

  Future<bool> acquireForVoiceAssistantRecording() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall) return false;
    _currentMode = SanadAudioMode.voiceAssistantRecording;
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionMode: AVAudioSessionMode.measurement,
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    return await session.setActive(true);
  }

  Future<bool> acquireForTtsOrMedicationAlarm() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall ||
        _currentMode == SanadAudioMode.voiceAssistantRecording) {
      return false;
    }
    _currentMode = SanadAudioMode.ttsOrAlarmPlayback;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
    return await session.setActive(true);
  }

  Future<void> releaseSession({SanadAudioMode? expectedMode}) async {
    if (expectedMode != null && _currentMode != expectedMode) {
      return;
    }
    if (await _recorder.isRecording()) await _recorder.stop();
    _currentMode = SanadAudioMode.idle;
    final session = await AudioSession.instance;
    await session.setActive(false);
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
  }
}
