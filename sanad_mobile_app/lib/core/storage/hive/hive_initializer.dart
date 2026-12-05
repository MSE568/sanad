import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'adapters/sanad_hive_models.dart';
import 'hive_box_names.dart';

enum HiveInitResult { ready, lockedBackgroundMode }

/// Direct-Boot Safe AES-256 Encrypted Hive CE Initializer for all 11 boxes (0..10).
/// NEVER blindly wipes patient clinical boxes on transient lock errors; only recovers from
/// verified cryptographic corruption, and exposes `clearAllSensitiveUserData()` for Law 151/2020.
class SanadHiveInitializer {
  static const String _encryptionKeyStorageName =
      'sanad_hive_aes256_master_key';
  static bool _isReady = false;
  static final Map<String, BoxBase<dynamic>> _openedBoxes =
      <String, BoxBase<dynamic>>{};
  static bool get isReady =>
      _isReady ||
      (Hive.isBoxOpen(HiveBoxNames.userProfile) &&
          Hive.isBoxOpen(HiveBoxNames.medications) &&
          Hive.isBoxOpen(HiveBoxNames.localStore));

  static Future<HiveInitResult> init() async {
    if (_isReady) return HiveInitResult.ready;
    await Hive.initFlutter();

    registerAdaptersOnce();

    final Uint8List? encryptionKey = await _readOrCreateMasterKeyWithRetry();
    if (encryptionKey == null) {
      // Device still locked (Android Direct Boot): degrade gracefully without wiping keys
      return HiveInitResult.lockedBackgroundMode;
    }

    final cipher = HiveAesCipher(encryptionKey);
    await Future.wait([
      _openEncryptedBoxSafely<UserProfileHiveModel>(
          HiveBoxNames.userProfile, cipher),
      _openEncryptedBoxSafely<MedicationHiveModel>(
          HiveBoxNames.medications, cipher),
      _openEncryptedBoxSafely<DoseScheduleHiveModel>(
          HiveBoxNames.doseSchedules, cipher),
      _openEncryptedBoxSafely<DoseLogHiveModel>(HiveBoxNames.doseLogs, cipher),
      _openEncryptedBoxSafely<VitalReadingHiveModel>(
          HiveBoxNames.vitals, cipher),
      _openEncryptedBoxSafely<DoctorNoteHiveModel>(
          HiveBoxNames.doctorNotes, cipher),
      _openEncryptedBoxSafely<CareMemberHiveModel>(
          HiveBoxNames.careCircle, cipher),
      _openEncryptedBoxSafely<ChatMessageHiveModel>(
          HiveBoxNames.chatMessages, cipher),
      _openEncryptedBoxSafely<DailyRoutineHabitHiveModel>(
          HiveBoxNames.dailyRoutine, cipher),
      _openEncryptedBoxSafely<OfflineSyncActionHiveModel>(
          HiveBoxNames.offlineSyncQueue, cipher),
      _openEncryptedBoxSafely<DoctorPortalCacheHiveModel>(
          HiveBoxNames.doctorPortalCache, cipher),
      _openEncryptedBoxSafely<DeadLetterSyncHiveModel>(
          HiveBoxNames.deadLetters, cipher),
      _openEncryptedBoxSafely<String>(HiveBoxNames.localStore, cipher),
    ]);

    _isReady = true;
    return HiveInitResult.ready;
  }

  static void registerAdaptersOnce() {
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(UserProfileHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(MedicationHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(DoseScheduleHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(DoseLogHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(VitalReadingHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(DoctorNoteHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(6)) {
      Hive.registerAdapter(CareMemberHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(7)) {
      Hive.registerAdapter(ChatMessageHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(8)) {
      Hive.registerAdapter(DailyRoutineHabitHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(9)) {
      Hive.registerAdapter(OfflineSyncActionHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(10)) {
      Hive.registerAdapter(DoctorPortalCacheHiveModelAdapter());
    }
    if (!Hive.isAdapterRegistered(11)) {
      Hive.registerAdapter(DeadLetterSyncHiveModelAdapter());
    }
  }

  static Future<void> _clearOrDeleteBox<T>(
    String name,
    bool destroyEncryptionKey,
  ) async {
    final BoxBase<dynamic>? box =
        _openedBoxes[name] ?? (Hive.isBoxOpen(name) ? Hive.box<T>(name) : null);
    if (box == null || !box.isOpen) return;
    try {
      await box.clear();
      if (destroyEncryptionKey) {
        await box.close();
        await Hive.deleteBoxFromDisk(name);
      }
    } catch (_) {}
  }

  /// Clears all open encrypted Hive boxes on Logout or Law 151/2020 PII Erasure.
  static Future<void> clearAllSensitiveUserData(
      {bool destroyEncryptionKey = false}) async {
    await Future.wait([
      _clearOrDeleteBox<UserProfileHiveModel>(
          HiveBoxNames.userProfile, destroyEncryptionKey),
      _clearOrDeleteBox<MedicationHiveModel>(
          HiveBoxNames.medications, destroyEncryptionKey),
      _clearOrDeleteBox<DoseScheduleHiveModel>(
          HiveBoxNames.doseSchedules, destroyEncryptionKey),
      _clearOrDeleteBox<DoseLogHiveModel>(
          HiveBoxNames.doseLogs, destroyEncryptionKey),
      _clearOrDeleteBox<VitalReadingHiveModel>(
          HiveBoxNames.vitals, destroyEncryptionKey),
      _clearOrDeleteBox<DoctorNoteHiveModel>(
          HiveBoxNames.doctorNotes, destroyEncryptionKey),
      _clearOrDeleteBox<CareMemberHiveModel>(
          HiveBoxNames.careCircle, destroyEncryptionKey),
      _clearOrDeleteBox<ChatMessageHiveModel>(
          HiveBoxNames.chatMessages, destroyEncryptionKey),
      _clearOrDeleteBox<DailyRoutineHabitHiveModel>(
          HiveBoxNames.dailyRoutine, destroyEncryptionKey),
      _clearOrDeleteBox<OfflineSyncActionHiveModel>(
          HiveBoxNames.offlineSyncQueue, destroyEncryptionKey),
      _clearOrDeleteBox<DoctorPortalCacheHiveModel>(
          HiveBoxNames.doctorPortalCache, destroyEncryptionKey),
      _clearOrDeleteBox<DeadLetterSyncHiveModel>(
          HiveBoxNames.deadLetters, destroyEncryptionKey),
    ]);
    if (destroyEncryptionKey) {
      await _clearOrDeleteBox<String>(HiveBoxNames.localStore, true);
      _openedBoxes.clear();
      _isReady = false;
      const secureStorage = FlutterSecureStorage(
        aOptions: AndroidOptions(
            encryptedSharedPreferences: true, resetOnError: false),
        iOptions: IOSOptions(
            accessibility: KeychainAccessibility.first_unlock_this_device),
      );
      try {
        await secureStorage.delete(key: _encryptionKeyStorageName);
      } catch (_) {}
    }
  }

  static Future<Uint8List?> _readOrCreateMasterKeyWithRetry() async {
    const secureStorage = FlutterSecureStorage(
      aOptions:
          AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
      iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device),
    );

    const delays = [
      Duration(milliseconds: 100),
      Duration(milliseconds: 300),
      Duration(milliseconds: 900),
    ];
    for (int attempt = 0; attempt <= delays.length; attempt++) {
      try {
        String? encodedKey =
            await secureStorage.read(key: _encryptionKeyStorageName);
        if (encodedKey == null) {
          final newKey = Hive.generateSecureKey();
          encodedKey = base64UrlEncode(newKey);
          await secureStorage.write(
              key: _encryptionKeyStorageName, value: encodedKey);
        }
        return base64Url.decode(encodedKey);
      } catch (_) {
        if (attempt == delays.length) return null;
        await Future.delayed(delays[attempt]);
      }
    }
    return null;
  }

  static Future<Box<T>> _openEncryptedBoxSafely<T>(
    String boxName,
    HiveAesCipher cipher,
  ) async {
    late final Box<T> box;
    try {
      box = await Hive.openBox<T>(boxName, encryptionCipher: cipher);
    } on HiveError catch (err) {
      final msg = err.message.toLowerCase();
      final isCorruption = msg.contains('corrupt') ||
          msg.contains('checksum') ||
          msg.contains('wrong key') ||
          msg.contains('mac');
      if (isCorruption) {
        await Hive.deleteBoxFromDisk(boxName);
        box = await Hive.openBox<T>(boxName, encryptionCipher: cipher);
      } else {
        // Transient file lock or I/O retry once WITHOUT wiping clinical patient data
        await Future<void>.delayed(const Duration(milliseconds: 150));
        try {
          box = await Hive.openBox<T>(boxName, encryptionCipher: cipher);
        } catch (_) {
          rethrow;
        }
      }
    }
    _openedBoxes[boxName] = box;
    return box;
  }
}
