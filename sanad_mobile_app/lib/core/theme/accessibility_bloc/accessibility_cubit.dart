import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AccessibilityState extends Equatable {
  final String fontScalePreset; // NORMAL | LARGE | EXTRA_LARGE
  final String audioVolumeMode; // NORMAL | HIGH_AUTO_SPEAK
  final bool highContrastEnabled;
  final bool reduceMotionEnabled;

  const AccessibilityState({
    this.fontScalePreset = 'LARGE',
    this.audioVolumeMode = 'HIGH_AUTO_SPEAK',
    this.highContrastEnabled = false,
    this.reduceMotionEnabled = false,
  });

  AccessibilityState copyWith({
    String? fontScalePreset,
    String? audioVolumeMode,
    bool? highContrastEnabled,
    bool? reduceMotionEnabled,
  }) {
    return AccessibilityState(
      fontScalePreset: fontScalePreset ?? this.fontScalePreset,
      audioVolumeMode: audioVolumeMode ?? this.audioVolumeMode,
      highContrastEnabled: highContrastEnabled ?? this.highContrastEnabled,
      reduceMotionEnabled: reduceMotionEnabled ?? this.reduceMotionEnabled,
    );
  }

  @override
  List<Object?> get props => [
        fontScalePreset,
        audioVolumeMode,
        highContrastEnabled,
        reduceMotionEnabled,
      ];
}

/// [Bloc 01] AccessibilityCubit — Manages elderly font scaling, voice volume, high contrast & reduce motion with local persistence.
class AccessibilityCubit extends Cubit<AccessibilityState> {
  static const _fontKey = 'sanad_acc_font_preset';
  static const _audioKey = 'sanad_acc_audio_mode';
  static const _contrastKey = 'sanad_acc_high_contrast';
  static const _reduceMotionKey = 'sanad_acc_reduce_motion';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  AccessibilityCubit() : super(const AccessibilityState()) {
    _restorePreferences();
  }

  bool _hasUserMutation = false;

  Future<void> _restorePreferences() async {
    try {
      final font = await _storage.read(key: _fontKey);
      final audio = await _storage.read(key: _audioKey);
      final contrast = await _storage.read(key: _contrastKey);
      final reduceMotion = await _storage.read(key: _reduceMotionKey);
      if (isClosed || _hasUserMutation) return;
      emit(AccessibilityState(
        fontScalePreset: font ?? state.fontScalePreset,
        audioVolumeMode: audio ?? state.audioVolumeMode,
        highContrastEnabled: contrast == 'true',
        reduceMotionEnabled: reduceMotion == 'true',
      ));
    } catch (_) {}
  }

  Future<void> setFontScalePreset(String preset) async {
    _hasUserMutation = true;
    if (isClosed) return;
    emit(state.copyWith(fontScalePreset: preset));
    try {
      await _storage.write(key: _fontKey, value: preset);
    } catch (_) {}
  }

  Future<void> cycleFontScalePreset() async {
    final next = switch (state.fontScalePreset) {
      'NORMAL' => 'LARGE',
      'LARGE' => 'EXTRA_LARGE',
      _ => 'NORMAL',
    };
    await setFontScalePreset(next);
  }

  Future<void> setAudioVolumeMode(String mode) async {
    _hasUserMutation = true;
    if (isClosed) return;
    emit(state.copyWith(audioVolumeMode: mode));
    try {
      await _storage.write(key: _audioKey, value: mode);
    } catch (_) {}
  }

  Future<void> toggleHighContrast() async {
    _hasUserMutation = true;
    if (isClosed) return;
    final next = !state.highContrastEnabled;
    emit(state.copyWith(highContrastEnabled: next));
    try {
      await _storage.write(key: _contrastKey, value: next.toString());
    } catch (_) {}
  }

  Future<void> toggleReduceMotion() async {
    _hasUserMutation = true;
    if (isClosed) return;
    final next = !state.reduceMotionEnabled;
    emit(state.copyWith(reduceMotionEnabled: next));
    try {
      await _storage.write(key: _reduceMotionKey, value: next.toString());
    } catch (_) {}
  }
}
