import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show rootBundle;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

/// Generates Clinical Summary PDFs (`SANAD Master 02`):
/// 1) True UTF-8 Arabic RTL PDF (`buildRichArabicClinicalPdfBytes`) using bundled `Cairo` TTF fonts via `package:pdf`.
/// 2) Synchronous fallback pure ASCII `%PDF-1.4` (`buildClinicalSummaryPdfBytes`) for headless/unit-test environments.
class PdfClinicalReportGenerator {
  static const Map<String, String> _arabicTermMap = {
    'كونكور': 'Concor',
    'أملوديبين': 'Amlodipine',
    'ميتفورمين': 'Metformin',
    'باراسيتامول': 'Paracetamol',
    'بنادول': 'Panadol',
    'فيتامين د': 'Vitamin D3',
    'أسبيرين': 'Aspirin',
    'ملجم': 'mg',
    'مجم': 'mg',
    'وحدة': 'IU',
    'قرص واحد': '1 Tablet',
    'قرصين': '2 Tablets',
    'قرص': 'Tablet',
    'صباحاً': 'AM',
    'مساءً': 'PM',
    'بعد الأكل': 'After food',
    'بعد الإفطار': 'After breakfast',
    'بعد العشاء': 'After dinner',
    'قبل الأكل': 'Before food',
  };

  static const Map<String, String> _arabicCharTranslit = {
    'أ': 'A', 'إ': 'E', 'آ': 'A', 'ا': 'a', 'ب': 'b', 'ت': 't', 'ث': 'th',
    'ج': 'g', 'ح': 'h', 'خ': 'kh', 'د': 'd', 'ذ': 'z', 'ر': 'r', 'ز': 'z',
    'س': 's', 'ش': 'sh', 'ص': 's', 'ض': 'd', 'ط': 't', 'ظ': 'z', 'ع': 'a',
    'غ': 'gh', 'ف': 'f', 'ق': 'q', 'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n',
    'ه': 'h', 'ة': 'a', 'و': 'w', 'ي': 'y', 'ى': 'a', 'ئ': 'e', 'ؤ': 'o',
    'ء': '', '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4', '٥': '5',
    '٦': '6', '٧': '7', '٨': '8', '٩': '9', '،': ',', '—': '-', '•': '*',
  };

  static String _toPdfSafeAscii(String input) {
    var out = input;
    _arabicTermMap.forEach((ar, en) {
      out = out.replaceAll(ar, en);
    });
    final sb = StringBuffer();
    for (final rune in out.runes) {
      final ch = String.fromCharCode(rune);
      if (rune >= 0x20 && rune <= 0x7E) {
        sb.write(ch);
      } else if (_arabicCharTranslit.containsKey(ch)) {
        sb.write(_arabicCharTranslit[ch]);
      } else if (rune == 0x09 || rune == 0x0A || rune == 0x0D) {
        sb.write(' ');
      }
    }
    return sb
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
  }

  /// Generates a rich RTL Arabic Clinical Summary PDF using bundled `Cairo` TTF fonts.
  static Future<Uint8List> buildRichArabicClinicalPdfBytes({
    required String patientCode,
    required String patientNameAr,
    int? patientAgeYears,
    required int cssScorePercent,
    required String latestBp,
    required String latestGlucose,
    required int latestHeartRate,
    required int latestSpo2,
    double? latestTempCelsius,
    required List<String> activeMedicationsAr,
    String? doctorRecommendation,
    String? patientNoteAr,
  }) async {
    final cairoData =
        await rootBundle.load('assets/fonts/Cairo/Cairo-Variable.ttf');
    final cairoRegular = pw.Font.ttf(cairoData);
    final cairoBold = pw.Font.ttf(cairoData);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: cairoRegular, bold: cairoBold),
    );

    final cssLabel = cssScorePercent >= 80
        ? 'مستقر سريرياً'
        : (cssScorePercent >= 50 ? 'يحتاج متابعة' : 'حرج — مراجعة عاجلة');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#0F766E'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'منصة سَنَد للرعاية الصحية الذكية',
                      style: pw.TextStyle(
                        font: cairoBold,
                        fontSize: 18,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.Text(
                      'التقرير السريري المختصر (قانون 151 لسنة 2020)',
                      style: pw.TextStyle(
                        font: cairoRegular,
                        fontSize: 11,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  patientCode.isEmpty ? 'SANAD-REPORT' : patientCode,
                  style: pw.TextStyle(
                    font: cairoBold,
                    fontSize: 14,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'المريض: $patientNameAr${patientAgeYears != null && patientAgeYears > 0 ? " ($patientAgeYears سنة)" : ""}',
            style: pw.TextStyle(font: cairoBold, fontSize: 13),
          ),
          pw.Text(
            'تاريخ الإصدار: ${DateTime.now().toIso8601String().substring(0, 16).replaceAll("T", " ")}',
            style: pw.TextStyle(font: cairoRegular, fontSize: 10),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'مؤشر الاستقرار السريري (CSS v2.5): $cssScorePercent% — $cssLabel',
                  style: pw.TextStyle(font: cairoBold, fontSize: 13),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'ضغط الدم: $latestBp mmHg  |  النبض: $latestHeartRate نبضة/د  |  الأكسجين: $latestSpo2%',
                  style: pw.TextStyle(font: cairoRegular, fontSize: 11),
                ),
                pw.Text(
                  'السكر: $latestGlucose mg/dL${latestTempCelsius != null ? "  |  الحرارة: ${latestTempCelsius.toStringAsFixed(1)} °C" : ""}',
                  style: pw.TextStyle(font: cairoRegular, fontSize: 11),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'الأدوية النشطة والجرعات المجدولة:',
            style: pw.TextStyle(font: cairoBold, fontSize: 13),
          ),
          pw.SizedBox(height: 6),
          if (activeMedicationsAr.isEmpty)
            pw.Text(
              'لا توجد أدوية نشطة مسجلة حالياً.',
              style: pw.TextStyle(font: cairoRegular, fontSize: 11),
            )
          else
            ...activeMedicationsAr.map(
              (m) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text(
                  '• $m',
                  style: pw.TextStyle(font: cairoRegular, fontSize: 11),
                ),
              ),
            ),
          if (doctorRecommendation != null &&
              doctorRecommendation.trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              'ملاحظات وتوصيات الطبيب المعالج:',
              style: pw.TextStyle(font: cairoBold, fontSize: 13),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              doctorRecommendation,
              style: pw.TextStyle(font: cairoRegular, fontSize: 11),
            ),
          ],
          if (patientNoteAr != null && patientNoteAr.trim().isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'ملاحظات المريض:',
              style: pw.TextStyle(font: cairoBold, fontSize: 13),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              patientNoteAr,
              style: pw.TextStyle(font: cairoRegular, fontSize: 11),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  /// Builds pure ASCII `%PDF-1.4` bytes synchronously with automatic multi-page pagination.
  static List<int> buildClinicalSummaryPdfBytes({
    required String patientCode,
    required String patientNameEn,
    required int cssScorePercent,
    required String latestBp,
    required String latestGlucose,
    required int latestHeartRate,
    required int latestSpo2,
    required List<String> activeMedicationsEn,
    int? patientAgeYears,
    double? latestTempCelsius,
    String? doctorRecommendation,
    String? patientNoteEn,
  }) {
    final meds = activeMedicationsEn.isEmpty
        ? const ['No active medications recorded']
        : activeMedicationsEn;
    final ageSuffix = (patientAgeYears != null && patientAgeYears > 0)
        ? ' | Age: $patientAgeYears Years'
        : '';
    final lines = <String>[
      'SANAD Smart Healthcare Platform (v2.5.0-Audited) - Clinical Summary',
      'Patient: $patientNameEn ($patientCode)$ageSuffix | Egypt',
      '--------------------------------------------------------------------',
      '7-Day Clinical Stability Score (CSS v2.5): $cssScorePercent% (${cssScorePercent >= 80 ? "STABLE" : (cssScorePercent >= 50 ? "NEEDS_FOLLOWUP" : "CRITICAL")})',
      'Latest Blood Pressure: $latestBp mmHg | Heart Rate: $latestHeartRate bpm | SpO2: $latestSpo2%',
      'Latest Blood Glucose: $latestGlucose mg/dL${latestTempCelsius != null ? " | Temp: ${latestTempCelsius.toStringAsFixed(1)} C" : ""}',
      '--------------------------------------------------------------------',
      'Active Medications & Normalized Schedule:',
      ...meds.map((m) => '  * $m'),
      if (doctorRecommendation != null &&
          doctorRecommendation.trim().isNotEmpty) ...[
        '--------------------------------------------------------------------',
        'Doctor Clinical Note: $doctorRecommendation',
      ],
      if (patientNoteEn != null && patientNoteEn.trim().isNotEmpty) ...[
        '--------------------------------------------------------------------',
        'Patient Note: $patientNoteEn',
      ],
      '--------------------------------------------------------------------',
      'Generated locally on device under Egyptian Data Protection Law 151/2020.',
    ];

    const linesPerPage = 42;
    final pages = <List<String>>[];
    for (var i = 0; i < lines.length; i += linesPerPage) {
      pages.add(
        lines.sublist(
          i,
          i + linesPerPage > lines.length ? lines.length : i + linesPerPage,
        ),
      );
    }

    // Object numbering: 1 = Catalog, 2 = Pages, 3 = Font, then pairs (Page, Content)
    final pageCount = pages.length;
    final pageObjIds = <int>[];
    final objects = <String>['', '', '']; // placeholders 1, 2, 3 (0-indexed 0..2)

    var nextId = 4;
    for (final pageLines in pages) {
      final pageObjId = nextId++;
      final contentObjId = nextId++;
      pageObjIds.add(pageObjId);

      final contentBuf = StringBuffer('BT\n/F1 11 Tf\n44 760 Td\n16 TL\n');
      for (final line in pageLines) {
        contentBuf.writeln('(${_toPdfSafeAscii(line)}) Tj T*');
      }
      contentBuf.write('ET\n');
      final streamText = contentBuf.toString();
      final streamBytes = ascii.encode(streamText);

      objects.add(
        '$pageObjId 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R >> >> /Contents $contentObjId 0 R >>\nendobj\n',
      );
      objects.add(
        '$contentObjId 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n$streamText\nendstream\nendobj\n',
      );
    }

    objects[0] = '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n';
    objects[1] =
        '2 0 obj\n<< /Type /Pages /Kids [${pageObjIds.map((id) => "$id 0 R").join(" ")}] /Count $pageCount >>\nendobj\n';
    objects[2] =
        '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n';

    final out = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[0];
    for (final obj in objects) {
      offsets.add(ascii.encode(out.toString()).length);
      out.write(obj);
    }
    final xrefStart = ascii.encode(out.toString()).length;
    out.writeln('xref');
    out.writeln('0 ${objects.length + 1}');
    out.writeln('0000000000 65535 f ');
    for (var i = 1; i < offsets.length; i++) {
      out.writeln('${offsets[i].toString().padLeft(10, '0')} 00000 n ');
    }
    out.writeln('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>');
    out.writeln('startxref\n$xrefStart\n%%EOF');
    return ascii.encode(out.toString());
  }

  Future<File> exportPatientClinicalReport({
    required String patientCode,
    required String patientNameAr,
    int? patientAgeYears,
    required int cssScorePercent,
    required String latestBp,
    required String latestGlucose,
    required int latestHeartRate,
    required int latestSpo2,
    double? latestTempCelsius,
    String? doctorRecommendation,
    String? patientNoteAr,
    required List<String> activeMedicationsAr,
    Directory? overrideDirectory,
  }) async {
    late List<int> bytes;
    try {
      bytes = await buildRichArabicClinicalPdfBytes(
        patientCode: patientCode,
        patientNameAr: patientNameAr,
        patientAgeYears: patientAgeYears,
        cssScorePercent: cssScorePercent,
        latestBp: latestBp,
        latestGlucose: latestGlucose,
        latestHeartRate: latestHeartRate,
        latestSpo2: latestSpo2,
        latestTempCelsius: latestTempCelsius,
        doctorRecommendation: doctorRecommendation,
        patientNoteAr: patientNoteAr,
        activeMedicationsAr: activeMedicationsAr,
      );
    } catch (_) {
      bytes = buildClinicalSummaryPdfBytes(
        patientCode: patientCode,
        patientNameEn: patientNameAr,
        patientAgeYears: patientAgeYears,
        cssScorePercent: cssScorePercent,
        latestBp: latestBp,
        latestGlucose: latestGlucose,
        latestHeartRate: latestHeartRate,
        latestSpo2: latestSpo2,
        latestTempCelsius: latestTempCelsius,
        doctorRecommendation: doctorRecommendation,
        patientNoteEn: patientNoteAr,
        activeMedicationsEn: activeMedicationsAr,
      );
    }

    final rawCode = patientCode.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final safeCode = rawCode.isEmpty ? 'SANAD' : rawCode;
    final dir = overrideDirectory ?? await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/SANAD_Clinical_Report_$safeCode.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<File> exportAndShareOrOpenReport({
    required String patientCode,
    required String patientNameAr,
    int? patientAgeYears,
    required int cssScorePercent,
    required String latestBp,
    required String latestGlucose,
    required int latestHeartRate,
    required int latestSpo2,
    double? latestTempCelsius,
    String? doctorRecommendation,
    String? patientNoteAr,
    required List<String> activeMedicationsAr,
    bool share = true,
    Rect? sharePositionOrigin,
  }) async {
    final file = await exportPatientClinicalReport(
      patientCode: patientCode,
      patientNameAr: patientNameAr,
      patientAgeYears: patientAgeYears,
      cssScorePercent: cssScorePercent,
      latestBp: latestBp,
      latestGlucose: latestGlucose,
      latestHeartRate: latestHeartRate,
      latestSpo2: latestSpo2,
      latestTempCelsius: latestTempCelsius,
      doctorRecommendation: doctorRecommendation,
      patientNoteAr: patientNoteAr,
      activeMedicationsAr: activeMedicationsAr,
    );
    if (share) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: 'التقرير الصحي من سَنَد ($patientNameAr)',
          text: 'ملف التقرير الطبي المحدث من تطبيق سَنَد',
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } else {
      await OpenFilex.open(file.path);
    }
    return file;
  }
}
