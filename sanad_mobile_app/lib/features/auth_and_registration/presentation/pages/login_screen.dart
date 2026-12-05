import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../bloc/auth_session_bloc.dart';
import '../bloc/otp_and_recovery_bloc.dart';

/// Screen 20 (Figma Node `2001:2531` — `أهلاً بعودتك / تسجيل الدخول`):
/// Unified Login Screen supporting Email, Phone (+20), and Hardware Biometrics.
class LoginScreen extends StatefulWidget {
  final VoidCallback onForgotPassword;
  final VoidCallback onCreateAccount;
  final VoidCallback onAuthenticatedPatient;
  final VoidCallback onAuthenticatedCaregiver;
  final VoidCallback onAuthenticatedDoctor;

  const LoginScreen({
    super.key,
    required this.onForgotPassword,
    required this.onCreateAccount,
    required this.onAuthenticatedPatient,
    required this.onAuthenticatedCaregiver,
    required this.onAuthenticatedDoctor,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _useEmail = true;
  bool _obscurePassword = true;
  bool _rememberMe = true;
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleAuthSuccess(SanadUserRole role) {
    switch (role) {
      case SanadUserRole.doctor:
        widget.onAuthenticatedDoctor();
      case SanadUserRole.caregiver:
        widget.onAuthenticatedCaregiver();
      case SanadUserRole.patient:
        widget.onAuthenticatedPatient();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthSessionBloc, AuthSessionState>(
      listener: (context, state) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (state.status == AuthStatus.authenticated) {
          _handleAuthSuccess(state.selectedRole);
        } else if (state.status == AuthStatus.doctorPendingAudit) {
          context.go(RouteNames.doctorPendingAudit);
        } else if (state.status == AuthStatus.otpVerificationPending) {
          try {
            if (state.userPhoneE164 != null &&
                state.userPhoneE164!.isNotEmpty) {
              context.read<OtpAndRecoveryBloc>().add(
                    OtpSessionConfigured(
                      userId: state.pendingOtpUserId ?? state.userId,
                      phoneE164: state.userPhoneE164!,
                      usesFirebaseOtp: state.usesFirebasePhoneOtp,
                    ),
                  );
            }
          } catch (_) {}
          context.push(
            '${RouteNames.otpVerify}?flow=reg&role=${state.selectedRole.name}',
          );
        } else if (state.status == AuthStatus.failure &&
            state.errorMessageAr != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.errorMessageAr!)),
          );
        }
      },
      builder: (context, authState) {
        final isSubmitting = authState.status == AuthStatus.submitting;
        return Scaffold(
        backgroundColor: AppColors.cardSurfaceWhite,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Logo Card
                Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1400254E),
                          blurRadius: 18,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/illustrations/m2/s20_login_img_6d265.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Heading & Subtitle
                Text(
                  'أهلاً بعودتك',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineScreenLg.copyWith(
                    fontSize: 28,
                    color: AppColors.primaryBrandNavy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'سجّل دخولك لمتابعة صحتك والتواصل مع عائلتك بكل طمأنينة.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyDefaultMd.copyWith(
                    fontSize: 15,
                    color: AppColors.textBodySecondary,
                  ),
                ),
                const SizedBox(height: 22),

                // Segmented Method Switcher (رقم الهاتف | البريد الإلكتروني)
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MethodTabButton(
                          label: 'رقم الهاتف',
                          svgAsset:
                              'assets/illustrations/m2/s20_login_imgVariant82_f7b03.svg',
                          selected: !_useEmail,
                          onTap: () => setState(() => _useEmail = false),
                        ),
                      ),
                      Expanded(
                        child: _MethodTabButton(
                          label: 'البريد الإلكتروني',
                          svgAsset:
                              'assets/illustrations/m2/s20_login_imgVariant80_eae84.svg',
                          selected: _useEmail,
                          onTap: () => setState(() => _useEmail = true),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Email / Phone Input Label Row
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s20_login_imgVariant83_1cb20.svg',
                          width: 18,
                          height: 20,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _useEmail ? 'البريد الإلكتروني' : 'رقم الهاتف المصري',
                            style: AppTypography.bodyDefaultMd.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryNavyDeepest,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'مطلوب',
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.textPlaceholder,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _identifierController,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  keyboardType: _useEmail
                      ? TextInputType.emailAddress
                      : TextInputType.phone,
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText:
                        _useEmail ? 'example@domain.com' : '+20 10 1234 5678',
                    hintTextDirection: TextDirection.ltr,
                    suffixIcon: Padding(
                      padding: const EdgeInsets.all(14),
                      child: SvgPicture.asset(
                        'assets/illustrations/m2/s20_login_imgComponent1_01a79.svg',
                        width: 18,
                        height: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Password Label + Forgot Password Link
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s20_login_imgVariant84_2c4ab.svg',
                          width: 18,
                          height: 20,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'كلمة المرور',
                            style: AppTypography.bodyDefaultMd.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryNavyDeepest,
                            ),
                          ),
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: widget.onForgotPassword,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'نسيت كلمة المرور؟',
                          style: AppTypography.labelBadgeSm.copyWith(
                            color: AppColors.interactiveMedicalBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'أدخل كلمة المرور',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: SvgPicture.asset(
                        'assets/illustrations/m2/s20_login_imgVariant86_18e65.svg',
                        width: 20,
                        height: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Remember Login Checkbox Row
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _rememberMe = !_rememberMe),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: _rememberMe
                                ? AppColors.secondaryDeepNavy
                                : AppColors.cardSurfaceWhite,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _rememberMe
                                  ? AppColors.secondaryDeepNavy
                                  : AppColors.borderOutline,
                              width: 1.5,
                            ),
                          ),
                          child: _rememberMe
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'تذكّر تسجيل الدخول على هذا الجهاز',
                            style: AppTypography.bodyDefaultMd.copyWith(
                              fontSize: 14,
                              color: AppColors.textBodySecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Primary Sign-In CTA
                Material(
                  color: AppColors.secondaryDeepNavy,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: isSubmitting
                        ? null
                        : () {
                            final identifier =
                                _identifierController.text.trim();
                            final password = _passwordController.text;
                            if (identifier.isEmpty || password.length < 6) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'يرجى إدخال البريد الإلكتروني أو رقم الهاتف المصري وكلمة مرور صحيحة.',
                                  ),
                                ),
                              );
                              return;
                            }
                            context.read<AuthSessionBloc>().add(
                                  AuthLoginSubmitted(
                                    identifier: identifier,
                                    password: password,
                                    rememberMe: _rememberMe,
                                  ),
                                );
                          },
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
                            if (isSubmitting) ...[
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: Text(
                                isSubmitting
                                    ? 'جارٍ التحقق...'
                                    : 'تسجيل الدخول',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (!isSubmitting) ...[
                              const SizedBox(width: 10),
                              SvgPicture.asset(
                                'assets/illustrations/m2/s20_login_imgVariant32_677e4.svg',
                                width: 20,
                                height: 20,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Biometric Sign-In Button (ECDSA P-256 Hardware Keystore)
                Material(
                  color: AppColors.surfaceContainerLow.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: isSubmitting
                        ? null
                        : () {
                            context
                                .read<AuthSessionBloc>()
                                .add(const AuthBiometricLoginRequested());
                          },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.dividerHairline),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SvgPicture.asset(
                            'assets/illustrations/m2/s20_login_imgVariant87_e4cdf.svg',
                            width: 22,
                            height: 26,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'الدخول ببصمة الإصبع أو الوجه',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyDefaultMd.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBrandNavy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Create New Account Link
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      'ليس لديك حساب؟',
                      style: AppTypography.bodyDefaultMd,
                    ),
                    InkWell(
                      onTap: widget.onCreateAccount,
                      child: Text(
                        'إنشاء حساب جديد',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.secondaryDeepNavy,
                          decoration: TextDecoration.underline,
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

class _MethodTabButton extends StatelessWidget {
  final String label;
  final String svgAsset;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTabButton({
    required this.label,
    required this.svgAsset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: AnimatedContainer(
          duration: dur,
          curve: SanadMotion.standardCurve,
          decoration: BoxDecoration(
            color: selected ? AppColors.secondaryDeepNavy : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SvgPicture.asset(
                svgAsset,
                width: 17,
                height: 19,
                colorFilter: ColorFilter.mode(
                  selected ? Colors.white : AppColors.textBodySecondary,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: dur,
                  curve: SanadMotion.standardCurve,
                  style: AppTypography.labelBadgeSm.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textBodySecondary,
                  ),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
