import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import '../bloc/medications_bloc.dart';
import '../bloc/patient_dashboard_bloc.dart';
import '../bloc/prescription_ocr_bloc.dart';

/// Screen 32 — AI Prescription OCR Review (`مراجعة بيانات الروشتة` — Figma Node `2001:5587`).
class PrescriptionOcrReviewScreen extends StatefulWidget {
  final String jobId;

  const PrescriptionOcrReviewScreen({
    super.key,
    this.jobId = '',
  });

  @override
  State<PrescriptionOcrReviewScreen> createState() =>
      _PrescriptionOcrReviewScreenState();
}

class _PrescriptionOcrReviewScreenState
    extends State<PrescriptionOcrReviewScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.jobId.isNotEmpty &&
          widget.jobId != 'latest' &&
          widget.jobId != 'scan') {
        context
            .read<PrescriptionOcrBloc>()
            .add(OcrJobHydrationRequested(widget.jobId));
      }
    });
  }

  Future<void> _pickAndScanPrescription(BuildContext context) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked != null && context.mounted) {
        context
            .read<PrescriptionOcrBloc>()
            .add(OcrImageScanRequested(File(picked.path)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح الكاميرا؛ تأكد من منح إذن الكاميرا في الإعدادات.'),
          ),
        );
      }
    }
  }

  void _showOcrDdiOverrideDialog(
    BuildContext context,
    String conflictMessageAr,
  ) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.cardSurfaceWhite,
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.emergencyCrimson,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تحذير سلامة دوائية في الروشتة',
                style: AppTypography.titleSectionSm.copyWith(
                  color: AppColors.emergencyCrimson,
                ),
              ),
            ),
          ],
        ),
        content: Text(conflictMessageAr, style: AppTypography.bodyDefaultMd),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('مراجعة الأدوية'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBrandNavy,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(dlgCtx).pop();
              context.read<PrescriptionOcrBloc>().add(
                    const OcrConfirmAndImportRequested(
                      overrideDdiWarning: true,
                    ),
                  );
            },
            child: const Text('اعتماد تحت إشراف الطبيب'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: Column(
          children: [
            const SanadSubScreenHeader(title: 'مراجعة بيانات الروشتة'),
            Expanded(
              child: BlocConsumer<PrescriptionOcrBloc, PrescriptionOcrState>(
                listenWhen: (prev, curr) =>
                    prev.importCompleted != curr.importCompleted ||
                    (prev.importRequiresDdiOverride !=
                            curr.importRequiresDdiOverride &&
                        curr.importRequiresDdiOverride),
                listener: (context, ocrState) {
                  if (ocrState.importCompleted) {
                    context
                        .read<MedicationsBloc>()
                        .add(const MedicationsHydrationRequested());
                    context
                        .read<PatientDashboardBloc>()
                        .add(const DashboardHydrationRequested());
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تم اعتماد واستيراد أدوية الروشتة إلى جدولك اليومي بنجاح.',
                          ),
                          backgroundColor: AppColors.onGreenDark,
                        ),
                      );
                    context.go(RouteNames.patientMedications);
                  } else if (ocrState.importRequiresDdiOverride &&
                      ocrState.errorMessageAr != null) {
                    _showOcrDdiOverrideDialog(
                      context,
                      ocrState.errorMessageAr!,
                    );
                  }
                },
                builder: (context, ocrState) {
                  CareCircleQrState? careState;
                  try {
                    careState = context.watch<CareCircleQrBloc>().state;
                  } catch (_) {}
                  final caregiverName = careState?.directoryEntries
                      .where((e) =>
                          e.roleCategory == 'CAREGIVER' && e.isConnected)
                      .firstOrNull
                      ?.nameAr;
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
                        if (ocrState.isScanning)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Column(
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(height: 12),
                                Text('جاري تحليل الروشتة عبر الذكاء الاصطناعي...'),
                              ],
                            ),
                          ),
                        if (ocrState.errorMessageAr != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SanadStatusCard(
                              rightAccentColor: AppColors.emergencyCrimson,
                              child: Text(
                                ocrState.errorMessageAr!,
                                style: AppTypography.bodyDefaultMd.copyWith(
                                  color: AppColors.emergencyCrimson,
                                ),
                              ),
                            ),
                          ),
                        if (ocrState.extractedItems.isEmpty && !ocrState.isScanning) ...[
                          SanadStatusCard(
                            rightAccentColor: AppColors.interactiveMedicalBlue,
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.document_scanner_rounded,
                                  size: 48,
                                  color: AppColors.interactiveMedicalBlue,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'التقط صورة واضحة للروشتة أو عبوة الدواء لتحليلها واستخراج الأدوية والمواعيد تلقائياً.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyDefaultMd,
                                ),
                                const SizedBox(height: 16),
                                SanadPrimaryButton(
                                  label: 'تصوير الروشتة الآن بالكاميرا',
                                  leadingIcon: Icons.camera_alt_rounded,
                                  onPressed: () =>
                                      _pickAndScanPrescription(context),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        Text(
                          'راجع البيانات المستخرجة قبل إضافتها إلى جدول أدويتك اليومي بدقة وسهولة.',
                          style: AppTypography.bodyDefaultMd,
                        ),
                        const SizedBox(height: 14),
                        _ScannedPrescriptionHeaderCard(
                          doctorTitle: ocrState.doctorNameAr.isNotEmpty
                              ? ocrState.doctorNameAr
                              : 'روشتة طبية',
                          timestampLabel: ocrState.scanTimestampAr.isNotEmpty
                              ? ocrState.scanTimestampAr
                              : 'بانتظار المسح',
                          imagePath: ocrState.imagePath,
                          onZoomTap: () => _showPrescriptionImageDialog(
                            context,
                            ocrState.imagePath,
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
                              'الأدوية المستخرجة (${ocrState.extractedItems.length})',
                              style: AppTypography.titleSectionSm,
                            ),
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
                                '${ocrState.extractedItems.length} أدوية',
                                style: AppTypography.captionNavXs.copyWith(
                                  color: AppColors.deepMedicalBlue,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        for (final item in ocrState.extractedItems) ...[
                          _ExtractedOcrDrugCard(item: item),
                          const SizedBox(height: 16),
                        ],
                        OutlinedButton(
                          onPressed: () =>
                              context.push(RouteNames.addMedication),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryBrandNavy,
                            minimumSize: const Size.fromHeight(52),
                            side: const BorderSide(
                              color: AppColors.borderOutline,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.add_circle_outline_rounded),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  ocrState.extractedItems.isEmpty
                                      ? 'إضافة دواء يدوياً إلى جدولي'
                                      : 'إضافة دواء آخر من نفس الروشتة',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: AppColors.primaryBrandNavy,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (ocrState.extractedItems.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurfaceWhite,
                              borderRadius: BorderRadius.circular(
                                AppDimensions.radiusCard,
                              ),
                              border: Border.all(
                                color: AppColors.dividerHairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'مشاركة مع المرافق',
                                        style: AppTypography.bodyEmphasizedLg,
                                      ),
                                      Text(
                                        caregiverName != null
                                            ? 'سيتم إرسال إشعار إلى المرافق ($caregiverName)'
                                            : 'إرسال إشعار للمرافق العائلي فور الإضافة',
                                        style: AppTypography.captionNavXs,
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: ocrState.shareWithCaregiver,
                                  activeThumbColor: AppColors.primaryBrandNavy,
                                  onChanged: (_) => context
                                      .read<PrescriptionOcrBloc>()
                                      .add(const OcrShareWithCaregiverToggled()),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          SanadPrimaryButton(
                            label: ocrState.isImporting
                                ? 'جاري الحفظ...'
                                : 'تأكيد وإضافة الدواء لجدولي',
                            leadingIcon: Icons.check_circle_outline_rounded,
                            isLoading: ocrState.isImporting,
                            backgroundColor: ocrState.allItemsReadyToConfirm
                                ? AppColors.primaryBrandNavy
                                : AppColors.disabledButtonSlate,
                            onPressed: ocrState.isImporting
                                ? null
                                : () {
                                    if (!ocrState.allItemsReadyToConfirm) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'يرجى اختيار أو إدخال تركيز كل دواء (مثال: 500 ملجم) قبل الاعتماد.',
                                          ),
                                          backgroundColor:
                                              AppColors.emergencyCrimson,
                                        ),
                                      );
                                      return;
                                    }
                                    context.read<PrescriptionOcrBloc>().add(
                                          const OcrConfirmAndImportRequested(),
                                        );
                                  },
                          ),
                        ],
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

  void _showPrescriptionImageDialog(BuildContext context, String? imagePath) {
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: AppColors.cardSurfaceWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'صورة الروشتة الممسوحة (قابلة للتكبير)',
                style: AppTypography.titleSectionSm,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 280,
                child: InteractiveViewer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: (imagePath != null &&
                            imagePath.isNotEmpty &&
                            File(imagePath).existsSync())
                        ? Image.file(
                            File(imagePath),
                            fit: BoxFit.contain,
                          )
                        : Container(
                            color: AppColors.surfaceContainerLow,
                            child: const Center(
                              child: Icon(
                                Icons.document_scanner_outlined,
                                size: 64,
                                color: AppColors.textMutedCaption,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SanadPrimaryButton(
                label: 'إغلاق المعاينة',
                onPressed: () => Navigator.of(dlgCtx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScannedPrescriptionHeaderCard extends StatelessWidget {
  final String doctorTitle;
  final String timestampLabel;
  final String? imagePath;
  final VoidCallback onZoomTap;

  const _ScannedPrescriptionHeaderCard({
    required this.doctorTitle,
    required this.timestampLabel,
    this.imagePath,
    required this.onZoomTap,
  });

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/illustrations/m3/s32_ocr_a576c.svg',
                width: 18,
                height: 18,
                placeholderBuilder: (_) => const Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: AppColors.interactiveMedicalBlue,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'تم التحليل بواسطة سند الذكي',
                  style: AppTypography.captionNavXs.copyWith(
                    color: AppColors.interactiveMedicalBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: onZoomTap,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: (imagePath != null &&
                              imagePath!.isNotEmpty &&
                              File(imagePath!).existsSync())
                          ? Image.file(
                              File(imagePath!),
                              width: 68,
                              height: 82,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 68,
                              height: 82,
                              color: AppColors.surfaceContainerMid,
                              child: const Icon(Icons.description_rounded),
                            ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBrandNavy.withValues(
                          alpha: 0.85,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'ممسوحة',
                        style: AppTypography.captionNavXs.copyWith(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doctorTitle, style: AppTypography.bodyEmphasizedLg),
                    const SizedBox(height: 4),
                    Text(timestampLabel, style: AppTypography.captionNavXs),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: onZoomTap,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.zoom_in_rounded,
                            size: 18,
                            color: AppColors.interactiveMedicalBlue,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'عرض الروشتة',
                              style: AppTypography.labelBadgeSm.copyWith(
                                color: AppColors.interactiveMedicalBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExtractedOcrDrugCard extends StatelessWidget {
  final OcrExtractedMedication item;

  const _ExtractedOcrDrugCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final ready = item.isReady;

    return SanadStatusCard(
      rightAccentColor: ready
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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: ready
                      ? AppColors.softGreenContainer
                      : AppColors.softAmberBadge,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusPill),
                ),
                child: Text(
                  ready ? 'جاهز للتأكيد' : 'يحتاج إكمال',
                  style: AppTypography.captionNavXs.copyWith(
                    color: ready
                        ? AppColors.onGreenDark
                        : AppColors.onAmberDeep,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'حذف الدواء من القائمة',
                onPressed: () => context
                    .read<PrescriptionOcrBloc>()
                    .add(OcrItemRemoved(item.id)),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.emergencyCrimson,
                ),
              ),
            ],
          ),
          Text(item.titleAr, style: AppTypography.titleSectionSm),
          Text(item.subtitleEn, style: AppTypography.bodyDefaultMd),
          if (!ready && item.ambiguityReasonAr != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warmCreamSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.goldBorderMuted.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.onAmberDark,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.ambiguityReasonAr!,
                      style: AppTypography.captionNavXs.copyWith(
                        color: AppColors.onAmberDeep,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (item.candidateConcentrations.isNotEmpty) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'تركيز الدواء المطلوب',
                  style: AppTypography.labelBadgeSm,
                ),
                if (!ready)
                  Text(
                    '* مطلوب إدخاله',
                    style: AppTypography.captionNavXs.copyWith(
                      color: AppColors.emergencyCrimson,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('خيارات شائعة:', style: AppTypography.captionNavXs),
                for (final conc in item.candidateConcentrations)
                  ChoiceChip(
                    label: Text(conc),
                    selected: item.selectedConcentration == conc,
                    selectedColor: AppColors.softBlueContainer,
                    onSelected: (_) => context.read<PrescriptionOcrBloc>().add(
                          OcrConcentrationSelected(
                            itemId: item.id,
                            concentration: conc,
                          ),
                        ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(
                    item.selectedConcentration != null &&
                            !item.candidateConcentrations
                                .contains(item.selectedConcentration)
                        ? item.selectedConcentration!
                        : 'إدخال تركيز آخر',
                    style: AppTypography.captionNavXs,
                  ),
                  onPressed: () => _promptCustomConcentration(context, item),
                ),
              ],
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _FieldBadge(label: 'الشكل: ${item.dosageFormAr}'),
                _FieldBadge(
                  label:
                      'التركيز: ${item.selectedConcentration ?? "غير محدد"}',
                ),
                ActionChip(
                  avatar: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(
                    ready ? 'تعديل التركيز' : 'أدخل التركيز يدوياً *',
                    style: AppTypography.captionNavXs.copyWith(
                      color: ready
                          ? AppColors.primaryBrandNavy
                          : AppColors.emergencyCrimson,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => _promptCustomConcentration(context, item),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FieldBadge(label: 'الجرعة: ${item.frequencyAr}'),
              _FieldBadge(label: 'ميعاد الجرعة: ${item.firstDoseTimeAr}'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'تعليمات أخذ الدواء مع الوجبات',
            style: AppTypography.captionNavXs,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final meal in const [
                'قبل الأكل',
                'بعد الأكل',
                'مع الأكل',
                'حسب الطبيب',
              ])
                ChoiceChip(
                  label: Text(meal, style: AppTypography.captionNavXs),
                  selected: item.mealTimingAr == meal,
                  selectedColor: AppColors.softBlueContainer,
                  onSelected: (_) => context.read<PrescriptionOcrBloc>().add(
                        OcrMealTimingUpdated(
                          itemId: item.id,
                          mealTimingAr: meal,
                        ),
                      ),
                ),
            ],
          ),
          if (item.notesAr.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(item.notesAr, style: AppTypography.captionNavXs),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _promptCustomConcentration(
    BuildContext context,
    OcrExtractedMedication item,
  ) async {
    final ctrl = TextEditingController(text: item.selectedConcentration ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('تحديد تركيز ${item.titleAr}'),
        content: TextField(
          controller: ctrl,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            hintText: 'مثال: 500 ملجم أو 20 مجم',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dlgCtx).pop(ctrl.text.trim()),
            child: const Text('حفظ التركيز'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    });
    if (result != null && result.isNotEmpty && context.mounted) {
      context.read<PrescriptionOcrBloc>().add(
            OcrConcentrationSelected(
              itemId: item.id,
              concentration: result,
            ),
          );
    }
  }
}

class _FieldBadge extends StatelessWidget {
  final String label;

  const _FieldBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: AppTypography.captionNavXs.copyWith(
          color: AppColors.primaryBrandNavy,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
