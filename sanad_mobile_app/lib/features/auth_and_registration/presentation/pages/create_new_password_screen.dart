import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../bloc/otp_and_recovery_bloc.dart';

/// Screen 02 (Figma Node `2001:5236` — `إنشاء كلمة مرور جديدة`):
/// Final Step 3 of Password Recovery with Live 3-Rule Validation Checklist.
class CreateNewPasswordScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onPasswordSaved;

  const CreateNewPasswordScreen({
    super.key,
    required this.onBack,
    required this.onPasswordSaved,
  });

  @override
  State<CreateNewPasswordScreen> createState() =>
      _CreateNewPasswordScreenState();
}

class _CreateNewPasswordScreenState extends State<CreateNewPasswordScreen> {
  final _newPwdCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;

  bool get _hasMin8 => _newPwdCtrl.text.length >= 8;
  bool get _hasLetterAndDigit =>
      RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(_newPwdCtrl.text) &&
      RegExp(r'\d').hasMatch(_newPwdCtrl.text);
  bool get _matchesConfirm =>
      _newPwdCtrl.text.isNotEmpty && _newPwdCtrl.text == _confirmCtrl.text;
  bool get _allValid => _hasMin8 && _hasLetterAndDigit && _matchesConfirm;

  @override
  void dispose() {
    _newPwdCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OtpAndRecoveryBloc, OtpRecoveryState>(
      listener: (context, state) {
        if (state.isError && state.feedbackMessageAr != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.feedbackMessageAr!)),
          );
        } else if (state.passwordResetCompleted && !state.isError) {
          widget.onPasswordSaved();
        }
      },
      builder: (context, state) {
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
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s02_newpwd_imgContainer11_1d621.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'إنشاء كلمة مرور جديدة',
                        textAlign: TextAlign.center,
                        style: AppTypography.titlePageMd.copyWith(fontSize: 19),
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
                          'assets/illustrations/m2/s02_newpwd_imgContainer10_59e02.svg',
                          width: 18,
                          height: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Stepper Header: التحقق (✓) ---- (3) كلمة المرور
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(
                        color: AppColors.interactiveMedicalBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'التحقق',
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.interactiveMedicalBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 3,
                        color: AppColors.interactiveMedicalBlue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.secondaryDeepNavy,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '3',
                        style: AppTypography.labelBadgeSm.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'كلمة المرور',
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelBadgeSm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Hero Navy Lock Circle + Gold Shield
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: AppColors.secondaryDeepNavy,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.softBlueContainer,
                            width: 6,
                          ),
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s02_newpwd_imgContainer1_fd31b.svg',
                            width: 34,
                            height: 34,
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: AppColors.softAmberBadge,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s02_newpwd_imgContainer2_e67aa.svg',
                              width: 16,
                              height: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  'أنشئ كلمة مرور جديدة',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineScreenLg.copyWith(fontSize: 25),
                ),
                const SizedBox(height: 6),
                Text(
                  'اختر كلمة مرور قوية وسهلة التذكر لحماية حسابك الطبي، واستخدمها لتسجيل الدخول مرة أخرى.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyDefaultMd,
                ),
                const SizedBox(height: 18),

                // New Password Input
                Row(
                  children: [
                    SvgPicture.asset(
                      'assets/illustrations/m2/s02_newpwd_imgContainer3_d9881.svg',
                      width: 18,
                      height: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'كلمة المرور الجديدة',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _newPwdCtrl,
                  obscureText: _obscure1,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'أدخل كلمة المرور الجديدة',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure1 = !_obscure1),
                      icon: SvgPicture.asset(
                        'assets/illustrations/m2/s02_newpwd_imgContainer4_8a983.svg',
                        width: 20,
                        height: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Confirm Password Input
                Row(
                  children: [
                    SvgPicture.asset(
                      'assets/illustrations/m2/s02_newpwd_imgContainer5_9455c.svg',
                      width: 18,
                      height: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'تأكيد كلمة المرور',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: _obscure2,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: 'أعد إدخال كلمة المرور الجديدة',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure2 = !_obscure2),
                      icon: SvgPicture.asset(
                        'assets/illustrations/m2/s02_newpwd_imgContainer4_8a983.svg',
                        width: 20,
                        height: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 3-Item Validation Checklist Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurfaceWhite,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.dividerHairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SvgPicture.asset(
                            'assets/illustrations/m2/s02_newpwd_imgContainer6_98f2f.svg',
                            width: 18,
                            height: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'شروط كلمة المرور لسلامتك:',
                              style: AppTypography.bodyDefaultMd.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBrandNavy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _RuleCheckRow(
                        label: 'يجب أن تحتوي على ٨ أحرف على الأقل',
                        passed: _hasMin8,
                      ),
                      const SizedBox(height: 8),
                      _RuleCheckRow(
                        label: 'تتضمن حرفاً واحداً ورقماً واحداً على الأقل',
                        passed: _hasLetterAndDigit,
                      ),
                      const SizedBox(height: 8),
                      _RuleCheckRow(
                        label: 'تتطابق كلمة المرور مع حقل التأكيد',
                        passed: _matchesConfirm,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Save Button (Disabled #7C93AB until rules pass, #00254E when valid)
                ElevatedButton.icon(
                  onPressed: _allValid && !state.isSubmitting
                      ? () {
                          context.read<OtpAndRecoveryBloc>().add(
                                NewPasswordSaved(
                                  newPassword: _newPwdCtrl.text,
                                  confirmPassword: _confirmCtrl.text,
                                ),
                              );
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBrandNavy,
                    disabledBackgroundColor: AppColors.disabledButtonSlate,
                    disabledForegroundColor: Colors.white,
                  ),
                  icon: state.isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      state.isSubmitting
                          ? 'جارٍ الحفظ...'
                          : 'حفظ كلمة المرور الجديدة',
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

class _RuleCheckRow extends StatelessWidget {
  final String label;
  final bool passed;

  const _RuleCheckRow({required this.label, required this.passed});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          passed
              ? Icons.check_circle_rounded
              : Icons.radio_button_unchecked_rounded,
          size: 20,
          color: passed
              ? AppColors.clinicalStableGreen
              : AppColors.borderOutline,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: AppTypography.labelBadgeSm.copyWith(
              color: passed
                  ? AppColors.primaryBrandNavy
                  : AppColors.textMutedCaption,
              fontWeight: passed ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
