import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../bloc/otp_and_recovery_bloc.dart';

/// Screen 13 (Figma Node `2001:4775` — `تغيير كلمة المرور - سند`):
/// Authenticated Change Password Screen from Settings Hub.
class ChangePasswordScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onForgotPassword;
  final VoidCallback onPasswordChanged;

  const ChangePasswordScreen({
    super.key,
    required this.onBack,
    required this.onForgotPassword,
    required this.onPasswordChanged,
  });

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;

  bool get _validLength {
    final pwd = _newCtrl.text;
    final hasLetter = RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(pwd);
    final hasDigit = RegExp(r'\d').hasMatch(pwd);
    return pwd.length >= 8 && hasLetter && hasDigit;
  }

  bool get _validMatch =>
      _newCtrl.text.isNotEmpty && _newCtrl.text == _confirmCtrl.text;

  @override
  void initState() {
    super.initState();
    try {
      context.read<OtpAndRecoveryBloc>().add(const OtpRecoveryResetRequested());
    } catch (_) {}
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OtpAndRecoveryBloc, OtpRecoveryState>(
      listener: (context, state) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (state.isError && state.feedbackMessageAr != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.feedbackMessageAr!)),
          );
        } else if (state.passwordResetCompleted && !state.isError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                state.feedbackMessageAr ?? 'تم تحديث كلمة المرور بنجاح.',
              ),
            ),
          );
          widget.onPasswordChanged();
        }
      },
      builder: (context, otpState) {
        return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Bar
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(9999),
                    onTap: widget.onBack,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/illustrations/m2/s13_chgpwd_imgContainer11_1d621.svg',
                          width: 20,
                          height: 20,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'تغيير كلمة المرور',
                      textAlign: TextAlign.center,
                      style: AppTypography.titlePageMd,
                    ),
                  ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryBrandNavy,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/illustrations/m2/s13_chgpwd_imgContainer10_59e02.svg',
                        width: 18,
                        height: 18,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Intro Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.softBlueContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/illustrations/m2/s13_chgpwd_imgContainer2_366c1.svg',
                          width: 24,
                          height: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تغيير كلمة المرور',
                            style: AppTypography.titleSectionSm.copyWith(
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'قم بإنشاء كلمة مرور قوية لحماية حسابك الطبي وسجلاتك الصحية وسهولة وصول المرافقين.',
                            style: AppTypography.bodyDefaultMd.copyWith(
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Current Password Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'كلمة المرور الحالية',
                      style: AppTypography.bodyDefaultMd.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBrandNavy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _currentCtrl,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        hintText: 'أدخل كلمة المرور الحالية',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(13),
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s13_chgpwd_imgContainer4_e6ce8.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: SvgPicture.asset(
                            'assets/illustrations/m2/s13_chgpwd_imgContainer3_55bd3.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        InkWell(
                          onTap: widget.onForgotPassword,
                          child: Text(
                            'هل نسيت كلمة المرور؟',
                            style: AppTypography.labelBadgeSm.copyWith(
                              color: AppColors.interactiveMedicalBlue,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: widget.onForgotPassword,
                          child: Text(
                            'طلب مساعدة العائلة',
                            style: AppTypography.labelBadgeSm.copyWith(
                              color: AppColors.interactiveMedicalBlue,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // New Password Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'كلمة المرور الجديدة',
                      style: AppTypography.bodyDefaultMd.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBrandNavy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _newCtrl,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'أدخل كلمة مرور قوية',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(13),
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s13_chgpwd_imgContainer5_443d4.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Confirm New Password Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'تأكيد كلمة المرور الجديدة',
                      style: AppTypography.bodyDefaultMd.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBrandNavy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _confirmCtrl,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'أعد كتابة كلمة المرور الجديدة',
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(13),
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s13_chgpwd_imgContainer6_c60d0.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Checklist + Grandchild Tip Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s13_chgpwd_imgContainer7_469c7.svg',
                          width: 18,
                          height: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'شروط كلمة المرور السليمة',
                            style: AppTypography.titleSectionSm.copyWith(
                              fontSize: 16.5,
                              color: AppColors.primaryBrandNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _ConditionTile(
                      text: 'تحتوي على 8 أحرف وأرقام على الأقل',
                      ok: _validLength,
                    ),
                    const SizedBox(height: 8),
                    _ConditionTile(
                      text: 'تطابق كلمة المرور الجديدة مع التأكيد',
                      ok: _validMatch,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s13_chgpwd_imgMargin_a24f6.svg',
                          width: 18,
                          height: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'اختر كلمة سهلة التذكر بالنسبة لك، مثل اسم مكان مفضل مع سنة ميلاد حفيدك.',
                            style: AppTypography.captionNavXs.copyWith(
                              fontSize: 12.2,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Primary Change Password CTA (Strictly dispatches real backend password update)
              ElevatedButton.icon(
                onPressed: otpState.isSubmitting
                    ? null
                    : () {
                        final curr = _currentCtrl.text;
                        final next = _newCtrl.text;
                        final hasLetter =
                            RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(next);
                        final hasDigit = RegExp(r'\d').hasMatch(next);
                        if (curr.length < 6) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('يرجى إدخال كلمة المرور الحالية أولاً.'),
                            ),
                          );
                          return;
                        }
                        if (!_validLength ||
                            !hasLetter ||
                            !hasDigit ||
                            !_validMatch) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'يرجى استيفاء شروط كلمة المرور (8 أحرف وأرقام على الأقل) وتطابق التأكيد.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (next == curr) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'يجب أن تختلف كلمة المرور الجديدة عن كلمة المرور الحالية.',
                              ),
                            ),
                          );
                          return;
                        }
                        context.read<OtpAndRecoveryBloc>().add(
                              ChangePasswordSubmitted(
                                currentPassword: curr,
                                newPassword: next,
                                confirmPassword: _confirmCtrl.text,
                              ),
                            );
                      },
                icon: otpState.isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : SvgPicture.asset(
                        'assets/illustrations/m2/s13_chgpwd_imgContainer9_b47dc.svg',
                        width: 20,
                        height: 20,
                      ),
                label: Text(
                  otpState.isSubmitting
                      ? 'جارٍ تحديث كلمة المرور...'
                      : 'تغيير كلمة المرور',
                ),
              ),
              const SizedBox(height: 10),

              // Secondary Cancel CTA
              TextButton(
                onPressed: widget.onBack,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.surfaceContainerLow,
                  foregroundColor: AppColors.primaryBrandNavy,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  'إلغاء والعودة',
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
        );
      },
    );
  }
}

class _ConditionTile extends StatelessWidget {
  final String text;
  final bool ok;

  const _ConditionTile({required this.text, required this.ok});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            ok
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 20,
            color: ok ? AppColors.clinicalStableGreen : AppColors.textMutedCaption,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.labelBadgeSm.copyWith(
                fontWeight: ok ? FontWeight.w700 : FontWeight.w500,
                color:
                    ok ? AppColors.primaryBrandNavy : AppColors.textBodySecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
