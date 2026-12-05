import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../bloc/auth_session_bloc.dart';

/// Screen 19 (Figma Node `2001:2338` — `إنشاء حساب جديد / كيف ستستخدم تطبيق سَنَد؟`):
/// Role Selection Screen (Step 1 of 2: Patient, Caregiver, or Doctor).
class RoleSelectionScreen extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final ValueChanged<SanadUserRole> onContinueWithRole;

  const RoleSelectionScreen({
    super.key,
    required this.onBack,
    required this.onSignIn,
    required this.onContinueWithRole,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthSessionBloc, AuthSessionState>(
      builder: (context, state) {
        return Scaffold(
          backgroundColor: AppColors.cardSurfaceWhite,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Bar: Right back arrow, Center title, Left shield circle
                  Row(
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
                              'assets/illustrations/m2/s19_role_imgVariant58_80784.svg',
                              width: 24,
                              height: 28,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'إنشاء حساب جديد',
                          textAlign: TextAlign.center,
                          style: AppTypography.titlePageMd.copyWith(
                            color: AppColors.primaryBrandNavy,
                          ),
                        ),
                      ),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s19_role_imgVariant61_5e3b4.svg',
                            width: 18,
                            height: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Step 1 of 2 Progress Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'الخطوة ١ من ٢: اختر صفتك',
                          style: AppTypography.labelBadgeSm.copyWith(
                            fontSize: 13.8,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBrandNavy,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warmCreamSurface,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          '٥٠٪ مكتمل',
                          style: AppTypography.captionNavXs.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldBorderMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9999),
                            gradient: const LinearGradient(
                              colors: [
                                AppColors.secondaryDeepNavy,
                                AppColors.sanadWarmGold,
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Heading & Subtitle
                  Text(
                    'كيف ستستخدم تطبيق سَنَد؟',
                    style: AppTypography.headlineScreenLg.copyWith(
                      fontSize: 24,
                      color: AppColors.primaryBrandNavy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اختر صفتك لنخصص لك تجربة تناسب احتياجاتك الصحية والرعائية بكل سهولة وطمأنينة.',
                    style: AppTypography.bodyDefaultMd,
                  ),
                  const SizedBox(height: 18),

                  // 3 Role Cards
                  _RoleCard(
                    title: 'مريض أو كبير سن',
                    description:
                        'متابعة أدويتي اليومية، طلب مساعدة فورية بضغطة واحدة، والتواصل المباشر مع عائلتي.',
                    iconSvg:
                        'assets/illustrations/m2/s19_role_imgVariant63_8d06e.svg',
                    iconCircleBg: AppColors.softAmberBadge.withValues(alpha: 0.65),
                    selected: state.selectedRole == SanadUserRole.patient,
                    onTap: () => context
                        .read<AuthSessionBloc>()
                        .add(const AuthRoleSelected(SanadUserRole.patient)),
                  ),
                  const SizedBox(height: 14),
                  _RoleCard(
                    title: 'فرد من العائلة أو مرافق',
                    description:
                        'الاطمئنان اليومي على والديّ، استلام تنبيهات مواعيد الجرعات، وإدارة جداول الرعاية.',
                    iconSvg:
                        'assets/illustrations/m2/s19_role_imgVariant64_9d774.svg',
                    iconCircleBg: AppColors.softBlueContainer.withValues(alpha: 0.65),
                    selected: state.selectedRole == SanadUserRole.caregiver,
                    onTap: () => context
                        .read<AuthSessionBloc>()
                        .add(const AuthRoleSelected(SanadUserRole.caregiver)),
                  ),
                  const SizedBox(height: 14),
                  _RoleCard(
                    title: 'طبيب أو ممارس صحي',
                    description:
                        'متابعة المؤشرات الحيوية للمرضى، تحديث الخطط العلاجية بدقة، وتقديم التوصيات.',
                    iconSvg:
                        'assets/illustrations/m2/s19_role_imgVariant65_12a65.svg',
                    iconCircleBg: AppColors.softBlueContainer,
                    selected: state.selectedRole == SanadUserRole.doctor,
                    onTap: () => context
                        .read<AuthSessionBloc>()
                        .add(const AuthRoleSelected(SanadUserRole.doctor)),
                  ),
                  const SizedBox(height: 20),

                  // Primary Continue Button
                  Material(
                    color: AppColors.secondaryDeepNavy,
                    borderRadius: BorderRadius.circular(14),
                    elevation: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onContinueWithRole(state.selectedRole),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  'المتابعة لإكمال البيانات',
                                  style: AppTypography.bodyEmphasizedLg.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SvgPicture.asset(
                                'assets/illustrations/m2/s19_role_imgVariant67_3c8b9.svg',
                                width: 20,
                                height: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Login Link
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        'لديك حساب بالفعل؟',
                        style: AppTypography.bodyDefaultMd,
                      ),
                      InkWell(
                        onTap: onSignIn,
                        child: Text(
                          'تسجيل الدخول',
                          style: AppTypography.bodyDefaultMd.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.interactiveMedicalBlue,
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
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String description;
  final String iconSvg;
  final Color iconCircleBg;
  final bool selected;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.description,
    required this.iconSvg,
    required this.iconCircleBg,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: dur,
          curve: SanadMotion.standardCurve,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.cardSurfaceWhite
                : AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primaryBrandNavy : Colors.transparent,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: dur,
                  curve: SanadMotion.standardCurve,
                  width: selected ? 6 : 0,
                  color: AppColors.sanadWarmGold,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: iconCircleBg,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              iconSvg,
                              width: 28,
                              height: 28,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      style:
                                          AppTypography.titleSectionSm.copyWith(
                                        fontSize: 17.5,
                                        color: AppColors.primaryBrandNavy,
                                      ),
                                    ),
                                  ),
                                  AnimatedContainer(
                                    duration: dur,
                                    curve: SanadMotion.standardCurve,
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppColors.secondaryDeepNavy
                                          : AppColors.surfaceContainerHigh,
                                      shape: BoxShape.circle,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration: dur,
                                      switchInCurve: SanadMotion.standardCurve,
                                      switchOutCurve: SanadMotion.exitCurve,
                                      child: selected
                                          ? const Icon(
                                              Icons.check_rounded,
                                              key: ValueKey('role_checked'),
                                              size: 16,
                                              color: Colors.white,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                description,
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  fontSize: 14.2,
                                  height: 1.45,
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
