import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/bloc/connectivity_bloc/connectivity_bloc.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import '../../../voice_assistant_ai/presentation/bloc/voice_assistant_bloc.dart';
import '../bloc/medications_bloc.dart';
import '../bloc/patient_dashboard_bloc.dart';
import '../bloc/prescription_ocr_bloc.dart';
import '../widgets/sanad_patient_top_bar.dart';

bool _isOfflineMode(BuildContext context) {
  try {
    return !context.read<ConnectivityBloc>().state.isOnline;
  } catch (_) {
    return false;
  }
}

/// Screen 17 — Patient Home Dashboard (`الصفحة الرئيسية للمريض` — Figma Node `2001:2987`).
class PatientHomeScreen extends StatelessWidget {
  const PatientHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<VoiceAssistantBloc, VoiceAssistantState>(
      listenWhen: (prev, curr) => prev.actionNonce != curr.actionNonce,
      listener: (context, voiceState) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (voiceState.detectedIntent == 'TRIGGER_SOS' ||
            voiceState.detectedIntent == 'TRIGGER_EMERGENCY_SOS' ||
            voiceState.detectedIntent == 'EMERGENCY_SOS') {
          context.push(RouteNames.sosHub);
          return;
        }
        if (voiceState.pendingNavigationRoute != null) {
          context.push(voiceState.pendingNavigationRoute!);
        }
        if (voiceState.cloudActionAlreadyExecuted) {
          context
              .read<MedicationsBloc>()
              .add(const MedicationsHydrationRequested());
          context
              .read<PatientDashboardBloc>()
              .add(const DashboardHydrationRequested());
          context
              .read<HealthVitalsBloc>()
              .add(const HealthVitalsHydrationRequested());
          return;
        }
        if (voiceState.pendingLoggedGlucoseMgDl != null) {
          try {
            context.read<HealthVitalsBloc>().add(
                  VitalReadingAdded(
                    glucoseMgDl: voiceState.pendingLoggedGlucoseMgDl,
                    sourceLabelAr: 'المساعد الصوتي',
                    sourceTypeCode: 'VOICE_ASSISTANT',
                  ),
                );
          } catch (_) {}
        }
        if (voiceState.pendingLoggedSystolicBp != null &&
            voiceState.pendingLoggedDiastolicBp != null) {
          try {
            context.read<HealthVitalsBloc>().add(
                  VitalReadingAdded(
                    systolicBp: voiceState.pendingLoggedSystolicBp,
                    diastolicBp: voiceState.pendingLoggedDiastolicBp,
                    sourceLabelAr: 'المساعد الصوتي',
                    sourceTypeCode: 'VOICE_ASSISTANT',
                  ),
                );
          } catch (_) {}
        }
        if (voiceState.pendingDoseConfirmMedId != null) {
          context.read<MedicationsBloc>().add(
                MedicationDoseTaken(voiceState.pendingDoseConfirmMedId!),
              );
        }
        if (voiceState.pendingDoseSnoozeMedId != null) {
          context.read<MedicationsBloc>().add(
                MedicationDoseSnoozed(voiceState.pendingDoseSnoozeMedId!),
              );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        floatingActionButton: FloatingActionButton(
          heroTag: 'patient_home_chat_fab',
          tooltip: 'تواصل مع العائلة أو الطبيب',
          backgroundColor: AppColors.interactiveMedicalBlue,
          foregroundColor: Colors.white,
          onPressed: () => context.push(RouteNames.chatRooms),
          child: const Icon(Icons.forum_rounded),
        ),
        bottomNavigationBar: SanadPatientBottomNavBar(
          currentIndex: 0,
          onTabSelected: (index) {
            if (index != 0) handlePatientBottomTabNavigation(context, index);
          },
          onSosPressed: () => context.push(RouteNames.sosHub),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const SanadPatientTopBar(),
              Expanded(
                child: BlocBuilder<PatientDashboardBloc, PatientDashboardState>(
                  builder: (context, dashState) {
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
                          SanadCalmEntrance(
                            slideOffsetY: 8.0,
                            child: _GreetingCard(
                              onAvatarTap: () =>
                                  context.push(RouteNames.patientProfile),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SanadCalmEntrance(
                            delay: SanadMotion.staggerStep,
                            slideOffsetY: 8.0,
                            child: _ImmediateNextDoseCard(state: dashState),
                          ),
                          const SizedBox(
                            height: AppDimensions.sectionVerticalSpacing,
                          ),
                          SanadCalmEntrance(
                            delay: SanadMotion.staggerStep * 2,
                            slideOffsetY: 8.0,
                            child: const _VoiceAssistantHeroCard(),
                          ),
                          const SizedBox(
                            height: AppDimensions.sectionVerticalSpacing,
                          ),
                          SanadCalmEntrance(
                            delay: SanadMotion.staggerStep * 3,
                            slideOffsetY: 8.0,
                            child: _SmartPrescriptionReaderCard(
                              onScanTap: () async {
                              final picker = ImagePicker();
                              final source = await showModalBottomSheet<ImageSource>(
                                context: context,
                                builder: (sheetCtx) => SafeArea(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ListTile(
                                        leading: const Icon(Icons.camera_alt_rounded),
                                        title: const Text('التقاط صورة بكاميرا الهاتف'),
                                        onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
                                      ),
                                      ListTile(
                                        leading: const Icon(Icons.photo_library_rounded),
                                        title: const Text('اختيار صورة الروشتة من المعرض'),
                                        onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              if (source == null || !context.mounted) return;
                              try {
                                final picked = await picker.pickImage(
                                  source: source,
                                  imageQuality: 85,
                                  maxWidth: 1600,
                                );
                                if (picked == null || !context.mounted) return;
                                context.read<PrescriptionOcrBloc>().add(
                                      OcrImageScanRequested(File(picked.path)),
                                    );
                                context.push('/patient/ocr/review/scan');
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'تعذر فتح الكاميرا أو معرض الصور؛ يرجى التحقق من الأذونات.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                          ),
                          if (dashState.deadLetterCount > 0) ...[
                            const SizedBox(height: 12),
                            SanadStatusCard(
                              rightAccentColor: AppColors.emergencyCrimson,
                              child: Row(
                                children: [
                                  const Icon(Icons.sync_problem_rounded,
                                      color: AppColors.emergencyCrimson),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'يوجد ${dashState.deadLetterCount} عملية متزامنة معلقة تحتاج مراجعتك.',
                                      style: AppTypography.bodyDefaultMd,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
                                        final dls = sl<SanadOfflineFirstRepository>().loadDeadLetters();
                                        for (final d in dls) {
                                          await sl<SanadOfflineFirstRepository>().retryDeadLetter(d.actionId);
                                        }
                                      }
                                      if (context.mounted) {
                                        context.read<PatientDashboardBloc>().add(const DashboardHydrationRequested());
                                      }
                                    },
                                    child: const Text('إعادة المحاولة'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(
                            height: AppDimensions.sectionVerticalSpacing,
                          ),
                          _QuickActionsSection(
                            onHealthRecordTap: () =>
                                context.go(RouteNames.patientHealthRecord),
                            onSosHelpTap: () => context.push(RouteNames.sosHub),
                          ),
                          const SizedBox(
                            height: AppDimensions.sectionVerticalSpacing,
                          ),
                          _DailyHabitsSection(state: dashState),
                        ],
                      ),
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

class _GreetingCard extends StatelessWidget {
  final VoidCallback onAvatarTap;

  const _GreetingCard({required this.onAvatarTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
        boxShadow: AppDimensions.cardAmbientShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onAvatarTap,
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.sanadWarmGold, width: 2.5),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/illustrations/m3/s17_home_692e1.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const ColoredBox(
                    color: AppColors.softBlueContainer,
                    child: Icon(
                      Icons.person_rounded,
                      color: AppColors.primaryBrandNavy,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مرحبًا${_patientFirstName(context)}',
                  style: AppTypography.titlePageMd,
                ),
                const SizedBox(height: 2),
                Text(
                  'إزاي نقدر نساعدك النهارده؟',
                  style: AppTypography.bodyDefaultMd,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('اليوم', style: AppTypography.captionNavXs),
                Text(
                  _formatCurrentTimeAr(),
                  style: AppTypography.labelBadgeSm.copyWith(
                    color: AppColors.primaryBrandNavy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _patientFirstName(BuildContext context) {
  try {
    final full = context.watch<AuthSessionBloc>().state.userFullName ?? '';
    final trimmed = full.trim();
    if (trimmed.isNotEmpty) {
      return ' يا ${trimmed.split(' ').first}';
    }
  } catch (_) {}
  return '';
}

String _formatCurrentTimeAr() {
  final now = DateTime.now();
  final isPm = now.hour >= 12;
  final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
  final mm = now.minute.toString().padLeft(2, '0');
  return '$h12:$mm ${isPm ? "م" : "ص"}';
}

class _ImmediateNextDoseCard extends StatelessWidget {
  final PatientDashboardState state;

  const _ImmediateNextDoseCard({required this.state});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MedicationsBloc, MedicationsState>(
      builder: (context, medState) {
        final hasAnyMeds = medState.items.isNotEmpty;
        final activeMeds = medState.items.where((m) => !m.isPaused).toList();
        final allPaused = hasAnyMeds && activeMeds.isEmpty;
        final nextMed = medState.nextActionableDose;
        final isTaken = activeMeds.isNotEmpty && nextMed == null;
        final isSnoozed = nextMed?.doseStatus == 'SNOOZED_15M';
        final displayTitle = !hasAnyMeds
            ? 'لا توجد أدوية مسجلة بعد'
            : (allPaused
                ? 'جميع الأدوية متوقفة مؤقتاً'
                : (nextMed?.tradeNameAr ?? 'أتممت جميع جرعات اليوم بنجاح!'));
        final displayInstructions = !hasAnyMeds
            ? 'أضف دواءك الأول يدوياً أو بتصوير الروشتة لتفعيل التنبيهات'
            : (allPaused
                ? 'يمكنك استئناف تنبيهات أدويتك في أي وقت من صفحة أدويتي'
                : (nextMed != null
                    ? '${nextMed.frequencyAr} • ${nextMed.mealTimingAr}'
                    : 'تغطية ١٠٠٪ لجرعات اليوم (${medState.completedDosesCount}/${activeMeds.length})'));
        final displayTime = !hasAnyMeds
            ? 'بانتظار الإضافة'
            : (allPaused
                ? 'متوقف مؤقتاً'
                : (nextMed == null
                    ? 'مكتمل اليوم'
                    : (isSnoozed
                        ? '${nextMed.scheduledTimeAr} (مؤجل ١٥ د)'
                        : nextMed.scheduledTimeAr)));

        return SanadStatusCard(
          rightAccentColor: isTaken
              ? AppColors.clinicalStableGreen
              : AppColors.sanadWarmGold,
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
                          : AppColors.softAmberBadge,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusPill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: SanadMotion.durationOf(
                            context,
                            SanadMotion.stateChange,
                          ),
                          child: Icon(
                            isTaken
                                ? Icons.check_circle_rounded
                                : Icons.notifications_active_rounded,
                            key: ValueKey('dose_icon_$isTaken'),
                            size: 16,
                            color: isTaken
                                ? AppColors.onGreenDark
                                : AppColors.onAmberDeep,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            isTaken
                                ? 'تم تناول جميع جرعات اليوم'
                                : (isSnoozed
                                    ? 'مؤجل لمدة ١٥ دقيقة'
                                    : 'الجرعة القادمة الآن'),
                            style: AppTypography.labelBadgeSm.copyWith(
                              color: isTaken
                                  ? AppColors.onGreenDark
                                  : AppColors.onAmberDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 17,
                        color: AppColors.interactiveMedicalBlue,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          displayTime,
                          style: AppTypography.bodyEmphasizedLg.copyWith(
                            color: AppColors.interactiveMedicalBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: nextMed != null
                    ? () => context.push('/patient/medications/${nextMed.id}')
                    : () => context.go(RouteNames.patientMedications),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.warmCreamSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isTaken
                            ? Icons.task_alt_rounded
                            : Icons.medication_liquid_rounded,
                        color: isTaken
                            ? AppColors.clinicalStableGreen
                            : AppColors.onAmberDark,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayTitle,
                            style: AppTypography.titleSectionSm,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            displayInstructions,
                            style: AppTypography.bodyDefaultMd,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (nextMed != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 50),
                        child: ElevatedButton(
                          onPressed: () {
                            context.read<MedicationsBloc>().add(
                                  MedicationDoseTaken(nextMed.id),
                                );
                            context
                                .read<PatientDashboardBloc>()
                                .add(const DashboardHydrationRequested());
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBrandNavy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.check_rounded, size: 20),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'تم تناول الدواء',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 50),
                        child: OutlinedButton(
                          onPressed: () {
                            context.read<MedicationsBloc>().add(
                                  MedicationDoseSnoozed(nextMed.id),
                                );
                            context
                                .read<PatientDashboardBloc>()
                                .add(const DashboardHydrationRequested());
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryBrandNavy,
                            side:
                                const BorderSide(color: AppColors.borderOutline),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.snooze_rounded, size: 18),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'أجّل التذكير',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: AppColors.primaryBrandNavy,
                                    fontWeight: FontWeight.w700,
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
              ],
            ],
          ),
        );
      },
    );
  }
}

class _VoiceAssistantHeroCard extends StatelessWidget {
  const _VoiceAssistantHeroCard();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VoiceAssistantBloc, VoiceAssistantState>(
      builder: (context, voiceState) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppColors.heroNavyGradient,
            borderRadius: BorderRadius.circular(AppDimensions.radiusHero),
            boxShadow: AppDimensions.heroElevatedShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusPill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.graphic_eq_rounded,
                          color: AppColors.sanadWarmGold,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'مساعدك الصوتي',
                          style: AppTypography.captionNavXs.copyWith(
                            color: AppColors.sanadWarmGold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'اتكلم مع سند',
                style: AppTypography.headlineScreenLg.copyWith(
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'اسأل عن مواعيد علاجك، استفسر عن صحتك، أو اطلب المساعدة في أي وقت بصوتك مباشرة.',
                style: AppTypography.bodyDefaultMd.copyWith(
                  color: AppColors.softBlueContainer,
                ),
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: ElevatedButton(
                  onPressed: () => context.read<VoiceAssistantBloc>().add(
                        VoiceMicToggled(isOfflineMode: _isOfflineMode(context)),
                      ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: voiceState.isListening
                        ? AppColors.emergencyRedBright
                        : AppColors.sanadWarmGold,
                    foregroundColor: voiceState.isListening
                        ? Colors.white
                        : AppColors.onAmberInk,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusButton),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SanadPulseRing(
                        active: voiceState.isListening,
                        color: Colors.white,
                        size: 28,
                        maxScale: 1.35,
                        duration: SanadMotion.voiceListeningPulse,
                        child: Icon(
                          voiceState.isListening
                              ? Icons.hearing_rounded
                              : Icons.mic_rounded,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          voiceState.isListening
                              ? 'سند يستمع إليك... اضغط للإرسال'
                              : 'اضغط واتكلم',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyEmphasizedLg.copyWith(
                            color: voiceState.isListening
                                ? Colors.white
                                : AppColors.onAmberInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _VoiceSuggestionChip(
                    label: '"امتى ميعاد دوا الضغط؟"',
                    onTap: () => context.read<VoiceAssistantBloc>().add(
                          VoicePromptChipTapped(
                            'امتى ميعاد دوا الضغط؟',
                            isOfflineMode: _isOfflineMode(context),
                          ),
                        ),
                  ),
                  _VoiceSuggestionChip(
                    label: '"سجل قراءة السكر 125"',
                    onTap: () => context.read<VoiceAssistantBloc>().add(
                          VoicePromptChipTapped(
                            'سجل قراءة السكر 125',
                            isOfflineMode: _isOfflineMode(context),
                          ),
                        ),
                  ),
                ],
              ),
              AnimatedSwitcher(
                duration: SanadMotion.durationOf(
                  context,
                  SanadMotion.stateChange,
                ),
                switchInCurve: SanadMotion.standardCurve,
                switchOutCurve: SanadMotion.exitCurve,
                child: voiceState.lastSpokenReplyAr != null
                    ? Padding(
                        key: ValueKey('hero_reply_${voiceState.lastSpokenReplyAr}'),
                        padding: const EdgeInsets.only(top: 14),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.sanadWarmGold
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.volume_up_rounded,
                                color: AppColors.sanadWarmGold,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  voiceState.lastSpokenReplyAr!,
                                  style: AppTypography.labelBadgeSm.copyWith(
                                    color: Colors.white,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VoiceSuggestionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _VoiceSuggestionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Text(
          label,
          style: AppTypography.captionNavXs.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}

class _SmartPrescriptionReaderCard extends StatelessWidget {
  final VoidCallback onScanTap;

  const _SmartPrescriptionReaderCard({required this.onScanTap});

  @override
  Widget build(BuildContext context) {
    return SanadStatusCard(
      rightAccentColor: AppColors.interactiveMedicalBlue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.softBlueContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: SvgPicture.asset(
                    'assets/illustrations/m3/s17_home_650c1.svg',
                    placeholderBuilder: (_) => const Icon(
                      Icons.document_scanner_rounded,
                      color: AppColors.interactiveMedicalBlue,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softBlueContainer,
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusPill),
                      ),
                      child: Text(
                        'جديد ذكي',
                        style: AppTypography.captionNavXs.copyWith(
                          color: AppColors.deepMedicalBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('قراءة الروشتة', style: AppTypography.titleSectionSm),
                    const SizedBox(height: 4),
                    Text(
                      'صوّر الروشتة أو الدواء وخلي سند يقرأ المعلومات ليك.',
                      style: AppTypography.bodyDefaultMd,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SanadPrimaryButton(
            label: 'تصوير الروشتة',
            leadingIcon: Icons.camera_alt_rounded,
            backgroundColor: AppColors.interactiveMedicalBlue,
            onPressed: onScanTap,
          ),
        ],
      ),
    );
  }
}

class _QuickActionsSection extends StatelessWidget {
  final VoidCallback onHealthRecordTap;
  final VoidCallback onSosHelpTap;

  const _QuickActionsSection({
    required this.onHealthRecordTap,
    required this.onSosHelpTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('إجراءات سريعة', style: AppTypography.titleSectionSm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerMid,
                borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
              ),
              child: Text('وصول فوري', style: AppTypography.captionNavXs),
            ),
          ],
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _QuickActionTile(
                  title: 'سجلي الصحي',
                  subtitle: 'القراءات والملاحظات',
                  icon: Icons.monitor_heart_rounded,
                  iconBg: AppColors.softBlueContainer,
                  iconColor: AppColors.interactiveMedicalBlue,
                  cardBg: AppColors.cardSurfaceWhite,
                  borderColor: AppColors.dividerHairline,
                  onTap: onHealthRecordTap,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickActionTile(
                  title: 'طلب مساعدة',
                  subtitle: 'التواصل وقت الطوارئ',
                  icon: Icons.emergency_share_rounded,
                  iconBg: AppColors.softRoseContainer,
                  iconColor: AppColors.emergencyCrimson,
                  cardBg: const Color(0xFFFFF8F7),
                  borderColor:
                      AppColors.emergencyCrimson.withValues(alpha: 0.35),
                  onTap: onSosHelpTap,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color cardBg;
  final Color borderColor;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.cardBg,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
            border: Border.all(color: borderColor),
            boxShadow: AppDimensions.cardAmbientShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(height: 12),
              Text(title, style: AppTypography.bodyEmphasizedLg),
              const SizedBox(height: 4),
              Text(subtitle, style: AppTypography.labelBadgeSm),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyHabitsSection extends StatelessWidget {
  final PatientDashboardState state;

  const _DailyHabitsSection({required this.state});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('اقتراحات ليومك', style: AppTypography.titleSectionSm),
        const SizedBox(height: 4),
        Text(
          'خطوات بسيطة تساعدك تهتم بصحتك',
          style: AppTypography.bodyDefaultMd,
        ),
        const SizedBox(height: 12),
        _HabitRowCard(
          title: 'اشرب مياه',
          subtitle: 'خد استراحة واشرب كوب مياه.',
          icon: Icons.water_drop_rounded,
          completed: state.waterCompleted,
          onTap: () => context
              .read<PatientDashboardBloc>()
              .add(const DashboardRoutineHabitToggled('WATER')),
        ),
        const SizedBox(height: 10),
        _HabitRowCard(
          title: 'وقت للحركة',
          subtitle: 'جرّب تتحرك شوية حسب قدرتك.',
          icon: Icons.directions_walk_rounded,
          completed: state.movementCompleted,
          onTap: () => context
              .read<PatientDashboardBloc>()
              .add(const DashboardRoutineHabitToggled('MOVEMENT')),
        ),
        const SizedBox(height: 10),
        _HabitRowCard(
          title: 'وقت للراحة',
          subtitle: 'خصص وقتًا للراحة خلال يومك.',
          icon: Icons.self_improvement_rounded,
          completed: state.restCompleted,
          onTap: () => context
              .read<PatientDashboardBloc>()
              .add(const DashboardRoutineHabitToggled('REST')),
        ),
      ],
    );
  }
}

class _HabitRowCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool completed;
  final VoidCallback onTap;

  const _HabitRowCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.completed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SanadStatusCard(
      onTap: onTap,
      backgroundColor: completed
          ? const Color(0xFFF3FBF8)
          : AppColors.cardSurfaceWhite,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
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
              color: completed
                  ? AppColors.softGreenContainer
                  : AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: completed
                  ? AppColors.onGreenDark
                  : AppColors.interactiveMedicalBlue,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.bodyEmphasizedLg),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTypography.labelBadgeSm),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: SanadMotion.durationOf(
              context,
              SanadMotion.stateChange,
            ),
            switchInCurve: SanadMotion.standardCurve,
            switchOutCurve: SanadMotion.exitCurve,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Icon(
              completed
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              key: ValueKey('habit_check_$completed'),
              color: completed
                  ? AppColors.clinicalStableGreen
                  : AppColors.borderOutline,
              size: 26,
            ),
          ),
        ],
      ),
    );
  }
}
