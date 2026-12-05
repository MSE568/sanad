# الدليل التطبيقي لإدارة الحالة (`17 Blocs`)، التخزين المحلي (`Hive CE + SQLite FTS5`)، منسق الصوت، `ScreenUtil`، ومحلل البلوتوث (`SANAD v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD HEALTHCARE v2.5.0-Audited`)  
**اسم الحزمة الرسمي في `pubspec.yaml`:** `package:sanad_healthcare`  
**الأرقام المعمارية الموحدة (`SSOT`):** **18 ملفاً** | **47 شاشة** | **17 Bloc/Cubit** | **11 صندوق Hive CE مشفراً (`typeId: 0..10`)** + **قاعدة بيانات `SQLite FTS5` للأدوية المصرية (`25,000` دواء)**.

## 1. جدول وحدات إدارة الحالة الـ 17 (`17 Blocs/Cubits & Concurrency Matrix`)

جميع مسارات المجلدات في `lib/features/` تتبع معيار التسمية الرسمي في Dart (`lowercase_with_underscores` بدون أرقام بادئة):

| # | اسم الـ `Bloc / Cubit` | المسار داخل `lib/` (`package:sanad_healthcare/...`) | الشاشات المغطاة | استراتيجية `bloc_concurrency` |
| :--- | :--- | :--- | :--- | :--- |
| `01` | `AccessibilityCubit` | `core/theme/accessibility_bloc` | جميع الشاشات (`1..47`) | متزامن (حجم الخط والصوت) |
| `02` | `ConnectivityBloc` | `core/bloc/connectivity_bloc` | جميع الشاشات + `OfflineSyncQueue` | `restartable()` |
| `03` | `SplashOnboardingCubit` | `features/onboarding_splash` | `24, 23, 22, 21` | متزامن |
| `04` | `AuthSessionBloc` | `features/auth_and_registration` | `20, 19, 18, 1, 33, 42` | `droppable()` لمنع تكرار الدخول |
| `05` | `OtpAndRecoveryBloc` | `features/auth_and_registration` | `8, 7, 2, 13` | `droppable()` |
| `06` | `PatientDashboardBloc` | `features/patient_home_and_medications` | `17` | `concurrent()` |
| `07` | `MedicationsBloc` | `features/patient_home_and_medications` | `16, 27, 28` | `sequential()` لحماية `Causal FIFO` |
| `08` | `PrescriptionOcrBloc` | `features/patient_home_and_medications` | `17, 32` | `droppable()` |
| `09` | `VoiceAssistantBloc` | `features/voice_assistant_ai` | `17, 16` | `restartable()` |
| `10` | `HealthVitalsBloc` | `features/health_record_and_vitals` | `15` | `sequential()` |
| `11` | `BleMedicalDeviceBloc` | `features/health_record_and_vitals` | `46` | `restartable()` |
| `12` | `EmergencySosBloc` | `features/emergency_sos` | `6, 3, 5, 4` | `droppable()` بأولوية قصوى |
| `13` | `CareCircleQrBloc` | `features/care_circle_qr_and_chat` | `26, 30, 25` | `droppable()` |
| `14` | `HealthcareChatBloc` | `features/care_circle_qr_and_chat` | `29, 31` | `sequential()` لحفظ ترتيب الرسائل |
| `15` | `CaregiverPortalBloc` | `features/care_circle_qr_and_chat` | `43, 44, 45` | `restartable()` عند تبديل المريض |
| `16` | `ProfileSettingsBloc` | `features/profile_settings_and_support` | `9, 10, 11, 12, 14, 38, 39` | `concurrent()` |
| `17` | `DoctorPortalBloc` | `features/doctor_clinical_portal` | `37, 35, 34, 36, 40` | `restartable()` |

## 2. تهيئة `Hive CE` الآمنة ضد قفل الشاشة (`Direct Boot Safe`) وتلف الصناديق

بدلاً من رمي استثناء ينهي `main()` عند استيقاظ التطبيق في الخلفية عبر `FCM` قبل فتح القفل، يعود `SanadHiveInitializer.init()` بحالة `HiveInitResult.lockedBackgroundMode`، ويكمل فتح الصناديق فور عودة التطبيق للواجهة (`AppLifecycleState.resumed`).

```dart
// lib/core/storage/hive/hive_initializer.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'hive_box_names.dart';

import 'adapters/user_profile_hive_model.dart';         // typeId: 0
import 'adapters/medication_hive_model.dart';           // typeId: 1
import 'adapters/dose_schedule_hive_model.dart';        // typeId: 2
import 'adapters/dose_log_hive_model.dart';             // typeId: 3
import 'adapters/vital_reading_hive_model.dart';        // typeId: 4
import 'adapters/doctor_note_hive_model.dart';          // typeId: 5
import 'adapters/care_member_hive_model.dart';          // typeId: 6
import 'adapters/chat_message_hive_model.dart';         // typeId: 7
import 'adapters/daily_routine_habit_hive_model.dart';  // typeId: 8
import 'adapters/offline_sync_action_hive_model.dart';  // typeId: 9
import 'adapters/doctor_portal_cache_hive_model.dart';  // typeId: 10

enum HiveInitResult { ready, lockedBackgroundMode }

class SanadHiveInitializer {
  static const String _encryptionKeyStorageName = 'sanad_hive_aes256_master_key';
  static bool _isReady = false;
  static bool get isReady => _isReady;

  static Future<HiveInitResult> init() async {
    if (_isReady) return HiveInitResult.ready;
    await Hive.initFlutter();

    _registerAdaptersOnce();

    final Uint8List? encryptionKey = await _readOrCreateMasterKeyWithRetry();
    if (encryptionKey == null) {
      // الجهاز ما زال مقفولاً (Direct Boot): لا ننهي التطبيق ولا نمسح المفتاح
      return HiveInitResult.lockedBackgroundMode;
    }

    final cipher = HiveAesCipher(encryptionKey);
    await Future.wait([
      _openEncryptedBoxSafely<UserProfileHiveModel>(HiveBoxNames.userProfile, cipher),
      _openEncryptedBoxSafely<MedicationHiveModel>(HiveBoxNames.medications, cipher),
      _openEncryptedBoxSafely<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules, cipher),
      _openEncryptedBoxSafely<DoseLogHiveModel>(HiveBoxNames.doseLogs, cipher),
      _openEncryptedBoxSafely<VitalReadingHiveModel>(HiveBoxNames.vitals, cipher),
      _openEncryptedBoxSafely<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes, cipher),
      _openEncryptedBoxSafely<CareMemberHiveModel>(HiveBoxNames.careCircle, cipher),
      _openEncryptedBoxSafely<ChatMessageHiveModel>(HiveBoxNames.chatMessages, cipher),
      _openEncryptedBoxSafely<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine, cipher),
      _openEncryptedBoxSafely<OfflineSyncActionHiveModel>(HiveBoxNames.offlineSyncQueue, cipher),
      _openEncryptedBoxSafely<DoctorPortalCacheHiveModel>(HiveBoxNames.doctorPortalCache, cipher),
    ]);

    _isReady = true;
    return HiveInitResult.ready;
  }

  static void _registerAdaptersOnce() {
    if (!Hive.isAdapterRegistered(0))  Hive.registerAdapter(UserProfileHiveModelAdapter());
    if (!Hive.isAdapterRegistered(1))  Hive.registerAdapter(MedicationHiveModelAdapter());
    if (!Hive.isAdapterRegistered(2))  Hive.registerAdapter(DoseScheduleHiveModelAdapter());
    if (!Hive.isAdapterRegistered(3))  Hive.registerAdapter(DoseLogHiveModelAdapter());
    if (!Hive.isAdapterRegistered(4))  Hive.registerAdapter(VitalReadingHiveModelAdapter());
    if (!Hive.isAdapterRegistered(5))  Hive.registerAdapter(DoctorNoteHiveModelAdapter());
    if (!Hive.isAdapterRegistered(6))  Hive.registerAdapter(CareMemberHiveModelAdapter());
    if (!Hive.isAdapterRegistered(7))  Hive.registerAdapter(ChatMessageHiveModelAdapter());
    if (!Hive.isAdapterRegistered(8))  Hive.registerAdapter(DailyRoutineHabitHiveModelAdapter());
    if (!Hive.isAdapterRegistered(9))  Hive.registerAdapter(OfflineSyncActionHiveModelAdapter());
    if (!Hive.isAdapterRegistered(10)) Hive.registerAdapter(DoctorPortalCacheHiveModelAdapter());
  }

  static Future<Uint8List?> _readOrCreateMasterKeyWithRetry() async {
    const secureStorage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
      iOptions: IOSOptions(accessibility: KeychainAccessibility.AfterFirstUnlockThisDeviceOnly),
    );

    const delays = [Duration(milliseconds: 100), Duration(milliseconds: 300), Duration(milliseconds: 900)];
    for (int attempt = 0; attempt <= delays.length; attempt++) {
      try {
        String? encodedKey = await secureStorage.read(key: _encryptionKeyStorageName);
        if (encodedKey == null) {
          final newKey = Hive.generateSecureKey();
          encodedKey = base64UrlEncode(newKey);
          await secureStorage.write(key: _encryptionKeyStorageName, value: encodedKey);
        }
        return base64Url.decode(encodedKey);
      } catch (_) {
        if (attempt == delays.length) return null;
        await Future.delayed(delays[attempt]);
      }
    }
    return null;
  }

  static Future<Box<T>> _openEncryptedBoxSafely<T>(String boxName, HiveAesCipher cipher) async {
    try {
      return await Hive.openBox<T>(boxName, encryptionCipher: cipher);
    } on HiveError {
      await Hive.deleteBoxFromDisk(boxName);
      return await Hive.openBox<T>(boxName, encryptionCipher: cipher);
    }
  }
}
```

## 3. منسّق جلسات الصوت المركزي (`SanadAudioSessionCoordinator` — محصّن ضد تجمّد الحالة)

```dart
// lib/core/services/audio_session_coordinator.dart
import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

enum SanadAudioMode { idle, ttsOrAlarmPlayback, voiceAssistantRecording, emergencyVoipCall }

class SanadAudioSessionCoordinator {
  final FlutterTts _tts;
  final AudioPlayer _player;
  final AudioRecorder _recorder;
  SanadAudioMode _currentMode = SanadAudioMode.idle;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  SanadAudioSessionCoordinator(this._tts, this._player, this._recorder);

  Future<void> initInterruptionListener() async {
    final session = await AudioSession.instance;
    _interruptionSub ??= session.interruptionEventStream.listen((event) async {
      if (event.begin) {
        if (await _recorder.isRecording()) await _recorder.cancel();
        await _tts.stop();
        await _player.pause();
        if (_currentMode != SanadAudioMode.emergencyVoipCall) {
          _currentMode = SanadAudioMode.idle;
        }
      } else if (event.type == AudioInterruptionType.pause && _currentMode == SanadAudioMode.idle) {
        await session.setActive(false);
      }
    });
  }

  Future<void> acquireForEmergencyVoipCall({bool enableSpeakerphone = true}) async {
    _currentMode = SanadAudioMode.emergencyVoipCall;
    if (await _recorder.isRecording()) await _recorder.cancel();
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions: enableSpeakerphone
          ? AVAudioSessionCategoryOptions.defaultToSpeaker
          : AVAudioSessionCategoryOptions.allowBluetooth,
      avAudioSessionMode: AVAudioSessionMode.voiceChat,
      androidAudioAttributes: const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.voiceCommunication,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    await session.setActive(true);
  }

  Future<bool> acquireForVoiceAssistantRecording() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall) return false;
    _currentMode = SanadAudioMode.voiceAssistantRecording;
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionMode: AVAudioSessionMode.measurement,
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    return await session.setActive(true);
  }

  Future<bool> acquireForTtsOrMedicationAlarm() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall ||
        _currentMode == SanadAudioMode.voiceAssistantRecording) {
      return false;
    }
    _currentMode = SanadAudioMode.ttsOrAlarmPlayback;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
    return await session.setActive(true);
  }

  Future<void> releaseSession() async {
    if (await _recorder.isRecording()) await _recorder.stop();
    _currentMode = SanadAudioMode.idle;
    final session = await AudioSession.instance;
    await session.setActive(false);
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
  }
}
```

## 4. البحث في قاموس الـ 25,000 دواء مصري أوفلاين (`SQLite FTS5` + نسخ الأصول + `Persistent Isolate`)

```dart
// lib/core/services/drug_interaction_checker_service.dart
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

class OfflineDrugCatalogService {
  static const int _catalogAssetVersion = 250;
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  late String _localDbPath;

  Future<void> initialize() async {
    final docsDir = await getApplicationDocumentsDirectory();
    _localDbPath = '${docsDir.path}/egyptian_drugs_atc_fts_v$_catalogAssetVersion.db';
    final dbFile = File(_localDbPath);

    if (!await dbFile.exists()) {
      final data = await rootBundle.load('assets/data/egyptian_drugs_atc_fts.db');
      await dbFile.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }

    final receivePort = ReceivePort();
    _workerIsolate = await Isolate.spawn(_dbWorkerEntry, [receivePort.sendPort, _localDbPath]);
    _workerSendPort = await receivePort.first as SendPort;
  }

  String _sanitizeFtsQuery(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'["*+\-():^~]'), ' ').replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return '';
    return cleaned.split(' ').where((t) => t.isNotEmpty).map((t) => '"$t"*').join(' ');
  }

  Future<List<Map<String, Object?>>> search(String rawQuery) async {
    final sanitized = _sanitizeFtsQuery(rawQuery);
    if (sanitized.isEmpty || _workerSendPort == null) return [];
    final replyPort = ReceivePort();
    _workerSendPort!.send([sanitized, replyPort.sendPort]);
    return (await replyPort.first as List).cast<Map<String, Object?>>();
  }

  static void _dbWorkerEntry(List<Object> args) {
    final mainSendPort = args[0] as SendPort;
    final dbPath = args[1] as String;
    final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    commandPort.listen((message) {
      final query = (message as List)[0] as String;
      final replyPort = message[1] as SendPort;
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
    });
  }

  void dispose() => _workerIsolate?.kill(priority: Isolate.immediate);
}
```

## 5. تهيئة `ScreenUtil` وتحجيم الخط (`ElderlyTextScaler`) ومدير طابور المزامنة (`OfflineSyncQueueManager`)

```dart
// lib/core/responsive/elderly_text_scaler.dart
import 'package:flutter/widgets.dart';

class ElderlyTextScaler {
  /// متوافق 100% مع قيم OpenAPI 3.1: NORMAL | LARGE | EXTRA_LARGE
  static TextScaler resolve(BuildContext context, String fontScalePreset) {
    final systemFactor = MediaQuery.textScalerOf(context).scale(1.0);
    final appBonus = switch (fontScalePreset) {
      'EXTRA_LARGE' => 1.25,
      'LARGE' || 'LARGE_COMFORTABLE' => 1.12,
      _ => 1.0,
    };
    return TextScaler.linear((systemFactor * appBonus).clamp(1.0, 1.45));
  }
}
```

```dart
// lib/core/storage/hive/offline_sync_queue_manager.dart
import 'package:dio/dio.dart';
import 'package:hive_ce/hive_ce.dart';
import 'adapters/offline_sync_action_hive_model.dart';

class OfflineSyncQueueManager {
  final Box<OfflineSyncActionHiveModel> _queueBox;
  final Dio _dio;
  bool _isSyncing = false;

  OfflineSyncQueueManager(this._queueBox, this._dio);

  /// يرسل دفعة العمليات المرتبة بـ UUIDv7 ويعزل العمليات المرفوضة وتوابعها (depends_on_action_id)
  /// دون تعطيل العمليات المستقلة الأخرى (No Head-of-Line Blocking).
  Future<void> flushPendingQueue(String deviceId) async {
    if (_isSyncing || _queueBox.isEmpty) return;
    _isSyncing = true;
    try {
      final pending = _queueBox.values.toList()
        ..sort((a, b) => a.actionId.compareTo(b.actionId)); // UUIDv7 chronological order

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/sync/offline-batch',
        data: {
          'device_id': deviceId,
          'operations': pending.map((item) => {
            'action_id': item.actionId,
            'depends_on_action_id': item.dependsOnActionId,
            'idempotency_key': item.idempotencyKey,
            'entity_type': item.entityType,
            'operation': item.operation,
            'payload': item.payloadJson,
            'client_timestamp': item.clientTimestampIso,
          }).toList(),
        },
      );

      final data = response.data ?? {};
      final committed = Set<String>.from((data['committed_action_ids'] as List?) ?? const []);
      final quarantined = ((data['quarantined_dead_letters'] as List?) ?? const [])
          .map((e) => (e as Map)['action_id'] as String)
          .toSet();

      for (final item in pending) {
        if (committed.contains(item.actionId) || quarantined.contains(item.actionId)) {
          await _queueBox.delete(item.actionId);
        }
      }
    } finally {
      _isSyncing = false;
    }
  }
}
```

## 6. محلل بايتات أجهزة البلوتوث الطبية (`Ieee11073Parser` — `SFLOAT 16-bit` + `RACP 0x2A52`)

هذا الكلاس هو الذي يستورده ويختبره ملف `sanad_mobile_app/test/ble/ieee_11073_parser_test.dart` في `SANAD_16`:

```dart
// lib/features/health_record_and_vitals/domain/parsers/ieee_11073_parser.dart
import 'dart:math' as math;
import 'dart:typed_data';

class BleBloodPressureReading {
  final double systolicMmHg;
  final double diastolicMmHg;
  final double meanArterialPressureMmHg;
  final double? pulseBpm;

  const BleBloodPressureReading({
    required this.systolicMmHg,
    required this.diastolicMmHg,
    required this.meanArterialPressureMmHg,
    this.pulseBpm,
  });
}

class Ieee11073Parser {
  /// يفك تشفير IEEE-11073 16-bit SFLOAT ويكتشف قيم الحراسة الطبية (NaN 0x07FF, NRes 0x0800)
  static double parseSFloat(int raw16Bit) {
    final u16 = raw16Bit & 0xFFFF;
    if (u16 == 0x07FF || u16 == 0x0800 || u16 == 0x0801) {
      return double.nan;
    }
    if (u16 == 0x07FE) return double.infinity;
    if (u16 == 0x0802) return double.negativeInfinity;

    int mantissa = u16 & 0x0FFF;
    if ((mantissa & 0x0800) != 0) {
      mantissa = -((~mantissa & 0x0FFF) + 1);
    }
    int exponent = (u16 >> 12) & 0x0F;
    if ((exponent & 0x08) != 0) {
      exponent = -((~exponent & 0x0F) + 1);
    }
    return mantissa * math.pow(10.0, exponent).toDouble();
  }

  /// يحلل حزمة ضغط الدم القياسية (GATT Characteristic 0x2A35) مع تحويل kPa إلى mmHg تلقائياً
  static BleBloodPressureReading? parseBloodPressureMeasurement(Uint8List packet) {
    if (packet.length < 7) return null;
    final bd = ByteData.sublistView(packet);
    final flags = bd.getUint8(0);
    final isKpa = (flags & 0x01) != 0;
    final hasTimestamp = (flags & 0x02) != 0;
    final hasPulseRate = (flags & 0x04) != 0;

    double sys = parseSFloat(bd.getUint16(1, Endian.little));
    double dia = parseSFloat(bd.getUint16(3, Endian.little));
    double map = parseSFloat(bd.getUint16(5, Endian.little));
    if (!sys.isFinite || !dia.isFinite || !map.isFinite) return null;

    if (isKpa) {
      sys = (sys * 7.50062).roundToDouble();
      dia = (dia * 7.50062).roundToDouble();
      map = (map * 7.50062).roundToDouble();
    }

    int offset = 7;
    if (hasTimestamp) offset += 7;
    double? pulse;
    if (hasPulseRate && packet.length >= offset + 2) {
      final hr = parseSFloat(bd.getUint16(offset, Endian.little));
      if (hr.isFinite) pulse = hr;
    }

    return BleBloodPressureReading(
      systolicMmHg: sys,
      diastolicMmHg: dia,
      meanArterialPressureMmHg: map,
      pulseBpm: pulse,
    );
  }

  /// أمر سحب جميع القراءات المخزنة في ذاكرة الجهاز عبر Record Access Control Point (0x2A52)
  static Uint8List buildRacpReportAllStoredRecordsCommand() {
    return Uint8List.fromList(const [0x01, 0x01]); // OpCode 0x01 (Report Stored Records), Operator 0x01 (All)
  }
}
```


## 7. معترض `Dio` القياسي (`X-Idempotency-Key` + `X-Active-Patient-Id`) وعميل `Socket.IO` المباشر (`WebSocket-Only Transport`)

لضمان عدم فشل مصافحة `Socket.IO` عبر عمال `Uvicorn` الأربعة داخل الحاوية الواحدة (تجاوز `HTTP Long-Polling` الذي توزعه نواة لينكس عشوائياً بين العمال المشتركين في مقبس الاستماع)، يُجبر عميل الموبايل والويب على استخدام `transports: ['websocket']` مباشرة:

```dart
// lib/core/network/sanad_network_clients.dart
import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:uuid/uuid.dart';

class SanadIdempotencyAndAbacInterceptor extends Interceptor {
  final String? Function() _getAccessToken;
  final String? Function() _getActivePatientId;
  final Uuid _uuid = const Uuid();

  SanadIdempotencyAndAbacInterceptor(this._getAccessToken, this._getActivePatientId);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    final activePatientId = _getActivePatientId();
    if (activePatientId != null && activePatientId.isNotEmpty) {
      options.headers['X-Active-Patient-Id'] = activePatientId;
    }
    if (const {'POST', 'PATCH', 'PUT', 'DELETE'}.contains(options.method.toUpperCase())) {
      options.headers.putIfAbsent('X-Idempotency-Key', () => _uuid.v7());
    }
    handler.next(options);
  }
}

class SanadRealtimeSocketClient {
  io.Socket? _socket;

  void connect({required String baseUrl, required String jwtAccessToken}) {
    _socket = io.io(
      baseUrl,
      io.OptionBuilder()
          // إلزامي مع Uvicorn --workers 4: فتح اتصال WebSocket TCP واحد مباشرة بدون HTTP Long-Polling
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': jwtAccessToken})
          .enableReconnection()
          .build(),
    );
    _socket!.connect();
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
  }
}
```
