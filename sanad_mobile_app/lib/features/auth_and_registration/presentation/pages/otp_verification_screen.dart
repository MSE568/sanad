import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pinput/pinput.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/services/location_gps_service.dart';
import '../bloc/auth_session_bloc.dart';
import '../bloc/otp_and_recovery_bloc.dart';

/// Screen 07 (Figma Node `2001:5042` — `التحقق من الحساب`):
/// 6-Digit OTP Verification Screen with Live 60s Countdown, Support Dialer (`19800`) & Caregiver Alert.
class OtpVerificationScreen extends StatefulWidget {
  final bool isPasswordResetFlow;
  final SanadUserRole registrationRole;
  final VoidCallback onBack;
  final VoidCallback onVerified;

  const OtpVerificationScreen({
    super.key,
    required this.isPasswordResetFlow,
    this.registrationRole = SanadUserRole.patient,
    required this.onBack,
    required this.onVerified,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _pinController = TextEditingController();
  Timer? _resendTimer;
  StreamSubscription<AuthSessionState>? _authSub;
  int _secondsRemaining = 60;
  bool _hasCompletedNavigation = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    try {
      final authBloc = context.read<AuthSessionBloc>();
      _authSub = authBloc.stream.listen((authState) {
        if (!mounted ||
            _hasCompletedNavigation ||
            widget.isPasswordResetFlow ||
            !(ModalRoute.of(context)?.isCurrent ?? true)) {
          return;
        }
        if (authState.status == AuthStatus.authenticated ||
            authState.status == AuthStatus.doctorPendingAudit) {
          _hasCompletedNavigation = true;
          widget.onVerified();
        }
      });
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final authState = context.read<AuthSessionBloc>().state;
        if (!widget.isPasswordResetFlow &&
            (authState.userPhoneE164 != null &&
                authState.userPhoneE164!.isNotEmpty)) {
          context.read<OtpAndRecoveryBloc>().add(
                OtpSessionConfigured(
                  userId: authState.pendingOtpUserId ?? authState.userId,
                  phoneE164: authState.userPhoneE164!,
                  usesFirebaseOtp: authState.usesFirebasePhoneOtp,
                ),
              );
        }
      } catch (_) {}
    });
  }

  void _startCountdown() {
    _resendTimer?.cancel();
    setState(() => _secondsRemaining = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _resendTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final defaultPinTheme = PinTheme(
      width: 64,
      height: 64,
      textStyle: AppTypography.displayVitalXl.copyWith(
        fontSize: 24,
        color: AppColors.primaryBrandNavy,
      ),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.dividerHairline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A00254E),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
    );

    return BlocConsumer<OtpAndRecoveryBloc, OtpRecoveryState>(
      listenWhen: (previous, current) =>
          previous.resendCountThisHour != current.resendCountThisHour ||
          previous.otpVerified != current.otpVerified ||
          previous.feedbackMessageAr != current.feedbackMessageAr,
      listener: (context, state) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (!state.isError &&
            state.feedbackMessageAr != null &&
            state.feedbackMessageAr!.contains('إعادة إرسال')) {
          _startCountdown();
        }
        if (state.otpVerified) {
          if (widget.isPasswordResetFlow) {
            if (!_hasCompletedNavigation) {
              _hasCompletedNavigation = true;
              widget.onVerified();
            }
          } else {
            try {
              final authBloc = context.read<AuthSessionBloc>();
              if (authBloc.state.status == AuthStatus.authenticated ||
                  authBloc.state.status == AuthStatus.doctorPendingAudit) {
                if (!_hasCompletedNavigation) {
                  _hasCompletedNavigation = true;
                  widget.onVerified();
                }
              } else {
                authBloc.add(
                  AuthOtpCompleted(roleOverride: widget.registrationRole),
                );
              }
            } catch (_) {
              if (!_hasCompletedNavigation) {
                _hasCompletedNavigation = true;
                widget.onVerified();
              }
            }
          }
        } else if (state.feedbackMessageAr != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.feedbackMessageAr!)),
          );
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
                              'assets/illustrations/m2/s07_otp_imgContainer9_1d621.svg',
                              width: 20,
                              height: 20,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'التحقق من الحساب',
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
                            'assets/illustrations/m2/s07_otp_imgContainer8_59e02.svg',
                            width: 18,
                            height: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Shield Check Hero Badge
                  Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: const BoxDecoration(
                            color: AppColors.cardSurfaceWhite,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x1400254E),
                                blurRadius: 18,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s07_otp_imgContainer_13982.svg',
                              width: 34,
                              height: 38,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -2,
                          left: -2,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: const BoxDecoration(
                              color: AppColors.softAmberBadge,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: SvgPicture.asset(
                                'assets/illustrations/m2/s07_otp_imgContainer1_a1918.svg',
                                width: 16,
                                height: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  Text(
                    'تحقق من حسابك',
                    textAlign: TextAlign.center,
                    style:
                        AppTypography.headlineScreenLg.copyWith(fontSize: 27),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    SanadServiceLocator.kLocalStandaloneMode
                        ? 'وضع التشغيل المحلي نشط — أدخل أي 6 أرقام (مثل 123456) للمتابعة'
                        : (state.usesFirebaseOtp
                            ? 'أدخل كود التحقق المكوّن من 6 أرقام المرسل إلى هاتفك عبر Firebase SMS'
                            : 'أدخل كود التحقق المكوّن من 6 أرقام الذي أرسلناه إلى وسيلة التواصل الخاصة بك'),
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyDefaultMd,
                  ),
                  const SizedBox(height: 20),

                  // Destination Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.softBlueContainer
                                .withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s07_otp_imgContainer2_cd240.svg',
                              width: 22,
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
                                'تم إرسال الكود إلى:',
                                style: AppTypography.captionNavXs,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                state.destinationMasked,
                                textDirection: TextDirection.ltr,
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  fontFamily: AppTypography.numericFontFamily,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: widget.onBack,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Text(
                              'تغيير الوسيلة؟',
                              textAlign: TextAlign.end,
                              style: AppTypography.labelBadgeSm.copyWith(
                                color: AppColors.interactiveMedicalBlue,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 6-Digit OTP Input Squares
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Pinput(
                          length: 6,
                          controller: _pinController,
                          defaultPinTheme: defaultPinTheme,
                          focusedPinTheme: defaultPinTheme.copyWith(
                            decoration: defaultPinTheme.decoration!.copyWith(
                              border: Border.all(
                                color: AppColors.primaryBrandNavy,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Live Ticking 60s Countdown / Resend Action Row
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text('لم يصلك الكود؟', style: AppTypography.bodyDefaultMd),
                      if (_secondsRemaining > 0) ...[
                        Text(
                          'إعادة الإرسال خلال',
                          style: AppTypography.bodyDefaultMd.copyWith(
                            color: AppColors.interactiveMedicalBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.softAmberBadge,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '00:${_secondsRemaining.toString().padLeft(2, '0')}',
                            style: AppTypography.labelBadgeSm.copyWith(
                              fontFamily: AppTypography.numericFontFamily,
                              fontWeight: FontWeight.w800,
                              color: AppColors.onAmberDeep,
                            ),
                          ),
                        ),
                      ] else
                        TextButton(
                          onPressed: state.isSubmitting
                              ? null
                              : () {
                                  context
                                      .read<OtpAndRecoveryBloc>()
                                      .add(const OtpResendRequested());
                                },
                          child: const Text('إعادة إرسال الكود الآن'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Confirm Code CTA (Strictly requires 6-digit OTP — zero blank bypass!)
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
                                    OtpCodeVerified(
                                      otpCode: _pinController.text.trim(),
                                      isPasswordResetFlow:
                                          widget.isPasswordResetFlow,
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
                              Flexible(
                                child: Text(
                                  'تأكيد الكود',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodyEmphasizedLg.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SvgPicture.asset(
                                'assets/illustrations/m2/s07_otp_imgContainer3_7e792.svg',
                                width: 18,
                                height: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Elderly Support Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: AppColors.softAmberBadge,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/illustrations/m2/s07_otp_imgContainer6_72eff.svg',
                              width: 22,
                              height: 22,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تواجه مشكلة في استلام الكود؟',
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBrandNavy,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'يمكنك الاتصال بمركز رعاية عملاء «سند» على مدار الساعة أو طلب المساعدة الفورية من مرافقك العائلي المسجل.',
                                style: AppTypography.labelBadgeSm.copyWith(
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 14,
                                runSpacing: 8,
                                children: [
                                  InkWell(
                                    onTap: () {
                                      if (sl.isRegistered<
                                          LocationGpsAndEmergencyFallbackService>()) {
                                        sl<LocationGpsAndEmergencyFallbackService>()
                                            .dialElderlySupport19800();
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SvgPicture.asset(
                                          'assets/illustrations/m2/s07_otp_imgContainer5_1d4c5.svg',
                                          width: 16,
                                          height: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            'الاتصال بالدعم',
                                            style: AppTypography.labelBadgeSm
                                                .copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: AppColors
                                                  .interactiveMedicalBlue,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () {
                                      context.read<OtpAndRecoveryBloc>().add(
                                            CaregiverRecoveryAlertSent(
                                              state.activePhoneE164 ??
                                                  state.destinationMasked,
                                            ),
                                          );
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SvgPicture.asset(
                                          'assets/illustrations/m2/s07_otp_imgContainer4_6f94f.svg',
                                          width: 16,
                                          height: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            'إشعار المرافق',
                                            style: AppTypography.labelBadgeSm
                                                .copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.onAmberDeep,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
          ),
        );
      },
    );
  }
}
