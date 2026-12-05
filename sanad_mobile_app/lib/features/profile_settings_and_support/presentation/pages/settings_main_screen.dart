import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/accessibility_bloc/accessibility_cubit.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../../../patient_home_and_medications/presentation/widgets/sanad_patient_top_bar.dart';
import '../bloc/profile_settings_bloc.dart';

/// Screen 14 — Main Settings Hub (`الاعدادات` — Figma Node `2001:3799`).
class SettingsMainScreen extends StatefulWidget {
  const SettingsMainScreen({super.key});

  @override
  State<SettingsMainScreen> createState() => _SettingsMainScreenState();
}

class _SettingsMainScreenState extends State<SettingsMainScreen> {
  late final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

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
    CareCircleQrState? qrState;
    try {
      qrState = context.watch<CareCircleQrBloc>().state;
    } catch (_) {}

    final connectedDoctor = (qrState?.directoryEntries ?? const [])
        .where((e) => e.roleCategory == 'DOCTOR' && e.isConnected)
        .firstOrNull;
    final connectedCaregiver = (qrState?.directoryEntries ?? const [])
        .where((e) => e.roleCategory == 'CAREGIVER' && e.isConnected)
        .firstOrNull;
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthSessionBloc, AuthSessionState>(
          listenWhen: (p, c) =>
              (p.biometricEnrolled != c.biometricEnrolled) ||
              (p.errorMessageAr != c.errorMessageAr &&
                  c.errorMessageAr != null),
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
            } else if (st.biometricEnrolled) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content:
                        Text('تم تفعيل الدخول بالبصمة ومزامنة المفتاح بنجاح.'),
                    backgroundColor: AppColors.onGreenDark,
                  ),
                );
            } else {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('تم إيقاف تسجيل الدخول بالبصمة على هذا الجهاز.'),
                    backgroundColor: AppColors.primaryBrandNavy,
                  ),
                );
            }
          },
        ),
        BlocListener<ProfileSettingsBloc, ProfileSettingsState>(
          listenWhen: (p, c) =>
              !p.medRemindersEnabled && c.medRemindersEnabled,
          listener: (context, _) {
            try {
              context
                  .read<MedicationsBloc>()
                  .add(const MedicationsHydrationRequested());
            } catch (_) {}
          },
        ),
      ],
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: SanadPatientBottomNavBar(
        currentIndex: 4,
        onTabSelected: (index) {
          if (index != 4) handlePatientBottomTabNavigation(context, index);
        },
        onSosPressed: () => context.push(RouteNames.sosHub),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SanadPatientTopBar(),
            Expanded(
              child: BlocBuilder<ProfileSettingsBloc, ProfileSettingsState>(
                builder: (context, profState) {
                  return BlocBuilder<AccessibilityCubit, AccessibilityState>(
                    builder: (context, accState) {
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
                              'الإعدادات',
                              style: AppTypography.headlineScreenLg,
                            ),
                            const SizedBox(height: 14),

                            // Top Split Summary Row (Profile + QR)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: SanadStatusCard(
                                    rightAccentColor:
                                        AppColors.primaryBrandNavy,
                                    onTap: () =>
                                        context.push(RouteNames.patientProfile),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'الملف الشخصي',
                                          style: AppTypography.captionNavXs,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          profState.fullNameAr.trim().isNotEmpty
                                              ? profState.fullNameAr.trim()
                                              : (authState.userFullName ??
                                                  'مستخدم سند'),
                                          style:
                                              AppTypography.bodyEmphasizedLg,
                                        ),
                                        Text(
                                          [
                                            if (profState.ageYears > 0)
                                              '${profState.ageYears} سنة',
                                            if (profState.bloodType
                                                .trim()
                                                .isNotEmpty)
                                              profState.bloodType.trim(),
                                          ].isEmpty
                                              ? 'الملف الصحي الشخصي'
                                              : [
                                                  if (profState.ageYears > 0)
                                                    '${profState.ageYears} سنة',
                                                  if (profState.bloodType
                                                      .trim()
                                                      .isNotEmpty)
                                                    profState.bloodType.trim(),
                                                ].join(' • '),
                                          style: AppTypography.captionNavXs,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'تعديل الملف >',
                                          style: AppTypography.captionNavXs
                                              .copyWith(
                                            color: AppColors
                                                .interactiveMedicalBlue,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 2,
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardSurfaceWhite,
                                      borderRadius: BorderRadius.circular(
                                        AppDimensions.radiusCard,
                                      ),
                                      border: Border.all(
                                        color: AppColors.dividerHairline,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        QrImageView(
                                          data: (qrState?.activeQrToken
                                                      ?.isNotEmpty ??
                                                  false)
                                              ? qrState!.activeQrToken!
                                              : (profState.publicSanadCode
                                                      .isNotEmpty
                                                  ? profState.publicSanadCode
                                                  : (authState.publicSanadCode ??
                                                      'SANAD')),
                                          size: 68,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          profState.publicSanadCode.isNotEmpty
                                              ? profState.publicSanadCode
                                              : (authState.publicSanadCode ??
                                                  'معرّف سند'),
                                          style: AppTypography.captionNavXs
                                              .copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // Account & Security
                            Text(
                              'الحساب والأمان',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 10),
                            _SettingsNavRow(
                              title: 'الملف الشخصي والرمز الطبي',
                              icon: Icons.person_outline_rounded,
                              onTap: () =>
                                  context.push(RouteNames.patientProfile),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'تغيير كلمة المرور',
                              icon: Icons.lock_reset_rounded,
                              onTap: () =>
                                  context.push(RouteNames.changePassword),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'تفعيل الدخول بالبصمة (حماية العتاد)',
                              badgeText: authState.biometricEnrolled
                                  ? 'مفعّل'
                                  : 'تفعيل',
                              icon: Icons.fingerprint_rounded,
                              onTap: () {
                                context.read<AuthSessionBloc>().add(
                                      authState.biometricEnrolled
                                          ? const AuthBiometricUnenrollRequested()
                                          : const AuthBiometricEnrollmentRequested(),
                                    );
                              },
                            ),
                            const SizedBox(height: 20),

                            // Healthcare Team
                            Text(
                              'فريق الرعاية الصحية والمواعيد',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 10),
                            _SettingsNavRow(
                              title: connectedDoctor != null
                                  ? 'الطبيب المرتبط (${connectedDoctor.nameAr})'
                                  : 'الطبيب المرتبط (لم يتم الربط بعد)',
                              icon: Icons.medical_services_outlined,
                              onTap: () => context.push(
                                connectedDoctor != null
                                    ? '/care-circle/member/${connectedDoctor.id}'
                                    : RouteNames.careCircleList,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: connectedCaregiver != null
                                  ? 'المرافقون المعتمدون (${connectedCaregiver.nameAr})'
                                  : 'المرافقون المعتمدون (لم يتم الربط بعد)',
                              icon: Icons.family_restroom_rounded,
                              onTap: () => context.push(
                                connectedCaregiver != null
                                    ? '/care-circle/member/${connectedCaregiver.id}'
                                    : RouteNames.careCircleList,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'إضافة شخص جديد لدائرة الرعاية',
                              badgeText: '+ إضافة',
                              icon: Icons.person_add_alt_1_rounded,
                              onTap: () =>
                                  context.push(RouteNames.careCircleList),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'حجز موعد عيادة أو استشارة عن بُعد',
                              icon: Icons.calendar_month_rounded,
                              onTap: () =>
                                  context.push(RouteNames.bookAppointment),
                            ),
                            const SizedBox(height: 20),

                            // Notification Settings
                            Text(
                              'إعدادات التنبيهات',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.cardSurfaceWhite,
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusCard,
                                ),
                                border: Border.all(
                                  color: AppColors.dividerHairline,
                                ),
                              ),
                              child: Column(
                                children: [
                                  _SettingsToggleRow(
                                    title: 'تذكير الأدوية (رنين بصوت ناطق واضح)',
                                    value: profState.medRemindersEnabled,
                                    onChanged: (_) => context
                                        .read<ProfileSettingsBloc>()
                                        .add(
                                          const AlertToggleChanged(
                                            'MED_REMINDERS',
                                          ),
                                        ),
                                  ),
                                  const Divider(height: 16),
                                  _SettingsToggleRow(
                                    title: 'تنبيهات المواعيد الطبية',
                                    value: profState.appointmentAlertsEnabled,
                                    onChanged: (_) => context
                                        .read<ProfileSettingsBloc>()
                                        .add(
                                          const AlertToggleChanged(
                                            'APPOINTMENT_ALERTS',
                                          ),
                                        ),
                                  ),
                                  const Divider(height: 16),
                                  _SettingsToggleRow(
                                    title: 'تنبيهات الطوارئ (صوت عالي)',
                                    value: profState.loudSosEnabled,
                                    onChanged: (_) => context
                                        .read<ProfileSettingsBloc>()
                                        .add(
                                          const AlertToggleChanged('LOUD_SOS'),
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Accessibility & Comfort
                            Text(
                              'إمكانية الوصول والراحة لكبار السن',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 10),
                            _SettingsNavRow(
                              title: 'حجم الخط',
                              badgeText: accState.fontScalePreset == 'EXTRA_LARGE'
                                  ? 'كبير جداً (+25%)'
                                  : (accState.fontScalePreset == 'LARGE'
                                      ? 'كبير ومريح (+12%)'
                                      : 'عادي'),
                              icon: Icons.format_size_rounded,
                              onTap: () => context
                                  .read<AccessibilityCubit>()
                                  .cycleFontScalePreset(),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'التباين العالي المريح للعين',
                              badgeText:
                                  accState.highContrastEnabled ? 'مفعل' : 'قياسي',
                              icon: Icons.contrast_rounded,
                              onTap: () => context
                                  .read<AccessibilityCubit>()
                                  .toggleHighContrast(),
                            ),
                            const SizedBox(height: 8),
                            _SettingsNavRow(
                              title: 'تقليل الحركة والتأثيرات البصرية',
                              badgeText:
                                  accState.reduceMotionEnabled ? 'مفعل' : 'متوازن',
                              icon: Icons.motion_photos_off_rounded,
                              onTap: () => context
                                  .read<AccessibilityCubit>()
                                  .toggleReduceMotion(),
                            ),
                            const SizedBox(height: 20),

                            // Support & Information
                            Text(
                              'الدعم والمعلومات',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 10),
                            _SettingsNavRow(
                              title: 'المساعدة والدعم الفني',
                              icon: Icons.headset_mic_rounded,
                              onTap: () => context.push(RouteNames.helpSupport),
                            ),
                            const SizedBox(height: 8),
                            FutureBuilder<PackageInfo>(
                              future: _packageInfoFuture,
                              builder: (context, snap) {
                                final versionBadge = snap.hasData
                                    ? 'v${snap.data!.version}'
                                    : 'v2.5.0';
                                return _SettingsNavRow(
                                  title: 'حول تطبيق سند',
                                  badgeText: versionBadge,
                                  icon: Icons.info_outline_rounded,
                                  onTap: () =>
                                      context.push(RouteNames.aboutLegal),
                                );
                              },
                            ),
                            const SizedBox(height: 22),

                            // Logout Button (#FFDAD6 fill, #93000A text)
                            SanadPrimaryButton(
                              label: 'تسجيل الخروج',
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
                  );
                },
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  final String title;
  final String? badgeText;
  final IconData icon;
  final VoidCallback onTap;

  const _SettingsNavRow({
    required this.title,
    this.badgeText,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.dividerHairline),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primaryBrandNavy, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.bodyDefaultMd.copyWith(
                    color: AppColors.textPrimaryInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softBlueContainer,
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusPill),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          badgeText!,
                          maxLines: 1,
                          softWrap: false,
                          style: AppTypography.captionNavXs.copyWith(
                            color: AppColors.deepMedicalBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMutedCaption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsToggleRow({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppTypography.bodyDefaultMd.copyWith(
              color: AppColors.textPrimaryInk,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: AppColors.interactiveMedicalBlue,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
