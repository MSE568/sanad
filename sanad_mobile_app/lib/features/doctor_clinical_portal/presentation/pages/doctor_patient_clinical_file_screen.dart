import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../../../../core/services/pdf_report_generator.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/healthcare_chat_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../../../health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import '../bloc/doctor_portal_bloc.dart';
import '../widgets/sanad_doctor_bottom_nav_bar.dart';

/// Screen 34 — Doctor Portal: Patient Clinical Profile (`ملف المريض السريري الشامل` — Figma Node `2001:6922`).
class DoctorPatientClinicalFileScreen extends StatefulWidget {
  final String patientId;

  const DoctorPatientClinicalFileScreen({
    super.key,
    this.patientId = '',
  });

  @override
  State<DoctorPatientClinicalFileScreen> createState() =>
      _DoctorPatientClinicalFileScreenState();
}

class _DoctorPatientClinicalFileScreenState
    extends State<DoctorPatientClinicalFileScreen> {
  String? _hydratedPatientId;

  void _hydratePatientScope(String patientId) {
    if (patientId.isEmpty || _hydratedPatientId == patientId) return;
    _hydratedPatientId = patientId;
    SanadServiceLocator.currentActivePatientId = patientId;
    context
        .read<DoctorPortalBloc>()
        .add(DoctorPatientFileOpened(patientId));
    try {
      context
          .read<MedicationsBloc>()
          .add(const MedicationsHydrationRequested());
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
      if (!mounted || widget.patientId.isEmpty) return;
      _hydratePatientScope(widget.patientId);
    });
  }

  (String, Color, Color) _evaluateBpLabel(String bpText) {
    final parts = bpText.split('/');
    if (parts.length < 2) {
      return (
        'بانتظار تسجيل قراءة ضغط حديثة',
        AppColors.deepMedicalBlue,
        AppColors.interactiveMedicalBlue,
      );
    }
    final sys = int.tryParse(parts[0].trim());
    final dia = int.tryParse(parts[1].trim());
    if (sys == null || dia == null) {
      return (
        'بانتظار تسجيل قراءة ضغط حديثة',
        AppColors.deepMedicalBlue,
        AppColors.interactiveMedicalBlue,
      );
    }
    if (sys >= 180 || dia >= 120) {
      return (
        'حرج — يتطلب تدخلاً فورياً',
        AppColors.emergencyCrimson,
        AppColors.emergencyCrimson,
      );
    }
    if (sys < 90 || dia < 60) {
      return (
        'هبوط في الضغط — يحتاج متابعة',
        AppColors.emergencyCrimson,
        AppColors.emergencyCrimson,
      );
    }
    if (sys >= 140 || dia >= 90) {
      return (
        'أعلى من المستهدف الروتيني',
        AppColors.onAmberDeep,
        AppColors.sanadWarmGold,
      );
    }
    return (
      'طبيعي ضمن النطاق المستقر',
      AppColors.onGreenDark,
      AppColors.clinicalStableGreen,
    );
  }

  @override
  Widget build(BuildContext context) {
    List<String> activeMedsAr = const [];
    try {
      activeMedsAr = context
          .watch<MedicationsBloc>()
          .state
          .items
          .map((m) => '${m.tradeNameAr} ${m.concentrationAr}'.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {}

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: const SanadDoctorBottomNavBar(currentIndex: 1),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'ملف المريض السريري'),
            Expanded(
              child: BlocConsumer<DoctorPortalBloc, DoctorPortalState>(
                listenWhen: (p, c) =>
                    p.feedbackNonce != c.feedbackNonce &&
                    c.lastFeedbackAr != null,
                listener: (context, state) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(state.lastFeedbackAr!),
                        backgroundColor: AppColors.onGreenDark,
                      ),
                    );
                },
                builder: (context, state) {
                  final patient = state.patientById(widget.patientId);
                  if (patient == null) {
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
                                'لا يوجد ملف مريض متاح للعرض',
                                style: AppTypography.titleSectionSm,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'اختر مريضاً من قائمة مرضاك المرتبطين أو شارك رمز QR العيادة لربط مرضى جدد.',
                                style: AppTypography.bodyDefaultMd,
                              ),
                              const SizedBox(height: 14),
                              SanadPrimaryButton(
                                label: 'الانتقال إلى قائمة المرضى',
                                onPressed: () =>
                                    context.go(RouteNames.doctorPatients),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  if (_hydratedPatientId != patient.id) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _hydratePatientScope(patient.id);
                    });
                  }

                  HealthVitalsState? vitalsState;
                  try {
                    vitalsState = context.watch<HealthVitalsBloc>().state;
                  } catch (_) {}

                  final bpEval = _evaluateBpLabel(patient.latestBpMmHg);
                  final patientNote = state.noteForPatient(patient.id);
                  final nextApt = state.appointments
                      .where(
                        (a) => a.patientId == patient.id && a.status == 'UPCOMING',
                      )
                      .firstOrNull;
                  final medsSummary = activeMedsAr.isNotEmpty
                      ? activeMedsAr.take(3).join(' + ')
                      : 'لا توجد أدوية مسجلة حالياً';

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
                        // Patient Identity Card
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurfaceWhite,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusHero,
                            ),
                            border: Border.all(
                              color: AppColors.dividerHairline,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                patient.nameAr,
                                textAlign: TextAlign.center,
                                style: AppTypography.titlePageMd,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (patient.ageYears > 0)
                                    '${patient.ageYears} سنة',
                                  if (patient.genderAr.isNotEmpty)
                                    patient.genderAr,
                                  if (patient.publicCode.isNotEmpty)
                                    patient.publicCode,
                                ].join(' • '),
                                textAlign: TextAlign.center,
                                style: AppTypography.bodyDefaultMd,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.softBlueContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppDimensions.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      patient.publicCode.isNotEmpty
                                          ? 'مريض مرتبط (${patient.publicCode})'
                                          : 'مريض مرتبط بالعيادة',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: AppColors.deepMedicalBlue,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: patient.needsFollowUp
                                          ? AppColors.softAmberBadge
                                          : AppColors.softGreenContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppDimensions.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      patient.needsFollowUp
                                          ? 'يحتاج متابعة دورية'
                                          : 'حالة مستقرة',
                                      style:
                                          AppTypography.captionNavXs.copyWith(
                                        color: patient.needsFollowUp
                                            ? AppColors.onAmberDeep
                                            : AppColors.onGreenDark,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        if (patient.phone.isEmpty) {
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'رقم هاتف المريض غير مسجل.',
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
                                              .dialPhoneNumber(patient.phone);
                                        }
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              dialed
                                                  ? 'جاري الاتصال بالمريض ${patient.nameAr} (${patient.phone})...'
                                                  : 'تعذر فتح تطبيق الاتصال لهذا الرقم.',
                                            ),
                                            backgroundColor: dialed
                                                ? AppColors.primaryBrandNavy
                                                : AppColors.emergencyCrimson,
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.call_rounded,
                                        size: 18,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('اتصال بالمريض'),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () async {
                                        try {
                                          final chatBloc = context
                                              .read<HealthcareChatBloc>();
                                          final existing = chatBloc.state.rooms
                                              .where((r) =>
                                                  r.participantId == patient.id)
                                              .firstOrNull;
                                          if (existing != null) {
                                            context.push(
                                                '/chat/rooms/${existing.roomId}');
                                            return;
                                          }
                                          final prevNonce =
                                              chatBloc.state.feedbackNonce;
                                          chatBloc.add(
                                            ChatDirectRoomWithUserRequested(
                                              participantUserId: patient.id,
                                              participantRole: 'PATIENT',
                                            ),
                                          );
                                          final nextState = await chatBloc
                                              .stream
                                              .firstWhere(
                                                (s) =>
                                                    s.rooms.any((r) =>
                                                        r.participantId ==
                                                        patient.id) ||
                                                    s.feedbackNonce !=
                                                        prevNonce,
                                              )
                                              .timeout(
                                                const Duration(seconds: 5),
                                                onTimeout: () => chatBloc.state,
                                              );
                                          if (!context.mounted) return;
                                          final created = nextState.rooms
                                              .where((r) =>
                                                  r.participantId == patient.id)
                                              .firstOrNull;
                                          if (created != null) {
                                            context.push(
                                                '/chat/rooms/${created.roomId}');
                                            return;
                                          }
                                        } catch (_) {}
                                        if (context.mounted) {
                                          context.push(RouteNames.chatRooms);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.chat_rounded,
                                        size: 18,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('محادثة المريض'),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Latest Clinical Measurements (Dynamic BP classification)
                        SanadStatusCard(
                          rightAccentColor: bpEval.$3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    'آخر القياسات السريرية — ${patient.lastFollowUpAr}',
                                    style: AppTypography.titleSectionSm,
                                  ),
                                  Text(
                                    'جهاز معتمد',
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: AppColors.interactiveMedicalBlue,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'ضغط الدم: ${patient.latestBpMmHg} mmHg • ${bpEval.$1}',
                                style: AppTypography.bodyEmphasizedLg.copyWith(
                                  color: bpEval.$2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                patient.latestPulseBpm > 0
                                    ? 'النبض: ${patient.latestPulseBpm} ن/دقيقة • ${patient.latestPulseBpm >= 60 && patient.latestPulseBpm <= 100 ? "ضمن النطاق الطبيعي" : "يحتاج تقييم"}'
                                    : 'النبض: لا توجد قراءة نبض حديثة بعد',
                                style: AppTypography.bodyDefaultMd,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Medical Files & Plans
                        Text(
                          'المعلومات والملفات الطبية',
                          style: AppTypography.titleSectionSm,
                        ),
                        const SizedBox(height: 10),
                        for (final row in [
                          ('حالة التقييم السريري', bpEval.$1),
                          ('خطة الأدوية والجرعات', medsSummary),
                          (
                            'الموعد القادم',
                            nextApt != null
                                ? '${nextApt.timeAr} (${nextApt.badgeAr})'
                                : 'لا يوجد موعد مجدول',
                          ),
                        ]) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurfaceWhite,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.dividerHairline,
                              ),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  row.$1,
                                  style: AppTypography.bodyEmphasizedLg,
                                ),
                                Text(
                                  row.$2,
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.interactiveMedicalBlue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        const SizedBox(height: 12),

                        // Editable Doctor Clinical Note (Per Patient)
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'ملاحظة الطبيب السريعة',
                              style: AppTypography.titleSectionSm,
                            ),
                            TextButton.icon(
                              onPressed: () {
                                final bloc = context.read<DoctorPortalBloc>();
                                showDialog<void>(
                                  context: context,
                                  builder: (_) => _DoctorNoteEditorDialog(
                                    initialNote:
                                        state.clinicalNotesByPatientId[patient.id] ??
                                            '',
                                    onSaved: (note) => bloc.add(
                                      DoctorClinicalNoteUpdated(
                                        note,
                                        patientId: patient.id,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.edit_rounded, size: 18),
                              label: const Text('تعديل الملاحظة'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SanadStatusCard(
                          rightAccentColor: AppColors.primaryBrandNavy,
                          child: Text(
                            patientNote,
                            style: AppTypography.bodyDefaultMd.copyWith(
                              color: AppColors.textPrimaryInk,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        SanadPrimaryButton(
                          label: 'تصدير التقرير السريري للمريض (PDF)',
                          leadingIcon: Icons.picture_as_pdf_rounded,
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final glucoseLabel =
                                  (vitalsState != null &&
                                          vitalsState.latestGlucoseMgDl > 0)
                                      ? '${vitalsState.latestGlucoseMgDl.round()} mg/dL'
                                      : '--';
                              final hrVal = (vitalsState != null &&
                                      vitalsState.latestHeartRate > 0)
                                  ? vitalsState.latestHeartRate
                                  : patient.latestPulseBpm;
                              final spo2Val = vitalsState?.latestSpo2 ?? 0;
                              final cssPct = vitalsState != null &&
                                      vitalsState.hasReadings
                                  ? vitalsState.cssStabilityPercent
                                  : (patient.needsFollowUp ? 68 : 95);
                              final bpLabel = (vitalsState != null &&
                                      vitalsState.hasReadings &&
                                      vitalsState.latestSystolic > 0 &&
                                      vitalsState.latestDiastolic > 0)
                                  ? '${vitalsState.latestSystolic}/${vitalsState.latestDiastolic}'
                                  : patient.latestBpMmHg;
                              final file = await PdfClinicalReportGenerator()
                                  .exportAndShareOrOpenReport(
                                patientCode:
                                    patient.publicCode.replaceAll('#', ''),
                                patientNameAr: patient.nameAr,
                                patientAgeYears: patient.ageYears > 0
                                    ? patient.ageYears
                                    : null,
                                cssScorePercent: cssPct,
                                latestBp: bpLabel,
                                latestGlucose: glucoseLabel,
                                latestHeartRate: hrVal,
                                latestSpo2: spo2Val,
                                doctorRecommendation: patientNote,
                                activeMedicationsAr: activeMedsAr,
                              );
                              final fileName = file.uri.pathSegments.last;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تم توليد التقرير الطبي ($fileName) بنجاح.',
                                  ),
                                  backgroundColor: AppColors.primaryBrandNavy,
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تعذر تصدير التقرير السريري (PDF): $e',
                                  ),
                                  backgroundColor: AppColors.emergencyCrimson,
                                ),
                              );
                            }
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

class _DoctorNoteEditorDialog extends StatefulWidget {
  final String initialNote;
  final ValueChanged<String> onSaved;

  const _DoctorNoteEditorDialog({
    required this.initialNote,
    required this.onSaved,
  });

  @override
  State<_DoctorNoteEditorDialog> createState() =>
      _DoctorNoteEditorDialogState();
}

class _DoctorNoteEditorDialogState extends State<_DoctorNoteEditorDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'تحديث الملاحظة السريرية للمريض',
        style: AppTypography.titleSectionSm,
      ),
      content: TextFormField(
        controller: _ctrl,
        maxLines: 4,
        decoration: const InputDecoration(
          hintText: 'اكتب التوصية السريرية وخطة المتابعة...',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.isNotEmpty) widget.onSaved(text);
            Navigator.of(context).pop();
          },
          child: const Text('حفظ التوصية'),
        ),
      ],
    );
  }
}
