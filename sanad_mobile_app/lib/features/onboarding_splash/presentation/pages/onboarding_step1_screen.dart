import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';

/// Screen 23 (Figma Node `2001:1746` — `onborading 1`):
/// Onboarding Step 1 of 3 (`أدويتك في مواعيدها`).
class OnboardingStep1Screen extends StatelessWidget {
  final VoidCallback onNext;
  final VoidCallback onSkip;

  const OnboardingStep1Screen({
    super.key,
    required this.onNext,
    required this.onSkip,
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
                      // Header - Top Bar with Brand Badge (Right in RTL) & Dignified Skip Action (Left in RTL)
                      SizedBox(
                        height: 56,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SvgPicture.asset(
                                    'assets/illustrations/m1/s23_onb1_imgVariant4_fbacd.svg',
                                    width: 18,
                                    height: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'تطبيق سَنَد',
                                    style: AppTypography.labelBadgeSm.copyWith(
                                      fontSize: 13.9,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryBrandNavy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: onSkip,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 56,
                                  minHeight: 56,
                                ),
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Text(
                                      'تخطي',
                                      style:
                                          AppTypography.bodyEmphasizedLg.copyWith(
                                        fontSize: 16.7,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.interactiveMedicalBlue,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Central Visual Section + Empathy Messaging
                      SanadCalmEntrance(
                        slideOffsetY: 10.0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                          Container(
                            width: 270,
                            height: 270,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurfaceWhite,
                              borderRadius: BorderRadius.circular(32),
                              border: Border.all(
                                color: AppColors.borderOutline
                                    .withValues(alpha: 0.35),
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x1F123B6D),
                                  blurRadius: 28,
                                  offset: Offset(0, 12),
                                ),
                              ],
                            ),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(24),
                                    child: SvgPicture.asset(
                                      'assets/illustrations/m1/s23_onb1_imgComponent2_6ee7d.svg',
                                      width: 248,
                                      height: 248,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 10,
                                  right: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardSurfaceWhite
                                          .withValues(alpha: 0.96),
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x1A000000),
                                          blurRadius: 8,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: const BoxDecoration(
                                            color: AppColors.softAmberBadge,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Center(
                                            child: SvgPicture.asset(
                                              'assets/illustrations/m1/s23_onb1_imgVariant5_fd3ab.svg',
                                              width: 16,
                                              height: 20,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'جرعة الصباح',
                                              style: AppTypography.labelBadgeSm
                                                  .copyWith(
                                                fontSize: 12.3,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textPrimaryInk,
                                              ),
                                            ),
                                            Text(
                                              '٠٨:٠٠ ص',
                                              style: AppTypography.captionNavXs
                                                  .copyWith(
                                                fontSize: 11.8,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors
                                                    .interactiveMedicalBlue,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 26),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 330),
                            child: Column(
                              children: [
                                Text(
                                  'أدويتك في مواعيدها',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.headlineScreenLg.copyWith(
                                    fontSize: 27,
                                    color: AppColors.primaryBrandNavy,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'سَنَد',
                                        style: AppTypography.bodyDefaultMd
                                            .copyWith(
                                          fontSize: 17.2,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryBrandNavy,
                                          height: 1.65,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            ' يفكّرك بمواعيد أدويتك ويساعدك على الالتزام بجرعاتك اليومية بكل راحة وطمأنينة.',
                                        style: AppTypography.bodyDefaultMd
                                            .copyWith(
                                          fontSize: 17.2,
                                          fontWeight: FontWeight.w400,
                                          color: AppColors.textBodySecondary,
                                          height: 1.65,
                                        ),
                                      ),
                                    ],
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Footer: Stepper Dots + Ergonomic 58px Primary CTA
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SanadOnboardingDots(activeIndex: 0),
                          const SizedBox(height: 20),
                          Material(
                            color: AppColors.secondaryDeepNavy,
                            borderRadius: BorderRadius.circular(16),
                            elevation: 4,
                            shadowColor: const Color(0x38123B6D),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: onNext,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: double.infinity,
                                  minHeight: 58,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'التالي',
                                        style: AppTypography.bodyEmphasizedLg
                                            .copyWith(
                                          fontSize: 16,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      SvgPicture.asset(
                                        'assets/illustrations/m1/s23_onb1_imgVariant6_eb491.svg',
                                        width: 24,
                                        height: 28,
                                      ),
                                    ],
                                  ),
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
