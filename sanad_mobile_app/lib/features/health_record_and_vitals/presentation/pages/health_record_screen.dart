import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/pdf_report_generator.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../../../patient_home_and_medications/presentation/widgets/sanad_patient_top_bar.dart';
import '../bloc/health_vitals_bloc.dart';

/// Screen 15 — Health Record & Clinical Vitals (`السجل الصحي` — Figma Node `2001:2791`).
class HealthRecordScreen extends StatelessWidget {
  const HealthRecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      bottomNavigationBar: SanadPatientBottomNavBar(
        currentIndex: 3,
        onTabSelected: (index) {
          if (index != 3) handlePatientBottomTabNavigation(context, index);
        },
        onSosPressed: () => context.push(RouteNames.sosHub),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const SanadPatientTopBar(),
            Expanded(
              child: BlocBuilder<HealthVitalsBloc, HealthVitalsState>(
                builder: (context, state) {
                  final isCritical =
                      state.hasReadings && state.cssStabilityPercent < 50;
                  final isWarning = state.hasReadings &&
                      state.cssStabilityPercent >= 50 &&
                      state.cssStabilityPercent < 80;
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
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Text(
                              'السجل الصحي',
                              style: AppTypography.headlineScreenLg,
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => context
                                      .push(RouteNames.bleDevicePairing),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor:
                                        AppColors.interactiveMedicalBlue,
                                    side: const BorderSide(
                                      color: AppColors.interactiveMedicalBlue,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.bluetooth_connected_rounded,
                                    size: 18,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('جهاز بلوتوث'),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      _showAddVitalBottomSheet(context, state),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primaryBrandNavy,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('إضافة'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SanadCalmEntrance(
                          child: SanadStatusCard(
                            rightAccentColor: isCritical
                                ? AppColors.emergencyCrimson
                                : (isWarning
                                    ? AppColors.sanadWarmGold
                                    : AppColors.interactiveMedicalBlue),
                            backgroundColor: isCritical
                                ? const Color(0xFFFFF8F7)
                                : AppColors.cardSurfaceWhite,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      state.generalStatusLabelAr,
                                      style: AppTypography.bodyEmphasizedLg
                                          .copyWith(
                                        color: isCritical
                                            ? AppColors.emergencyCrimson
                                            : (isWarning
                                                ? AppColors.onAmberDeep
                                                : AppColors.primaryBrandNavy),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                        decoration: BoxDecoration(
                                          color: !state.hasReadings
                                              ? AppColors.surfaceContainerMid
                                              : (isCritical
                                                  ? AppColors.softRoseContainer
                                                  : (isWarning
                                                      ? AppColors.softAmberBadge
                                                      : AppColors.softGreenContainer)),
                                          borderRadius: BorderRadius.circular(
                                            AppDimensions.radiusPill,
                                          ),
                                        ),
                                        child: Text(
                                          state.hasReadings
                                              ? 'CSS ${state.cssStabilityPercent}%'
                                              : 'بانتظار القياس',
                                          style:
                                              AppTypography.captionNavXs.copyWith(
                                            color: !state.hasReadings
                                                ? AppColors.textMutedCaption
                                                : (isCritical
                                                    ? AppColors.emergencyCrimson
                                                    : (isWarning
                                                        ? AppColors.onAmberDeep
                                                        : AppColors.onGreenDark)),
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  state.doctorAuthorAr.isNotEmpty
                                      ? 'متزامن محلياً ومشفراً مع ملف ${state.doctorAuthorAr}'
                                      : 'سجلك الصحي مشفر محلياً ومتزامن مع خادم سَنَد',
                                  style: AppTypography.captionNavXs,
                                ),
                              ],
                            ),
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
                              'آخر القراءات المسجلة',
                              style: AppTypography.titleSectionSm,
                            ),
                            Text(
                              state.latestGlucoseMgDl > 0
                                  ? 'السكر: ${state.latestGlucoseMgDl} مجم/ديسيلتر'
                                  : 'السكر: بانتظار القراءة',
                              style: AppTypography.captionNavXs.copyWith(
                                color: AppColors.interactiveMedicalBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SanadCalmEntrance(
                          delay: SanadMotion.staggerStep,
                          child: _VitalsGrid2x2(state: state),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        SanadCalmEntrance(
                          delay: SanadMotion.staggerStep * 2,
                          child: _WeeklyStabilityChartCard(state: state),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        Text(
                          'السجلات السابقة',
                          style: AppTypography.titleSectionSm,
                        ),
                        const SizedBox(height: 12),
                        for (final log in state.previousLogs) ...[
                          _HistoricalVitalCard(log: log),
                          const SizedBox(height: 10),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'ملاحظات صحية',
                              style: AppTypography.titleSectionSm,
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  _showAddHealthNoteDialog(context),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('إضافة ملاحظة'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (state.doctorNoteTextAr.isNotEmpty)
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            backgroundColor: AppColors.cardSurfaceWhite,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'توصية الطبيب المعالج:',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.primaryBrandNavy,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  state.doctorNoteTextAr,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: AppColors.textPrimaryInk,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (state.doctorAuthorAr.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    state.doctorAuthorAr,
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: AppColors.textBodySecondary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        if (state.patientNoteTextAr != null &&
                            state.patientNoteTextAr!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            backgroundColor: AppColors.softBlueContainer,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ملاحظتك المسجلة للطبيب:',
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: AppColors.deepMedicalBlue,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  state.patientNoteTextAr!,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: AppColors.primaryBrandNavy,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        _PdfExportButton(state: state),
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

  void _showAddVitalBottomSheet(BuildContext context, HealthVitalsState state) {
    final bloc = context.read<HealthVitalsBloc>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddVitalBottomSheet(
        initialState: state,
        onSubmitted: (event) => bloc.add(event),
      ),
    );
  }

  void _showAddHealthNoteDialog(BuildContext context) {
    final bloc = context.read<HealthVitalsBloc>();
    showDialog<void>(
      context: context,
      builder: (_) => _AddHealthNoteDialog(
        onSaved: (note) => bloc.add(PatientHealthNoteAdded(note)),
      ),
    );
  }
}

class _PdfExportButton extends StatefulWidget {
  final HealthVitalsState state;

  const _PdfExportButton({required this.state});

  @override
  State<_PdfExportButton> createState() => _PdfExportButtonState();
}

class _PdfExportButtonState extends State<_PdfExportButton> {
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return SanadPrimaryButton(
      label: _isExporting
          ? 'جاري تجهيز التقرير...'
          : 'تصدير ومشاركة التقرير الطبي (PDF)',
      leadingIcon: Icons.picture_as_pdf_rounded,
      isLoading: _isExporting,
      onPressed: _isExporting
          ? null
          : () async {
              final messenger = ScaffoldMessenger.of(context);
              List<String> activeMeds = const [];
              try {
                activeMeds = context
                    .read<MedicationsBloc>()
                    .state
                    .items
                    .where((m) => !m.isPaused)
                    .map(
                      (m) =>
                          '${m.tradeNameAr} (${m.concentrationAr}) - ${m.frequencyAr} • ${m.scheduledTimeAr}',
                    )
                    .toList();
              } catch (_) {}

              if (!state.hasReadings &&
                  activeMeds.isEmpty &&
                  state.doctorNoteTextAr.trim().isEmpty &&
                  (state.patientNoteTextAr ?? '').trim().isEmpty) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'لا توجد قراءات حيوية أو أدوية مسجلة لتصدير التقرير بعد.',
                    ),
                  ),
                );
                return;
              }

              final renderBox = context.findRenderObject() as RenderBox?;
              final shareOrigin = renderBox != null && renderBox.hasSize
                  ? renderBox.localToGlobal(Offset.zero) & renderBox.size
                  : null;

              final profile = sl.isRegistered<SanadOfflineFirstRepository>()
                  ? sl<SanadOfflineFirstRepository>().loadCachedUserProfile()
                  : null;
              final authState = context.read<AuthSessionBloc>().state;
              final pCode =
                  profile?.publicSanadCode ?? authState.publicSanadCode ?? 'SANAD';
              final pName =
                  profile?.fullName ?? authState.userFullName ?? 'مريض سَنَد';
              final ageYears = (profile != null && profile.birthYear > 1900)
                  ? (DateTime.now().year - profile.birthYear)
                  : null;

              setState(() => _isExporting = true);
              try {
                final pdfFile = await PdfClinicalReportGenerator()
                    .exportAndShareOrOpenReport(
                  patientCode: pCode,
                  patientNameAr: pName,
                  patientAgeYears: ageYears,
                  cssScorePercent: state.cssStabilityPercent,
                  latestBp: state.latestSystolic > 0 && state.latestDiastolic > 0
                      ? '${state.latestSystolic}/${state.latestDiastolic}'
                      : '--/--',
                  latestGlucose: state.latestGlucoseMgDl > 0
                      ? '${state.latestGlucoseMgDl}'
                      : '--',
                  latestHeartRate: state.latestHeartRate,
                  latestSpo2: state.latestSpo2,
                  latestTempCelsius:
                      state.latestTemp > 0 ? state.latestTemp : null,
                  doctorRecommendation: state.doctorNoteTextAr,
                  patientNoteAr: state.patientNoteTextAr,
                  activeMedicationsAr: activeMeds,
                  sharePositionOrigin: shareOrigin,
                );
                if (!mounted) return;
                final exportedHint = pdfFile.uri.pathSegments.last;
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'تم توليد وحفظ التقرير الطبي ($exportedHint) باللغة العربية بنجاح.',
                    ),
                    backgroundColor: AppColors.primaryBrandNavy,
                  ),
                );
              } catch (e) {
                if (!mounted) return;
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'تعذر توليد أو مشاركة ملف التقرير الطبي: $e',
                    ),
                    backgroundColor: AppColors.emergencyCrimson,
                  ),
                );
              } finally {
                if (mounted) setState(() => _isExporting = false);
              }
            },
    );
  }
}

class _AddVitalBottomSheet extends StatefulWidget {
  final HealthVitalsState initialState;
  final ValueChanged<VitalReadingAdded> onSubmitted;

  const _AddVitalBottomSheet({
    required this.initialState,
    required this.onSubmitted,
  });

  @override
  State<_AddVitalBottomSheet> createState() => _AddVitalBottomSheetState();
}

class _AddVitalBottomSheetState extends State<_AddVitalBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sysCtrl;
  late final TextEditingController _diaCtrl;
  late final TextEditingController _hrCtrl;
  late final TextEditingController _spo2Ctrl;
  late final TextEditingController _tempCtrl;
  late final TextEditingController _glucoseCtrl;
  String? _crossFieldError;

  static String _normalizeDigits(String raw) {
    return raw
        .trim()
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9')
        .replaceAll('٫', '.')
        .replaceAll(',', '.');
  }

  @override
  void initState() {
    super.initState();
    final s = widget.initialState;
    _sysCtrl = TextEditingController(
      text: s.latestSystolic > 0 ? '${s.latestSystolic}' : '',
    );
    _diaCtrl = TextEditingController(
      text: s.latestDiastolic > 0 ? '${s.latestDiastolic}' : '',
    );
    _hrCtrl = TextEditingController(
      text: s.latestHeartRate > 0 ? '${s.latestHeartRate}' : '',
    );
    _spo2Ctrl = TextEditingController(
      text: s.latestSpo2 > 0 ? '${s.latestSpo2}' : '',
    );
    _tempCtrl = TextEditingController(
      text: s.latestTemp > 0 ? s.latestTemp.toStringAsFixed(1) : '',
    );
    _glucoseCtrl = TextEditingController(
      text: s.latestGlucoseMgDl > 0 ? '${s.latestGlucoseMgDl}' : '',
    );
  }

  @override
  void dispose() {
    _sysCtrl.dispose();
    _diaCtrl.dispose();
    _hrCtrl.dispose();
    _spo2Ctrl.dispose();
    _tempCtrl.dispose();
    _glucoseCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _crossFieldError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final sysRaw = _normalizeDigits(_sysCtrl.text);
    final diaRaw = _normalizeDigits(_diaCtrl.text);
    final hrRaw = _normalizeDigits(_hrCtrl.text);
    final spo2Raw = _normalizeDigits(_spo2Ctrl.text);
    final tempRaw = _normalizeDigits(_tempCtrl.text);
    final glucoseRaw = _normalizeDigits(_glucoseCtrl.text);

    if (sysRaw.isEmpty &&
        diaRaw.isEmpty &&
        hrRaw.isEmpty &&
        spo2Raw.isEmpty &&
        tempRaw.isEmpty &&
        glucoseRaw.isEmpty) {
      setState(
        () => _crossFieldError = 'يرجى إدخال قياس حيوي واحد على الأقل قبل الحفظ.',
      );
      return;
    }

    if (sysRaw.isNotEmpty != diaRaw.isNotEmpty) {
      setState(
        () => _crossFieldError =
            'يرجى إدخال قيمتي الضغط الانقباضي والانبساطي معاً أو تركهما فارغين.',
      );
      return;
    }

    final sys = sysRaw.isEmpty ? null : int.parse(sysRaw);
    final dia = diaRaw.isEmpty ? null : int.parse(diaRaw);
    if (sys != null && dia != null && sys <= dia) {
      setState(
        () => _crossFieldError =
            'يجب أن يكون الضغط الانقباضي أكبر من الضغط الانبساطي.',
      );
      return;
    }

    final hr = hrRaw.isEmpty ? null : int.parse(hrRaw);
    final spo2 = spo2Raw.isEmpty ? null : int.parse(spo2Raw);
    final temp = tempRaw.isEmpty ? null : double.parse(tempRaw);
    final glucose = glucoseRaw.isEmpty ? null : int.tryParse(glucoseRaw);

    widget.onSubmitted(
      VitalReadingAdded(
        systolicBp: sys,
        diastolicBp: dia,
        heartRateBpm: hr,
        spo2Percent: spo2,
        tempCelsius: temp,
        glucoseMgDl: glucose,
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تسجيل قراءة حيوية جديدة',
                style: AppTypography.titlePageMd,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _sysCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = int.tryParse(raw);
                        if (n == null || n < 60 || n > 260) {
                          return '60–260';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'الانقباضي (اختياري)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _diaCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = int.tryParse(raw);
                        if (n == null || n < 35 || n > 160) {
                          return '35–160';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'الانبساطي (اختياري)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _hrCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = int.tryParse(raw);
                        if (n == null || n < 25 || n > 220) {
                          return '25–220';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'النبض (اختياري)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _spo2Ctrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = int.tryParse(raw);
                        if (n == null || n < 50 || n > 100) {
                          return '50–100%';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'الأكسجين % (اختياري)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _tempCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = double.tryParse(raw);
                        if (n == null || n < 34.0 || n > 42.5) {
                          return '34–42.5°';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'الحرارة °C (اختياري)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _glucoseCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final raw = _normalizeDigits(v ?? '');
                        if (raw.isEmpty) return null;
                        final n = int.tryParse(raw);
                        if (n == null || n < 30 || n > 600) {
                          return '30–600';
                        }
                        return null;
                      },
                      decoration: const InputDecoration(
                        labelText: 'السكر (اختياري)',
                      ),
                    ),
                  ),
                ],
              ),
              if (_crossFieldError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _crossFieldError!,
                  style: AppTypography.captionNavXs.copyWith(
                    color: AppColors.emergencyCrimson,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SanadPrimaryButton(
                label: 'حفظ القراءة وحساب مؤشر الاستقرار',
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddHealthNoteDialog extends StatefulWidget {
  final ValueChanged<String> onSaved;

  const _AddHealthNoteDialog({required this.onSaved});

  @override
  State<_AddHealthNoteDialog> createState() => _AddHealthNoteDialogState();
}

class _AddHealthNoteDialogState extends State<_AddHealthNoteDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('إضافة ملاحظة صحية', style: AppTypography.titleSectionSm),
      content: TextFormField(
        controller: _noteCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'اكتب شعورك اليوم أو أي عرض تود إبلاغ الطبيب به...',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            final text = _noteCtrl.text.trim();
            if (text.isNotEmpty) {
              widget.onSaved(text);
            }
            Navigator.of(context).pop();
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _VitalsGrid2x2 extends StatelessWidget {
  final HealthVitalsState state;

  const _VitalsGrid2x2({required this.state});

  (String, Color, Color) _bpBadge(int sys, int dia) {
    if (sys >= 180 || dia >= 120) {
      return ('حرج', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (sys < 90 || dia < 60) {
      return ('هبوط حاد', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (sys > 135 || dia > 85) {
      return ('مرتفع', AppColors.softAmberBadge, AppColors.onAmberDeep);
    }
    return ('مثالي', AppColors.softBlueContainer, AppColors.deepMedicalBlue);
  }

  (String, Color, Color) _hrBadge(int hr) {
    if (hr < 45) {
      return ('بطء حرج', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (hr > 130) {
      return ('مرتفع جداً', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (hr < 60 || hr > 100) {
      return ('غير منتظم', AppColors.softAmberBadge, AppColors.onAmberDeep);
    }
    return ('طبيعي', AppColors.softBlueContainer, AppColors.deepMedicalBlue);
  }

  (String, Color, Color) _spo2Badge(int spo2) {
    if (spo2 < 90) {
      return ('نقص حرج', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (spo2 < 95) {
      return ('منخفض', AppColors.softAmberBadge, AppColors.onAmberDeep);
    }
    return ('ممتاز', AppColors.softGreenContainer, AppColors.onGreenDark);
  }

  (String, Color, Color) _tempBadge(double temp) {
    if (temp >= 39.0 || temp < 35.5) {
      return ('حرجة', AppColors.softRoseContainer, AppColors.emergencyCrimson);
    }
    if (temp >= 37.5) {
      return ('مرتفعة', AppColors.softAmberBadge, AppColors.onAmberDeep);
    }
    return ('سليمة', AppColors.softGreenContainer, AppColors.onGreenDark);
  }

  @override
  Widget build(BuildContext context) {
    final hasBp = state.latestSystolic > 0 && state.latestDiastolic > 0;
    final hasHr = state.latestHeartRate > 0;
    final hasSpo2 = state.latestSpo2 > 0;
    final hasTemp = state.latestTemp > 0;

    final bp = _bpBadge(state.latestSystolic, state.latestDiastolic);
    final hr = _hrBadge(state.latestHeartRate);
    final spo2 = _spo2Badge(state.latestSpo2);
    final temp = _tempBadge(state.latestTemp);

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _VitalMetricTile(
                  label: 'ضغط الدم',
                  value: hasBp
                      ? '${state.latestSystolic}/${state.latestDiastolic}'
                      : '--/--',
                  unit: 'ملم زئبق',
                  badgeText: hasBp ? bp.$1 : 'بانتظار القراءة',
                  badgeBg: hasBp ? bp.$2 : AppColors.surfaceContainerMid,
                  badgeColor: hasBp ? bp.$3 : AppColors.textMutedCaption,
                  icon: Icons.favorite_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _VitalMetricTile(
                  label: 'النبض',
                  value: hasHr ? '${state.latestHeartRate}' : '--',
                  unit: 'نبضة / دقيقة',
                  badgeText: hasHr ? hr.$1 : 'بانتظار القراءة',
                  badgeBg: hasHr ? hr.$2 : AppColors.surfaceContainerMid,
                  badgeColor: hasHr ? hr.$3 : AppColors.textMutedCaption,
                  icon: Icons.monitor_heart_rounded,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _VitalMetricTile(
                  label: 'نسبة الأكسجين',
                  value: hasSpo2 ? '${state.latestSpo2}%' : '--%',
                  unit: 'تشبع SpO2',
                  badgeText: hasSpo2 ? spo2.$1 : 'بانتظار القراءة',
                  badgeBg: hasSpo2 ? spo2.$2 : AppColors.surfaceContainerMid,
                  badgeColor: hasSpo2 ? spo2.$3 : AppColors.textMutedCaption,
                  icon: Icons.air_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _VitalMetricTile(
                  label: 'درجة الحرارة',
                  value: hasTemp ? '${state.latestTemp.toStringAsFixed(1)}°' : '--°',
                  unit: 'مئوية (C°)',
                  badgeText: hasTemp ? temp.$1 : 'بانتظار القراءة',
                  badgeBg: hasTemp ? temp.$2 : AppColors.surfaceContainerMid,
                  badgeColor: hasTemp ? temp.$3 : AppColors.textMutedCaption,
                  icon: Icons.thermostat_rounded,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VitalMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final String badgeText;
  final Color badgeBg;
  final Color badgeColor;
  final IconData icon;

  const _VitalMetricTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
        boxShadow: AppDimensions.cardAmbientShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Icon(icon, color: AppColors.interactiveMedicalBlue, size: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  badgeText,
                  style: AppTypography.captionNavXs.copyWith(
                    color: badgeColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(label, style: AppTypography.labelBadgeSm),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: AppTypography.displayVitalXl),
          ),
          const SizedBox(height: 2),
          Text(unit, style: AppTypography.captionNavXs),
        ],
      ),
    );
  }
}

class _WeeklyStabilityChartCard extends StatelessWidget {
  final HealthVitalsState state;

  const _WeeklyStabilityChartCard({required this.state});

  static List<String> _recentDaysAr(int count) {
    const weekdayNames = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final today = DateTime.now();
    return List.generate(count, (idx) {
      final daysAgo = count - 1 - idx;
      if (daysAgo == 0) return 'اليوم';
      final day = today.subtract(Duration(days: daysAgo));
      return weekdayNames[(day.weekday - 1) % 7];
    });
  }

  @override
  Widget build(BuildContext context) {
    final series = state.weeklySystolicSeries;
    final dayLabels = state.weeklyDayLabelsAr.length == series.length
        ? state.weeklyDayLabelsAr
        : _recentDaysAr(series.length);
    if (series.isEmpty) {
      return SanadStatusCard(
        rightAccentColor: AppColors.interactiveMedicalBlue,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'مخطط الاستقرار الأسبوعي — آخر ٧ أيام',
              style: AppTypography.titleSectionSm,
            ),
            const SizedBox(height: 6),
            Text(
              'سيظهر الرسم البياني تلقائياً بمجرد تسجيل أول قراءة لضغط الدم يدوياً أو عبر جهاز البلوتوث.',
              style: AppTypography.bodyDefaultMd,
            ),
          ],
        ),
      );
    }
    final minVal = series.reduce(math.min);
    final maxVal = series.reduce(math.max);
    final chartMinY = math.min(90.0, (minVal - 10).floorToDouble());
    final chartMaxY = math.max(165.0, (maxVal + 15).ceilToDouble());

    final spots = <FlSpot>[
      for (int i = 0; i < series.length; i++) FlSpot(i.toDouble(), series[i]),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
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
            runSpacing: 4,
            children: [
              Text(
                'مستوى الاستقرار الأسبوعي — آخر ٧ أيام',
                style: AppTypography.titleSectionSm,
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: state.cssStabilityPercent < 50
                      ? AppColors.softRoseContainer
                      : AppColors.softGreenContainer,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  'مؤشر الاستقرار ${state.cssStabilityPercent}٪',
                  style: AppTypography.captionNavXs.copyWith(
                    color: state.cssStabilityPercent < 50
                        ? AppColors.emergencyCrimson
                        : AppColors.onGreenDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'معدل الانقباضي (${minVal.round()} - ${maxVal.round()} ملم زئبق)',
            style: AppTypography.captionNavXs,
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 170,
            child: LineChart(
              LineChartData(
                minY: chartMinY,
                maxY: chartMaxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 20,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: AppColors.dividerHairline,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 28,
                      getTitlesWidget: (value, _) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= dayLabels.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              dayLabels[idx],
                              style: AppTypography.captionNavXs.copyWith(
                                fontSize: 10,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppColors.interactiveMedicalBlue,
                    barWidth: 3.5,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.softBlueContainer.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoricalVitalCard extends StatelessWidget {
  final HistoricalVitalLog log;

  const _HistoricalVitalCard({required this.log});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.dividerHairline),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.history_rounded,
              color: AppColors.interactiveMedicalBlue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(log.summaryLineAr, style: AppTypography.bodyEmphasizedLg),
                const SizedBox(height: 2),
                Text(log.timestampLabelAr, style: AppTypography.captionNavXs),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
