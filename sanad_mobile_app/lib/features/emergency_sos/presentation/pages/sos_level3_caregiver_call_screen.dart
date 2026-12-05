import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/emergency_sos_bloc.dart';
import 'sos_selector_hub_screen.dart';

/// Screen 04 — Level 3 Emergency: Family Caregiver Call (`الاتصال بالمرافق` — Figma Node `2001:3612`).
class SosLevel3CaregiverCallScreen extends StatelessWidget {
  const SosLevel3CaregiverCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context
            .read<EmergencySosBloc>()
            .add(const SosCallEnded(cancelFalseAlarm: true));
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RouteNames.patientHome);
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocConsumer<EmergencySosBloc, EmergencySosState>(
          listenWhen: (prev, curr) =>
              prev.lastStatusMessageAr != curr.lastStatusMessageAr &&
              curr.lastStatusMessageAr != null,
          listener: (context, sosState) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(sosState.lastStatusMessageAr!),
                  backgroundColor: AppColors.primaryBrandNavy,
                ),
              );
          },
          builder: (context, sosState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.pageHorizontalMargin,
                18,
                AppDimensions.pageHorizontalMargin,
                32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warmCreamSurface,
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusPill),
                      ),
                      child: Text(
                        '• المستوى الثالث: إشعار واتصال بالعائلة',
                        textAlign: TextAlign.center,
                        style: AppTypography.captionNavXs.copyWith(
                          color: AppColors.onAmberDeep,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'الاتصال بالمرافق',
                    textAlign: TextAlign.center,
                    style: AppTypography.headlineScreenLg,
                  ),
                  const SizedBox(height: 18),

                  // Caregiver Identity Card
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusHero),
                      border: Border.all(color: AppColors.dividerHairline),
                      boxShadow: AppDimensions.cardAmbientShadow,
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.bottomLeft,
                          clipBehavior: Clip.none,
                          children: [
                            SanadPulseRing(
                              active: true,
                              color: AppColors.sanadWarmGold,
                              size: 90,
                              maxScale: 1.22,
                              duration: SanadMotion.emergencyBeaconPulse,
                              child: Container(
                                width: 90,
                                height: 90,
                                decoration: const BoxDecoration(
                                  color: AppColors.warmCreamSurface,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.family_restroom_rounded,
                                  color: AppColors.primaryBrandNavy,
                                  size: 44,
                                ),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: AppColors.interactiveMedicalBlue,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.verified_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Builder(
                          builder: (ctx) {
                            CareCircleQrState? careState;
                            try {
                              careState = ctx.watch<CareCircleQrBloc>().state;
                            } catch (_) {}
                            final directory = careState?.directoryEntries ??
                                const <CareCircleDirectoryEntry>[];
                            final caregiver = directory
                                .where((e) =>
                                    e.roleCategory == 'CAREGIVER' &&
                                    e.isConnected)
                                .firstOrNull;
                            final caregiverChoices = directory
                                .where((e) =>
                                    e.roleCategory == 'CAREGIVER' &&
                                    e.phone.trim().isNotEmpty)
                                .toList();
                            final profile =
                                sl.isRegistered<SanadOfflineFirstRepository>()
                                    ? sl<SanadOfflineFirstRepository>()
                                        .loadCachedUserProfile()
                                    : null;
                            final fallbackPhone =
                                profile?.emergencyContactPhone?.trim() ?? '';
                            final localCgPhone =
                                (caregiver?.phone.trim().isNotEmpty ?? false)
                                    ? caregiver!.phone.trim()
                                    : (caregiverChoices.firstOrNull?.phone
                                            .trim() ??
                                        fallbackPhone);
                            final cgPhone =
                                (sosState.targetContactPhone?.isNotEmpty == true)
                                    ? sosState.targetContactPhone!
                                    : localCgPhone;
                            final cgName =
                                (sosState.targetContactNameAr?.isNotEmpty == true)
                                    ? sosState.targetContactNameAr!
                                    : (caregiver?.nameAr ??
                                        profile?.emergencyContactName ??
                                        'المرافق العائلي المرتبط');
                            return Column(
                              children: [
                                Text(
                                  cgName,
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
                                    color: AppColors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(
                                      AppDimensions.radiusPill,
                                    ),
                                  ),
                                  child: Text(
                                    caregiver?.subtitleAr.isNotEmpty == true
                                        ? caregiver!.subtitleAr
                                        : 'المرافق المسؤول في دائرة الرعاية',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: AppColors.textPrimaryInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (cgPhone.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    cgPhone,
                                    textDirection: TextDirection.ltr,
                                    textAlign: TextAlign.center,
                                    style: AppTypography.labelBadgeSm.copyWith(
                                      color: AppColors.interactiveMedicalBlue,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Text(
                                  '• جارٍ الاتصال بالمرافق... (${sosState.formattedCallDuration})',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: AppColors.interactiveMedicalBlue,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (cgPhone.isNotEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () => ctx
                                            .read<EmergencySosBloc>()
                                            .add(
                                              SosDialDirectRequested(
                                                cgPhone,
                                                targetNameAr: cgName,
                                              ),
                                            ),
                                        icon: const Icon(
                                          Icons.phone_in_talk_rounded,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'اتصال هاتفي مباشر بالمرافق',
                                        ),
                                      ),
                                    if (caregiverChoices.length > 1)
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final picked =
                                              await showSosContactPickerSheet(
                                            ctx,
                                            title: 'اختر فرد العائلة للاتصال',
                                            contacts: caregiverChoices,
                                          );
                                          if (picked == null || !ctx.mounted) {
                                            return;
                                          }
                                          ctx.read<EmergencySosBloc>().add(
                                                SosDialDirectRequested(
                                                  picked.phone,
                                                  targetNameAr: picked.nameAr,
                                                ),
                                              );
                                        },
                                        icon: const Icon(
                                          Icons.group_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('اختيار فرد آخر'),
                                      ),
                                    if (cgPhone.isEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () => ctx
                                            .push(RouteNames.careCircleList),
                                        icon: const Icon(
                                          Icons.person_add_alt_1_rounded,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'إضافة رقم عائلي للطوارئ',
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 3-Tile Action Row
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _CaregiverActionTile(
                            label: 'مكبر الصوت',
                            icon: Icons.volume_up_rounded,
                            active: sosState.speakerEnabled,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosSpeakerToggled()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CaregiverActionTile(
                            label: sosState.fallbackSmsDispatched
                                ? 'تم إرسال SMS ✓'
                                : 'إرسال SMS بديل',
                            icon: Icons.sms_rounded,
                            active: sosState.fallbackSmsDispatched,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosFallbackSmsSent()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CaregiverActionTile(
                            label: 'تتبع الموقع •',
                            icon: Icons.my_location_rounded,
                            active: true,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosOpenMapsRequested()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),

                  // Full-width #BA1A1A red pill CTA `إنهاء الاتصال`
                  SanadPrimaryButton(
                    label: 'إنهاء الاتصال',
                    leadingIcon: Icons.call_end_rounded,
                    backgroundColor: AppColors.emergencyCrimson,
                    onPressed: () {
                      context
                          .read<EmergencySosBloc>()
                          .add(const SosCallEnded());
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(RouteNames.patientHome);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      context
                          .read<EmergencySosBloc>()
                          .add(const SosCallEnded(cancelFalseAlarm: true));
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(RouteNames.patientHome);
                      }
                    },
                    child: Text(
                      'إلغاء النداء (ضغط بالخطأ)',
                      style: AppTypography.labelBadgeSm.copyWith(
                        color: AppColors.textBodySecondary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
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

class _CaregiverActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _CaregiverActionTile({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.softBlueContainer : AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active
                  ? AppColors.interactiveMedicalBlue
                  : AppColors.dividerHairline,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppColors.primaryBrandNavy, size: 24),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.captionNavXs.copyWith(
                  color: AppColors.primaryBrandNavy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
