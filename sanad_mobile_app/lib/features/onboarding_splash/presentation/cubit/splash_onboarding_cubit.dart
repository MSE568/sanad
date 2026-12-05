import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SplashOnboardingState extends Equatable {
  final int currentStep; // 0: Splash, 1: Step1, 2: Step2, 3: Step3
  final bool onboardingCompleted;
  final bool isAuthenticated;

  const SplashOnboardingState({
    this.currentStep = 0,
    this.onboardingCompleted = false,
    this.isAuthenticated = false,
  });

  SplashOnboardingState copyWith({
    int? currentStep,
    bool? onboardingCompleted,
    bool? isAuthenticated,
  }) {
    return SplashOnboardingState(
      currentStep: currentStep ?? this.currentStep,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    );
  }

  @override
  List<Object?> get props => [currentStep, onboardingCompleted, isAuthenticated];
}

/// [Bloc 03] SplashOnboardingCubit — Controls Screens 24 -> 23 -> 22 -> 21 with persistent completion flag.
class SplashOnboardingCubit extends Cubit<SplashOnboardingState> {
  static const String _seenKey = 'sanad_onboarding_completed_v25';
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  SplashOnboardingCubit() : super(const SplashOnboardingState());

  Future<bool> loadOnboardingSeenStatus() async {
    try {
      final raw = await _storage.read(key: _seenKey);
      final seen = raw == 'true';
      if (seen != state.onboardingCompleted) {
        emit(state.copyWith(onboardingCompleted: seen));
      }
      return seen;
    } catch (_) {
      return state.onboardingCompleted;
    }
  }

  void setStep(int step) => emit(state.copyWith(currentStep: step));

  void setAuthenticated(bool authenticated) =>
      emit(state.copyWith(isAuthenticated: authenticated));

  Future<void> completeOnboarding() async {
    emit(state.copyWith(onboardingCompleted: true, currentStep: 3));
    try {
      await _storage.write(key: _seenKey, value: 'true');
    } catch (_) {}
  }
}
