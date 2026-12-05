import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';

/// Screen 22 (Figma Node `2001:2287` — `onborading 2`):
/// Onboarding Step 2 of 3 (`أهلك دايمًا معاك`).
class OnboardingStep2Screen extends StatelessWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  const OnboardingStep2Screen({
    super.key,
    required this.onNext,
    required this.onBack,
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
                      // Top Navigation Bar: Back circle on Right (RTL), Skip on Left (RTL)
                      SizedBox(
                        height: 56,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(9999),
                              onTap: onBack,
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: const BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: SvgPicture.asset(
                                    'assets/illustrations/m1/s22_onb2_imgVariant58_80784.svg',
                                    width: 26,
                                    height: 32,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: onSkip,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 56,
                                  minHeight: 48,
                                ),
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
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

                      const SizedBox(height: 12),

                      // Illustration & Message Section
                      SanadCalmEntrance(
                        slideOffsetY: 10.0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              ImageFiltered(
                                imageFilter:
                                    ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                                child: Container(
                                  width: 256,
                                  height: 256,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.softAmberBadge
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                              Container(
                                width: 296,
                                height: 296,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurfaceWhite,
                                  borderRadius: BorderRadius.circular(32),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x1A123B6D),
                                      blurRadius: 25,
                                      offset: Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(20),
                                        child: SvgPicture.asset(
                                          'assets/illustrations/m1/s22_onb2_imgComponent2_ca734.svg',
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 8,
                                      right: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.cardSurfaceWhite
                                              .withValues(alpha: 0.96),
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x1A000000),
                                              blurRadius: 6,
                                              offset: Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              decoration: const BoxDecoration(
                                                color:
                                                    AppColors.clinicalStableGreen,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'مترابطون الآن',
                                              style: AppTypography.captionNavXs
                                                  .copyWith(
                                                fontSize: 11.2,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textPrimaryInk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 26),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Column(
                              children: [
                                Text(
                                  'أهلك دايمًا معاك',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.headlineScreenLg.copyWith(
                                    fontSize: 28,
                                    color: AppColors.primaryBrandNavy,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'خلي أسرتك على اطلاع بمواعيد أدويتك واحتياجاتك الصحية المهمة.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    fontSize: 17.2,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.textBodySecondary,
                                    height: 1.65,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Footer: Stepper Dots + Tactile CTA
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SanadOnboardingDots(activeIndex: 1),
                          const SizedBox(height: 22),
                          Material(
                            color: AppColors.secondaryDeepNavy,
                            borderRadius: BorderRadius.circular(16),
                            elevation: 4,
                            shadowColor: const Color(0x40123B6D),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: onNext,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: double.infinity,
                                  minHeight: 56,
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
                                          fontSize: 15.5,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      SvgPicture.asset(
                                        'assets/illustrations/m1/s22_onb2_imgVariant60_7601b.svg',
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
