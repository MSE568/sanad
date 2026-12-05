import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/medications_bloc.dart';
import '../widgets/sanad_patient_top_bar.dart';

String _formatTodayDateAr() {
  final now = DateTime.now();
  const weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  return '${weekdays[(now.weekday - 1) % 7]}، ${now.day} ${months[now.month - 1]}';
}

/// Screen 16 — My Medications & Daily Schedule (`أدويتي` — Figma Node `2001:2620`).
class MyMedicationsScreen extends StatelessWidget {
  const MyMedicationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: SanadPatientBottomNavBar(
        currentIndex: 1,
        onTabSelected: (index) {
          if (index != 1) handlePatientBottomTabNavigation(context, index);
        },
        onSosPressed: () => context.push(RouteNames.sosHub),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SanadPatientTopBar(),
            Expanded(
              child: BlocConsumer<MedicationsBloc, MedicationsState>(
                listenWhen: (prev, curr) =>
                    prev.feedbackNonce != curr.feedbackNonce &&
                    curr.lastFeedbackAr != null,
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
                builder: (context, medState) {
                  final progress = medState.totalDosesCount == 0
                      ? 0.0
                      : medState.completedDosesCount / medState.totalDosesCount;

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
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'أدويتي',
                                    style: AppTypography.headlineScreenLg,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'تابع مواعيد أدويتك اليومية بكل طمأنينة',
                                    style: AppTypography.bodyDefaultMd,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: ElevatedButton(
                                onPressed: () =>
                                    context.push(RouteNames.addMedication),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryBrandNavy,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.add_rounded, size: 20),
                                    const SizedBox(width: 4),
                                    Text(
                                      'إضافة دواء',
                                      style:
                                          AppTypography.labelBadgeSm.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SanadCalmEntrance(
                          child: _DailyProgressSummaryCard(
                            completed: medState.completedDosesCount,
                            total: medState.totalDosesCount,
                            progress: progress,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SanadCalmEntrance(
                          delay: SanadMotion.staggerStep,
                          child: _VoiceShortcutBanner(
                            onVoiceRecordTap: () async {
                              await context.push(RouteNames.voiceAssistant);
                              if (context.mounted) {
                                context
                                    .read<MedicationsBloc>()
                                    .add(const MedicationsHydrationRequested());
                              }
                            },
                          ),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'الجدول الزمني لليوم',
                              style: AppTypography.titleSectionSm,
                            ),
                            Text(
                              _formatTodayDateAr(),
                              style: AppTypography.labelBadgeSm.copyWith(
                                color: AppColors.textMutedCaption,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (medState.items.isEmpty && !medState.isLoading) ...[
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'لا توجد أدوية مضافة حتى الآن',
                                  style: AppTypography.titleSectionSm,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'أضف دواءك الأول يدوياً أو عبر تصوير الروشتة لبدء جدولة التذكيرات وفحص التداخلات الدوائية.',
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                const SizedBox(height: 14),
                                SanadPrimaryButton(
                                  label: 'إضافة دواء الآن',
                                  leadingIcon: Icons.add_rounded,
                                  onPressed: () =>
                                      context.push(RouteNames.addMedication),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        for (final item in medState.items) ...[
                          _MedicationTimelineCard(item: item),
                          const SizedBox(height: AppDimensions.cardStackGap),
                        ],
                        const SizedBox(height: 8),
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                'صحتك وراحتك هي غايتنا الأولى •',
                                style: AppTypography.labelBadgeSm,
                              ),
                              InkWell(
                                onTap: () =>
                                    _showWeeklyAdherenceBottomSheet(context),
                                child: Text(
                                  'عرض تقرير الالتزام الأسبوعي',
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: AppColors.interactiveMedicalBlue,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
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

  void _showWeeklyAdherenceBottomSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderOutline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'تقرير الالتزام بالأدوية',
                  style: AppTypography.titlePageMd,
                ),
                const SizedBox(height: 8),
                Builder(
                  builder: (_) {
                    final medState = context.read<MedicationsBloc>().state;
                    final authName =
                        context.read<AuthSessionBloc>().state.userFullName ?? '';
                    final firstName = authName.trim().isNotEmpty
                        ? authName.trim().split(' ').first
                        : '';
                    final caregiver = context
                        .read<CareCircleQrBloc>()
                        .state
                        .directoryEntries
                        .where((e) =>
                            e.roleCategory == 'CAREGIVER' && e.isConnected)
                        .firstOrNull;
                    final total = medState.totalDosesCount;
                    final done = medState.completedDosesCount;
                    final pct = total == 0 ? 0 : ((done * 100) / total).round();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.softGreenContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '$pct%',
                                style: AppTypography.displayVitalXl.copyWith(
                                  color: AppColors.onGreenDark,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  total == 0
                                      ? 'لا توجد جرعات مجدولة اليوم بعد.'
                                      : 'أحسنت${firstName.isEmpty ? "" : " يا $firstName"}! تناولت $done من $total جرعة مسجلة اليوم.',
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: AppColors.onGreenDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SanadPrimaryButton(
                          label: caregiver != null
                              ? 'مشاركة التقرير مع ${caregiver.nameAr}'
                              : 'مشاركة تقرير الالتزام',
                          leadingIcon: Icons.share_rounded,
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            SharePlus.instance.share(
                              ShareParams(
                                text:
                                    'تقرير الالتزام الدوائي في سَنَد: تم تناول $done من $total جرعة بنسبة $pct%.',
                              ),
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DailyProgressSummaryCard extends StatelessWidget {
  final int completed;
  final int total;
  final double progress;

  const _DailyProgressSummaryCard({
    required this.completed,
    required this.total,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = (total - completed).clamp(0, total);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
        boxShadow: AppDimensions.cardAmbientShadow,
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
              Text('أدوية اليوم', style: AppTypography.titleSectionSm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softBlueContainer,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  '$completed من $total جرعات',
                  style: AppTypography.labelBadgeSm.copyWith(
                    color: AppColors.deepMedicalBlue,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'أنت تسير بشكل ممتاز! أتممت جرعاتك بانتظام لهذا اليوم.',
            style: AppTypography.bodyDefaultMd,
          ),
          const SizedBox(height: 14),
          SanadAnimatedProgressBar(
            value: progress,
            trackColor: AppColors.surfaceContainerMid,
            fillColor: AppColors.interactiveMedicalBlue,
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'تم تناولها ($completed)',
                style: AppTypography.captionNavXs.copyWith(
                  color: AppColors.onGreenDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'متبقية اليوم ($remaining)',
                style: AppTypography.captionNavXs.copyWith(
                  color: AppColors.interactiveMedicalBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VoiceShortcutBanner extends StatelessWidget {
  final VoidCallback onVoiceRecordTap;

  const _VoiceShortcutBanner({required this.onVoiceRecordTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        onTap: onVoiceRecordTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: AppColors.supportNavyGradient,
            borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mic_rounded,
                  color: AppColors.sanadWarmGold,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مساعد سند الصوتي',
                      style: AppTypography.bodyDefaultMd.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'يمكنك قول: "يا سند سجل دواء الصباح"',
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.sanadWarmGold,
                        decoration: TextDecoration.underline,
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
  }
}

class _MedicationTimelineCard extends StatelessWidget {
  final PatientMedicationItem item;

  const _MedicationTimelineCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final isTaken = item.doseStatus == 'TAKEN';
    final isPending = item.doseStatus == 'PENDING_CONFIRMATION' ||
        item.doseStatus == 'SNOOZED_15M';

    final Color accentColor = isTaken
        ? AppColors.clinicalStableGreen
        : (isPending
            ? AppColors.sanadWarmGold
            : AppColors.interactiveMedicalBlue);

    final String statusBadgeText = item.isPaused
        ? 'متوقف مؤقتاً'
        : (isTaken
            ? 'مكتملة'
            : (isPending ? 'في انتظار التأكيد' : 'الجرعة القادمة'));

    return SanadStatusCard(
      rightAccentColor: accentColor,
      backgroundColor: isTaken
          ? AppColors.surfaceContainerLow
          : AppColors.cardSurfaceWhite,
      onTap: () => context.push('/patient/medications/${item.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              AnimatedContainer(
                duration: SanadMotion.durationOf(
                  context,
                  SanadMotion.stateChange,
                ),
                curve: SanadMotion.standardCurve,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isTaken
                      ? AppColors.softGreenContainer
                      : (isPending
                          ? AppColors.softAmberBadge
                          : AppColors.softBlueContainer),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: AnimatedDefaultTextStyle(
                  duration: SanadMotion.durationOf(
                    context,
                    SanadMotion.stateChange,
                  ),
                  curve: SanadMotion.standardCurve,
                  style: AppTypography.captionNavXs.copyWith(
                    color: isTaken
                        ? AppColors.onGreenDark
                        : (isPending
                            ? AppColors.onAmberDeep
                            : AppColors.deepMedicalBlue),
                    fontWeight: FontWeight.w700,
                  ),
                  child: Text(statusBadgeText),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 16,
                    color: AppColors.textMutedCaption,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      item.scheduledTimeAr,
                      style: AppTypography.labelBadgeSm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBrandNavy,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AnimatedContainer(
                duration: SanadMotion.durationOf(
                  context,
                  SanadMotion.stateChange,
                ),
                curve: SanadMotion.standardCurve,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isTaken
                      ? AppColors.cardSurfaceWhite
                      : AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AnimatedSwitcher(
                  duration: SanadMotion.durationOf(context, SanadMotion.micro),
                  switchInCurve: SanadMotion.standardCurve,
                  switchOutCurve: SanadMotion.exitCurve,
                  child: Icon(
                    isTaken
                        ? Icons.task_alt_rounded
                        : Icons.medication_rounded,
                    key: ValueKey<bool>(isTaken),
                    color: isTaken
                        ? AppColors.clinicalStableGreen
                        : AppColors.primaryBrandNavy,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.tradeNameAr,
                      style: AppTypography.titleSectionSm.copyWith(
                        decoration:
                            isTaken ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${item.frequencyAr} • ${item.mealTimingAr}',
                      style: AppTypography.bodyDefaultMd,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMutedCaption,
              ),
            ],
          ),
          if (isPending && !item.isPaused) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton(
                      onPressed: () => context
                          .read<MedicationsBloc>()
                          .add(MedicationDoseTaken(item.id)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBrandNavy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'تم تناول الدواء',
                        textAlign: TextAlign.center,
                        style: AppTypography.labelBadgeSm.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      onPressed: () => context
                          .read<MedicationsBloc>()
                          .add(MedicationDoseSnoozed(item.id)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryBrandNavy,
                        side: const BorderSide(color: AppColors.borderOutline),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'أجّل التذكير (١٥ دقيقة)',
                        textAlign: TextAlign.center,
                        style: AppTypography.captionNavXs.copyWith(
                          color: AppColors.primaryBrandNavy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (!isTaken) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.volume_up_rounded,
                    size: 18,
                    color: AppColors.interactiveMedicalBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سيتم تذكيرك بالصوت العالي والاهتزاز قبل الموعد بـ ١٥ دقيقة',
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.textBodySecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
