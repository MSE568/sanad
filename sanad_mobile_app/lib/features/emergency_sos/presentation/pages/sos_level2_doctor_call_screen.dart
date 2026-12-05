import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/emergency_sos_bloc.dart';
import 'sos_selector_hub_screen.dart';

/// Screen 05 — Level 2 Emergency: Urgent Doctor Consultation (`المستوى الثاني: استشارة عاجلة` — Figma Node `2001:3534`).
class SosLevel2DoctorCallScreen extends StatelessWidget {
  const SosLevel2DoctorCallScreen({super.key});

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
                (!prev.doctorAutoEscalatedToFamily &&
                    curr.doctorAutoEscalatedToFamily) ||
                (prev.lastStatusMessageAr != curr.lastStatusMessageAr &&
                    curr.lastStatusMessageAr != null),
            listener: (context, sosState) {
              if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
              if (sosState.doctorAutoEscalatedToFamily) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      sosState.lastStatusMessageAr ??
                          'تم التصعيد التلقائي إلى المرافق العائلي بعد ٣٠ ثانية.',
                    ),
                    backgroundColor: AppColors.emergencyCrimson,
                  ),
                );
                context.go(RouteNames.sosLevel3Family);
              } else if (sosState.lastStatusMessageAr != null) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(sosState.lastStatusMessageAr!),
                      backgroundColor: AppColors.primaryBrandNavy,
                    ),
                  );
              }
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
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softBlueContainer,
                          borderRadius:
                              BorderRadius.circular(AppDimensions.radiusPill),
                        ),
                        child: Text(
                          '• المستوى الثاني: استشارة عاجلة',
                          style: AppTypography.captionNavXs.copyWith(
                            color: AppColors.deepMedicalBlue,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softGreenContainer,
                          borderRadius:
                              BorderRadius.circular(AppDimensions.radiusPill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.lock_rounded,
                              size: 14,
                              color: AppColors.onGreenDark,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'اتصال آمن',
                              style: AppTypography.captionNavXs.copyWith(
                                color: AppColors.onGreenDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Doctor Profile Card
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
                              active: !sosState.doctorAutoEscalatedToFamily,
                              color: AppColors.interactiveMedicalBlue,
                              size: 92,
                              maxScale: 1.24,
                              duration: SanadMotion.emergencyBeaconPulse,
                              child: Container(
                                width: 92,
                                height: 92,
                                decoration: const BoxDecoration(
                                  color: AppColors.softBlueContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.medical_information_rounded,
                                  color: AppColors.primaryBrandNavy,
                                  size: 46,
                                ),
                              ),
                            ),
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.interactiveMedicalBlue,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 18,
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
                            final linkedDoc = directory
                                .where((e) =>
                                    e.roleCategory == 'DOCTOR' && e.isConnected)
                                .firstOrNull;
                            final doctorChoices = directory
                                .where((e) =>
                                    e.roleCategory == 'DOCTOR' &&
                                    e.phone.trim().isNotEmpty)
                                .toList();
                            final doc = linkedDoc ?? doctorChoices.firstOrNull;
                            final resolvedName =
                                (sosState.targetContactNameAr?.isNotEmpty == true)
                                    ? sosState.targetContactNameAr!
                                    : (doc?.nameAr ?? 'الطبيب المعالج المناوب');
                            final resolvedPhone =
                                (sosState.targetContactPhone?.isNotEmpty == true)
                                    ? sosState.targetContactPhone!
                                    : (doc?.phone.trim() ?? '');
                            return Column(
                              children: [
                                Text(
                                  resolvedName,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.titlePageMd,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  doc != null
                                      ? 'طبيبك الخاص — ${doc.subtitleAr}'
                                      : 'الاستشارة الطبية العاجلة مع الطبيب المطلوب',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                if (resolvedPhone.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    resolvedPhone,
                                    textDirection: TextDirection.ltr,
                                    textAlign: TextAlign.center,
                                    style: AppTypography.labelBadgeSm.copyWith(
                                      color: AppColors.interactiveMedicalBlue,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (resolvedPhone.isNotEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () => ctx
                                            .read<EmergencySosBloc>()
                                            .add(
                                              SosDialDirectRequested(
                                                resolvedPhone,
                                                targetNameAr: resolvedName,
                                              ),
                                            ),
                                        icon: const Icon(
                                          Icons.phone_in_talk_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('اتصال مباشر بالطبيب'),
                                      ),
                                    if (doctorChoices.length > 1 ||
                                        (resolvedPhone.isEmpty &&
                                            doctorChoices.isNotEmpty))
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final picked =
                                              await showSosContactPickerSheet(
                                            ctx,
                                            title: 'اختر الطبيب للاتصال المباشر',
                                            contacts: doctorChoices,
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
                                          Icons.person_search_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('اختيار طبيب للاتصال'),
                                      ),
                                    if (resolvedPhone.isEmpty &&
                                        doctorChoices.isEmpty)
                                      OutlinedButton.icon(
                                        onPressed: () => ctx
                                            .push(RouteNames.careCircleList),
                                        icon: const Icon(
                                          Icons.person_add_alt_1_rounded,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'ربط طبيب في دائرة الرعاية',
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius:
                                BorderRadius.circular(AppDimensions.radiusPill),
                          ),
                          child: Text(
                            'جارٍ الاتصال بالطبيب... • ${sosState.formattedCallDuration} (التصعيد التلقائي خلال ${sosState.doctorEscalationRemainingSeconds} ث)',
                            textAlign: TextAlign.center,
                            style: AppTypography.labelBadgeSm.copyWith(
                              color: AppColors.interactiveMedicalBlue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceWhite,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusCard),
                      border: Border.all(
                        color: AppColors.dividerHairline,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.record_voice_over_rounded,
                          color: AppColors.interactiveMedicalBlue,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'موافقة توثيق المكالمة (قانون 151/2020)',
                                style: AppTypography.labelBadgeSm.copyWith(
                                  color: AppColors.primaryBrandNavy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                sosState.recordingConsentGranted
                                    ? 'تم تفعيل التسجيل الطبي المشفر بموافقتك الصريحة.'
                                    : 'التسجيل متوقف افتراضياً ولا يبدأ إلا بعد موافقة الطرفين.',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.textBodySecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: sosState.recordingConsentGranted,
                          activeThumbColor: AppColors.primaryBrandNavy,
                          onChanged: (_) => context
                              .read<EmergencySosBloc>()
                              .add(const SosRecordingConsentToggled()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 3 Control Tiles
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _CallControlTile(
                            label: sosState.speakerEnabled
                                ? 'مكبر الصوت (مفعل)'
                                : 'مكبر الصوت',
                            icon: Icons.volume_up_rounded,
                            highlighted: sosState.speakerEnabled,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosSpeakerToggled()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CallControlTile(
                            label: 'كتم الصوت',
                            icon: sosState.micMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            highlighted: sosState.micMuted,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosMuteToggled()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CallControlTile(
                            label: 'مشاركة السجل',
                            icon: Icons.folder_shared_rounded,
                            highlighted: sosState.medicalRecordShared,
                            onTap: () => context
                                .read<EmergencySosBloc>()
                                .add(const SosRecordSharedToggled()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),

                  // End Call Crimson CTA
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

class _CallControlTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool highlighted;
  final VoidCallback onTap;

  const _CallControlTile({
    required this.label,
    required this.icon,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted
          ? AppColors.skyBlueHighlight.withValues(alpha: 0.25)
          : AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted
                  ? AppColors.skyBlueHighlight
                  : AppColors.dividerHairline,
              width: highlighted ? 1.6 : 1,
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
