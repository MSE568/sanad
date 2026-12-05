import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/constants/sanad_app_constants.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/services/tts_voice_service.dart';
import '../bloc/otp_and_recovery_bloc.dart';

/// Screen 08 (Figma Node `2001:5140` — `نسيت كلمة المرور`):
/// Elderly-Reassuring Password Recovery Screen with Family Assisted Ping.
class ForgotPasswordScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final VoidCallback onCodeSent;

  const ForgotPasswordScreen({
    super.key,
    required this.onBack,
    required this.onSignIn,
    required this.onCodeSent,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _identifierCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    try {
      context.read<OtpAndRecoveryBloc>().add(const OtpRecoveryResetRequested());
    } catch (_) {}
  }

  @override
  void dispose() {
    _identifierCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OtpAndRecoveryBloc, OtpRecoveryState>(
      listener: (context, state) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (state.feedbackMessageAr != null &&
            (state.caregiverNotified || state.isError)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.feedbackMessageAr!)),
          );
        }
        if (state.codeDispatched && !state.isError) {
          widget.onCodeSent();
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
                // Top Header
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(9999),
                      onTap: widget.onBack,
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s08_forgot_imgContainer10_1d621.svg',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'نسيت كلمة المرور',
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
                          'assets/illustrations/m2/s08_forgot_imgContainer9_59e02.svg',
                          width: 18,
                          height: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Hero Navy Lock-Refresh Circle with Gold Care Hand Badge
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.cardSurfaceWhite,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x1400254E),
                              blurRadius: 20,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryBrandNavy,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s08_forgot_imgContainer_e4305.svg',
                              width: 32,
                              height: 32,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: AppColors.softAmberBadge,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s08_forgot_imgContainer1_ac92e.svg',
                              width: 20,
                              height: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                Text(
                  'نسيت كلمة المرور؟',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineScreenLg.copyWith(fontSize: 27),
                ),
                const SizedBox(height: 8),
                Text(
                  'لا تقلق يا غالي، أدخل رقم هاتفك المحمول المسجل وسنرسل لك رمز تحقق عبر رسالة SMS للدخول.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyDefaultMd,
                ),
                const SizedBox(height: 24),

                // Input Label + Field
                Row(
                  children: [
                    SvgPicture.asset(
                      'assets/illustrations/m2/s08_forgot_imgContainer2_8b2a8.svg',
                      width: 20,
                      height: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'رقم الهاتف المحمول المسجل',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrandNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _identifierCtrl,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    fillColor: AppColors.cardSurfaceWhite,
                    hintText: '+20 10 1234 5678',
                    hintTextDirection: TextDirection.ltr,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SvgPicture.asset(
                      'assets/illustrations/m2/s08_forgot_imgContainer3_78a56.svg',
                      width: 15,
                      height: 15,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'يمكنك كتابة رقم الهاتف مباشرة بـ 010 أو +20',
                        style: AppTypography.captionNavXs.copyWith(
                          fontSize: 12.5,
                          color: AppColors.textBodySecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Family Assisted Recovery Card (Constant-Time Zero-PII Endpoint Op 12)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurfaceWhite,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.dividerHairline),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: const BoxDecoration(
                          color: AppColors.softBlueContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/illustrations/m2/s08_forgot_imgContainer5_7c4ed.svg',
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
                              'تحتاج لمساعدة إضافية؟',
                              style: AppTypography.titleSectionSm.copyWith(
                                fontSize: 16.5,
                                color: AppColors.primaryBrandNavy,
                              ),
                            ),
                            const SizedBox(height: 4),
                            // Zero-PII copy: never leaks caregiver name before authentication
                            Text(
                              'يمكنك إرسال تنبيه مباشر إلى مرافقك العائلي المسجل لمساعدتك في استعادة حسابك بأمان.',
                              style: AppTypography.labelBadgeSm.copyWith(
                                color: AppColors.textBodySecondary,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            InkWell(
                              onTap: () {
                                context.read<OtpAndRecoveryBloc>().add(
                                      CaregiverRecoveryAlertSent(
                                        _identifierCtrl.text.trim(),
                                      ),
                                    );
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SvgPicture.asset(
                                    'assets/illustrations/m2/s08_forgot_imgContainer4_93202.svg',
                                    width: 18,
                                    height: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'إرسال تنبيه للمرافق العائلي',
                                      style:
                                          AppTypography.labelBadgeSm.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBrandNavy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Primary Send Verification Code CTA
                Material(
                  color: AppColors.primaryBrandNavy,
                  borderRadius: BorderRadius.circular(14),
                  elevation: 3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: state.isSubmitting
                        ? null
                        : () {
                            context.read<OtpAndRecoveryBloc>().add(
                                  ForgotPasswordCodeRequested(
                                    _identifierCtrl.text.trim(),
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
                            if (state.isSubmitting) ...[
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
                                state.isSubmitting
                                    ? 'جارٍ الإرسال...'
                                    : 'إرسال كود التحقق',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (!state.isSubmitting) ...[
                              const SizedBox(width: 10),
                              SvgPicture.asset(
                                'assets/illustrations/m2/s08_forgot_imgContainer6_7e792.svg',
                                width: 18,
                                height: 18,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Voice Guidance Link (Real TTS + visual fallback)
                Center(
                  child: InkWell(
                    onTap: () {
                      const guideText =
                          'أدخل رقم هاتفك المسجل ثم اضغط على الزر الكحلي لإرسال كود التحقق.';
                      if (sl.isRegistered<TtsVoiceService>()) {
                        sl<TtsVoiceService>().speakArabic(guideText);
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('صوت سَنَد: $guideText'),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SvgPicture.asset(
                            'assets/illustrations/m2/s08_forgot_imgContainer7_eff07.svg',
                            width: 18,
                            height: 18,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'استمع للإرشادات الصوتية بصوت واضح',
                              style: AppTypography.labelBadgeSm.copyWith(
                                color: AppColors.interactiveMedicalBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: [
                    Text('تذكرت كلمة المرور؟', style: AppTypography.bodyDefaultMd),
                    InkWell(
                      onTap: widget.onSignIn,
                      child: Text(
                        'تسجيل الدخول',
                        style: AppTypography.bodyDefaultMd.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.interactiveMedicalBlue,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Toll-Free Support Pill (Real tel:19800 dialer)
                Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9999),
                    onTap: () {
                      if (sl.isRegistered<LocationGpsAndEmergencyFallbackService>()) {
                        sl<LocationGpsAndEmergencyFallbackService>()
                            .dialElderlySupport19800();
                      }
                    },
                    child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerMid,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/illustrations/m2/s08_forgot_imgContainer8_2a028.svg',
                          width: 16,
                          height: 16,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'مساعدة فورية؟ اتصل بنا مجاناً: ${SanadAppConstants.sanadSupportHotline}-سند',
                            style: AppTypography.captionNavXs.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimaryInk,
                            ),
                          ),
                        ),
                      ],
                    ),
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
