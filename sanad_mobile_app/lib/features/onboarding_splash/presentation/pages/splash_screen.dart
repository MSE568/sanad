import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../cubit/splash_onboarding_cubit.dart';

/// Screen 24 (Figma Node `2001:1804` — `spalsh view 0`):
/// Launch Splash Screen (`سَنَد — مَعَك في كل خطوة`).
class SplashScreen extends StatefulWidget {
  final VoidCallback onSplashComplete;
  final VoidCallback? onOnboardingAlreadySeen;
  final Duration autoRedirectDelay;

  const SplashScreen({
    super.key,
    required this.onSplashComplete,
    this.onOnboardingAlreadySeen,
    this.autoRedirectDelay = const Duration(milliseconds: 2400),
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  Timer? _redirectTimer;

  Future<void> _navigateNext() async {
    _redirectTimer?.cancel();
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    bool seen = false;
    try {
      seen = await context
          .read<SplashOnboardingCubit>()
          .loadOnboardingSeenStatus();
    } catch (_) {}
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    try {
      final authState = context.read<AuthSessionBloc>().state;
      if (authState.status == AuthStatus.authenticated ||
          authState.status == AuthStatus.doctorPendingAudit) {
        if (widget.onOnboardingAlreadySeen != null) {
          widget.onOnboardingAlreadySeen!();
          return;
        }
      }
    } catch (_) {}
    if (seen && widget.onOnboardingAlreadySeen != null) {
      widget.onOnboardingAlreadySeen!();
    } else {
      widget.onSplashComplete();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = SanadMotion.shouldReduceMotion(context);
    if (reduceMotion) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.value = 0.0;
      }
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat();
    }
  }

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: SanadMotion.splashPulse,
    );

    if (widget.autoRedirectDelay > Duration.zero) {
      _redirectTimer = Timer(widget.autoRedirectDelay, () {
        if (mounted) _navigateNext();
      });
    }
  }

  @override
  void dispose() {
    _redirectTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardSurfaceWhite,
      body: Stack(
        children: [
          // Top Subtle Ambient Radiant Blue Glow (#D4E3FF 30%)
          Positioned(
            top: -96,
            left: 0,
            right: 0,
            child: Center(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.softBlueContainer.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
          // Bottom Subtle Ambient Warm Gold Glow (#FFDEA1 35%)
          Positioned(
            bottom: -112,
            left: 0,
            right: 0,
            child: Center(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(
                  width: 320,
                  height: 320,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.softAmberBadge.withValues(alpha: 0.38),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                      minWidth: constraints.maxWidth,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 28,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SizedBox(height: 8),

                          // Centered Brand Identity Block
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SanadCalmEntrance(
                                duration: SanadMotion.splashLogoReveal,
                                slideOffsetY: 10.0,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (context, child) {
                                        final reduceMotion =
                                            SanadMotion.shouldReduceMotion(
                                          context,
                                        );
                                        final wave = reduceMotion
                                            ? 0.5
                                            : 0.5 +
                                                0.5 *
                                                    math.sin(
                                                      2 *
                                                          math.pi *
                                                          _pulseController.value,
                                                    );
                                        final scale = reduceMotion
                                            ? 1.0
                                            : 0.96 + 0.08 * wave;
                                        return Transform.scale(
                                          scale: scale,
                                          child: child,
                                        );
                                      },
                                      child: Container(
                                        width: 176,
                                        height: 176,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            begin: Alignment.bottomLeft,
                                            end: Alignment.topRight,
                                            colors: [
                                              AppColors.softBlueContainer
                                                  .withValues(alpha: 0.42),
                                              AppColors.softAmberBadge
                                                  .withValues(alpha: 0.30),
                                              AppColors.softAmberBadge
                                                  .withValues(alpha: 0.0),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: _navigateNext,
                                      child: Container(
                                        width: 160,
                                        height: 160,
                                        padding: const EdgeInsets.all(20),
                                        decoration: BoxDecoration(
                                          color: AppColors.cardSurfaceWhite,
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x1A000000),
                                              blurRadius: 25,
                                              offset: Offset(0, 14),
                                            ),
                                            BoxShadow(
                                              color: Color(0x0F000000),
                                              blurRadius: 10,
                                              offset: Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Image.asset(
                                          'assets/illustrations/m1/s24_splash_img_6d265.png',
                                          fit: BoxFit.contain,
                                          semanticLabel:
                                              'شعار سند للرعاية الصحية',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 26),
                              Text(
                                'سَنَد',
                                textAlign: TextAlign.center,
                                style: AppTypography.headlineScreenLg.copyWith(
                                  fontSize: 33.7,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBrandNavy,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'مَعَك في كل خطوة',
                                textAlign: TextAlign.center,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  fontSize: 16.7,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.interactiveMedicalBlue,
                                ),
                              ),
                              const SizedBox(height: 18),
                              // Architectural Blue & Gold Divider Motif
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: AppColors.secondaryDeepNavy
                                          .withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      color: AppColors.goldBorderMuted,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 32,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: AppColors.secondaryDeepNavy
                                          .withValues(alpha: 0.20),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'نظام المتابعة الطبية والتنبيه الذكي',
                                textAlign: TextAlign.center,
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  fontSize: 13.9,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textBodySecondary
                                      .withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 28),

                          // Bottom Pulse Indicator & Family Reassurance
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedBuilder(
                                animation: _pulseController,
                                builder: (context, _) {
                                  final reduceMotion =
                                      SanadMotion.shouldReduceMotion(context);
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: List.generate(3, (index) {
                                      final wave = reduceMotion
                                          ? 1.0
                                          : 0.5 +
                                              0.5 *
                                                  math.sin(
                                                    2 *
                                                        math.pi *
                                                        (_pulseController
                                                                .value -
                                                            index * 0.22),
                                                  );
                                      final opacity = reduceMotion
                                          ? 0.85
                                          : 0.40 + 0.60 * wave;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Opacity(
                                          opacity: opacity,
                                          child: Container(
                                            width: 12,
                                            height: 12,
                                            decoration: const BoxDecoration(
                                              color: AppColors.goldBorderMuted,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
