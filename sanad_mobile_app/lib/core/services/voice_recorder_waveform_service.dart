import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'audio_session_coordinator.dart';

/// 16kHz Mono PCM WAV Voice Recorder Service (`SANAD_05 Section 1`).
/// Coordinates microphone focus strictly through `SanadAudioSessionCoordinator`.
class VoiceRecorderWaveformService {
  final AudioRecorder _recorder;
  final SanadAudioSessionCoordinator _audioCoordinator;
  String? _activeRecordingPath;

  VoiceRecorderWaveformService(this._recorder, this._audioCoordinator);

  Future<bool> start16kHzMonoRecording() async {
    final grantedFocus =
        await _audioCoordinator.acquireForVoiceAssistantRecording();
    if (!grantedFocus) return false;
    try {
      if (!await _recorder.hasPermission()) {
        await _audioCoordinator.releaseSession(
          expectedMode: SanadAudioMode.voiceAssistantRecording,
        );
        return false;
      }
      await _deletePreviousTempRecording();
      final tempDir = await getTemporaryDirectory();
      _activeRecordingPath =
          '${tempDir.path}/sanad_voice_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: _activeRecordingPath!,
      );
      return true;
    } catch (_) {
      await _audioCoordinator.releaseSession(
        expectedMode: SanadAudioMode.voiceAssistantRecording,
      );
      return false;
    }
  }

  Future<void> _deletePreviousTempRecording() async {
    final prev = _activeRecordingPath;
    _activeRecordingPath = null;
    if (prev == null || prev.isEmpty) return;
    try {
      final f = File(prev);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Future<void> deleteRecordingFile(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
      if (_activeRecordingPath == file.path) {
        _activeRecordingPath = null;
      }
    } catch (_) {}
  }

  Future<File?> stopAndExportWav() async {
    try {
      final path = await _recorder.stop();
      await _audioCoordinator.releaseSession(
        expectedMode: SanadAudioMode.voiceAssistantRecording,
      );
      final resolved = path ?? _activeRecordingPath;
      if (resolved == null) return null;
      final file = File(resolved);
      return await file.exists() ? file : null;
    } catch (_) {
      await _audioCoordinator.releaseSession(
        expectedMode: SanadAudioMode.voiceAssistantRecording,
      );
      return null;
    }
  }
}
