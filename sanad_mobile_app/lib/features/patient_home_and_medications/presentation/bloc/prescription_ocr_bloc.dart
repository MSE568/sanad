import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';

class OcrExtractedMedication extends Equatable {
  final String id;
  final String titleAr;
  final String subtitleEn;
  final String? selectedConcentration;
  final List<String> candidateConcentrations;
  final String dosageFormAr;
  final String frequencyAr;
  final String firstDoseTimeAr;
  final String mealTimingAr;
  final bool isChronic;
  final String verificationState; // READY_TO_CONFIRM | NEEDS_COMPLETION | LASA_WARNING
  final String? ambiguityReasonAr;
  final String notesAr;
  final List<String> atcCodes;
  final String? matchedDrugCatalogId;

  const OcrExtractedMedication({
    required this.id,
    required this.titleAr,
    required this.subtitleEn,
    this.selectedConcentration,
    this.candidateConcentrations = const [],
    this.dosageFormAr = 'أقراص',
    required this.frequencyAr,
    required this.firstDoseTimeAr,
    this.mealTimingAr = 'بعد الأكل',
    this.isChronic = true,
    required this.verificationState,
    this.ambiguityReasonAr,
    this.notesAr = '',
    this.atcCodes = const [],
    this.matchedDrugCatalogId,
  });

  bool get isReady =>
      selectedConcentration != null && selectedConcentration!.trim().isNotEmpty;

  OcrExtractedMedication copyWith({
    String? selectedConcentration,
    String? mealTimingAr,
    bool? isChronic,
    String? verificationState,
  }) {
    return OcrExtractedMedication(
      id: id,
      titleAr: titleAr,
      subtitleEn: subtitleEn,
      selectedConcentration:
          selectedConcentration ?? this.selectedConcentration,
      candidateConcentrations: candidateConcentrations,
      dosageFormAr: dosageFormAr,
      frequencyAr: frequencyAr,
      firstDoseTimeAr: firstDoseTimeAr,
      mealTimingAr: mealTimingAr ?? this.mealTimingAr,
      isChronic: isChronic ?? this.isChronic,
      verificationState: verificationState ?? this.verificationState,
      ambiguityReasonAr: ambiguityReasonAr,
      notesAr: notesAr,
      atcCodes: atcCodes,
      matchedDrugCatalogId: matchedDrugCatalogId,
    );
  }

  @override
  List<Object?> get props => [
        id,
        titleAr,
        selectedConcentration,
        mealTimingAr,
        isChronic,
        verificationState,
        matchedDrugCatalogId,
      ];
}

sealed class PrescriptionOcrEvent extends Equatable {
  const PrescriptionOcrEvent();
  @override
  List<Object?> get props => [];
}

class OcrImageScanRequested extends PrescriptionOcrEvent {
  final File imageFile;
  const OcrImageScanRequested(this.imageFile);
  @override
  List<Object?> get props => [imageFile.path];
}

class OcrJobHydrationRequested extends PrescriptionOcrEvent {
  final String jobId;
  const OcrJobHydrationRequested(this.jobId);
  @override
  List<Object?> get props => [jobId];
}

class OcrConfirmAndImportRequested extends PrescriptionOcrEvent {
  final bool overrideDdiWarning;
  const OcrConfirmAndImportRequested({this.overrideDdiWarning = false});
  @override
  List<Object?> get props => [overrideDdiWarning];
}

class OcrResetRequested extends PrescriptionOcrEvent {
  const OcrResetRequested();
}

class OcrConcentrationSelected extends PrescriptionOcrEvent {
  final String itemId;
  final String concentration;
  const OcrConcentrationSelected({
    required this.itemId,
    required this.concentration,
  });
  @override
  List<Object?> get props => [itemId, concentration];
}

class OcrMealTimingUpdated extends PrescriptionOcrEvent {
  final String itemId;
  final String mealTimingAr;
  const OcrMealTimingUpdated({
    required this.itemId,
    required this.mealTimingAr,
  });
  @override
  List<Object?> get props => [itemId, mealTimingAr];
}

class OcrChronicToggled extends PrescriptionOcrEvent {
  final String itemId;
  const OcrChronicToggled(this.itemId);
  @override
  List<Object?> get props => [itemId];
}

class OcrItemRemoved extends PrescriptionOcrEvent {
  final String itemId;
  const OcrItemRemoved(this.itemId);
  @override
  List<Object?> get props => [itemId];
}

class OcrShareWithCaregiverToggled extends PrescriptionOcrEvent {
  const OcrShareWithCaregiverToggled();
}

class PrescriptionOcrState extends Equatable {
  final String? activeJobId;
  final String? imagePath;
  final String doctorNameAr;
  final String scanTimestampAr;
  final List<OcrExtractedMedication> extractedItems;
  final bool shareWithCaregiver;
  final bool isScanning;
  final bool isImporting;
  final bool importCompleted;
  final bool importRequiresDdiOverride;
  final String? errorMessageAr;

  const PrescriptionOcrState({
    this.activeJobId,
    this.imagePath,
    this.doctorNameAr = '',
    this.scanTimestampAr = '',
    required this.extractedItems,
    this.shareWithCaregiver = true,
    this.isScanning = false,
    this.isImporting = false,
    this.importCompleted = false,
    this.importRequiresDdiOverride = false,
    this.errorMessageAr,
  });

  factory PrescriptionOcrState.initial() => const PrescriptionOcrState(
        extractedItems: [],
      );

  bool get allItemsReadyToConfirm =>
      extractedItems.isNotEmpty && extractedItems.every((e) => e.isReady);

  PrescriptionOcrState copyWith({
    String? activeJobId,
    String? imagePath,
    String? doctorNameAr,
    String? scanTimestampAr,
    List<OcrExtractedMedication>? extractedItems,
    bool? shareWithCaregiver,
    bool? isScanning,
    bool? isImporting,
    bool? importCompleted,
    bool? importRequiresDdiOverride,
    String? errorMessageAr,
  }) {
    return PrescriptionOcrState(
      activeJobId: activeJobId ?? this.activeJobId,
      imagePath: imagePath ?? this.imagePath,
      doctorNameAr: doctorNameAr ?? this.doctorNameAr,
      scanTimestampAr: scanTimestampAr ?? this.scanTimestampAr,
      extractedItems: extractedItems ?? this.extractedItems,
      shareWithCaregiver: shareWithCaregiver ?? this.shareWithCaregiver,
      isScanning: isScanning ?? false,
      isImporting: isImporting ?? false,
      importCompleted: importCompleted ?? false,
      importRequiresDdiOverride: importRequiresDdiOverride ?? false,
      errorMessageAr: errorMessageAr,
    );
  }

  @override
  List<Object?> get props => [
        activeJobId,
        imagePath,
        doctorNameAr,
        scanTimestampAr,
        extractedItems,
        shareWithCaregiver,
        isScanning,
        isImporting,
        importCompleted,
        importRequiresDdiOverride,
        errorMessageAr,
      ];
}

/// [Bloc 08] PrescriptionOcrBloc — Covers Screens 17 & 32 (`droppable()` + real Colab Qwen2-VL OCR).
class PrescriptionOcrBloc
    extends Bloc<PrescriptionOcrEvent, PrescriptionOcrState> {
  PrescriptionOcrBloc() : super(PrescriptionOcrState.initial()) {
    on<OcrResetRequested>((_, emit) => emit(PrescriptionOcrState.initial()));
    on<OcrImageScanRequested>(_onImageScanRequested, transformer: droppable());
    on<OcrJobHydrationRequested>(_onJobHydrationRequested,
        transformer: restartable());
    on<OcrConfirmAndImportRequested>(
      _onConfirmAndImport,
      transformer: droppable(),
    );
    on<OcrConcentrationSelected>(
      (event, emit) {
        final updated = state.extractedItems.map((item) {
          if (item.id != event.itemId) return item;
          return item.copyWith(
            selectedConcentration: event.concentration,
            verificationState: event.concentration.trim().isNotEmpty
                ? 'READY_TO_CONFIRM'
                : 'NEEDS_COMPLETION',
          );
        }).toList();
        emit(state.copyWith(extractedItems: updated));
      },
      transformer: droppable(),
    );

    on<OcrMealTimingUpdated>((event, emit) {
      final updated = state.extractedItems.map((item) {
        if (item.id != event.itemId) return item;
        return item.copyWith(mealTimingAr: event.mealTimingAr);
      }).toList();
      emit(state.copyWith(extractedItems: updated));
    });

    on<OcrChronicToggled>((event, emit) {
      final updated = state.extractedItems.map((item) {
        if (item.id != event.itemId) return item;
        return item.copyWith(isChronic: !item.isChronic);
      }).toList();
      emit(state.copyWith(extractedItems: updated));
    });

    on<OcrItemRemoved>((event, emit) {
      final updated =
          state.extractedItems.where((i) => i.id != event.itemId).toList();
      emit(state.copyWith(extractedItems: updated));
    });

    on<OcrShareWithCaregiverToggled>((event, emit) {
      emit(state.copyWith(shareWithCaregiver: !state.shareWithCaregiver));
    });
  }

  List<OcrExtractedMedication> _parseOcrItems(Map<String, dynamic> res) {
    final rawItems = (res['items'] as List?) ??
        (res['extracted_lines'] as List?) ??
        const [];
    final parsed = <OcrExtractedMedication>[];
    var idx = 1;
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final tradeAr = (m['matched_trade_name_ar'] ??
              m['trade_name_ar'] ??
              m['extracted_name_raw'] ??
              'دواء $idx')
          .toString();
      final conc = m['extracted_concentration']?.toString();
      final candidates = List<String>.from(
        (m['available_concentrations'] as List?) ??
            (m['suggested_concentrations'] as List?) ??
            const [],
      );
      parsed.add(
        OcrExtractedMedication(
          id: (m['id'] ?? 'ocr_$idx').toString(),
          titleAr: tradeAr,
          subtitleEn: (m['extracted_name_raw'] ?? tradeAr).toString(),
          selectedConcentration:
              (conc != null && conc.trim().isNotEmpty) ? conc : null,
          candidateConcentrations: candidates,
          dosageFormAr: (m['dosage_form'] ?? 'أقراص').toString(),
          frequencyAr: (m['frequency_ar'] ?? 'مرة يومياً').toString(),
          firstDoseTimeAr: (m['first_dose_time'] ?? '08:00').toString(),
          mealTimingAr: (m['meal_timing'] ?? 'بعد الأكل').toString(),
          isChronic: m['is_chronic_continuous'] as bool? ?? true,
          verificationState:
              (m['verification_state'] ?? 'NEEDS_COMPLETION').toString(),
          ambiguityReasonAr: m['verification_state'] == 'LASA_WARNING'
              ? 'تشابه أسماء دوائية (LASA) أو عدم وضوح التركيز — يرجى اختيار التركيز بدقة من القائمة.'
              : (conc == null || conc.trim().isEmpty
                  ? 'يرجى تحديد التركيز الدقيق من العبوة قبل التأكيد.'
                  : null),
          notesAr: (m['instructions_timing'] ?? '').toString(),
          atcCodes: List<String>.from((m['atc_codes'] as List?) ?? const []),
          matchedDrugCatalogId: m['matched_drug_catalog_id']?.toString(),
        ),
      );
      idx++;
    }
    return parsed;
  }

  Future<void> _onJobHydrationRequested(
    OcrJobHydrationRequested event,
    Emitter<PrescriptionOcrState> emit,
  ) async {
    final trimmedJobId = event.jobId.trim();
    if (trimmedJobId.isEmpty ||
        trimmedJobId == 'latest' ||
        trimmedJobId == state.activeJobId ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      return;
    }
    emit(state.copyWith(isScanning: true, errorMessageAr: null));
    try {
      final res = await sl<SanadOfflineFirstRepository>()
          .fetchPrescriptionOcrJob(trimmedJobId);
      final parsed = _parseOcrItems(res);
      emit(state.copyWith(
        activeJobId: (res['job_id'] ?? res['id'] ?? trimmedJobId).toString(),
        doctorNameAr:
            (res['doctor_name'] ?? 'روشتة طبية محللة بالذكاء الاصطناعي')
                .toString(),
        scanTimestampAr: 'نتائج التحليل المحفوظة',
        extractedItems: parsed,
        errorMessageAr: null,
      ));
    } catch (_) {
      emit(state.copyWith(
        extractedItems: state.extractedItems,
        errorMessageAr: 'تعذر تحميل تفاصيل تحليل الروشتة.',
      ));
    }
  }

  Future<void> _onImageScanRequested(
    OcrImageScanRequested event,
    Emitter<PrescriptionOcrState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    emit(state.copyWith(
      imagePath: event.imageFile.path,
      isScanning: true,
      errorMessageAr: null,
    ));

    try {
      final res = await sl<SanadOfflineFirstRepository>()
          .scanPrescriptionOcr(event.imageFile);
      final jobId = (res['job_id'] ?? res['id'] ?? '').toString();
      final doctorName =
          (res['doctor_name'] ?? 'روشتة طبية محللة بالذكاء الاصطناعي')
              .toString();
      final parsed = _parseOcrItems(res);

      emit(state.copyWith(
        activeJobId: jobId,
        imagePath: event.imageFile.path,
        doctorNameAr: doctorName,
        scanTimestampAr: 'تم المسح والتحليل الآن',
        extractedItems: parsed,
        errorMessageAr: parsed.isEmpty
            ? 'لم نتمكن من قراءة أسماء أدوية واضحة من الصورة — حاول التقاط صورة أوضح للروشتة.'
            : null,
      ));
    } catch (_) {
      emit(state.copyWith(
        extractedItems: state.extractedItems,
        errorMessageAr:
            'تعذر الاتصال بخادم قراءة الروشتات (Colab AI)؛ تأكد من تشغيل خادم الذكاء الاصطناعي.',
      ));
    }
  }

  Future<void> _onConfirmAndImport(
    OcrConfirmAndImportRequested event,
    Emitter<PrescriptionOcrState> emit,
  ) async {
    if (!state.allItemsReadyToConfirm ||
        state.activeJobId == null ||
        state.activeJobId!.isEmpty) {
      emit(state.copyWith(
        errorMessageAr: 'يرجى استكمال تركيز كل دواء قبل التأكيد.',
      ));
      return;
    }
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    emit(state.copyWith(isImporting: true, errorMessageAr: null));

    try {
      final confirmedPayload = state.extractedItems
          .map((item) => {
                'id': item.id,
                'custom_name_ar': item.titleAr,
                'trade_name_ar': item.titleAr,
                'concentration_text': item.selectedConcentration,
                'dosage_text_ar':
                    '${item.selectedConcentration ?? ""} — ${item.frequencyAr}',
                'dosage_form': item.dosageFormAr,
                'instructions_timing': item.mealTimingAr,
                'meal_timing': item.mealTimingAr,
                'scheduled_time': item.firstDoseTimeAr,
                'is_chronic_continuous': item.isChronic,
                'atc_codes': item.atcCodes,
                'candidate_atc_codes': item.atcCodes,
                if (item.matchedDrugCatalogId != null)
                  'drug_catalog_id': item.matchedDrugCatalogId,
              })
          .toList();

      await sl<SanadOfflineFirstRepository>().confirmOcrMedications(
        jobId: state.activeJobId!,
        confirmedItems: confirmedPayload,
        overrideDdiWarning: event.overrideDdiWarning,
      );

      emit(state.copyWith(
        importCompleted: true,
        importRequiresDdiOverride: false,
        errorMessageAr: null,
      ));
    } on DioException catch (e) {
      final data = e.response?.data;
      final detail = data is Map
          ? (data['detail'] ??
                  data['warning_message_ar'] ??
                  'تعارض دوائي أو تعذر استيراد الروشتة.')
              .toString()
          : 'فشل الاتصال بالخادم أثناء استيراد الروشتة.';
      final isDdiConflict =
          e.response?.statusCode == 409 || e.response?.statusCode == 422;
      emit(state.copyWith(
        importCompleted: false,
        importRequiresDdiOverride: isDdiConflict && !event.overrideDdiWarning,
        errorMessageAr: detail,
      ));
    } catch (e) {
      emit(state.copyWith(
        importCompleted: false,
        errorMessageAr: 'فشل استيراد الأدوية؛ تحقق من التداخلات الدوائية أو الاتصال: $e',
      ));
    }
  }
}
