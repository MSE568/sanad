import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/services/tts_voice_service.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/medications_bloc.dart';

/// Screen 27 — Medication Details (`تفاصيل الدواء` — Figma Node `2001:5851`).
class MedicationDetailsScreen extends StatefulWidget {
  final String medicationId;

  const MedicationDetailsScreen({
    super.key,
    this.medicationId = '',
  });

  @override
  State<MedicationDetailsScreen> createState() =>
      _MedicationDetailsScreenState();
}

class _MedicationDetailsScreenState extends State<MedicationDetailsScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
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
          builder: (context, state) {
            final med = widget.medicationId.isEmpty
                ? (state.items.isNotEmpty ? state.items.first : null)
                : state.items
                    .where((m) => m.id == widget.medicationId)
                    .firstOrNull;
            if (med == null) {
              return Column(
                children: [
                  const SanadSubScreenHeader(title: 'تفاصيل الدواء'),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'لم يتم العثور على هذا الدواء في قائمتك الحالية.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyDefaultMd,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            CareCircleQrState? careState;
            try {
              careState = context.watch<CareCircleQrBloc>().state;
            } catch (_) {}
            final linkedDoctor = careState?.directoryEntries
                .where((e) => e.roleCategory == 'DOCTOR' && e.isConnected)
                .firstOrNull;

            final dosesPerDay = math.max(
              1 + med.extraScheduleTimesAr.length,
              med.frequencyAr.contains('مرتان')
                  ? 2
                  : (med.frequencyAr.contains('ثلاث') ? 3 : 1),
            );
            final unitsPerDay = math.max(1, dosesPerDay * med.doseQty);
            final daysRemaining = (med.remainingStockPills / unitsPerDay).floor();

            return Column(
              children: [
                SanadSubScreenHeader(
                  title: 'تفاصيل الدواء',
                  trailingAction: TextButton(
                    onPressed: () => context.push(
                      '${RouteNames.addMedication}?editId=${med.id}',
                    ),
                    child: Text(
                      'تعديل',
                      style: AppTypography.labelBadgeSm.copyWith(
                        color: AppColors.interactiveMedicalBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Expanded(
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
                        _MedicationHeroCard(med: med),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _DosageAndDoctorSection(
                          med: med,
                          doctorNameAr:
                              linkedDoctor?.nameAr ?? 'طبيبك المعالج في سَنَد',
                          doctorSpecialtyAr: linkedDoctor?.subtitleAr ??
                              'يرجى مراجعة الجرعات مع الطبيب المعالج',
                        ),
                        const SizedBox(height: 16),
                        _HomeStockRefillCard(
                          remainingPills: med.remainingStockPills,
                          daysRemaining: daysRemaining,
                          onRefillPressed: () => context
                              .read<MedicationsBloc>()
                              .add(MedicationRefillOrdered(med.id)),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _ReminderScheduleCard(
                          med: med,
                          dosesPerDay: dosesPerDay,
                          morningEnabled: !med.isPaused,
                          eveningEnabled: !med.isPaused,
                          onMorningChanged: (_) => context
                              .read<MedicationsBloc>()
                              .add(MedicationPauseToggled(med.id)),
                          onEveningChanged: (_) => context
                              .read<MedicationsBloc>()
                              .add(MedicationPauseToggled(med.id)),
                          onAddScheduleTap: () => _pickAndAddSchedule(context, med),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        _MedicalTeamGuidanceCard(
                          med: med,
                          onOpenLeaflet: () =>
                              _showSimplifiedLeafletSheet(context, med),
                        ),
                        const SizedBox(
                          height: AppDimensions.sectionVerticalSpacing,
                        ),
                        Text(
                          'إجراءات إدارة الدواء',
                          style: AppTypography.titleSectionSm,
                        ),
                        const SizedBox(height: 12),
                        _ManagementActionTile(
                          label: 'تعديل بيانات وجرعات الدواء',
                          icon: Icons.edit_note_rounded,
                          color: AppColors.primaryBrandNavy,
                          onTap: () => context.push(
                            '${RouteNames.addMedication}?editId=${med.id}',
                          ),
                        ),
                        const SizedBox(height: 10),
                        _ManagementActionTile(
                          label: med.isPaused
                              ? 'استئناف تذكيرات الدواء'
                              : 'إيقاف الدواء مؤقتاً',
                          icon: med.isPaused
                              ? Icons.play_circle_outline_rounded
                              : Icons.pause_circle_outline_rounded,
                          color: AppColors.onAmberDark,
                          onTap: () => context
                              .read<MedicationsBloc>()
                              .add(MedicationPauseToggled(med.id)),
                        ),
                        const SizedBox(height: 10),
                        _ManagementActionTile(
                          label: 'حذف الدواء من قائمتي',
                          icon: Icons.delete_outline_rounded,
                          color: AppColors.emergencyCrimson,
                          onTap: () => _confirmDeleteMedication(context, med),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _pickAndAddSchedule(
    BuildContext context,
    PatientMedicationItem med,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 20, minute: 0),
    );
    if (picked == null || !context.mounted) return;
    final isPm = picked.hour >= 12;
    final h12 = picked.hour % 12 == 0 ? 12 : picked.hour % 12;
    final mm = picked.minute.toString().padLeft(2, '0');
    final formatted = '$h12:$mm ${isPm ? "مساءً" : "صباحاً"}';
    context.read<MedicationsBloc>().add(
          MedicationScheduleTimeAdded(
            medicationId: med.id,
            scheduledTimeAr: formatted,
          ),
        );
  }

  String _buildDrugSpecificLeaflet(PatientMedicationItem med) {
    final atc = med.atcCodes.isNotEmpty ? med.atcCodes.first : '';
    if (atc.startsWith('C07')) {
      return '• دواعي الاستعمال: تنظيم ضغط الدم ومعدل نبضات القلب وحماية الشرايين.\n'
          '• إرشادات هامة: يُؤخذ في نفس الموعد يومياً، ولا يُوقف فجأة دون مراجعة الطبيب.\n'
          '• متى تتصل بالطبيب؟ عند الشعور بدوار شديد أو انخفاض النبض أقل من ٥٠ نبضة/دقيقة.';
    }
    if (atc.startsWith('C08')) {
      return '• دواعي الاستعمال: خفض ضغط الدم المرتفع وتوسيع الأوعية الدموية.\n'
          '• إرشادات هامة: يُؤخذ بانتظام في موعده المحدد (${med.scheduledTimeAr}) مع النهوض ببطء لتجنب الدوار.\n'
          '• متى تتصل بالطبيب؟ عند ملاحظة تورم بالكاحلين أو هبوط ملحوظ في الضغط.';
    }
    if (atc.startsWith('N02')) {
      return '• دواعي الاستعمال: مسكن للألم وخافض للحرارة.\n'
          '• إرشادات هامة: لا تتجاوز الجرعة الموصوفة (${med.concentrationAr}) وتجنب الجمع مع أدوية أخرى تحتوي على الباراسيتامول.\n'
          '• متى تتصل بالطبيب؟ إذا استمرت الحرارة أو الألم لأكثر من ٣ أيام.';
    }
    if (atc.startsWith('A10')) {
      return '• دواعي الاستعمال: تنظيم مستوى السكر في الدم.\n'
          '• إرشادات هامة: يُفضل تناوله مع الوجبات أو بعدها مباشرة لتقليل اضطرابات المعدة.\n'
          '• متى تتصل بالطبيب؟ عند الشعور بدوخة أو تعرق شديد (علامات هبوط السكر).';
    }
    if (atc.startsWith('A11')) {
      return '• دواعي الاستعمال: مكمل غذائي لدعم صحة العظام والمناعة.\n'
          '• إرشادات هامة: يُفضل تناوله بعد الوجبة الرئيسية لتحسين الامتصاص.\n'
          '• متى تتصل بالطبيب؟ قبل مضاعفة الجرعة أو الجمع مع مكملات فيتامينات أخرى.';
    }
    return '• الاسم العلمي: ${med.scientificName}.\n'
        '• تعليمات الجرعة: ${med.frequencyAr} — ${med.mealTimingAr}.\n'
        '• ملاحظات سريرية: ${med.notesAr.isNotEmpty ? med.notesAr : "التزم بالجرعة الموصوفة وراجع طبيبك عند ظهور أي أعراض جانبية."}';
  }

  void _showSimplifiedLeafletSheet(
    BuildContext context,
    PatientMedicationItem med,
  ) {
    final leafletText = _buildDrugSpecificLeaflet(med);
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
                Text(
                  'النشرة الدوائية المبسطة — ${med.tradeNameAr}',
                  style: AppTypography.titlePageMd,
                ),
                const SizedBox(height: 10),
                Text(
                  leafletText,
                  style: AppTypography.bodyDefaultMd.copyWith(height: 1.65),
                ),
                const SizedBox(height: 18),
                SanadPrimaryButton(
                  label: 'استمع للنشرة بالصوت الواضح',
                  leadingIcon: Icons.volume_up_rounded,
                  onPressed: () async {
                    if (sl.isRegistered<TtsVoiceService>()) {
                      try {
                        await sl<TtsVoiceService>().speakArabic(
                          'النشرة المبسطة لدواء ${med.tradeNameAr}. $leafletText',
                        );
                      } catch (_) {}
                    }
                    if (sheetCtx.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'جاري قراءة النشرة الدوائية لـ (${med.tradeNameAr}) بالصوت الواضح.',
                          ),
                          backgroundColor: AppColors.primaryBrandNavy,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _confirmDeleteMedication(
    BuildContext context,
    PatientMedicationItem med,
  ) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(
          'تأكيد حذف الدواء',
          style: AppTypography.titleSectionSm,
        ),
        content: Text(
          'هل أنت متأكد من حذف (${med.tradeNameAr}) وإلغاء منبهاته القادمة؟',
          style: AppTypography.bodyDefaultMd,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emergencyCrimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              context.read<MedicationsBloc>().add(MedicationDeleted(med.id));
              Navigator.of(dlgCtx).pop();
              context.pop();
            },
            child: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }
}

class _MedicationHeroCard extends StatelessWidget {
  final PatientMedicationItem med;

  const _MedicationHeroCard({required this.med});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardSurfaceWhite,
        borderRadius: BorderRadius.circular(AppDimensions.radiusHero),
        border: Border.all(color: AppColors.dividerHairline),
        boxShadow: AppDimensions.cardAmbientShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: med.isPaused
                      ? AppColors.softAmberBadge
                      : AppColors.softGreenContainer,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  med.isPaused
                      ? 'متوقف مؤقتاً'
                      : 'نشط • التنبيهات مفعلة',
                  style: AppTypography.captionNavXs.copyWith(
                    color: med.isPaused
                        ? AppColors.onAmberDeep
                        : AppColors.onGreenDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (med.isChronic)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.softBlueContainer,
                    borderRadius:
                        BorderRadius.circular(AppDimensions.radiusPill),
                  ),
                  child: Text(
                    'علاج مزمن',
                    style: AppTypography.captionNavXs.copyWith(
                      color: AppColors.deepMedicalBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/illustrations/m3/s27_meddet_6fb1f.png',
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 72,
                    height: 72,
                    color: AppColors.softBlueContainer,
                    child: const Icon(
                      Icons.medication_rounded,
                      color: AppColors.primaryBrandNavy,
                      size: 36,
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
                      '${med.tradeNameAr} (${med.tradeNameEn})',
                      style: AppTypography.titlePageMd,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      med.scientificName,
                      style: AppTypography.bodyDefaultMd,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _InfoChip(label: med.dosageFormAr),
                        _InfoChip(label: med.concentrationAr),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.alarm_rounded,
                  color: AppColors.interactiveMedicalBlue,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الجرعة القادمة المجدولة',
                        style: AppTypography.captionNavXs,
                      ),
                      Text(
                        med.doseStatus == 'TAKEN'
                            ? 'غداً، ${med.scheduledTimeAr}'
                            : 'اليوم، ${med.scheduledTimeAr}',
                        style: AppTypography.bodyEmphasizedLg,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => context
                      .read<MedicationsBloc>()
                      .add(MedicationDoseTaken(med.id)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBrandNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'سجل التناول',
                    style: AppTypography.labelBadgeSm.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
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

class _InfoChip extends StatelessWidget {
  final String label;

  const _InfoChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerMid,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppTypography.captionNavXs.copyWith(
          color: AppColors.textPrimaryInk,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DosageAndDoctorSection extends StatelessWidget {
  final PatientMedicationItem med;
  final String doctorNameAr;
  final String doctorSpecialtyAr;

  const _DosageAndDoctorSection({
    required this.med,
    required this.doctorNameAr,
    required this.doctorSpecialtyAr,
  });

  @override
  Widget build(BuildContext context) {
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
          Text(
            'تفاصيل الجرعة والاستخدام',
            style: AppTypography.titleSectionSm,
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('كمية الجرعة', style: AppTypography.captionNavXs),
                        const SizedBox(height: 4),
                        Text(
                          med.doseQty == 1
                              ? '1 ${med.dosageFormAr}'
                              : '${med.doseQty} ${med.dosageFormAr}',
                          style: AppTypography.bodyEmphasizedLg,
                        ),
                        Text(
                          med.concentrationAr,
                          style: AppTypography.captionNavXs,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تكرار الاستخدام',
                          style: AppTypography.captionNavXs,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          med.frequencyAr,
                          style: AppTypography.bodyEmphasizedLg,
                        ),
                        Text(
                          med.scheduledTimeAr,
                          style: AppTypography.captionNavXs,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.restaurant_rounded,
                  color: AppColors.interactiveMedicalBlue,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تعليمات الوجبة والماء',
                        style: AppTypography.captionNavXs,
                      ),
                      Text(
                        med.mealTimingAr,
                        style: AppTypography.bodyDefaultMd.copyWith(
                          color: AppColors.textPrimaryInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 26),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.softBlueContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.medical_services_rounded,
                  color: AppColors.primaryBrandNavy,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الطبيب المشرف', style: AppTypography.captionNavXs),
                    Text(
                      doctorNameAr,
                      style: AppTypography.bodyEmphasizedLg,
                    ),
                    Text(
                      doctorSpecialtyAr,
                      style: AppTypography.captionNavXs,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            med.isChronic ? 'خطة علاجية مستمرة' : 'فترة علاجية محددة',
            style: AppTypography.captionNavXs,
          ),
        ],
      ),
    );
  }
}

class _HomeStockRefillCard extends StatelessWidget {
  final int remainingPills;
  final int daysRemaining;
  final VoidCallback onRefillPressed;

  const _HomeStockRefillCard({
    required this.remainingPills,
    required this.daysRemaining,
    required this.onRefillPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SanadStatusCard(
      rightAccentColor: AppColors.sanadWarmGold,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مخزون الدواء المتبقي في المنزل',
                  style: AppTypography.captionNavXs,
                ),
                const SizedBox(height: 4),
                Text(
                  'يكفي لمدة $daysRemaining يوماً ($remainingPills قرصاً)',
                  style: AppTypography.bodyEmphasizedLg,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: onRefillPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryBrandNavy,
              side: const BorderSide(color: AppColors.primaryBrandNavy),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'طلب إعادة صرف',
              style: AppTypography.captionNavXs.copyWith(
                color: AppColors.primaryBrandNavy,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderScheduleCard extends StatelessWidget {
  final PatientMedicationItem med;
  final int dosesPerDay;
  final bool morningEnabled;
  final bool eveningEnabled;
  final ValueChanged<bool> onMorningChanged;
  final ValueChanged<bool> onEveningChanged;
  final VoidCallback onAddScheduleTap;

  const _ReminderScheduleCard({
    required this.med,
    required this.dosesPerDay,
    required this.morningEnabled,
    required this.eveningEnabled,
    required this.onMorningChanged,
    required this.onEveningChanged,
    required this.onAddScheduleTap,
  });

  @override
  Widget build(BuildContext context) {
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'مواعيد التذكير اليومية',
                style: AppTypography.titleSectionSm,
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onAddScheduleTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    '+ إضافة موعد',
                    style: AppTypography.labelBadgeSm.copyWith(
                      color: AppColors.interactiveMedicalBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تفعيل منبهات الدواء (${med.scheduledTimeAr})',
                      style: AppTypography.bodyEmphasizedLg,
                    ),
                    Text(
                      med.isPaused
                          ? 'التنبيهات متوقفة مؤقتاً لجميع مواعيد هذا الدواء'
                          : (med.doseStatus == 'TAKEN'
                              ? 'الجرعة الأساسية (${med.doseQty} وحدة) • تم التناول'
                              : 'الجرعة المجدولة (${med.doseQty} وحدة) • مفعل'),
                      style: AppTypography.captionNavXs,
                    ),
                  ],
                ),
              ),
              Switch(
                value: morningEnabled,
                activeThumbColor: AppColors.primaryBrandNavy,
                onChanged: onMorningChanged,
              ),
            ],
          ),
          for (final extraTime in med.extraScheduleTimesAr) ...[
            const Divider(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(extraTime, style: AppTypography.bodyEmphasizedLg),
                      Text(
                        med.isPaused
                            ? 'موعد تذكير إضافي (${med.doseQty} وحدة) • متوقف مؤقتاً'
                            : 'موعد تذكير إضافي (${med.doseQty} وحدة) • مفعل',
                        style: AppTypography.captionNavXs,
                      ),
                    ],
                  ),
                ),
                Icon(
                  med.isPaused
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_active_outlined,
                  color: med.isPaused
                      ? AppColors.textMutedCaption
                      : AppColors.interactiveMedicalBlue,
                  size: 20,
                ),
              ],
            ),
          ],
          if (med.extraScheduleTimesAr.isEmpty && dosesPerDay >= 2) ...[
            const Divider(height: 16),
            Text(
              'التكرار محدد كـ (${med.frequencyAr}) — اضغط "+ إضافة موعد" لضبط الموعد الإضافي.',
              style: AppTypography.captionNavXs,
            ),
          ] else if (med.extraScheduleTimesAr.isEmpty) ...[
            const Divider(height: 16),
            Text(
              'ملاحظة الجدول اليومي: يُؤخذ (${med.tradeNameAr}) بمعدل ${med.frequencyAr} في الموعد ${med.scheduledTimeAr}.',
              style: AppTypography.captionNavXs,
            ),
          ],
        ],
      ),
    );
  }
}

class _MedicalTeamGuidanceCard extends StatelessWidget {
  final PatientMedicationItem med;
  final VoidCallback onOpenLeaflet;

  const _MedicalTeamGuidanceCard({
    required this.med,
    required this.onOpenLeaflet,
  });

  @override
  Widget build(BuildContext context) {
    final guidanceText = med.notesAr.isNotEmpty
        ? med.notesAr
        : 'يُؤخذ (${med.tradeNameAr}) بانتظام في نفس التوقيت يومياً (${med.mealTimingAr}). راجع طبيبك المعالج قبل أي تعديل في الجرعة.';

    return SanadStatusCard(
      rightAccentColor: AppColors.interactiveMedicalBlue,
      backgroundColor: AppColors.cardSurfaceWhite,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.health_and_safety_rounded,
                color: AppColors.interactiveMedicalBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'نصيحة الفريق الطبي',
                  style: AppTypography.bodyEmphasizedLg.copyWith(
                    color: AppColors.primaryBrandNavy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            guidanceText,
            style: AppTypography.bodyDefaultMd.copyWith(
              color: AppColors.textPrimaryInk,
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: onOpenLeaflet,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.menu_book_rounded,
                  size: 18,
                  color: AppColors.primaryBrandNavy,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'اقرأ النشرة الدوائية المبسطة',
                    style: AppTypography.labelBadgeSm.copyWith(
                      color: AppColors.primaryBrandNavy,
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
  }
}

class _ManagementActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ManagementActionTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardSurfaceWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.dividerHairline),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.bodyDefaultMd.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
