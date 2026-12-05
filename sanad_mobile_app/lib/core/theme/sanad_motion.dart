import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../constants/app_colors.dart';
import 'accessibility_bloc/accessibility_cubit.dart';

/// Elderly-calibrated motion tokens & reusable accessible animation primitives
/// for all 45 SANAD screens. Keeps medical readings, labels & hit-targets static
/// while giving clear, gentle feedback on state changes and active alerts.
abstract final class SanadMotion {
  /// Quick tab crossfades and tactile control state feedback.
  static const Duration micro = Duration(milliseconds: 180);

  /// Status cards, daily habit toggles, and voice reply swaps.
  static const Duration stateChange = Duration(milliseconds: 240);

  /// Subtle one-shot card/section entrance after screen load.
  static const Duration entrance = Duration(milliseconds: 260);

  /// Directional navigation transition for pushed detail/form routes.
  static const Duration pagePush = Duration(milliseconds: 280);
  static const Duration pagePop = Duration(milliseconds: 240);

  /// Bottom navigation root tab crossfade duration.
  static const Duration tabSwitch = Duration(milliseconds: 180);

  /// Stagger interval between consecutive cards on initial screen appearance.
  static const Duration staggerStep = Duration(milliseconds: 55);

  /// Splash logo calm entrance & continuous sinusoidal loading pulse period.
  static const Duration splashLogoReveal = Duration(milliseconds: 520);
  static const Duration splashPulse = Duration(milliseconds: 1400);

  /// Active functional indicators only (listening mic, SOS beacon, BLE radar).
  static const Duration voiceListeningPulse = Duration(milliseconds: 1000);
  static const Duration emergencyBeaconPulse = Duration(milliseconds: 1200);
  static const Duration radarPulse = Duration(milliseconds: 1400);

  static const Curve standardCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;
  static const Curve pulseCurve = Curves.easeInOutSine;

  /// Returns true if OS-level "Remove/Disable animations" OR SANAD's in-app
  /// "تقليل الحركة" accessibility setting is enabled.
  static bool shouldReduceMotion(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return true;
    }
    try {
      return context.watch<AccessibilityCubit>().state.reduceMotionEnabled;
    } catch (_) {
      return false;
    }
  }

  /// Resolves a motion duration respecting the active reduce-motion preference.
  static Duration durationOf(BuildContext context, Duration normal) {
    return shouldReduceMotion(context) ? Duration.zero : normal;
  }
}

/// Calm one-shot entrance (`fade 0 -> 1` + tiny `8px` vertical rise) that leaves
/// layout bounds untouched and collapses immediately under reduce-motion mode.
class SanadCalmEntrance extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final Duration delay;
  final double slideOffsetY;

  const SanadCalmEntrance({
    super.key,
    required this.child,
    this.duration = SanadMotion.entrance,
    this.delay = Duration.zero,
    this.slideOffsetY = 8.0,
  });

  @override
  State<SanadCalmEntrance> createState() => _SanadCalmEntranceState();
}

class _SanadCalmEntranceState extends State<SanadCalmEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: SanadMotion.standardCurve,
    );

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted && !_controller.isCompleted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SanadMotion.shouldReduceMotion(context)) {
      _delayTimer?.cancel();
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (SanadMotion.shouldReduceMotion(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: AnimatedBuilder(
        animation: _curved,
        child: widget.child,
        builder: (context, child) {
          final t = _curved.value.clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(0, widget.slideOffsetY * (1.0 - t)),
            child: child,
          );
        },
      ),
    );
  }
}

/// Decorative concentric outer pulse ring rendered strictly BEHIND [child],
/// ensuring foreground action buttons & medical labels stay 100% stationary.
class SanadPulseRing extends StatefulWidget {
  final bool active;
  final Color color;
  final double size;
  final double maxScale;
  final Duration duration;
  final Widget child;

  const SanadPulseRing({
    super.key,
    required this.active,
    required this.color,
    required this.size,
    required this.child,
    this.maxScale = 1.24,
    this.duration = SanadMotion.emergencyBeaconPulse,
  });

  @override
  State<SanadPulseRing> createState() => _SanadPulseRingState();
}

class _SanadPulseRingState extends State<SanadPulseRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
  }

  void _syncAnimationState() {
    if (widget.active && !_reduceMotion) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = SanadMotion.shouldReduceMotion(context);
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant SanadPulseRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    _syncAnimationState();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (widget.active && !reduce)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = SanadMotion.pulseCurve.transform(_controller.value);
                final scale = 1.0 + (widget.maxScale - 1.0) * t;
                final alpha = (1.0 - t) * 0.34;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: alpha),
                    ),
                  ),
                );
              },
            ),
          ),
        widget.child,
      ],
    );
  }
}

/// Shared animated pill indicator across the 3 Onboarding screens.
class SanadOnboardingDots extends StatelessWidget {
  final int activeIndex;
  final int count;
  final Color activeColor;

  const SanadOnboardingDots({
    super.key,
    required this.activeIndex,
    this.count = 3,
    this.activeColor = AppColors.goldBorderMuted,
  });

  @override
  Widget build(BuildContext context) {
    final dur = SanadMotion.durationOf(context, SanadMotion.stateChange);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final isActive = i == activeIndex;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: AnimatedContainer(
            duration: dur,
            curve: SanadMotion.standardCurve,
            width: isActive ? 30 : 10,
            height: 10,
            decoration: BoxDecoration(
              color: isActive ? activeColor : const Color(0xFFE0E3E5),
              borderRadius: BorderRadius.circular(9999),
            ),
          ),
        );
      }),
    );
  }
}

/// Smooth elderly-calibrated progress bar for adherence & stock gauges.
class SanadAnimatedProgressBar extends StatelessWidget {
  final double value;
  final Color trackColor;
  final Color fillColor;
  final double height;
  final BorderRadiusGeometry borderRadius;

  const SanadAnimatedProgressBar({
    super.key,
    required this.value,
    required this.trackColor,
    required this.fillColor,
    this.height = 10,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final dur = SanadMotion.durationOf(context, SanadMotion.stateChange);
    return ClipRRect(
      borderRadius: borderRadius,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: dur,
        curve: SanadMotion.standardCurve,
        builder: (context, animatedValue, _) {
          return LinearProgressIndicator(
            value: animatedValue,
            minHeight: height,
            backgroundColor: trackColor,
            valueColor: AlwaysStoppedAnimation<Color>(fillColor),
          );
        },
      ),
    );
  }
}

/// Calm accordion / drawer reveal without layout snap under normal motion,
/// collapsing instantaneously under reduce-motion accessibility mode.
class SanadAnimatedExpandable extends StatefulWidget {
  final bool expanded;
  final Widget child;

  const SanadAnimatedExpandable({
    super.key,
    required this.expanded,
    required this.child,
  });

  @override
  State<SanadAnimatedExpandable> createState() =>
      _SanadAnimatedExpandableState();
}

class _SanadAnimatedExpandableState extends State<SanadAnimatedExpandable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  bool _reduceMotion = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SanadMotion.stateChange,
      reverseDuration: SanadMotion.stateChange,
      value: widget.expanded ? 1.0 : 0.0,
    )..addStatusListener((status) {
        if (mounted && !_syncing && status == AnimationStatus.dismissed) {
          setState(() {});
        }
      });
    _curved = CurvedAnimation(
      parent: _controller,
      curve: SanadMotion.standardCurve,
      reverseCurve: SanadMotion.exitCurve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = SanadMotion.shouldReduceMotion(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SanadAnimatedExpandable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded != widget.expanded) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    _syncing = true;
    try {
      final target = widget.expanded ? 1.0 : 0.0;
      if (_reduceMotion) {
        _controller.stop();
        _controller.duration = Duration.zero;
        _controller.reverseDuration = Duration.zero;
        _controller.value = target;
        return;
      }
      _controller.duration = SanadMotion.stateChange;
      _controller.reverseDuration = SanadMotion.stateChange;
      if (widget.expanded) {
        if (_controller.value != 1.0) _controller.forward();
      } else {
        if (_controller.value != 0.0) _controller.reverse();
      }
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = SanadMotion.shouldReduceMotion(context);
    if (reduce) {
      return widget.expanded ? widget.child : const SizedBox.shrink();
    }
    if (!widget.expanded && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    return ClipRect(
      child: SizeTransition(
        sizeFactor: _curved,
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: _curved,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Fallback ThemeData transition builder matching SANAD's 4.5% RTL slide+fade
/// for any `MaterialPageRoute` outside `GoRouter`, honoring Reduce Motion.
class SanadPageTransitionsBuilder extends PageTransitionsBuilder {
  const SanadPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (SanadMotion.shouldReduceMotion(context)) {
      return child;
    }
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final beginX = isRtl ? -0.045 : 0.045;
    final curved = CurvedAnimation(
      parent: animation,
      curve: SanadMotion.standardCurve,
      reverseCurve: SanadMotion.exitCurve,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(beginX, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Route transition builders for `GoRouter` (crossfade for root tabs,
/// RTL-aware calm slide+fade for stacked screens).
abstract final class SanadRouteTransitions {
  static CustomTransitionPage<void> tabFadePage({
    required BuildContext context,
    required LocalKey key,
    required Widget child,
  }) {
    final dur = SanadMotion.durationOf(context, SanadMotion.tabSwitch);
    return CustomTransitionPage<void>(
      key: key,
      child: child,
      transitionDuration: dur,
      reverseTransitionDuration: dur,
      transitionsBuilder: (ctx, animation, secondaryAnimation, pageChild) {
        if (dur == Duration.zero) return pageChild;
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: SanadMotion.standardCurve,
          ),
          child: pageChild,
        );
      },
    );
  }

  static CustomTransitionPage<void> slideFadePage({
    required BuildContext context,
    required LocalKey key,
    required Widget child,
  }) {
    final fwd = SanadMotion.durationOf(context, SanadMotion.pagePush);
    final rev = SanadMotion.durationOf(context, SanadMotion.pagePop);
    return CustomTransitionPage<void>(
      key: key,
      child: child,
      transitionDuration: fwd,
      reverseTransitionDuration: rev,
      transitionsBuilder: (ctx, animation, secondaryAnimation, pageChild) {
        if (fwd == Duration.zero) return pageChild;
        final isRtl = Directionality.of(ctx) == TextDirection.rtl;
        final beginX = isRtl ? -0.045 : 0.045;
        final curved = CurvedAnimation(
          parent: animation,
          curve: SanadMotion.standardCurve,
          reverseCurve: SanadMotion.exitCurve,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(beginX, 0),
              end: Offset.zero,
            ).animate(curved),
            child: pageChild,
          ),
        );
      },
    );
  }
}
