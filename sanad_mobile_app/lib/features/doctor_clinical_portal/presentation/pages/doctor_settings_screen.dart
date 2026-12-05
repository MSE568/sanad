import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../../../profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';
import '../bloc/doctor_portal_bloc.dart';
import '../widgets/sanad_doctor_bottom_nav_bar.dart';

/// Screen 40 — Doctor Clinic Settings & On-Call Backup (`إعدادات الطبيب` — `SANAD_15`).
class DoctorSettingsScreen extends StatefulWidget {
  const DoctorSettingsScreen({super.key});

  @override
  State<DoctorSettingsScreen> createState() => _DoctorSettingsScreenState();
}

class _DoctorSettingsScreenState extends State<DoctorSettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final qrBloc = context.read<CareCircleQrBloc>();
        if (qrBloc.state.activeQrToken == null) {
          qrBloc.add(const CareQrTokenRequested());
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthSessionBloc>().state;
    final profState = context.watch<ProfileSettingsBloc>().state;
    CareCircleQrState? qrState;
    try {
      qrState = context.watch<CareCircleQrBloc>().state;
    } catch (_) {}

    return BlocListener<AuthSessionBloc, AuthSessionState>(
      listenWhen: (p, c) =>
          (p.biometricEnrolled != c.biometricEnrolled) ||
          (p.errorMessageAr != c.errorMessageAr && c.errorMessageAr != null),
      listener: (context, st) {
        if (st.errorMessageAr != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(st.errorMessageAr!),
                backgroundColor: AppColors.emergencyCrimson,
              ),
            );
        } else {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  st.biometricEnrolled
                      ? 'تم تفعيل الدخول بالبصمة لحساب الطبيب.'
                      : 'تم إيقاف الدخول بالبصمة على هذا الجهاز.',
                ),
                backgroundColor: st.biometricEnrolled
                    ? AppColors.onGreenDark
                    : AppColors.primaryBrandNavy,
              ),
            );
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: const SanadDoctorBottomNavBar(currentIndex: 3),
      body: SafeArea(
        bottom: false,
        child: BlocConsumer<DoctorPortalBloc, DoctorPortalState>(
          listenWhen: (p, c) =>
              p.feedbackNonce != c.feedbackNonce && c.lastFeedbackAr != null,
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.lastFeedbackAr!),
                  backgroundColor: AppColors.primaryBrandNavy,
                ),
              );
          },
          builder: (context, state) {
            final doctorName =
                (authState.userFullName?.trim().isNotEmpty ?? false)
                    ? authState.userFullName!.trim()
                    : (profState.fullNameAr.trim().isNotEmpty
                        ? profState.fullNameAr.trim()
                        : 'طبيب معتمد');
            final doctorCode = profState.publicSanadCode.trim().isNotEmpty
                ? profState.publicSanadCode.trim()
                : (authState.publicSanadCode ?? '');
            final qrPayload = (qrState?.activeQrToken?.isNotEmpty ?? false)
                ? qrState!.activeQrToken!
                : (doctorCode.isNotEmpty
                    ? 'sanad://doctor/$doctorCode'
                    : 'SANAD-DOCTOR-PENDING');

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.pageHorizontalMargin,
                16,
                AppDimensions.pageHorizontalMargin,
                32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'إعدادات العيادة الرقمية',
                    style: AppTypography.headlineScreenLg,
                  ),
                  const SizedBox(height: 16),

                  // Doctor Identity + RS256 Clinic QR Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusHero),
                      border: Border.all(color: AppColors.dividerHairline),
                    ),
                    child: Column(
                      children: [
                        Text(
                          doctorName,
                          textAlign: TextAlign.center,
                          style: AppTypography.titlePageMd,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (state.clinicNameAr.isNotEmpty)
                              state.clinicNameAr,
                            if (doctorCode.isNotEmpty) doctorCode,
                          ].join(' • '),
                          textAlign: TextAlign.center,
                          style: AppTypography.captionNavXs,
                        ),
                        const SizedBox(height: 14),
                        QrImageView(
                          data: qrPayload,
                          size: 124,
                        ),
                        const SizedBox(height: 6),
                        TextButton.icon(
                          onPressed: () => context
                              .read<CareCircleQrBloc>()
                              .add(const CareQrTokenRequested()),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('تحديث رمز العيادة الموقّع (RS256)'),
                        ),
                        Text(
                          'رمز QR الخاص بالعيادة لربط المرضى الجدد فوراً',
                          textAlign: TextAlign.center,
                          style: AppTypography.captionNavXs,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // On-Call Backup Doctor Routing
                  SanadStatusCard(
                    rightAccentColor: AppColors.interactiveMedicalBlue,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'تحويل الطوارئ للطبيب المناوب البديل',
                                    style: AppTypography.bodyEmphasizedLg,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    state.backupDoctorNameAr.isNotEmpty
                                        ? 'الطبيب البديل: ${state.backupDoctorNameAr} (عند عدم الرد خلال ٣٠ ثانية)'
                                        : 'تفعيل التحويل التلقائي لمناوب الطوارئ عند عدم الرد خلال ٣٠ ثانية',
                                    style: AppTypography.captionNavXs,
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: state.onCallBackupEnabled,
                              activeThumbColor: AppColors.primaryBrandNavy,
                              onChanged: (_) => context
                                  .read<DoctorPortalBloc>()
                                  .add(const DoctorOnCallToggled()),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        OutlinedButton.icon(
                          onPressed: () {
                            final bloc = context.read<DoctorPortalBloc>();
                            showDialog<void>(
                              context: context,
                              builder: (_) => _DoctorClinicSettingsDialog(
                                initialClinicName: state.clinicNameAr,
                                initialBackupName: state.backupDoctorNameAr,
                                onSaved: (clinic, backup) => bloc.add(
                                  DoctorClinicSettingsUpdated(
                                    clinicNameAr: clinic,
                                    backupDoctorNameAr: backup,
                                  ),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('تعديل اسم العيادة والطبيب البديل'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SanadStatusCard(
                    rightAccentColor: AppColors.primaryBrandNavy,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.fingerprint_rounded,
                          color: AppColors.primaryBrandNavy,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تسجيل الدخول ببصمة الإصبع',
                                style: AppTypography.bodyEmphasizedLg,
                              ),
                              Text(
                                authState.biometricEnrolled
                                    ? 'مفعّل — اضغط لإيقاف البصمة'
                                    : 'غير مفعّل — اضغط للتفعيل',
                                style: AppTypography.captionNavXs,
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: authState.biometricEnrolled,
                          activeThumbColor: AppColors.primaryBrandNavy,
                          onChanged: (_) => context.read<AuthSessionBloc>().add(
                                authState.biometricEnrolled
                                    ? const AuthBiometricUnenrollRequested()
                                    : const AuthBiometricEnrollmentRequested(),
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  SanadPrimaryButton(
                    label: 'تسجيل الخروج من بوابة الطبيب',
                    leadingIcon: Icons.logout_rounded,
                    backgroundColor: AppColors.softRoseContainer,
                    foregroundColor: AppColors.emergencyRedDark,
                    onPressed: () {
                      try {
                        context
                            .read<AuthSessionBloc>()
                            .add(const AuthLogoutRequested());
                      } catch (_) {}
                      context.go(RouteNames.login);
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}

class _DoctorClinicSettingsDialog extends StatefulWidget {
  final String initialClinicName;
  final String initialBackupName;
  final void Function(String clinicName, String backupName) onSaved;

  const _DoctorClinicSettingsDialog({
    required this.initialClinicName,
    required this.initialBackupName,
    required this.onSaved,
  });

  @override
  State<_DoctorClinicSettingsDialog> createState() =>
      _DoctorClinicSettingsDialogState();
}

class _DoctorClinicSettingsDialogState
    extends State<_DoctorClinicSettingsDialog> {
  late final TextEditingController _clinicCtrl;
  late final TextEditingController _backupCtrl;

  @override
  void initState() {
    super.initState();
    _clinicCtrl = TextEditingController(text: widget.initialClinicName);
    _backupCtrl = TextEditingController(text: widget.initialBackupName);
  }

  @override
  void dispose() {
    _clinicCtrl.dispose();
    _backupCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'إعدادات العيادة والمناوب البديل',
        style: AppTypography.titleSectionSm,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _clinicCtrl,
            decoration: const InputDecoration(
              labelText: 'اسم العيادة أو المستشفى',
              hintText: 'مثال: عيادة سَنَد للرعاية',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _backupCtrl,
            decoration: const InputDecoration(
              labelText: 'اسم الطبيب المناوب البديل',
              hintText: 'د. ... (عند عدم الرد خلال ٣٠ ثانية)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            widget.onSaved(_clinicCtrl.text.trim(), _backupCtrl.text.trim());
            Navigator.of(context).pop();
          },
          child: const Text('حفظ الإعدادات'),
        ),
      ],
    );
  }
}
