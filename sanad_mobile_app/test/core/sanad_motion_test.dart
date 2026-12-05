import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:sanad_healthcare/core/constants/app_colors.dart';
import 'package:sanad_healthcare/core/constants/app_dimensions.dart';
import 'package:sanad_healthcare/core/theme/accessibility_bloc/accessibility_cubit.dart';
import 'package:sanad_healthcare/core/theme/sanad_motion.dart';
import 'package:sanad_healthcare/core/widgets/sanad_widgets.dart';
import 'package:sanad_healthcare/features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/cubit/splash_onboarding_cubit.dart';
import 'package:sanad_healthcare/features/onboarding_splash/presentation/pages/splash_screen.dart';

class _MockAuthSessionBloc
    extends MockBloc<AuthSessionEvent, AuthSessionState>
    implements AuthSessionBloc {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final Map<String, String> memoryStorage = <String, String>{};

  setUp(() {
    memoryStorage.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
      final args = (call.arguments as Map?)?.cast<Object?, Object?>() ?? const {};
      final key = args['key']?.toString();
      switch (call.method) {
        case 'read':
          return key != null ? memoryStorage[key] : null;
        case 'write':
          if (key != null) {
            final value = args['value']?.toString();
            if (value == null) {
              memoryStorage.remove(key);
            } else {
              memoryStorage[key] = value;
            }
          }
          return null;
        case 'delete':
          if (key != null) memoryStorage.remove(key);
          return null;
        case 'deleteAll':
          memoryStorage.clear();
          return null;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  group('SanadMotion Elderly-Calibrated Animation Contracts', () {
    test('Motion tokens match calibrated elderly durations and curves', () {
      expect(SanadMotion.micro, const Duration(milliseconds: 180));
      expect(SanadMotion.stateChange, const Duration(milliseconds: 240));
      expect(SanadMotion.entrance, const Duration(milliseconds: 260));
      expect(SanadMotion.pagePush, const Duration(milliseconds: 280));
      expect(SanadMotion.pagePop, const Duration(milliseconds: 240));
      expect(SanadMotion.tabSwitch, const Duration(milliseconds: 180));
      expect(SanadMotion.staggerStep, const Duration(milliseconds: 55));
      expect(SanadMotion.splashLogoReveal, const Duration(milliseconds: 520));
      expect(SanadMotion.splashPulse, const Duration(milliseconds: 1400));
      expect(
        SanadMotion.voiceListeningPulse,
        const Duration(milliseconds: 1000),
      );
      expect(
        SanadMotion.emergencyBeaconPulse,
        const Duration(milliseconds: 1200),
      );
      expect(SanadMotion.radarPulse, const Duration(milliseconds: 1400));

      expect(SanadMotion.standardCurve, Curves.easeOutCubic);
      expect(SanadMotion.exitCurve, Curves.easeInCubic);
      expect(SanadMotion.pulseCurve, Curves.easeInOutSine);
    });

    testWidgets(
      'shouldReduceMotion & durationOf respect MediaQuery and AccessibilityCubit',
      (tester) async {
        final accCubit = AccessibilityCubit();
        addTearDown(accCubit.close);

        bool? reduceFlag;
        Duration? resolvedEntrance;

        await tester.pumpWidget(
          BlocProvider.value(
            value: accCubit,
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  reduceFlag = SanadMotion.shouldReduceMotion(context);
                  resolvedEntrance = SanadMotion.durationOf(
                    context,
                    SanadMotion.entrance,
                  );
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        expect(reduceFlag, isFalse);
        expect(resolvedEntrance, SanadMotion.entrance);

        // Toggle in-app reduceMotionEnabled
        await accCubit.toggleReduceMotion();
        await tester.pump();
        expect(accCubit.state.reduceMotionEnabled, isTrue);
        expect(reduceFlag, isTrue);
        expect(resolvedEntrance, Duration.zero);

        // Toggle back off, then test OS MediaQuery disableAnimations = true
        await accCubit.toggleReduceMotion();
        await tester.pump();
        expect(reduceFlag, isFalse);

        await tester.pumpWidget(
          BlocProvider.value(
            value: accCubit,
            child: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Builder(
                builder: (context) {
                  reduceFlag = SanadMotion.shouldReduceMotion(context);
                  resolvedEntrance = SanadMotion.durationOf(
                    context,
                    SanadMotion.entrance,
                  );
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        expect(reduceFlag, isTrue);
        expect(resolvedEntrance, Duration.zero);
      },
    );

    testWidgets(
      'SanadOnboardingDots, SanadCalmEntrance, SanadPulseRing, SanadStatusCard pump cleanly',
      (tester) async {
        final accCubit = AccessibilityCubit();
        addTearDown(accCubit.close);

        await tester.pumpWidget(
          BlocProvider.value(
            value: accCubit,
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Column(
                    children: [
                      SanadCalmEntrance(
                        child: SanadStatusCard(
                          rightAccentColor: AppColors.sanadWarmGold,
                          child: Text('بطاقة سَنَد'),
                        ),
                      ),
                      SanadPulseRing(
                        active: true,
                        color: AppColors.emergencyRedBright,
                        size: 52,
                        child: SizedBox(width: 52, height: 52),
                      ),
                      SanadOnboardingDots(activeIndex: 1),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // Pump several frames across entrance and pulse cycles
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 200));

        // Flip reduce-motion on mid-animation and pump again to verify clean ticker stop
        await accCubit.toggleReduceMotion();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('بطاقة سَنَد'), findsOneWidget);
        expect(find.byType(SanadOnboardingDots), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SplashScreen pumps continuous sinusoidal pulse and stops cleanly on Reduce Motion',
      (tester) async {
        final accCubit = AccessibilityCubit();
        final onboardingCubit = SplashOnboardingCubit();
        final authBloc = _MockAuthSessionBloc();
        when(() => authBloc.state).thenReturn(
          const AuthSessionState(status: AuthStatus.unauthenticated),
        );
        addTearDown(() async {
          await accCubit.close();
          await onboardingCubit.close();
          await authBloc.close();
        });

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: accCubit),
              BlocProvider.value(value: onboardingCubit),
              BlocProvider<AuthSessionBloc>.value(value: authBloc),
            ],
            child: ScreenUtilInit(
              designSize: const Size(
                AppDimensions.designWidth,
                AppDimensions.designHeight,
              ),
              builder: (_, __) => MaterialApp(
                home: SplashScreen(
                  autoRedirectDelay: Duration.zero,
                  onSplashComplete: () {},
                  onOnboardingAlreadySeen: () {},
                ),
              ),
            ),
          ),
        );

        // Pump across half and full sinusoidal cycles
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('سَنَد'), findsOneWidget);

        // Toggle reduce motion on and pump before widget disposal
        await accCubit.toggleReduceMotion();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SanadAnimatedProgressBar tweens smoothly and snaps under Reduce Motion',
      (tester) async {
        final accCubit = AccessibilityCubit();
        addTearDown(accCubit.close);
        double progress = 0.25;

        await tester.pumpWidget(
          BlocProvider.value(
            value: accCubit,
            child: StatefulBuilder(
              builder: (context, setState) {
                return MaterialApp(
                  home: Scaffold(
                    body: Column(
                      children: [
                        SanadAnimatedProgressBar(
                          value: progress,
                          trackColor: AppColors.surfaceContainerMid,
                          fillColor: AppColors.interactiveMedicalBlue,
                        ),
                        ElevatedButton(
                          onPressed: () => setState(() => progress = 0.75),
                          child: const Text('advance'),
                        ),
                        ElevatedButton(
                          onPressed: () => setState(() => progress = 0.90),
                          child: const Text('finish'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );

        var indicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indicator.value, closeTo(0.25, 0.001));

        await tester.tap(find.text('advance'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        indicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indicator.value, greaterThan(0.25));
        expect(indicator.value, lessThan(0.75));

        await tester.pumpAndSettle();
        indicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indicator.value, closeTo(0.75, 0.001));

        // Enable reduce motion -> immediate value update without tween lag
        await accCubit.toggleReduceMotion();
        await tester.pump();
        await tester.tap(find.text('finish'));
        await tester.pump();
        indicator = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(indicator.value, closeTo(0.90, 0.001));
      },
    );

    testWidgets(
      'SanadAnimatedExpandable & SanadPrimaryButton animate cleanly and respect Reduce Motion',
      (tester) async {
        final accCubit = AccessibilityCubit();
        addTearDown(accCubit.close);
        bool expanded = false;
        bool loading = false;

        await tester.pumpWidget(
          BlocProvider.value(
            value: accCubit,
            child: StatefulBuilder(
              builder: (context, setState) {
                return MaterialApp(
                  home: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Scaffold(
                      body: Column(
                        children: [
                          SanadAnimatedExpandable(
                            expanded: expanded,
                            child: const Text('إجابة السؤال الشائع'),
                          ),
                          SanadPrimaryButton(
                            label: 'حفظ التغييرات',
                            isLoading: loading,
                            onPressed: () => setState(() {
                              expanded = !expanded;
                              loading = !loading;
                            }),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              expanded = !expanded;
                              loading = !loading;
                            }),
                            child: const Text('toggle'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );

        expect(find.text('إجابة السؤال الشائع'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.tap(find.byType(SanadPrimaryButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('إجابة السؤال الشائع'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Collapse under reduce motion — instantaneous collapse & button restoration
        await accCubit.toggleReduceMotion();
        await tester.pump();
        await tester.tap(find.text('toggle'));
        await tester.pump();
        expect(find.text('إجابة السؤال الشائع'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('حفظ التغييرات'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
