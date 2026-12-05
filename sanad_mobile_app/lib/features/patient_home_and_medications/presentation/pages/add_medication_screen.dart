import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/drug_interaction_checker_service.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../bloc/medications_bloc.dart';

/// Screen 28 — Add or Edit Medication (`إضافة دواء جديد` — Figma Node `2001:5356`).
/// Wired directly to SQLite FTS5 (`25,020` Egyptian drugs) + Gate 1/2 ATC/DDInter 2.0 checks.
class AddMedicationScreen extends StatefulWidget {
  final String? editingMedicationId;

  const AddMedicationScreen({super.key, this.editingMedicationId});

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _concentrationController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedForm = 'أقراص';
  int _doseQty = 1;
  String _selectedFrequency = 'مرتان يومياً (صباحاً ومساءً)';
  String _selectedMealTiming = 'بعد الأكل';
  bool _isChronic = true;

  TimeOfDay _firstDoseTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _secondDoseTime = const TimeOfDay(hour: 20, minute: 0);
  TimeOfDay _thirdDoseTime = const TimeOfDay(hour: 14, minute: 0);
  DateTime _startDate = DateTime.now();

  TimeOfDay _parseTimeOrFallback(String raw, TimeOfDay fallback) {
    final digits = raw
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(digits);
    if (m == null) return fallback;
    var h = int.tryParse(m.group(1)!) ?? fallback.hour;
    final min = int.tryParse(m.group(2)!) ?? fallback.minute;
    if ((digits.contains('مساء') || digits.toLowerCase().contains('pm')) &&
        h < 12) {
      h += 12;
    } else if ((digits.contains('صباح') || digits.toLowerCase().contains('am')) &&
        h == 12) {
      h = 0;
    }
    return TimeOfDay(hour: h.clamp(0, 23), minute: min.clamp(0, 59));
  }

  double? _computeDailyTotalMg(int slotsCount) {
    final digits = _concentrationController.text
        .replaceAll('٠', '0')
        .replaceAll('١', '1')
        .replaceAll('٢', '2')
        .replaceAll('٣', '3')
        .replaceAll('٤', '4')
        .replaceAll('٥', '5')
        .replaceAll('٦', '6')
        .replaceAll('٧', '7')
        .replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(digits);
    if (m == null) return null;
    final perUnitMg = double.tryParse(m.group(1)!);
    if (perUnitMg == null || perUnitMg <= 0) return null;
    return perUnitMg * _doseQty * slotsCount;
  }

  String _selectedTradeNameEn = '';
  String _selectedScientificName = 'مسجل ضمن الدليل الدوائي المصري المعتمد';
  List<String> _selectedAtcCodes = const [];
  List<Map<String, Object?>> _catalogSuggestions = const [];
  PatientMedicationItem? _existingEditingItem;
  Timer? _searchDebounceTimer;
  int _searchGeneration = 0;

  static const List<(String, IconData)> _dosageForms = [
    ('أقراص', Icons.medication_rounded),
    ('كبسولات', Icons.vaccines_rounded),
    ('شراب', Icons.local_drink_rounded),
    ('حقن', Icons.colorize_rounded),
    ('قطرات', Icons.water_drop_rounded),
    ('أخرى', Icons.more_horiz_rounded),
  ];

  static const List<String> _frequencyOptions = [
    'مرة يومياً (صباحاً)',
    'مرتان يومياً (صباحاً ومساءً)',
    'ثلاث مرات يومياً',
    'عند اللزوم',
  ];

  static const List<String> _mealOptions = [
    'قبل الأكل',
    'بعد الأكل',
    'مع الوجبة',
    'حسب إرشادات الطبيب',
  ];

  bool get _isEditMode => widget.editingMedicationId != null;

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final items = context.read<MedicationsBloc>().state.items;
        final match = items
            .where((m) => m.id == widget.editingMedicationId)
            .firstOrNull;
        if (match != null) {
          setState(() {
            _existingEditingItem = match;
            _nameController.text = match.tradeNameAr;
            _concentrationController.text = match.concentrationAr;
            _notesController.text = match.notesAr;
            _selectedTradeNameEn = match.tradeNameEn;
            _selectedScientificName = match.scientificName;
            _selectedAtcCodes = List<String>.from(match.atcCodes);
            _doseQty = match.doseQty;
            _selectedFrequency = _frequencyOptions.contains(match.frequencyAr)
                ? match.frequencyAr
                : (match.frequencyAr.contains('ثلاث')
                    ? _frequencyOptions[2]
                    : (match.frequencyAr.contains('مرت')
                        ? _frequencyOptions[1]
                        : (match.frequencyAr.contains('لزوم')
                            ? _frequencyOptions[3]
                            : _frequencyOptions.first)));
            _selectedMealTiming = _mealOptions.contains(match.mealTimingAr)
                ? match.mealTimingAr
                : 'بعد الأكل';
            _isChronic = match.isChronic;
            _firstDoseTime = _parseTimeOrFallback(
              match.scheduledTimeAr,
              const TimeOfDay(hour: 8, minute: 0),
            );
            if (match.extraScheduleTimesAr.isNotEmpty) {
              _secondDoseTime = _parseTimeOrFallback(
                match.extraScheduleTimesAr.first,
                const TimeOfDay(hour: 20, minute: 0),
              );
            }
            if (match.extraScheduleTimesAr.length > 1) {
              _thirdDoseTime = _parseTimeOrFallback(
                match.extraScheduleTimesAr[1],
                const TimeOfDay(hour: 14, minute: 0),
              );
            }
            final knownForm = _dosageForms
                .map((e) => e.$1)
                .where((f) => match.dosageFormAr.contains(f))
                .firstOrNull;
            if (knownForm != null) _selectedForm = knownForm;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _nameController.dispose();
    _concentrationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _searchCatalog(String query) async {
    _searchDebounceTimer?.cancel();
    final q = query.trim();
    if (q.length < 2) {
      _searchGeneration++;
      if (_catalogSuggestions.isNotEmpty) {
        setState(() => _catalogSuggestions = const []);
      }
      return;
    }
    final gen = ++_searchGeneration;
    _searchDebounceTimer = Timer(const Duration(milliseconds: 220), () async {
      var hits = <Map<String, Object?>>[];
      if (sl.isRegistered<OfflineDrugCatalogService>() &&
          sl<OfflineDrugCatalogService>().isInitialized) {
        hits = await sl<OfflineDrugCatalogService>().search(q);
      }
      if (hits.isEmpty &&
          sl.isRegistered<SanadOfflineFirstRepository>() &&
          SanadServiceLocator.currentJwtAccessToken != null) {
        try {
          final remote =
              await sl<SanadOfflineFirstRepository>().searchDrugCatalogRemote(q);
          hits = remote.map((r) => Map<String, Object?>.from(r)).toList();
        } catch (_) {}
      }
      if (!mounted || gen != _searchGeneration) return;
      setState(() => _catalogSuggestions = hits.take(5).toList());
    });
  }

  void _applyCatalogHit(Map<String, Object?> hit) {
    final arName = (hit['trade_name_ar'] ?? '').toString();
    final enName = (hit['trade_name_en'] ?? arName).toString();
    final atcList = <String>[];
    final ingredientNames = <String>[];
    final rawIngredients = hit['ingredients_json']?.toString();
    if (rawIngredients != null && rawIngredients.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawIngredients) as List<dynamic>;
        for (final entry in decoded) {
          if (entry is Map) {
            final atc = entry['atc']?.toString();
            final name = entry['name']?.toString();
            if (atc != null && atc.isNotEmpty) atcList.add(atc);
            if (name != null && name.isNotEmpty) ingredientNames.add(name);
          }
        }
      } catch (_) {}
    }

    setState(() {
      _nameController.text = arName.isNotEmpty ? arName : enName;
      _selectedTradeNameEn = enName;
      _selectedScientificName = ingredientNames.isNotEmpty
          ? ingredientNames.join(' + ')
          : 'مسجل ضمن الدليل الدوائي المصري المعتمد';
      _selectedAtcCodes = atcList;
      _catalogSuggestions = const [];
    });
  }

  List<String> _inferAtcCodes(String tradeName) {
    if (_selectedAtcCodes.isNotEmpty) return _selectedAtcCodes;
    final normalized = tradeName.trim().toLowerCase();
    if (normalized.contains('بنادول') ||
        normalized.contains('panadol') ||
        normalized.contains('باراسيتامول')) {
      return const ['N02BE01'];
    }
    if (normalized.contains('كونكور') || normalized.contains('concor')) {
      return const ['C07AB07'];
    }
    if (normalized.contains('جلوكوفاج') ||
        normalized.contains('ميتفورمين') ||
        normalized.contains('glucophage')) {
      return const ['A10BA02'];
    }
    if (normalized.contains('ليبيتور') || normalized.contains('lipitor')) {
      return const ['C10AA05'];
    }
    if (normalized.contains('أملوديبين') || normalized.contains('amlodipine')) {
      return const ['C08CA01'];
    }
    if (normalized.contains('أسبرين') ||
        normalized.contains('أسبيرين') ||
        normalized.contains('aspirin')) {
      return const ['B01AC06'];
    }
    return const [];
  }

  String _formatTimeAr(TimeOfDay t) {
    final isPm = t.hour >= 12;
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final mm = t.minute.toString().padLeft(2, '0');
    return '$h12:$mm ${isPm ? "مساءً" : "صباحاً"}';
  }

  String _formatDateAr(DateTime d) {
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  PatientMedicationItem _buildMedicationDraft() {
    final name = _nameController.text.trim();
    final showSecondSlot = _selectedFrequency.startsWith('مرتان') ||
        _selectedFrequency.startsWith('ثلاث');
    final showThirdSlot = _selectedFrequency.startsWith('ثلاث');
    final extras = <String>[
      if (showSecondSlot) _formatTimeAr(_secondDoseTime),
      if (showThirdSlot) _formatTimeAr(_thirdDoseTime),
    ];
    return PatientMedicationItem(
      id: _existingEditingItem?.id ??
          'med_${DateTime.now().millisecondsSinceEpoch}',
      tradeNameAr: name,
      tradeNameEn: _selectedTradeNameEn.isNotEmpty ? _selectedTradeNameEn : name,
      scientificName: _selectedScientificName,
      concentrationAr: _concentrationController.text.trim(),
      dosageFormAr: _selectedForm,
      doseQty: _doseQty,
      frequencyAr: _selectedFrequency,
      mealTimingAr: _selectedMealTiming,
      scheduledTimeAr: _formatTimeAr(_firstDoseTime),
      extraScheduleTimesAr: extras,
      doseStatus: _existingEditingItem?.doseStatus ?? 'UPCOMING',
      remainingStockPills: _existingEditingItem?.remainingStockPills ?? 30,
      isChronic: _isChronic,
      isPaused: _existingEditingItem?.isPaused ?? false,
      atcCodes: _inferAtcCodes(name),
      notesAr: _notesController.text.trim(),
      scheduleId: _existingEditingItem?.scheduleId,
      doseLogId: _existingEditingItem?.doseLogId,
    );
  }

  void _onSavePressed() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final draft = _buildMedicationDraft();
    final dailyMg = _computeDailyTotalMg(1 + draft.extraScheduleTimesAr.length);
    if (_isEditMode && _existingEditingItem != null) {
      context.read<MedicationsBloc>().add(
            MedicationUpdatedRequested(
              draft,
              dailyTotalMg: dailyMg,
            ),
          );
    } else {
      context.read<MedicationsBloc>().add(
            MedicationAddedRequested(
              draft,
              dailyTotalMg: dailyMg,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<MedicationsBloc, MedicationsState>(
      listenWhen: (prev, curr) =>
          prev.ddiWarningNonce != curr.ddiWarningNonce ||
          prev.feedbackNonce != curr.feedbackNonce,
      listener: (context, state) {
        if (state.ddiConflictWarningAr != null) {
          _showGate1AtcConflictDialog(
            context,
            state.ddiConflictWarningAr!,
            isDuplicateAtc: state.ddiConflictIsDuplicateAtc,
            isFatal: state.ddiConflictIsFatal,
          );
        } else if (state.lastFeedbackAr != null &&
            (state.lastFeedbackAr!.contains('تم حفظ') ||
                state.lastFeedbackAr!.contains('وحفظ') ||
                state.lastFeedbackAr!.contains('بأمان') ||
                state.lastFeedbackAr!.contains('تعديلات'))) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.lastFeedbackAr!),
              backgroundColor: AppColors.onGreenDark,
            ),
          );
          if (context.canPop()) context.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        body: SafeArea(
          child: Column(
            children: [
              SanadSubScreenHeader(
                title: _isEditMode ? 'تعديل بيانات الدواء' : 'إضافة دواء جديد',
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimensions.pageHorizontalMargin,
                      8,
                      AppDimensions.pageHorizontalMargin,
                      32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: AppColors.supportNavyGradient,
                            borderRadius:
                                BorderRadius.circular(AppDimensions.radiusCard),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: SvgPicture.asset(
                                  'assets/illustrations/m3/s28_addmed_f3232.svg',
                                  placeholderBuilder: (_) => const Icon(
                                    Icons.medication_liquid_rounded,
                                    color: AppColors.sanadWarmGold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isEditMode
                                          ? 'تحديث بيانات وجرعات الدواء'
                                          : 'إضافة دواء جديد',
                                      style: AppTypography.bodyEmphasizedLg
                                          .copyWith(color: Colors.white),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'مدعوم بدليل ٢٥,٠٢٠ دواء مصري وفحص التداخلات الدوائية (DDInter 2.0).',
                                      style: AppTypography.captionNavXs.copyWith(
                                        color: AppColors.softBlueContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _buildBasicInfoCard(),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _buildDosageAndScheduleCard(),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _buildDurationAndNotesCard(),
                        const SizedBox(height: 20),
                        SanadPrimaryButton(
                          label: _isEditMode
                              ? 'حفظ تعديلات الدواء'
                              : 'حفظ الدواء وجدولة التذكيرات',
                          leadingIcon: _isEditMode
                              ? Icons.save_rounded
                              : Icons.alarm_add_rounded,
                          onPressed: _onSavePressed,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBasicInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('معلومات الدواء الأساسية', style: AppTypography.titleSectionSm),
          const SizedBox(height: 14),
          Text('اسم الدواء *', style: AppTypography.labelBadgeSm),
          const SizedBox(height: 6),
          TextFormField(
            controller: _nameController,
            onChanged: (v) {
              _selectedAtcCodes = const [];
              _searchCatalog(v);
            },
            validator: (v) =>
                (v == null || v.trim().length < 2) ? 'يرجى إدخال اسم الدواء' : null,
            decoration: const InputDecoration(
              hintText: 'ابحث في الدليل المصري: بنادول، كونكور، جلوكوفاج...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          if (_catalogSuggestions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.interactiveMedicalBlue),
              ),
              child: Column(
                children: [
                  for (final hit in _catalogSuggestions)
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.verified_outlined,
                        color: AppColors.interactiveMedicalBlue,
                        size: 18,
                      ),
                      title: Text(
                        (hit['trade_name_ar'] ?? hit['trade_name_en'] ?? '')
                            .toString(),
                        style: AppTypography.labelBadgeSm
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        (hit['trade_name_en'] ?? '').toString(),
                        style: AppTypography.captionNavXs,
                      ),
                      onTap: () => _applyCatalogHit(hit),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in const [
                'بنادول إكسترا',
                'جلوكوفاج XR',
                'ليبيتور 20 مجم',
              ])
                ActionChip(
                  label: Text(preset, style: AppTypography.captionNavXs),
                  onPressed: () {
                    setState(() {
                      _nameController.text = preset;
                      _selectedAtcCodes = const [];
                    });
                    _searchCatalog(preset);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text('التركيز / القوة *', style: AppTypography.labelBadgeSm),
          const SizedBox(height: 6),
          TextFormField(
            controller: _concentrationController,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'يرجى إدخال تركيز الدواء' : null,
            decoration: const InputDecoration(
              hintText: '500 ملجم',
              prefixIcon: Icon(Icons.science_outlined),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'شكل الدواء (نوع المستحضر)',
            style: AppTypography.labelBadgeSm,
          ),
          const SizedBox(height: 10),
          for (int row = 0; row < _dosageForms.length; row += 2) ...[
            if (row > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildFormOption(_dosageForms[row])),
                  const SizedBox(width: 8),
                  Expanded(child: _buildFormOption(_dosageForms[row + 1])),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFormOption((String, IconData) entry) {
    final selected = _selectedForm == entry.$1;
    final dur = SanadMotion.durationOf(context, SanadMotion.micro);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _selectedForm = entry.$1),
      child: AnimatedContainer(
        duration: dur,
        curve: SanadMotion.standardCurve,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.softBlueContainer
              : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppColors.interactiveMedicalBlue
                : AppColors.dividerHairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              entry.$2,
              size: 18,
              color: selected
                  ? AppColors.primaryBrandNavy
                  : AppColors.textMutedCaption,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: AnimatedDefaultTextStyle(
                duration: dur,
                curve: SanadMotion.standardCurve,
                style: AppTypography.labelBadgeSm.copyWith(
                  color: selected
                      ? AppColors.primaryBrandNavy
                      : AppColors.textBodySecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
                child: Text(
                  entry.$1,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDosageAndScheduleCard() {
    final showSecondSlot = _selectedFrequency.startsWith('مرتان') ||
        _selectedFrequency.startsWith('ثلاث');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('الجرعة ومواعيد التذكير', style: AppTypography.titleSectionSm),
          const SizedBox(height: 14),
          Text(
            'كمية الجرعة في المرة الواحدة',
            style: AppTypography.labelBadgeSm,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed:
                      _doseQty > 1 ? () => setState(() => _doseQty--) : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Flexible(
                  child: Text(
                    '$_doseQty $_selectedForm',
                    textAlign: TextAlign.center,
                    style: AppTypography.titlePageMd,
                  ),
                ),
                IconButton(
                  onPressed: _doseQty < 6
                      ? () => setState(() => _doseQty++)
                      : null,
                  icon: const Icon(
                    Icons.add_circle_rounded,
                    color: AppColors.primaryBrandNavy,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('تكرار الاستخدام', style: AppTypography.labelBadgeSm),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              final nextIdx =
                  (_frequencyOptions.indexOf(_selectedFrequency) + 1) %
                      _frequencyOptions.length;
              setState(() => _selectedFrequency = _frequencyOptions[nextIdx]);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderOutline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedFrequency,
                      style: AppTypography.bodyEmphasizedLg,
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'مواعيد التنبيه اليومية (اضغط للتعديل)',
            style: AppTypography.labelBadgeSm,
          ),
          const SizedBox(height: 8),
          _ReminderSlotRow(
            label: 'الجرعة الصباحية الأولى',
            time: _formatTimeAr(_firstDoseTime),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: _firstDoseTime,
              );
              if (picked != null && mounted) {
                setState(() => _firstDoseTime = picked);
              }
            },
          ),
          if (showSecondSlot) ...[
            const SizedBox(height: 8),
            _ReminderSlotRow(
              label: 'الجرعة المسائية الثانية',
              time: _formatTimeAr(_secondDoseTime),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _secondDoseTime,
                );
                if (picked != null && mounted) {
                  setState(() => _secondDoseTime = picked);
                }
              },
            ),
          ],
          if (_selectedFrequency.startsWith('ثلاث')) ...[
            const SizedBox(height: 8),
            _ReminderSlotRow(
              label: 'الجرعة الثالثة (منتصف اليوم)',
              time: _formatTimeAr(_thirdDoseTime),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _thirdDoseTime,
                );
                if (picked != null && mounted) {
                  setState(() => _thirdDoseTime = picked);
                }
              },
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'تعليمات أخذ الدواء مع الأكل',
            style: AppTypography.labelBadgeSm,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _mealOptions)
                ChoiceChip(
                  label: Text(option),
                  selected: _selectedMealTiming == option,
                  selectedColor: AppColors.softBlueContainer,
                  onSelected: (_) =>
                      setState(() => _selectedMealTiming = option),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDurationAndNotesCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusCard),
        border: Border.all(color: AppColors.dividerHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('مدة العلاج وملاحظات', style: AppTypography.titleSectionSm),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _startDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2032),
              );
              if (picked != null && mounted) {
                setState(() => _startDate = picked);
              }
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 18,
                    color: AppColors.interactiveMedicalBlue,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تاريخ البدء: ${_formatDateAr(_startDate)}',
                      style: AppTypography.bodyDefaultMd.copyWith(
                        color: AppColors.textPrimaryInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.edit_calendar_rounded,
                    size: 18,
                    color: AppColors.textMutedCaption,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'علاج مستمر (دائم)',
                      style: AppTypography.bodyEmphasizedLg,
                    ),
                    Text(
                      'للأمراض المزمنة مثل الضغط والسكري',
                      style: AppTypography.captionNavXs,
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isChronic,
                activeThumbColor: AppColors.primaryBrandNavy,
                onChanged: (v) => setState(() => _isChronic = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('ملاحظات إضافية (اختياري)', style: AppTypography.labelBadgeSm),
          const SizedBox(height: 6),
          TextFormField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'مثال: يؤخذ مع كوب ماء دافئ، تجنب القيادة بعد الجرعة...',
            ),
          ),
        ],
      ),
    );
  }

  void _showGate1AtcConflictDialog(
    BuildContext context,
    String warningText, {
    required bool isDuplicateAtc,
    bool isFatal = false,
  }) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.cardSurfaceWhite,
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.emergencyCrimson,
              size: 28,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isFatal
                    ? 'حظر طبي صارم — تداخل خطير'
                    : (isDuplicateAtc
                        ? 'تحذير تكرار المادة الفعالة (ATC)'
                        : 'تحذير تداخل دوائي (DDInter 2.0)'),
                style: AppTypography.titleSectionSm.copyWith(
                  color: AppColors.emergencyCrimson,
                ),
              ),
            ),
          ],
        ),
        content: Text(warningText, style: AppTypography.bodyDefaultMd),
        actions: [
          TextButton(
            onPressed: () {
              context
                  .read<MedicationsBloc>()
                  .add(const MedicationDdiWarningCleared());
              Navigator.of(dlgCtx).pop();
            },
            child: const Text('إلغاء الإضافة'),
          ),
          if (!isFatal)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBrandNavy,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.of(dlgCtx).pop();
                final draft = _buildMedicationDraft();
                final dailyMg =
                    _computeDailyTotalMg(1 + draft.extraScheduleTimesAr.length);
                context.read<MedicationsBloc>().add(
                      MedicationAddedRequested(
                        draft,
                        replaceConflicting: isDuplicateAtc,
                        acknowledgeDdiCaution: !isDuplicateAtc,
                        dailyTotalMg: dailyMg,
                      ),
                    );
              },
              child: Text(
                isDuplicateAtc
                    ? 'استبدال المتعارض بأمان'
                    : 'تأكيد تحت إشراف الطبيب',
              ),
            ),
        ],
      ),
    );
  }
}

class _ReminderSlotRow extends StatelessWidget {
  final String label;
  final String time;
  final VoidCallback onTap;

  const _ReminderSlotRow({
    required this.label,
    required this.time,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.notifications_active_outlined,
              size: 20,
              color: AppColors.interactiveMedicalBlue,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: AppTypography.labelBadgeSm),
            ),
            Text(
              time,
              style: AppTypography.bodyEmphasizedLg.copyWith(
                color: AppColors.primaryBrandNavy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
