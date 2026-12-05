import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../cubit/splash_onboarding_cubit.dart';

/// Screen 21 (Figma Node `2001:1860` — `onborading 3`):
/// Onboarding Step 3 of 3 (`أمانك يهمنا`).
class OnboardingStep3Screen extends StatelessWidget {
  final VoidCallback onGetStarted;

  const OnboardingStep3Screen({
    super.key,
    required this.onGetStarted,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardSurfaceWhite,
      body: SafeArea(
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
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top Bar: Right protection pill, Left step counter (الخطوة ٣ من ٣)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.softBlueContainer
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SvgPicture.asset(
                                      'assets/illustrations/m1/s21_onb3_imgVariant9_af75c.svg',
                                      width: 14,
                                      height: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'حماية ورعاية مستمرة',
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.labelBadgeSm
                                            .copyWith(
                                          fontSize: 13.8,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              AppColors.interactiveMedicalBlue,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'الخطوة ٣ من ٣',
                              style: AppTypography.bodyDefaultMd.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textBodySecondary,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Hero Illustration Container with Soft Ambient Elevation
                      SanadCalmEntrance(
                        slideOffsetY: 10.0,
                        child: Container(
                          width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppColors.surfaceContainerLow,
                              AppColors.cardSurfaceWhite,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0D000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const _Onboarding3ShieldIllustration(),
                            Positioned(
                              bottom: 0,
                              left: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurfaceWhite
                                      .withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x14000000),
                                      blurRadius: 4,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SvgPicture.asset(
                                      'assets/illustrations/m1/s21_onb3_imgVariant12_d4013.svg',
                                      width: 16,
                                      height: 20,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'استجابة فورية',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        fontSize: 11.4,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBrandNavy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ),

                      const SizedBox(height: 16),

                      // Content Section + 2 Safety Touchpoint Cards
                      SanadCalmEntrance(
                        delay: SanadMotion.staggerStep,
                        slideOffsetY: 10.0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                          Text(
                            'أمانك يهمنا',
                            textAlign: TextAlign.center,
                            style: AppTypography.headlineScreenLg.copyWith(
                              fontSize: 28,
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'اطلب المساعدة وقت الحاجة، وسند يساعدك على التواصل مع أسرتك بسرعة وبكل طمأنينة.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodyDefaultMd.copyWith(
                              fontSize: 16.8,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textBodySecondary,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _SafetyTouchpointTile(
                                  title: 'تنبيه فوري',
                                  subtitle: 'إشعار الأبناء بلمسة',
                                  svgPath:
                                      'assets/illustrations/m1/s21_onb3_imgVariant11_d6e1f.svg',
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _SafetyTouchpointTile(
                                  title: 'موقعك آمن',
                                  subtitle: 'مشاركة دقيقة ومحمية',
                                  svgPath:
                                      'assets/illustrations/m1/s21_onb3_imgVariant10_2a4fc.svg',
                                ),
                              ),
                            ],
                          ),
                        ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Stepper Dots + Primary Bottom CTA with Right Gold Highlight Edge
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SanadOnboardingDots(
                            activeIndex: 2,
                            activeColor: AppColors.sanadWarmGold,
                          ),
                          const SizedBox(height: 18),
                          Material(
                            color: AppColors.primaryBrandNavy,
                            borderRadius: BorderRadius.circular(16),
                            clipBehavior: Clip.antiAlias,
                            elevation: 3,
                            child: InkWell(
                              onTap: () {
                                try {
                                  context
                                      .read<SplashOnboardingCubit>()
                                      .completeOnboarding();
                                } catch (_) {}
                                onGetStarted();
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: double.infinity,
                                  minHeight: 58,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Warm Golden visual highlight right edge (8px)
                                    Positioned(
                                      top: 0,
                                      bottom: 0,
                                      right: 0,
                                      child: Container(
                                        width: 8,
                                        color: AppColors.sanadWarmGold,
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'ابدأ الآن',
                                              style: AppTypography
                                                  .bodyEmphasizedLg
                                                  .copyWith(
                                                fontSize: 17.7,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: Colors.white
                                                  .withValues(alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Center(
                                              child: SvgPicture.asset(
                                                'assets/illustrations/m1/s21_onb3_imgVariant13_484a9.svg',
                                                width: 24,
                                                height: 28,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
    );
  }
}

class _SafetyTouchpointTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String svgPath;

  const _SafetyTouchpointTile({
    required this.title,
    required this.subtitle,
    required this.svgPath,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.cardSurfaceWhite,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset(
                svgPath,
                width: 20,
                height: 22,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelBadgeSm.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBrandNavy,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.captionNavXs.copyWith(
                    fontSize: 11.2,
                    color: AppColors.textBodySecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Exact 21-layer vector composition of Figma Component2 (`nodeId: 2001:831`, 280x260).
class _Onboarding3ShieldIllustration extends StatelessWidget {
  const _Onboarding3ShieldIllustration();

  static const double _w = 280;
  static const double _h = 260;

  Widget _layer(
    String file,
    double topPct,
    double rightPct,
    double bottomPct,
    double leftPct,
  ) {
    return Positioned(
      top: _h * topPct / 100.0,
      right: _w * rightPct / 100.0,
      bottom: _h * bottomPct / 100.0,
      left: _w * leftPct / 100.0,
      child: SvgPicture.asset(
        'assets/illustrations/m1/$file',
        fit: BoxFit.fill,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: _w,
        height: _h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _layer('s21_onb3_imgVector_de7c2.svg', 9.62, 12.5, 9.62, 12.5),
            _layer('s21_onb3_imgVector1_bb4b3.svg', 18.03, 20.31, 18.03, 20.31),
            _layer('s21_onb3_imgVector2_cb221.svg', 15.67, 25.63, 17.02, 25.62),
            _layer('s21_onb3_imgVector3_70874.svg', 19.04, 30.63, 21.73, 30.63),
            _layer('s21_onb3_imgVector4_9ab12.svg', 28.13, 38.13, 27.45, 38.13),
            _layer('s21_onb3_imgVector5_96398.svg', 30.48, 39.38, 29.81, 39.38),
            _layer('s21_onb3_imgVector6_e03b1.svg', 29.13, 46.25, 69.86, 46.25),
            _layer('s21_onb3_imgVector7_ebcf7.svg', 33.85, 41.25, 53.37, 41.25),
            _layer('s21_onb3_imgVector8_a9ca3.svg', 34.86, 46.56, 57.74, 46.56),
            _layer('s21_onb3_imgVector9_9a227.svg', 35.87, 48.75, 59.42, 48.75),
            _layer('s21_onb3_imgVector10_992d7.svg', 48.65, 43.13, 45.96, 43.13),
            _layer('s21_onb3_imgVector11_93db4.svg', 58.08, 46.25, 33.85, 46.25),
            _layer('s21_onb3_imgVector12_9c9d1.svg', 60.10, 48.12, 35.19, 48.13),
            _layer('s21_onb3_imgVector13_ba6af.svg', 54.04, 53.13, 31.15, 23.13),
            _layer('s21_onb3_imgVector14_5b267.svg', 43.27, 65.00, 45.96, 25.00),
            _layer('s21_onb3_imgVector15_a0fe8.svg', 54.04, 23.13, 31.15, 53.13),
            _layer('s21_onb3_imgVector16_aa775.svg', 43.27, 25.00, 45.96, 65.00),
            _layer('s21_onb3_imgVector17_8b8de.svg', 29.81, 71.88, 66.15, 24.38),
            _layer('s21_onb3_imgVector18_e09ea.svg', 28.13, 24.69, 68.51, 72.19),
            _layer('s21_onb3_imgVector19_208b3.svg', 27.12, 71.88, 68.85, 24.38),
            _layer('s21_onb3_imgVector20_0c311.svg', 59.42, 25.00, 36.54, 71.25),
          ],
        ),
      ),
    );
  }
}
