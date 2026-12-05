import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../../../health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import '../bloc/caregiver_portal_bloc.dart';
import '../bloc/healthcare_chat_bloc.dart';

/// Screen 43 — Caregiver Home & Multi-Patient Switcher (`اللوحة الرئيسية للمرافق ومبدّل المرضى` — `SANAD_15`).
class CaregiverHomeScreen extends StatefulWidget {
  const CaregiverHomeScreen({super.key});

  @override
  State<CaregiverHomeScreen> createState() => _CaregiverHomeScreenState();
}

class _CaregiverHomeScreenState extends State<CaregiverHomeScreen> {
  void _syncPatientScope(String? patientUuid) {
    if (patientUuid == null || patientUuid.isEmpty) return;
    SanadServiceLocator.currentActivePatientId = patientUuid;
    try {
      context.read<MedicationsBloc>().add(const MedicationsHydrationRequested());
    } catch (_) {}
    try {
      context
          .read<HealthVitalsBloc>()
          .add(const HealthVitalsHydrationRequested());
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CaregiverPortalBloc>().add(const CaregiverHydrationRequested());
      final active = context.read<CaregiverPortalBloc>().state.activeSenior;
      if (active != null) {
        _syncPatientScope(active.backendUuid);
      }
      try {
        context
            .read<HealthcareChatBloc>()
            .add(const ChatInboxHydrationRequested());
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocConsumer<CaregiverPortalBloc, CaregiverPortalState>(
          listenWhen: (p, c) =>
              p.activeSeniorId != c.activeSeniorId ||
              (p.feedbackNonce != c.feedbackNonce && c.feedbackAr != null),
          listener: (context, state) {
            final senior = state.activeSenior;
            if (senior != null) {
              _syncPatientScope(senior.backendUuid);
            }
            if (state.feedbackAr != null) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(state.feedbackAr!),
                    backgroundColor: AppColors.primaryBrandNavy,
                  ),
                );
            }
          },
          builder: (context, state) {
            final authState = context.watch<AuthSessionBloc>().state;
            final caregiverName =
                (authState.userFullName?.trim().isNotEmpty ?? false)
                    ? authState.userFullName!.trim()
                    : 'المرافق العائلي';
            final senior = state.activeSenior;
            final ratio = senior == null || senior.totalDoses == 0
                ? 0.0
                : (senior.completedDoses / senior.totalDoses).clamp(0.0, 1.0);

            String? nextDoseId;
            try {
              nextDoseId = context
                  .watch<MedicationsBloc>()
                  .state
                  .nextActionableDose
                  ?.id;
            } catch (_) {}

            ChatRoomSummary? doctorRoom;
            try {
              final chatRooms = context.watch<HealthcareChatBloc>().state.rooms;
              doctorRoom =
                  chatRooms.where((r) => r.accentKind == 'DOCTOR').firstOrNull;
            } catch (_) {}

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
                  // Top Bar: Caregiver Greeting + Logout
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'بوابة المرافق العائلي',
                            style: AppTypography.captionNavXs.copyWith(
                              color: AppColors.interactiveMedicalBlue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'مرحباً، $caregiverName',
                            style: AppTypography.titlePageMd,
                          ),
                        ],
                      ),
                      IconButton(
                        tooltip: 'تسجيل الخروج',
                        onPressed: () {
                          try {
                            context
                                .read<AuthSessionBloc>()
                                .add(const AuthLogoutRequested());
                          } catch (_) {}
                          context.go(RouteNames.login);
                        },
                        icon: const Icon(Icons.logout_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (senior == null) ...[
                    SanadStatusCard(
                      rightAccentColor: AppColors.sanadWarmGold,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'لا يوجد مريض مرتبط بحسابك حالياً',
                            style: AppTypography.titleSectionSm,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'امسح رمز QR الخاص بالمريض أو أدخل معرّف سند لمتابعة التزامه بالأدوية والقياسات وتنبيهات الطوارئ مباشرة.',
                            style: AppTypography.bodyDefaultMd,
                          ),
                          const SizedBox(height: 14),
                          SanadPrimaryButton(
                            label: 'ربط مريض جديد عبر مسح QR',
                            leadingIcon: Icons.qr_code_scanner_rounded,
                            onPressed: () =>
                                context.push(RouteNames.careCircleQrScan),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.push(RouteNames.careCircleList),
                            icon: const Icon(Icons.group_add_rounded),
                            label: const Text('فتح دليل دائرة الرعاية'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SanadPrimaryButton(
                      label: 'رسائل الرعاية الصحية',
                      leadingIcon: Icons.chat_rounded,
                      onPressed: () => context.push(RouteNames.chatRooms),
                    ),
                  ] else ...[
                    // CaregiverPatientSwitcherBar
                    SanadCalmEntrance(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppColors.heroNavyGradient,
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusHero),
                        boxShadow: AppDimensions.heroElevatedShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'المريض النشط تحت رعايتك (${senior.ageYears > 0 ? '${senior.ageYears} سنة • ' : ''}${senior.publicCode})',
                            style: AppTypography.captionNavXs.copyWith(
                              color: AppColors.sanadWarmGold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            senior.nameAr,
                          style: AppTypography.titleSectionSm.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedContainer(
                          duration: SanadMotion.durationOf(
                            context,
                            SanadMotion.stateChange,
                          ),
                          curve: SanadMotion.standardCurve,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: senior.isOnline
                                ? AppColors.softGreenContainer
                                : AppColors.softAmberBadge,
                            borderRadius:
                                BorderRadius.circular(AppDimensions.radiusPill),
                          ),
                          child: Text(
                            senior.syncLabelAr,
                            style: AppTypography.captionNavXs.copyWith(
                              color: senior.isOnline
                                  ? AppColors.onGreenDark
                                  : AppColors.onAmberDeep,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in state.linkedSeniors)
                              ChoiceChip(
                                label: Text(p.nameAr),
                                selected: p.id == state.activeSeniorId,
                                selectedColor: AppColors.sanadWarmGold,
                                onSelected: (_) => context
                                    .read<CaregiverPortalBloc>()
                                    .add(CaregiverPatientSwitched(p.id)),
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.qr_code_rounded, size: 16),
                              label: const Text('+ ربط مسن جديد عبر QR'),
                              onPressed: () =>
                                  context.push(RouteNames.careCircleQrScan),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(
                    height: AppDimensions.sectionVerticalSpacing,
                  ),

                  // Today's Care Snapshot
                  SanadCalmEntrance(
                    delay: SanadMotion.staggerStep,
                    child: SanadStatusCard(
                      rightAccentColor: AppColors.sanadWarmGold,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'ملخص الاطمئنان اليومي للأدوية',
                          style: AppTypography.titleSectionSm,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${senior.completedDoses} من ${senior.totalDoses} جرعات مكتملة (${(ratio * 100).round()}٪)',
                          style: AppTypography.bodyEmphasizedLg,
                        ),
                        const SizedBox(height: 8),
                        SanadAnimatedProgressBar(
                          value: ratio,
                          trackColor: AppColors.surfaceContainerMid,
                          fillColor: AppColors.clinicalStableGreen,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () => context.push(
                                '/caregiver/missed-dose-alert/${nextDoseId != null && nextDoseId.isNotEmpty ? nextDoseId : 'active'}',
                              ),
                              icon: const Icon(
                                Icons.notification_important_rounded,
                                size: 18,
                              ),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('فحص تنبيه الجرعة الفائتة'),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.push(RouteNames.addMedication),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('إضافة / تعديل دواء عن بُعد'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(height: 16),

                  // Parent Vitals Summary
                  SanadStatusCard(
                    rightAccentColor: AppColors.interactiveMedicalBlue,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'آخر القياسات الحيوية المسجلة',
                          style: AppTypography.titleSectionSm,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'ضغط الدم المسجل: ${senior.latestBpLabel}',
                          style: AppTypography.bodyDefaultMd.copyWith(
                            color: AppColors.textPrimaryInk,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () =>
                              context.push(RouteNames.patientHealthRecord),
                          icon: const Icon(Icons.picture_as_pdf_rounded),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('عرض السجل الصحي الكامل وتصدير PDF'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quick Emergency & Communication Actions
                  SanadPrimaryButton(
                    label: 'فتح خريطة تتبع الطوارئ الحية (CallKit SOS)',
                    leadingIcon: Icons.emergency_share_rounded,
                    backgroundColor: AppColors.emergencyCrimson,
                    onPressed: () =>
                        context.push('/caregiver/sos-live-map/active'),
                  ),
                  const SizedBox(height: 10),
                  SanadPrimaryButton(
                    label: doctorRoom != null
                        ? 'محادثة الطبيب المعالج (${doctorRoom.participantNameAr})'
                        : 'رسائل الرعاية الصحية والتواصل',
                    leadingIcon: Icons.chat_rounded,
                    onPressed: () => context.push(
                      doctorRoom != null
                          ? '/chat/rooms/${doctorRoom.roomId}'
                          : RouteNames.chatRooms,
                    ),
                  ),
                ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
