import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// Persistent Worker Isolate SQLite FTS5 Egyptian Drug Catalog & DDInter 2.0 Service (`SANAD_06 & SANAD_17`).
/// Queries `25,020` Egyptian Drug SKUs and `500` DDInter 2.0 interaction rules in `< 1ms` without UI jank.
class OfflineDrugCatalogService {
  static const int _catalogAssetVersion = 252;
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  late String _localDbPath;

  bool get isInitialized => _workerSendPort != null;

  Future<void> initialize({String? overrideDbPath}) async {
    if (_workerSendPort != null) return;
    if (overrideDbPath != null) {
      _localDbPath = overrideDbPath;
    } else {
      final docsDir = await getApplicationDocumentsDirectory();
      _localDbPath =
          '${docsDir.path}/egyptian_drugs_atc_fts_v$_catalogAssetVersion.db';
      final dbFile = File(_localDbPath);

      if (!await dbFile.exists()) {
        final data =
            await rootBundle.load('assets/data/egyptian_drugs_atc_fts.db');
        await dbFile.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
    }

    final receivePort = ReceivePort();
    try {
      _workerIsolate = await Isolate.spawn(
        _dbWorkerEntry,
        [receivePort.sendPort, _localDbPath],
      );
      final firstMsg = await receivePort.first.timeout(
        const Duration(seconds: 5),
      );
      if (firstMsg is SendPort) {
        _workerSendPort = firstMsg;
      } else {
        dispose();
      }
    } catch (_) {
      receivePort.close();
      dispose();
    }
  }

  static String sanitizeFtsQuery(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'["*+\-():^~]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return '';
    return cleaned
        .split(' ')
        .where((t) => t.isNotEmpty)
        .map((t) => '"$t"*')
        .join(' ');
  }

  Future<List<Map<String, Object?>>> search(String rawQuery) async {
    final sanitized = sanitizeFtsQuery(rawQuery);
    if (sanitized.isEmpty || _workerSendPort == null) return [];
    final replyPort = ReceivePort();
    _workerSendPort!.send(['SEARCH', sanitized, replyPort.sendPort]);
    return (await replyPort.first as List).cast<Map<String, Object?>>();
  }

  Future<List<Map<String, Object?>>> checkLocalDrugInteractions({
    required List<String> activeAtcCodes,
    required List<String> candidateAtcCodes,
  }) async {
    if (_workerSendPort == null ||
        activeAtcCodes.isEmpty ||
        candidateAtcCodes.isEmpty) {
      return [];
    }
    final replyPort = ReceivePort();
    _workerSendPort!.send([
      'CHECK_DDI',
      activeAtcCodes,
      candidateAtcCodes,
      replyPort.sendPort,
    ]);
    return (await replyPort.first as List).cast<Map<String, Object?>>();
  }

  Future<Map<String, Object?>?> checkGeriatricCeiling({
    required List<String> candidateAtcCodes,
    required double candidateDailyMg,
  }) async {
    if (_workerSendPort == null ||
        candidateAtcCodes.isEmpty ||
        candidateDailyMg <= 0) {
      return null;
    }
    final replyPort = ReceivePort();
    _workerSendPort!.send([
      'CHECK_GERIATRIC',
      candidateAtcCodes,
      candidateDailyMg,
      replyPort.sendPort,
    ]);
    final res = await replyPort.first;
    if (res is Map) {
      return Map<String, Object?>.from(res);
    }
    return null;
  }

  static void _dbWorkerEntry(List<Object> args) {
    final mainSendPort = args[0] as SendPort;
    final dbPath = args[1] as String;
    late final Database db;
    try {
      db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    } catch (e) {
      mainSendPort.send(e.toString());
      return;
    }
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    commandPort.listen((message) {
      final msg = message as List;
      final cmd = msg[0] as String;
      if (cmd == 'SEARCH') {
        final query = msg[1] as String;
        final replyPort = msg[2] as SendPort;
        try {
          final rows = db.select(
            '''
            SELECT d.id, d.trade_name_ar, d.trade_name_en, d.lasa_high_alert_group,
                   json_group_array(json_object('atc', ai.atc_code, 'name', ai.ingredient_name_ar, 'max_mg', ai.geriatric_max_daily_mg)) AS ingredients_json
            FROM drug_catalog_fts fts
            JOIN drug_catalog d ON d.rowid = fts.rowid
            JOIN drug_catalog_ingredients dci ON dci.drug_catalog_id = d.id
            JOIN active_ingredients ai ON ai.id = dci.ingredient_id
            WHERE drug_catalog_fts MATCH ?
            GROUP BY d.id
            LIMIT 10;
            ''',
            [query],
          );
          replyPort.send(rows.map((r) => Map<String, Object?>.from(r)).toList());
        } catch (_) {
          replyPort.send(<Map<String, Object?>>[]);
        }
      } else if (cmd == 'CHECK_DDI') {
        final activeList = (msg[1] as List).cast<String>();
        final candidateList = (msg[2] as List).cast<String>();
        final replyPort = msg[3] as SendPort;
        final hits = <Map<String, Object?>>[];
        try {
          for (final a in activeList) {
            for (final b in candidateList) {
              if (a.toUpperCase() == b.toUpperCase()) {
                hits.add({
                  'atc_code_a': a,
                  'atc_code_b': b,
                  'severity': 'CONTRAINDICATED',
                  'warning_message_ar':
                      'تكرار نفس المادة الفعالة ($a) بين دواءين نشطين — خطر جرعة زائدة.',
                });
                continue;
              }
              final rows = db.select(
                'SELECT atc_code_a, atc_code_b, severity, warning_message_ar FROM drug_interactions WHERE (UPPER(atc_code_a) = UPPER(?) AND UPPER(atc_code_b) = UPPER(?)) OR (UPPER(atc_code_a) = UPPER(?) AND UPPER(atc_code_b) = UPPER(?)) LIMIT 1;',
                [a, b, b, a],
              );
              for (final r in rows) {
                hits.add(Map<String, Object?>.from(r));
              }
            }
          }
          replyPort.send(hits);
        } catch (_) {
          replyPort.send(<Map<String, Object?>>[]);
        }
      } else if (cmd == 'CHECK_GERIATRIC') {
        final candidateList = (msg[1] as List).cast<String>();
        final dailyMg = (msg[2] as num).toDouble();
        final replyPort = msg[3] as SendPort;
        try {
          Map<String, Object?>? violation;
          for (final code in candidateList) {
            final cleanCode = code.trim().toUpperCase();
            if (cleanCode.isEmpty) continue;
            final rows = db.select(
              'SELECT atc_code, ingredient_name_ar, geriatric_max_daily_mg FROM active_ingredients WHERE UPPER(atc_code) = ? AND geriatric_max_daily_mg IS NOT NULL AND geriatric_max_daily_mg > 0 LIMIT 1;',
              [cleanCode],
            );
            if (rows.isNotEmpty) {
              final r = rows.first;
              final maxMg = (r['geriatric_max_daily_mg'] as num?)?.toDouble();
              if (maxMg != null && maxMg > 0 && dailyMg > maxMg) {
                violation = {
                  'atc_code': r['atc_code'],
                  'ingredient_name_ar': r['ingredient_name_ar'],
                  'geriatric_max_daily_mg': maxMg,
                  'candidate_daily_mg': dailyMg,
                };
                break;
              }
            }
          }
          replyPort.send(violation);
        } catch (_) {
          replyPort.send(null);
        }
      }
    });
  }

  void dispose() {
    _workerIsolate?.kill(priority: Isolate.immediate);
    _workerIsolate = null;
    _workerSendPort = null;
  }
}
