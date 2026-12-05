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
import '../bloc/profile_settings_bloc.dart';

/// Screen 09 — Patient Personal Profile & Medical QR (`الملف الشخصي` — Figma Node `2001:4121`).
class PatientProfileScreen extends StatefulWidget {
  const PatientProfileScreen({super.key});

  @override
  State<PatientProfileScreen> createState() => _PatientProfileScreenState();
}

class _PatientProfileScreenState extends State<PatientProfileScreen> {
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

    final connectedCaregiver = (qrState?.directoryEntries ?? const [])
        .where((e) => e.roleCategory == 'CAREGIVER' && e.isConnected)
        .firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'الملف الشخصي'),
            Expanded(
              child: BlocBuilder<ProfileSettingsBloc, ProfileSettingsState>(
                builder: (context, state) {
                  final fullName = state.fullNameAr.trim().isNotEmpty
                      ? state.fullNameAr.trim()
                      : (authState.userFullName ?? 'مستخدم سند');
                  final publicCode = state.publicSanadCode.trim().isNotEmpty
                      ? state.publicSanadCode.trim()
                      : (authState.publicSanadCode ?? '');
                  final qrPayload = (qrState?.activeQrToken?.isNotEmpty ?? false)
                      ? qrState!.activeQrToken!
                      : (publicCode.isNotEmpty
                          ? 'sanad://patient/$publicCode'
                          : 'SANAD-PENDING');
                  final phoneVal = state.phone.trim().isNotEmpty
                      ? state.phone.trim()
                      : (authState.userPhoneE164 ?? 'غير مسجل');
                  final emailVal = state.email.trim().isNotEmpty
                      ? state.email.trim()
                      : 'غير مسجل';
                  final ageBirthLabel = [
                    if (state.birthDateAr.trim().isNotEmpty)
                      state.birthDateAr.trim(),
                    if (state.ageYears > 0) '(${state.ageYears} سنة)',
                  ].join(' ');
                  final bloodLabel = state.bloodType.trim().isNotEmpty
                      ? 'فصيلة الدم ${state.bloodType.trim()}'
                      : 'غير محددة';
                  final personalEmergencyName =
                      state.emergencyContactName.trim();
                  final personalEmergencyPhone =
                      state.emergencyContactPhone.trim();
                  final emergencyContactLabel = connectedCaregiver != null
                      ? '${connectedCaregiver.nameAr}${connectedCaregiver.phone.isNotEmpty ? ' (${connectedCaregiver.phone})' : ''}'
                      : (personalEmergencyName.isNotEmpty ||
                              personalEmergencyPhone.isNotEmpty)
                          ? [
                              if (personalEmergencyName.isNotEmpty)
                                personalEmergencyName,
                              if (personalEmergencyPhone.isNotEmpty)
                                personalEmergencyPhone,
                            ].join(' • ')
                          : 'لم يتم ربط مرافق عائلي بعد';

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.pageHorizontalMargin,
                      8,
                      AppDimensions.pageHorizontalMargin,
                      32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Hero Identity & QR Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurfaceWhite,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusHero,
                            ),
                            border: Border.all(
                              color: AppColors.dividerHairline,
                            ),
                            boxShadow: AppDimensions.cardAmbientShadow,
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const [
                                    AppColors.softBlueContainer,
                                    AppColors.warmCreamSurface,
                                    AppColors.softGreenContainer,
                                    AppColors.softRoseContainer,
                                  ][state.avatarColorIndex.clamp(0, 3)],
                                  border: Border.all(
                                    color: AppColors.primaryBrandNavy,
                                    width: 2,
                                  ),
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/illustrations/m3/s17_home_692e1.png',
                                    width: 78,
                                    height: 78,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                      width: 78,
                                      height: 78,
                                      color: const [
                                        AppColors.softBlueContainer,
                                        AppColors.warmCreamSurface,
                                        AppColors.softGreenContainer,
                                        AppColors.softRoseContainer,
                                      ][state.avatarColorIndex.clamp(0, 3)],
                                      child: const Icon(
                                        Icons.person_rounded,
                                        size: 42,
                                        color: AppColors.primaryBrandNavy,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                fullName,
                                textAlign: TextAlign.center,
                                style: AppTypography.titlePageMd,
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.softBlueContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  publicCode.isNotEmpty
                                      ? 'معرّف سند: $publicCode'
                                      : 'ملف سند الشخصي',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.deepMedicalBlue,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: QrImageView(
                                  data: qrPayload,
                                  size: 132,
                                  backgroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextButton.icon(
                                onPressed: () => context
                                    .read<CareCircleQrBloc>()
                                    .add(const CareQrTokenRequested()),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('تحديث رمز الربط الآمن (RS256)'),
                              ),
                              Text(
                                'رمز الاستجابة السريعة لمشاركة الملف مع الطبيب والمرافق المعتمد فوراً',
                                textAlign: TextAlign.center,
                                style: AppTypography.captionNavXs,
                              ),
                              const SizedBox(height: 16),
                              SanadPrimaryButton(
                                label: 'تعديل الملف الشخصي',
                                leadingIcon: Icons.edit_rounded,
                                onPressed: () =>
                                    context.push(RouteNames.editProfile),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),

                        // Verified Personal Details
                        Container(
                          padding: const EdgeInsets.all(16),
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
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'قسم المعلومات الشخصية',
                                style: AppTypography.titleSectionSm,
                              ),
                              const SizedBox(height: 12),
                              _DetailRow(
                                label: 'الاسم الكامل',
                                value: fullName,
                              ),
                              const Divider(height: 18),
                              _DetailRow(
                                label: 'رقم الهاتف الموثق',
                                value: phoneVal,
                              ),
                              const Divider(height: 18),
                              _DetailRow(
                                label: 'البريد الإلكتروني',
                                value: emailVal,
                              ),
                              if (ageBirthLabel.isNotEmpty) ...[
                                const Divider(height: 18),
                                _DetailRow(
                                  label: 'تاريخ الميلاد والعمر',
                                  value: ageBirthLabel,
                                ),
                              ],
                              const Divider(height: 18),
                              _DetailRow(
                                label: 'فصيلة الدم',
                                value: bloodLabel,
                              ),
                              if (state.addressAr.trim().isNotEmpty) ...[
                                const Divider(height: 18),
                                _DetailRow(
                                  label: 'العنوان للطوارئ',
                                  value: state.addressAr.trim(),
                                ),
                              ],
                              if (state.chronicConditionsAr.isNotEmpty) ...[
                                const Divider(height: 18),
                                _DetailRow(
                                  label: 'الأمراض المزمنة المسجلة',
                                  value: state.chronicConditionsAr.join(' • '),
                                ),
                              ],
                              const Divider(height: 18),
                              _DetailRow(
                                label: 'جهة الاتصال للطوارئ',
                                value: emergencyContactLabel,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.captionNavXs),
        const SizedBox(height: 3),
        Text(value, style: AppTypography.bodyEmphasizedLg),
      ],
    );
  }
}
