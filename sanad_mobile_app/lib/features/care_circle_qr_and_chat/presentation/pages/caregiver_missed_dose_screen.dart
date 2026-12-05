import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../bloc/caregiver_portal_bloc.dart';
import '../bloc/healthcare_chat_bloc.dart';

/// Screen 45 — Caregiver Smart Missed-Dose Escalation (`شاشة تصعيد الجرعة الفائتة الذكية` — `SANAD_15`).
class CaregiverMissedDoseScreen extends StatefulWidget {
  final String doseLogId;

  const CaregiverMissedDoseScreen({
    super.key,
    this.doseLogId = '',
  });

  @override
  State<CaregiverMissedDoseScreen> createState() =>
      _CaregiverMissedDoseScreenState();
}

class _CaregiverMissedDoseScreenState extends State<CaregiverMissedDoseScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final senior = context.read<CaregiverPortalBloc>().state.activeSenior;
      if (senior != null && senior.backendUuid.isNotEmpty) {
        SanadServiceLocator.currentActivePatientId = senior.backendUuid;
      }
      try {
        context
            .read<MedicationsBloc>()
            .add(const MedicationsHydrationRequested());
      } catch (_) {}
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
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'متابعة الجرعة الفائتة'),
            Expanded(
              child: BlocConsumer<CaregiverPortalBloc, CaregiverPortalState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce && c.feedbackAr != null ||
                    (!p.remoteDoseConfirmed && c.remoteDoseConfirmed),
                listener: (context, state) {
                  if (state.remoteDoseConfirmed) {
                    try {
                      context
                          .read<MedicationsBloc>()
                          .add(const MedicationsHydrationRequested());
                    } catch (_) {}
                  }
                  if (state.feedbackAr != null) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(state.feedbackAr!),
                          backgroundColor: state.remoteDoseConfirmed
                              ? AppColors.onGreenDark
                              : AppColors.primaryBrandNavy,
                        ),
                      );
                  }
                },
                builder: (context, state) {
                  final senior = state.activeSenior;
                  if (senior == null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: SanadStatusCard(
                          rightAccentColor: AppColors.sanadWarmGold,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'لا يوجد مريض محدد للمتابعة',
                                style: AppTypography.titleSectionSm,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'يرجى اختيار المريض المرتبط أو ربط حساب جديد أولاً لمراجعة سجل الجرعات الفائتة.',
                                style: AppTypography.bodyDefaultMd,
                              ),
                              const SizedBox(height: 14),
                              SanadPrimaryButton(
                                label: 'العودة للوحة المرافق',
                                onPressed: () =>
                                    context.go(RouteNames.caregiverHome),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final isOffline = state.simulatePatientOfflineOnMissedDose;
                  String medLabel = 'الجرعة المجدولة';
                  String? nextMedicationId;
                  String? nextScheduleId;
                  String? nextDoseLogId;
                  try {
                    final medState = context.watch<MedicationsBloc>().state;
                    final matchedByLog = (widget.doseLogId.isNotEmpty &&
                            widget.doseLogId != 'active')
                        ? medState.items
                            .where((m) =>
                                m.doseLogId == widget.doseLogId ||
                                m.id == widget.doseLogId)
                            .firstOrNull
                        : null;
                    final nextMed = matchedByLog ?? medState.nextActionableDose;
                    if (nextMed != null) {
                      medLabel =
                          '${nextMed.tradeNameAr} ${nextMed.concentrationAr}'
                              .trim();
                      nextMedicationId = nextMed.id;
                      nextScheduleId = nextMed.scheduleId;
                      nextDoseLogId = nextMed.doseLogId;
                    }
                  } catch (_) {}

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
                        // Toggle to preview Online vs Offline distinction
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ActionChip(
                            avatar: Icon(
                              isOffline
                                  ? Icons.wifi_off_rounded
                                  : Icons.wifi_rounded,
                              size: 16,
                            ),
                            label: Text(
                              isOffline
                                  ? 'حالة الجهاز: غير متصل بالإنترنت'
                                  : 'حالة الجهاز: متصل بالإنترنت',
                              style: AppTypography.captionNavXs,
                            ),
                            onPressed: () => context
                                .read<CaregiverPortalBloc>()
                                .add(const CaregiverMissedDoseModeToggled()),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Smart Online vs Offline Distinction Banner
                        SanadStatusCard(
                          rightAccentColor: isOffline
                              ? AppColors.interactiveMedicalBlue
                              : AppColors.emergencyCrimson,
                          backgroundColor: isOffline
                              ? AppColors.softBlueContainer
                              : AppColors.warmCreamSurface,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isOffline
                                    ? 'معلومة مطمئنة — الهاتف يعمل محلياً بدون إنترنت'
                                    : 'تنبيه جرعة فائتة بعد انتهاء مهلة التذكير',
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: isOffline
                                      ? AppColors.primaryBrandNavy
                                      : AppColors.emergencyCrimson,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isOffline
                                    ? 'هاتف ${senior.nameAr} غير متصل حالياً (${senior.syncLabelAr}) — قد يكون تناول جرعة ($medLabel) وسجلها محلياً على جهازه.'
                                    : 'لم يؤكد ${senior.nameAr} تناول جرعة ($medLabel) رغم اتصال جهازه بالإنترنت.',
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  color: AppColors.textPrimaryInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        // 3 Caregiver Action Buttons
                        SanadPrimaryButton(
                          label: 'اتصال بـ ${senior.nameAr} للاطمئنان وتذكيره',
                          leadingIcon: Icons.call_rounded,
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            if (senior.phone.isEmpty) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'رقم هاتف المريض غير مسجل في الحساب.',
                                  ),
                                ),
                              );
                              return;
                            }
                            var dialed = false;
                            if (sl.isRegistered<
                                LocationGpsAndEmergencyFallbackService>()) {
                              dialed = await sl<
                                      LocationGpsAndEmergencyFallbackService>()
                                  .dialPhoneNumber(senior.phone);
                            }
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  dialed
                                      ? 'جاري الاتصال بـ ${senior.phone}...'
                                      : 'تعذر فتح تطبيق الاتصال لـ ${senior.phone}.',
                                ),
                                backgroundColor: dialed
                                    ? AppColors.primaryBrandNavy
                                    : AppColors.emergencyCrimson,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        SanadPrimaryButton(
                          label:
                              'إرسال رسالة تذكير سريعة ("متنساش ميعاد الدواء")',
                          leadingIcon: Icons.chat_bubble_outline_rounded,
                          backgroundColor: AppColors.interactiveMedicalBlue,
                          onPressed: () async {
                            try {
                              final chatBloc =
                                  context.read<HealthcareChatBloc>();
                              final rooms = chatBloc.state.rooms;
                              final patientRoom = rooms
                                  .where((r) =>
                                      r.participantId == senior.backendUuid)
                                  .firstOrNull;
                              if (patientRoom != null) {
                                chatBloc.add(
                                  ChatMessageSent(
                                    'تذكير لطيف: لا تنسَ موعد جرعة ($medLabel).',
                                    roomId: patientRoom.roomId,
                                  ),
                                );
                                context.push('/chat/rooms/${patientRoom.roomId}');
                                return;
                              }
                              final prevNonce = chatBloc.state.feedbackNonce;
                              chatBloc.add(
                                ChatDirectRoomWithUserRequested(
                                  participantUserId: senior.backendUuid,
                                  participantRole: 'PATIENT',
                                ),
                              );
                              final nextState = await chatBloc.stream
                                  .firstWhere(
                                    (s) =>
                                        s.rooms.any((r) =>
                                            r.participantId ==
                                            senior.backendUuid) ||
                                        s.feedbackNonce != prevNonce,
                                  )
                                  .timeout(
                                    const Duration(seconds: 5),
                                    onTimeout: () => chatBloc.state,
                                  );
                              if (!context.mounted) return;
                              final createdRoom = nextState.rooms
                                  .where((r) =>
                                      r.participantId == senior.backendUuid)
                                  .firstOrNull;
                              if (createdRoom != null) {
                                chatBloc.add(
                                  ChatMessageSent(
                                    'تذكير لطيف: لا تنسَ موعد جرعة ($medLabel).',
                                    roomId: createdRoom.roomId,
                                  ),
                                );
                                context.push(
                                  '/chat/rooms/${createdRoom.roomId}',
                                );
                                return;
                              }
                            } catch (_) {}
                            if (context.mounted) {
                              context.push(RouteNames.chatRooms);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        SanadPrimaryButton(
                          label: state.remoteDoseConfirmed
                              ? 'تم التأكيد نيابة عن المريض ✓'
                              : 'تأكيد نيابة عن المريض (أخبرني هاتفياً أنه تناولها)',
                          leadingIcon: Icons.task_alt_rounded,
                          backgroundColor: AppColors.clinicalStableGreen,
                          onPressed: state.remoteDoseConfirmed
                              ? null
                              : () {
                                  final resolvedDoseLogId =
                                      (widget.doseLogId.isNotEmpty &&
                                              widget.doseLogId != 'active')
                                          ? widget.doseLogId
                                          : nextDoseLogId;
                                  context.read<CaregiverPortalBloc>().add(
                                        CaregiverRemoteDoseConfirmed(
                                          doseLogId: resolvedDoseLogId,
                                          medicationId: nextMedicationId,
                                          scheduleId: nextScheduleId,
                                        ),
                                      );
                                },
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
