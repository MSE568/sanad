import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';

import '../../features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import '../../features/health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import '../di/injection_container.dart';
import '../services/drug_interaction_checker_service.dart';
import '../services/offline_voice_fallback_service.dart';
import '../storage/hive/adapters/sanad_hive_models.dart';
import '../storage/hive/hive_box_names.dart';

/// Pure Hive-backed on-device persistence engine (`kLocalStandaloneMode`) with
/// zero mock or seeded fake records. All data originates solely from real user actions.
class LocalStandaloneBackend {
  final Uuid _uuid;
  final Random _rng = Random.secure();

  static const _accountsKey = 'accounts';
  static const _domainKey = 'domain';
  static const _activeUserKey = 'active_user_id';

  /// Pure in-memory fallback used ONLY when Hive boxes are not opened
  /// (e.g. headless unit tests without `Hive.init`).
  final Map<String, String> _memoryFallback = <String, String>{};

  LocalStandaloneBackend(this._uuid);

  String? _readStoreString(String key) {
    if (Hive.isBoxOpen(HiveBoxNames.localStore)) {
      return Hive.box<String>(HiveBoxNames.localStore).get(key);
    }
    return _memoryFallback[key];
  }

  Future<void> _writeStoreString(String key, String value) async {
    if (Hive.isBoxOpen(HiveBoxNames.localStore)) {
      await Hive.box<String>(HiveBoxNames.localStore).put(key, value);
    } else {
      _memoryFallback[key] = value;
    }
  }

  Future<void> _deleteStoreString(String key) async {
    if (Hive.isBoxOpen(HiveBoxNames.localStore)) {
      await Hive.box<String>(HiveBoxNames.localStore).delete(key);
    } else {
      _memoryFallback.remove(key);
    }
  }

  List<Map<String, dynamic>> _loadAccounts() {
    final raw = _readStoreString(_accountsKey);
    if (raw == null || raw.trim().isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  Future<void> _saveAccounts(List<Map<String, dynamic>> accounts) async {
    await _writeStoreString(_accountsKey, jsonEncode(accounts));
  }

  Map<String, dynamic> _loadDomain() {
    final raw = _readStoreString(_domainKey);
    if (raw == null || raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> _saveDomain(Map<String, dynamic> domain) async {
    await _writeStoreString(_domainKey, jsonEncode(domain));
  }

  /// Authenticated session owner identity — NEVER hijacked by active clinical patient switching.
  String? get _loggedInUserId {
    final stored = _readStoreString(_activeUserKey);
    if (stored != null && stored.isNotEmpty) return stored;
    final token = SanadServiceLocator.currentJwtAccessToken;
    if (token != null && token.startsWith('local_jwt_')) {
      final id = token.substring('local_jwt_'.length);
      if (id.isNotEmpty) return id;
    }
    return null;
  }

  /// Clinical patient target ID (equals logged-in patient, or selected linked senior/patient).
  String? get _clinicalPatientId {
    final activeId = SanadServiceLocator.currentActivePatientId;
    if (activeId != null && activeId.isNotEmpty) return activeId;
    return _loggedInUserId;
  }

  bool get _isExternalPatientContext {
    final uid = _loggedInUserId;
    final pid = _clinicalPatientId;
    return pid != null && pid.isNotEmpty && pid != uid;
  }

  static String todayLocalDateKey([DateTime? ref]) {
    final d = (ref ?? DateTime.now()).toLocal();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static bool _doseLogMatchesDate(DoseLogHiveModel l, String dateKey) {
    final schedDate = l.scheduledDateLocal?.trim();
    if (schedDate != null && schedDate.isNotEmpty) {
      return schedDate == dateKey;
    }
    final iso = l.takenAtIso?.trim();
    if (iso == null || iso.isEmpty) return false;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return false;
    return todayLocalDateKey(parsed) == dateKey;
  }

  DioException _httpError(String path, int statusCode, String detailAr) {
    final req = RequestOptions(path: path);
    return DioException(
      requestOptions: req,
      response: Response<Map<String, dynamic>>(
        requestOptions: req,
        statusCode: statusCode,
        data: {'detail': detailAr},
      ),
      type: DioExceptionType.badResponse,
    );
  }

  String _generateSaltHex() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _hashPassword(String password, String saltHex) {
    final saltBytes = utf8.encode(saltHex);
    var digest = Hmac(sha256, saltBytes).convert(utf8.encode(password)).bytes;
    for (var i = 0; i < 2048; i++) {
      digest = Hmac(sha256, saltBytes).convert(digest).bytes;
    }
    return base64Encode(digest);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  bool _verifyAndMigratePassword(
    Map<String, dynamic> account,
    String candidate,
  ) {
    final storedHash = account['password_hash']?.toString();
    final storedSalt = account['password_salt']?.toString();
    if (storedHash != null &&
        storedHash.isNotEmpty &&
        storedSalt != null &&
        storedSalt.isNotEmpty) {
      return _constantTimeEquals(_hashPassword(candidate, storedSalt), storedHash);
    }
    // Legacy plaintext migration support on first sign-in after upgrade
    final legacyPlain = account['password']?.toString();
    if (legacyPlain != null && legacyPlain == candidate) {
      final salt = _generateSaltHex();
      account['password_salt'] = salt;
      account['password_hash'] = _hashPassword(candidate, salt);
      account.remove('password');
      return true;
    }
    return false;
  }

  String _generateSanadCode([
    String prefix = 'SND',
    List<Map<String, dynamic>>? existingAccounts,
  ]) {
    final existingCodes = (existingAccounts ?? const [])
        .map((a) => (a['public_sanad_code'] ?? '').toString().toUpperCase())
        .toSet();
    for (var i = 0; i < 20; i++) {
      final numPart = 100000 + _rng.nextInt(900000);
      final candidate = '$prefix-$numPart';
      if (!existingCodes.contains(candidate.toUpperCase())) return candidate;
    }
    final fallback = (DateTime.now().microsecondsSinceEpoch % 900000) + 100000;
    return '$prefix-$fallback';
  }

  Map<String, dynamic> _publicUser(Map<String, dynamic> acc) {
    final copy = Map<String, dynamic>.from(acc);
    copy.remove('password');
    copy.remove('password_hash');
    copy.remove('password_salt');
    return copy;
  }

  Map<String, dynamic>? _findAccount(
    List<Map<String, dynamic>> accounts,
    String identifier,
  ) {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    final upper = trimmed.toUpperCase();
    final phone = trimmed.contains('@') ||
            upper.startsWith('SND-') ||
            upper.startsWith('DOC-') ||
            upper.startsWith('PHM-')
        ? null
        : AuthSessionBloc.normalizeEgyptPhoneE164(trimmed);
    for (final acc in accounts) {
      if ((acc['email']?.toString().toLowerCase() ?? '') == lower) return acc;
      if ((acc['public_sanad_code']?.toString().toUpperCase() ?? '') == upper) {
        return acc;
      }
      if (phone != null && (acc['phone_e164']?.toString() ?? '') == phone) {
        return acc;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Per-User Encrypted Hive Box Snapshots (Multi-Account Safe on Single Device)
  // ---------------------------------------------------------------------------
  Map<String, dynamic>? _loadSnapshotMap(String userId) {
    final raw = _readStoreString('snapshot_$userId');
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> _saveSnapshotMap(
    String userId,
    Map<String, dynamic> snapshot,
  ) async {
    await _writeStoreString('snapshot_$userId', jsonEncode(snapshot));
  }

  Future<void> _clearClinicalHiveBoxes() async {
    if (Hive.isBoxOpen(HiveBoxNames.medications)) {
      await Hive.box<MedicationHiveModel>(HiveBoxNames.medications).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
      await Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      await Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.vitals)) {
      await Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      await Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.careCircle)) {
      await Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
      await Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages).clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      await Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine)
          .clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doctorPortalCache)) {
      await Hive.box<DoctorPortalCacheHiveModel>(HiveBoxNames.doctorPortalCache)
          .clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.offlineSyncQueue)) {
      await Hive.box<OfflineSyncActionHiveModel>(HiveBoxNames.offlineSyncQueue)
          .clear();
    }
    if (Hive.isBoxOpen(HiveBoxNames.deadLetters)) {
      await Hive.box<DeadLetterSyncHiveModel>(HiveBoxNames.deadLetters).clear();
    }
  }

  Future<void> snapshotCurrentUserBeforeLogout(String? userId) async {
    final uid = userId ?? _readStoreString(_activeUserKey);
    if (uid == null || uid.isEmpty) return;

    final snapshot = <String, dynamic>{};

    if (Hive.isBoxOpen(HiveBoxNames.medications)) {
      snapshot['medications'] = Hive.box<MedicationHiveModel>(
        HiveBoxNames.medications,
      ).values.map(_medToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
      snapshot['dose_schedules'] = Hive.box<DoseScheduleHiveModel>(
        HiveBoxNames.doseSchedules,
      ).values.map(_schedToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      snapshot['dose_logs'] = Hive.box<DoseLogHiveModel>(
        HiveBoxNames.doseLogs,
      ).values.map(_doseLogToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.vitals)) {
      snapshot['vitals'] = Hive.box<VitalReadingHiveModel>(
        HiveBoxNames.vitals,
      ).values.map(_vitalToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      snapshot['doctor_notes'] = Hive.box<DoctorNoteHiveModel>(
        HiveBoxNames.doctorNotes,
      ).values.map(_noteToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.careCircle)) {
      snapshot['care_circle'] = Hive.box<CareMemberHiveModel>(
        HiveBoxNames.careCircle,
      ).values.map(_careMemberToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
      snapshot['chat_messages'] = Hive.box<ChatMessageHiveModel>(
        HiveBoxNames.chatMessages,
      ).values.map(_chatMsgToJson).toList();
    }
    if (Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      snapshot['daily_routine'] = Hive.box<DailyRoutineHabitHiveModel>(
        HiveBoxNames.dailyRoutine,
      ).values.map(_routineToJson).toList();
    }

    await _saveSnapshotMap(uid, snapshot);
    await _deleteStoreString(_activeUserKey);
  }

  Future<void> _restoreUserSnapshotIntoHive(String userId) async {
    final prevUid = _readStoreString(_activeUserKey);
    if (prevUid != null && prevUid.isNotEmpty && prevUid != userId) {
      await snapshotCurrentUserBeforeLogout(prevUid);
    }

    // ALWAYS clear clinical & cache boxes on account switch / fresh registration
    // so previous rememberMe=false sessions NEVER leak into the new session!
    await _clearClinicalHiveBoxes();
    await _writeStoreString(_activeUserKey, userId);

    final snapshot = _loadSnapshotMap(userId) ?? const <String, dynamic>{};

    if (Hive.isBoxOpen(HiveBoxNames.medications) &&
        snapshot['medications'] is List) {
      final box = Hive.box<MedicationHiveModel>(HiveBoxNames.medications);
      for (final m in (snapshot['medications'] as List).whereType<Map>()) {
        final model = _medFromJson(Map<String, dynamic>.from(m));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseSchedules) &&
        snapshot['dose_schedules'] is List) {
      final box = Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
      for (final s in (snapshot['dose_schedules'] as List).whereType<Map>()) {
        final model = _schedFromJson(Map<String, dynamic>.from(s));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseLogs) &&
        snapshot['dose_logs'] is List) {
      final box = Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs);
      for (final l in (snapshot['dose_logs'] as List).whereType<Map>()) {
        final model = _doseLogFromJson(Map<String, dynamic>.from(l));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.vitals) && snapshot['vitals'] is List) {
      final box = Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals);
      for (final v in (snapshot['vitals'] as List).whereType<Map>()) {
        final model = _vitalFromJson(Map<String, dynamic>.from(v));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      final box = Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes);
      if (snapshot['doctor_notes'] is List) {
        for (final n in (snapshot['doctor_notes'] as List).whereType<Map>()) {
          final model = _noteFromJson(Map<String, dynamic>.from(n));
          await box.put(model.id, model);
        }
      }
      final domain = _loadDomain();
      final byPatient =
          (domain['doctor_notes_by_patient'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};
      final scopedNotes = byPatient[userId];
      if (scopedNotes is List) {
        for (final n in scopedNotes.whereType<Map>()) {
          final model = _noteFromJson(Map<String, dynamic>.from(n));
          await box.put(model.id, model);
        }
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.careCircle) &&
        snapshot['care_circle'] is List) {
      final box = Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle);
      for (final c in (snapshot['care_circle'] as List).whereType<Map>()) {
        final model = _careMemberFromJson(Map<String, dynamic>.from(c));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.chatMessages) &&
        snapshot['chat_messages'] is List) {
      final box = Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages);
      for (final msg in (snapshot['chat_messages'] as List).whereType<Map>()) {
        final model = _chatMsgFromJson(Map<String, dynamic>.from(msg));
        await box.put(model.id, model);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.dailyRoutine) &&
        snapshot['daily_routine'] is List) {
      final box =
          Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine);
      for (final r in (snapshot['daily_routine'] as List).whereType<Map>()) {
        final model = _routineFromJson(Map<String, dynamic>.from(r));
        await box.put(model.routineDateLocal, model);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Authentication & Profile (Pure Hive, Strict Registered Accounts)
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> registerUser({
    required String role,
    required String fullNameAr,
    required String phoneE164,
    required String password,
    String? email,
    int? birthYear,
    String? gender,
    String? bloodType,
    String? addressAr,
    List<String>? chronicConditionsAr,
    String? caregiverType,
    String? caregiverKinship,
    String? specialtyTitle,
    String? universityGraduation,
    String? clinicOrHospitalName,
    String? syndicateLicenseNumber,
    String? certificateFilePath,
  }) async {
    final accounts = _loadAccounts();
    final normalizedRole = role.toUpperCase();
    if (_findAccount(accounts, phoneE164) != null) {
      throw _httpError(
        '/api/v1/auth/register',
        409,
        'رقم الهاتف مسجل بالفعل؛ يمكنك تسجيل الدخول مباشرة.',
      );
    }
    final cleanEmail = email?.trim().toLowerCase();
    if (cleanEmail != null &&
        cleanEmail.isNotEmpty &&
        _findAccount(accounts, cleanEmail) != null) {
      throw _httpError(
        '/api/v1/auth/register',
        409,
        'البريد الإلكتروني مسجل بالفعل؛ يمكنك تسجيل الدخول مباشرة.',
      );
    }

    final userId = _uuid.v7();
    final sanadCode = _generateSanadCode(
      normalizedRole == 'DOCTOR'
          ? 'DOC'
          : (normalizedRole == 'PHARMACY' ? 'PHM' : 'SND'),
      accounts,
    );
    final verificationStatus =
        normalizedRole == 'DOCTOR' ? 'PENDING_AUDIT' : 'APPROVED';
    final salt = _generateSaltHex();
    final pwdHash = _hashPassword(password, salt);

    final account = <String, dynamic>{
      'id': userId,
      'user_id': userId,
      'public_sanad_code': sanadCode,
      'role': normalizedRole,
      'full_name_ar': fullNameAr.trim(),
      'phone_e164': phoneE164.trim(),
      if (cleanEmail != null && cleanEmail.isNotEmpty) 'email': cleanEmail,
      'password_salt': salt,
      'password_hash': pwdHash,
      'birth_year': birthYear ?? 1970,
      'gender': gender ?? 'MALE',
      if (bloodType != null) 'blood_type': bloodType,
      if (addressAr != null) 'home_address_ar': addressAr,
      if (chronicConditionsAr != null)
        'chronic_conditions_ar': chronicConditionsAr,
      if (caregiverType != null) 'caregiver_type': caregiverType,
      if (caregiverKinship != null) 'default_kinship': caregiverKinship,
      if (specialtyTitle != null) 'specialty_title': specialtyTitle,
      if (universityGraduation != null)
        'university_graduation': universityGraduation,
      if (clinicOrHospitalName != null)
        'clinic_or_hospital_name': clinicOrHospitalName,
      if (syndicateLicenseNumber != null)
        'syndicate_license_number': syndicateLicenseNumber,
      if (certificateFilePath != null && certificateFilePath.trim().isNotEmpty)
        'certificate_file_path': certificateFilePath.trim(),
      'is_phone_verified': false,
      'verification_status': verificationStatus,
      'on_call_enabled': false,
      'backup_doctor_name_ar': '',
    };

    final prevUserId = _loggedInUserId;
    if (prevUserId != null && prevUserId.isNotEmpty && prevUserId != userId) {
      await snapshotCurrentUserBeforeLogout(prevUserId);
    }
    await _clearClinicalHiveBoxes();
    if (Hive.isBoxOpen(HiveBoxNames.userProfile)) {
      await Hive.box<UserProfileHiveModel>(HiveBoxNames.userProfile).clear();
    }

    accounts.add(account);
    await _saveAccounts(accounts);
    await _writeStoreString(_activeUserKey, userId);

    return {
      'user_id': userId,
      'public_sanad_code': sanadCode,
      'role': normalizedRole,
      'otp_sent': true,
      'is_phone_verified': false,
      'verification_status': verificationStatus,
      if (normalizedRole == 'DOCTOR')
        'verification_upload_token': 'local_upload_$userId',
      'user': _publicUser(account),
    };
  }

  bool accountExistsByIdentifier(String identifier) {
    final accounts = _loadAccounts();
    return _findAccount(accounts, identifier) != null;
  }

  Future<Map<String, dynamic>> verifyOtpCode({
    required String userId,
    required String otpCode,
  }) async {
    final code = otpCode.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw _httpError(
        '/api/v1/auth/otp/verify',
        401,
        'يرجى إدخال كود التحقق المكوّن من 6 أرقام.',
      );
    }

    final accounts = _loadAccounts();
    Map<String, dynamic>? account;
    for (final acc in accounts) {
      if (acc['id']?.toString() == userId) {
        account = acc;
        break;
      }
    }
    if (account == null) {
      throw _httpError(
        '/api/v1/auth/otp/verify',
        404,
        'لم يتم العثور على الحساب؛ يرجى إعادة إنشاء الحساب.',
      );
    }

    account['is_phone_verified'] = true;
    await _saveAccounts(accounts);
    await _restoreUserSnapshotIntoHive(account['id'].toString());

    final uid = account['id'].toString();
    final role = account['role'].toString();
    return {
      'verified': true,
      'user_id': uid,
      'role': role,
      'access_token': 'local_jwt_$uid',
      'refresh_token': 'local_rt_$uid',
      'token_type': 'Bearer',
      'user': _publicUser(account),
    };
  }

  Future<Map<String, dynamic>> loginWithPassword({
    required String identifier,
    required String password,
  }) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      throw _httpError(
        '/api/v1/auth/login',
        401,
        'يرجى إدخال بيانات الدخول وكلمة المرور.',
      );
    }

    final accounts = _loadAccounts();
    final account = _findAccount(accounts, trimmed);
    if (account == null) {
      throw _httpError(
        '/api/v1/auth/login',
        401,
        'الحساب غير مسجل على هذا الجهاز؛ يرجى إنشاء حساب أولاً.',
      );
    }
    if (!_verifyAndMigratePassword(account, password)) {
      throw _httpError(
        '/api/v1/auth/login',
        401,
        'كلمة المرور غير صحيحة.',
      );
    }

    await _saveAccounts(accounts);
    final uid = account['id'].toString();
    final role = account['role'].toString();
    final isDoctorPending = role.toUpperCase() == 'DOCTOR' &&
        (account['verification_status'] ?? 'PENDING_AUDIT')
                .toString()
                .toUpperCase() !=
            'APPROVED';

    if (!isDoctorPending) {
      await _restoreUserSnapshotIntoHive(uid);
    } else {
      await _clearClinicalHiveBoxes();
      await _writeStoreString(_activeUserKey, uid);
    }

    return {
      'access_token': 'local_jwt_$uid',
      'refresh_token': 'local_rt_$uid',
      'token_type': 'Bearer',
      'expires_in': 86400,
      'user_id': uid,
      'role': role,
      'user': _publicUser(account),
    };
  }

  Future<Map<String, dynamic>> updateDoctorVerificationDocument(
    File file, {
    String? activeUserId,
  }) async {
    final accounts = _loadAccounts();
    final uid = activeUserId ?? _loggedInUserId;
    for (final acc in accounts) {
      if (acc['id']?.toString() == uid) {
        acc['certificate_file_path'] = file.path;
        acc['uploaded_document_name'] = file.uri.pathSegments.last;
        await _saveAccounts(accounts);
        return {
          'uploaded': true,
          'local_saved': true,
          'file_path': file.path,
        };
      }
    }
    return {'uploaded': true, 'local_saved': false};
  }

  Future<bool> verifyLocalDoctorAuditIfComplete({String? activeUserId}) async {
    final accounts = _loadAccounts();
    final uid = activeUserId ?? _loggedInUserId;
    for (final acc in accounts) {
      if (acc['id']?.toString() == uid &&
          (acc['role'] ?? '').toString().toUpperCase() == 'DOCTOR') {
        final cert = (acc['certificate_file_path'] ?? '').toString().trim();
        final univ = (acc['university_graduation'] ?? '').toString().trim();
        if (cert.isEmpty || univ.length < 3) {
          return false;
        }
        acc['verification_status'] = 'APPROVED';
        await _saveAccounts(accounts);
        await _restoreUserSnapshotIntoHive(uid!);
        if (Hive.isBoxOpen(HiveBoxNames.userProfile)) {
          await Hive.box<UserProfileHiveModel>(HiveBoxNames.userProfile)
              .put('current_user', _userMapToHive(_publicUser(acc)));
        }
        return true;
      }
    }
    return false;
  }

  Future<Map<String, dynamic>> resetPassword({
    required String phoneE164,
    required String newPassword,
  }) async {
    final accounts = _loadAccounts();
    final account = _findAccount(accounts, phoneE164);
    if (account == null) {
      throw _httpError(
        '/api/v1/auth/password/reset',
        404,
        'الحساب غير مسجل على هذا الجهاز.',
      );
    }
    final salt = _generateSaltHex();
    account['password_salt'] = salt;
    account['password_hash'] = _hashPassword(newPassword, salt);
    account.remove('password');
    await _saveAccounts(accounts);
    return {'reset': true};
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    String? activeUserId,
  }) async {
    final accounts = _loadAccounts();
    final uid = activeUserId ?? _loggedInUserId;
    Map<String, dynamic>? account;
    for (final acc in accounts) {
      if (acc['id']?.toString() == uid) {
        account = acc;
        break;
      }
    }
    if (account == null) {
      throw _httpError(
        '/api/v1/auth/password/change',
        404,
        'لم يتم العثور على الحساب الحالي.',
      );
    }
    if (!_verifyAndMigratePassword(account, currentPassword)) {
      throw _httpError(
        '/api/v1/auth/password/change',
        401,
        'كلمة المرور الحالية غير صحيحة.',
      );
    }
    final salt = _generateSaltHex();
    account['password_salt'] = salt;
    account['password_hash'] = _hashPassword(newPassword, salt);
    account.remove('password');
    await _saveAccounts(accounts);
  }

  Future<({String nonce, String userId})> requestBiometricChallenge(
    String identifier,
  ) async {
    final accounts = _loadAccounts();
    var account = _findAccount(accounts, identifier);
    if (account == null) {
      for (final acc in accounts) {
        if (acc['id']?.toString() == identifier) {
          account = acc;
          break;
        }
      }
    }
    if (account == null) {
      return (nonce: '', userId: '');
    }
    return (
      nonce: 'local_bio_nonce_${_uuid.v7()}',
      userId: account['id'].toString(),
    );
  }

  Future<Map<String, dynamic>> loginWithBiometric(String userId) async {
    final accounts = _loadAccounts();
    Map<String, dynamic>? account;
    for (final acc in accounts) {
      if (acc['id']?.toString() == userId) {
        account = acc;
        break;
      }
    }
    if (account == null) {
      throw _httpError(
        '/api/v1/auth/biometric/login',
        401,
        'الحساب غير مسجل على هذا الجهاز؛ يرجى إنشاء حساب أولاً.',
      );
    }
    final uid = account['id'].toString();
    final role = account['role'].toString();
    final isDoctorPending = role.toUpperCase() == 'DOCTOR' &&
        (account['verification_status'] ?? 'PENDING_AUDIT')
                .toString()
                .toUpperCase() !=
            'APPROVED';

    if (!isDoctorPending) {
      await _restoreUserSnapshotIntoHive(uid);
    } else {
      await _clearClinicalHiveBoxes();
      await _writeStoreString(_activeUserKey, uid);
    }

    return {
      'access_token': 'local_jwt_$uid',
      'refresh_token': 'local_rt_$uid',
      'user_id': uid,
      'role': role,
      'user': _publicUser(account),
    };
  }

  Future<UserProfileHiveModel?> getCurrentProfile(
    UserProfileHiveModel? cached,
  ) async {
    if (cached != null && cached.id.isNotEmpty) return cached;
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return null;
    for (final acc in _loadAccounts()) {
      if (acc['id']?.toString() == uid) {
        return _userMapToHive(_publicUser(acc));
      }
    }
    return null;
  }

  Future<UserProfileHiveModel> updateCurrentProfile(
    Map<String, dynamic> patch,
    UserProfileHiveModel? cached,
  ) async {
    final accounts = _loadAccounts();
    final uid = (cached?.id.isNotEmpty ?? false) ? cached!.id : _loggedInUserId;
    Map<String, dynamic>? account;
    for (final acc in accounts) {
      if (acc['id']?.toString() == uid) {
        account = acc;
        break;
      }
    }
    if (account != null) {
      for (final entry in patch.entries) {
        if (entry.value == null) {
          account.remove(entry.key);
        } else {
          account[entry.key] = entry.value;
        }
      }
      await _saveAccounts(accounts);
      final updated = _userMapToHive(_publicUser(account));
      if (Hive.isBoxOpen(HiveBoxNames.userProfile)) {
        await Hive.box<UserProfileHiveModel>(HiveBoxNames.userProfile)
            .put('current_user', updated);
      }
      return updated;
    }
    return UserProfileHiveModel(
      id: uid ?? _uuid.v7(),
      publicSanadCode:
          cached?.publicSanadCode ?? _generateSanadCode('SND', accounts),
      role: cached?.role ?? 'PATIENT',
      fullName: (patch['full_name_ar'] ?? cached?.fullName ?? '').toString(),
      phoneNumber: (patch['phone_e164'] ?? cached?.phoneNumber ?? '').toString(),
      email: patch.containsKey('email')
          ? patch['email']?.toString()
          : cached?.email,
      birthYear: (patch['birth_year'] as num?)?.toInt() ??
          cached?.birthYear ??
          0,
      gender: (patch['gender'] ?? cached?.gender ?? 'MALE').toString(),
      fontScalePreset: (patch['font_scale_preset'] ??
              cached?.fontScalePreset ??
              'LARGE')
          .toString()
          .toUpperCase(),
      onboardingCompleted: cached?.onboardingCompleted ?? true,
      bloodType: patch.containsKey('blood_type')
          ? patch['blood_type']?.toString()
          : cached?.bloodType,
      addressAr: patch.containsKey('home_address_ar')
          ? patch['home_address_ar']?.toString()
          : cached?.addressAr,
      chronicConditionsAr: patch.containsKey('chronic_conditions_ar')
          ? List<String>.from((patch['chronic_conditions_ar'] as List?) ?? const [])
          : (cached?.chronicConditionsAr ?? const []),
      avatarUrl: patch.containsKey('avatar_url')
          ? patch['avatar_url']?.toString()
          : cached?.avatarUrl,
      verificationStatus: cached?.verificationStatus ?? 'APPROVED',
      specialtyAr: cached?.specialtyAr,
      hospitalNameAr: cached?.hospitalNameAr,
      emergencyContactName: patch.containsKey('emergency_contact_name')
          ? patch['emergency_contact_name']?.toString()
          : cached?.emergencyContactName,
      emergencyContactPhone: patch.containsKey('emergency_contact_phone')
          ? patch['emergency_contact_phone']?.toString()
          : cached?.emergencyContactPhone,
    );
  }

  Future<void> clearAccountsForErasure() async {
    _memoryFallback.clear();
    if (Hive.isBoxOpen(HiveBoxNames.localStore)) {
      await Hive.box<String>(HiveBoxNames.localStore).clear();
    }
  }

  UserProfileHiveModel _userMapToHive(Map<String, dynamic> m) {
    return UserProfileHiveModel(
      id: (m['id'] ?? '').toString(),
      publicSanadCode: (m['public_sanad_code'] ?? '').toString(),
      role: (m['role'] ?? 'PATIENT').toString().toUpperCase(),
      fullName: (m['full_name_ar'] ?? m['full_name'] ?? '').toString(),
      phoneNumber: (m['phone_e164'] ?? '').toString(),
      email: m['email']?.toString(),
      birthYear: (m['birth_year'] as num?)?.toInt() ?? 0,
      gender: (m['gender'] ?? 'MALE').toString(),
      fontScalePreset: (m['font_scale_preset'] ?? 'LARGE').toString(),
      onboardingCompleted: true,
      bloodType: m['blood_type']?.toString(),
      addressAr: m['home_address_ar']?.toString(),
      chronicConditionsAr:
          List<String>.from((m['chronic_conditions_ar'] as List?) ?? const []),
      verificationStatus:
          (m['verification_status'] ?? 'APPROVED').toString().toUpperCase(),
      specialtyAr: m['specialty_title']?.toString(),
      hospitalNameAr: m['clinic_or_hospital_name']?.toString(),
      emergencyContactName: m['emergency_contact_name']?.toString(),
      emergencyContactPhone: m['emergency_contact_phone']?.toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // Medications, Doses, Offline Catalog, DDI & Voice (100% Hive + SQLite)
  // ---------------------------------------------------------------------------
  Future<List<MedicationHiveModel>> fetchMedications() async {
    if (_isExternalPatientContext) {
      final snap = _loadSnapshotMap(_clinicalPatientId!);
      final list = snap?['medications'];
      if (list is List) {
        return list
            .whereType<Map>()
            .map((m) => _medFromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
      return const [];
    }
    if (!Hive.isBoxOpen(HiveBoxNames.medications)) return const [];
    return Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
        .values
        .toList();
  }

  Future<List<Map<String, dynamic>>> fetchTodayDoseTimeline() async {
    final Iterable<MedicationHiveModel> meds;
    final Iterable<DoseScheduleHiveModel> scheds;
    final Iterable<DoseLogHiveModel> logs;

    if (_isExternalPatientContext) {
      final snap = _loadSnapshotMap(_clinicalPatientId!);
      if (snap == null) return const [];
      meds = ((snap['medications'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => _medFromJson(Map<String, dynamic>.from(m)))
          .where((m) => m.status == 'ACTIVE');
      scheds = ((snap['dose_schedules'] as List?) ?? const [])
          .whereType<Map>()
          .map((s) => _schedFromJson(Map<String, dynamic>.from(s)));
      logs = ((snap['dose_logs'] as List?) ?? const [])
          .whereType<Map>()
          .map((l) => _doseLogFromJson(Map<String, dynamic>.from(l)));
    } else {
      if (!Hive.isBoxOpen(HiveBoxNames.medications)) return const [];
      meds = Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
          .values
          .where((m) => m.status == 'ACTIVE');
      scheds = Hive.isBoxOpen(HiveBoxNames.doseSchedules)
          ? Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules).values
          : const Iterable<DoseScheduleHiveModel>.empty();
      logs = Hive.isBoxOpen(HiveBoxNames.doseLogs)
          ? Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs).values
          : const Iterable<DoseLogHiveModel>.empty();
    }

    final todayKey = todayLocalDateKey();
    final logBySched = <String, DoseLogHiveModel>{};
    for (final l in logs) {
      if (!_doseLogMatchesDate(l, todayKey)) continue;
      logBySched[l.scheduleId] = l;
    }

    final items = <Map<String, dynamic>>[];
    for (final med in meds) {
      final enabledScheds = scheds
          .where((s) => s.medicationId == med.id && s.isEnabled)
          .toList();
      final effectiveScheds = enabledScheds.isNotEmpty
          ? enabledScheds
          : (med.frequencyLabelAr.contains('عند اللزوم')
              ? const <DoseScheduleHiveModel>[]
              : [
                  DoseScheduleHiveModel(
                    id: 'sched_${med.id}',
                    medicationId: med.id,
                    scheduledLocalTime: '08:00',
                    periodLabelAr: 'صباحاً',
                    isEnabled: true,
                  ),
                ]);

      for (final sched in effectiveScheds) {
        final log = logBySched[sched.id];
        final doseId = log?.id ?? 'dose_${sched.id}_$todayKey';
        items.add({
          'id': doseId,
          'dose_log_id': doseId,
          'medication_id': med.id,
          'schedule_id': sched.id,
          'trade_name_ar': '${med.tradeNameAr} ${med.concentrationText}'.trim(),
          'custom_name_ar': med.tradeNameAr,
          'dosage_text_ar':
              'الجرعة: ${med.doseQuantityPerIntake} — ${med.frequencyLabelAr}',
          'meal_instructions_ar': med.mealTiming,
          'scheduled_time': sched.scheduledLocalTime,
          'scheduled_time_ar':
              '${sched.scheduledLocalTime} ${sched.periodLabelAr}',
          'scheduled_date_local': todayKey,
          'status': log?.status ?? 'PENDING_CONFIRMATION',
        });
      }
    }
    return items;
  }

  Future<List<Map<String, dynamic>>> searchDrugCatalog(String query) async {
    if (!sl.isRegistered<OfflineDrugCatalogService>()) return const [];
    final hits = await sl<OfflineDrugCatalogService>().search(query);
    return hits.map((row) {
      final atcCodes = <String>[];
      final names = <String>[];
      final ingRaw = row['ingredients_json']?.toString() ?? '';
      if (ingRaw.isNotEmpty) {
        try {
          final list = jsonDecode(ingRaw);
          if (list is List) {
            for (final item in list) {
              if (item is Map) {
                final atc = item['atc']?.toString() ?? '';
                final name = item['name']?.toString() ?? '';
                if (atc.isNotEmpty) atcCodes.add(atc);
                if (name.isNotEmpty) names.add(name);
              }
            }
          }
        } catch (_) {}
      }
      return <String, dynamic>{
        'id': (row['id'] ?? '').toString(),
        'trade_name_ar': (row['trade_name_ar'] ?? '').toString(),
        'trade_name_en': (row['trade_name_en'] ?? '').toString(),
        'active_ingredients_ar': names.join(' + '),
        'atc_codes': atcCodes,
      };
    }).toList();
  }

  Future<Map<String, dynamic>> checkMedicationSafety({
    required List<String> candidateAtcCodes,
    double? candidateDailyMg,
    String? customNameAr,
  }) async {
    final warnings = <Map<String, dynamic>>[];
    if (candidateAtcCodes.isNotEmpty) {
      final activeMeds = (await fetchMedications())
          .where((m) => m.status == 'ACTIVE');
      final activeAtcs = <String>{};
      for (final m in activeMeds) {
        for (final c in m.atcCodes) {
          activeAtcs.add(c.toUpperCase());
        }
        if (m.atcCodes.any((c) => candidateAtcCodes
            .map((e) => e.toUpperCase())
            .contains(c.toUpperCase()))) {
          warnings.add({
            'severity': 'HIGH',
            'message_ar':
                'تكرار علاجي محتمل بنفس التصنيف مع (${m.tradeNameAr}).',
          });
        }
      }
      if (sl.isRegistered<OfflineDrugCatalogService>()) {
        final catalog = sl<OfflineDrugCatalogService>();
        if (activeAtcs.isNotEmpty) {
          final ddiHits = await catalog.checkLocalDrugInteractions(
            activeAtcCodes: activeAtcs.toList(),
            candidateAtcCodes: candidateAtcCodes,
          );
          for (final h in ddiHits) {
            warnings.add({
              'severity': (h['severity'] ?? 'MODERATE').toString(),
              'message_ar': (h['warning_message_ar'] ?? '').toString(),
            });
          }
        }
        if (candidateDailyMg != null && candidateDailyMg > 0) {
          final ceilingHit = await catalog.checkGeriatricCeiling(
            candidateAtcCodes: candidateAtcCodes,
            candidateDailyMg: candidateDailyMg,
          );
          if (ceilingHit != null) {
            final maxMg = ceilingHit['geriatric_max_daily_mg'];
            final ing = ceilingHit['ingredient_name_ar'] ?? 'المادة الفعالة';
            warnings.add({
              'severity': 'CONTRAINDICATED',
              'message_ar':
                  'الجرعة اليومية ($candidateDailyMg مجم) تتجاوز الحد الأقصى لكبار السن لمادة $ing ($maxMg مجم/يوم).',
            });
          }
        }
      }
    }
    return {
      'safe': warnings.isEmpty,
      'warnings': warnings,
      if (customNameAr != null) 'drug_name_ar': customNameAr,
    };
  }

  Future<Map<String, dynamic>> saveMedication({
    required MedicationHiveModel medication,
    required List<DoseScheduleHiveModel> schedules,
  }) async {
    if (_isExternalPatientContext) {
      final pid = _clinicalPatientId!;
      final snap = _loadSnapshotMap(pid) ?? <String, dynamic>{};
      final meds = ((snap['medications'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((m) => m['id']?.toString() != medication.id)
          .toList()
        ..add(_medToJson(medication));
      final scheds = ((snap['dose_schedules'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((s) => s['medicationId']?.toString() != medication.id)
          .toList()
        ..addAll(schedules.map(_schedToJson));
      snap['medications'] = meds;
      snap['dose_schedules'] = scheds;
      await _saveSnapshotMap(pid, snap);
    } else {
      if (Hive.isBoxOpen(HiveBoxNames.medications)) {
        await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
            .put(medication.id, medication);
      }
      if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
        final sBox = Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
        final stale = sBox.values
            .where((s) => s.medicationId == medication.id)
            .map((s) => s.id)
            .toList();
        for (final id in stale) {
          await sBox.delete(id);
        }
        for (final s in schedules) {
          await sBox.put(s.id, s);
        }
      }
    }
    return {
      'medication': {
        'id': medication.id,
        'status': medication.status,
        'stock_pills_remaining': medication.remainingStockUnits,
      },
      'schedules': schedules
          .map((s) => {
                'id': s.id,
                'scheduled_time': s.scheduledLocalTime,
                'period_label_ar': s.periodLabelAr,
                'is_enabled': s.isEnabled,
              })
          .toList(),
    };
  }

  Future<void> discontinueMedication(String medicationId) async {
    if (_isExternalPatientContext) {
      final pid = _clinicalPatientId!;
      final snap = _loadSnapshotMap(pid);
      if (snap != null) {
        snap['medications'] = ((snap['medications'] as List?) ?? const [])
            .whereType<Map>()
            .where((m) => m['id']?.toString() != medicationId)
            .toList();
        snap['dose_schedules'] =
            ((snap['dose_schedules'] as List?) ?? const [])
                .whereType<Map>()
                .where((s) => s['medicationId']?.toString() != medicationId)
                .toList();
        snap['dose_logs'] = ((snap['dose_logs'] as List?) ?? const [])
            .whereType<Map>()
            .where((l) => l['medicationId']?.toString() != medicationId)
            .toList();
        await _saveSnapshotMap(pid, snap);
      }
      return;
    }
    if (Hive.isBoxOpen(HiveBoxNames.medications)) {
      await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
          .delete(medicationId);
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
      final sBox = Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
      final ids = sBox.values
          .where((s) => s.medicationId == medicationId)
          .map((s) => s.id)
          .toList();
      for (final id in ids) {
        await sBox.delete(id);
      }
    }
    if (Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      final lBox = Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs);
      final logIds = lBox.values
          .where((l) => l.medicationId == medicationId)
          .map((l) => l.id)
          .toList();
      for (final id in logIds) {
        await lBox.delete(id);
      }
    }
  }

  Future<Map<String, dynamic>> recordDoseAction({
    required String doseLogId,
    required String medicationId,
    required String scheduleId,
    required String action,
  }) async {
    final normalizedAction = switch (action.trim().toUpperCase()) {
      'SNOOZE' => 'SNOOZED_15M',
      'TAKE' => 'TAKEN',
      'SKIP' => 'SKIPPED',
      _ => action.trim().toUpperCase(),
    };
    final todayKey = todayLocalDateKey();
    final scopedDoseId = doseLogId.endsWith('_$todayKey')
        ? doseLogId
        : 'dose_${scheduleId.isNotEmpty ? scheduleId : medicationId}_$todayKey';
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final logModel = DoseLogHiveModel(
      id: scopedDoseId,
      scheduleId: scheduleId,
      medicationId: medicationId,
      status: normalizedAction,
      takenAtIso: nowIso,
      idempotencyKey: _uuid.v7(),
      scheduledDateLocal: todayKey,
    );

    if (_isExternalPatientContext) {
      final pid = _clinicalPatientId!;
      final snap = _loadSnapshotMap(pid) ?? <String, dynamic>{};
      final logs = ((snap['dose_logs'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((l) => l['id']?.toString() != scopedDoseId)
          .toList()
        ..add(_doseLogToJson(logModel));
      snap['dose_logs'] = logs;
      if (normalizedAction == 'TAKEN') {
        final meds = ((snap['medications'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => _medFromJson(Map<String, dynamic>.from(e)))
            .toList();
        for (var i = 0; i < meds.length; i++) {
          final med = meds[i];
          if (med.id == medicationId) {
            final nextUnits =
                (med.remainingStockUnits - med.doseQuantityPerIntake)
                    .clamp(0, 99999);
            meds[i] = MedicationHiveModel(
              id: med.id,
              tradeNameAr: med.tradeNameAr,
              tradeNameEn: med.tradeNameEn,
              concentrationText: med.concentrationText,
              dosageForm: med.dosageForm,
              doseQuantityPerIntake: med.doseQuantityPerIntake,
              frequencyLabelAr: med.frequencyLabelAr,
              mealTiming: med.mealTiming,
              remainingStockUnits: nextUnits,
              isChronicContinuous: med.isChronicContinuous,
              status: med.status,
              atcCodes: med.atcCodes,
              activeIngredientsAr: med.activeIngredientsAr,
              geriatricMaxDailyMg: med.geriatricMaxDailyMg,
              notesAr: med.notesAr,
            );
          }
        }
        snap['medications'] = meds.map(_medToJson).toList();
      }
      await _saveSnapshotMap(pid, snap);
      return {'status': normalizedAction, 'local_saved': true};
    }

    if (Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      await Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs)
          .put(scopedDoseId, logModel);
    }
    if (normalizedAction == 'TAKEN' &&
        Hive.isBoxOpen(HiveBoxNames.medications)) {
      final mBox = Hive.box<MedicationHiveModel>(HiveBoxNames.medications);
      final med = mBox.get(medicationId);
      if (med != null) {
        final nextUnits = (med.remainingStockUnits - med.doseQuantityPerIntake)
            .clamp(0, 99999);
        await mBox.put(
          medicationId,
          MedicationHiveModel(
            id: med.id,
            tradeNameAr: med.tradeNameAr,
            tradeNameEn: med.tradeNameEn,
            concentrationText: med.concentrationText,
            dosageForm: med.dosageForm,
            doseQuantityPerIntake: med.doseQuantityPerIntake,
            frequencyLabelAr: med.frequencyLabelAr,
            mealTiming: med.mealTiming,
            remainingStockUnits: nextUnits,
            isChronicContinuous: med.isChronicContinuous,
            status: med.status,
            atcCodes: med.atcCodes,
            activeIngredientsAr: med.activeIngredientsAr,
            geriatricMaxDailyMg: med.geriatricMaxDailyMg,
            notesAr: med.notesAr,
          ),
        );
      }
    }
    return {'status': normalizedAction, 'local_saved': true};
  }

  Future<Map<String, dynamic>> scanPrescriptionOcr(File imageFile) async {
    final jobId = 'local_ocr_${_uuid.v7()}';
    final job = <String, dynamic>{
      'job_id': jobId,
      'id': jobId,
      'image_path': imageFile.path,
      'items': const <Map<String, dynamic>>[],
    };
    final domain = _loadDomain();
    final jobs = (domain['ocr_jobs'] as Map?)?.cast<String, dynamic>() ?? {};
    jobs[jobId] = job;
    domain['ocr_jobs'] = jobs;
    await _saveDomain(domain);
    return job;
  }

  Future<Map<String, dynamic>> fetchPrescriptionOcrJob(String jobId) async {
    final domain = _loadDomain();
    final jobs = (domain['ocr_jobs'] as Map?)?.cast<String, dynamic>() ?? {};
    final existing = jobs[jobId];
    if (existing is Map) return Map<String, dynamic>.from(existing);
    return {'job_id': jobId, 'items': const <Map<String, dynamic>>[]};
  }

  Future<Map<String, dynamic>> confirmOcrMedications(
    List<Map<String, dynamic>> confirmedItems,
  ) async {
    for (final item in confirmedItems) {
      final medId = 'ocr_med_${_uuid.v7()}';
      final tradeAr = (item['trade_name_ar'] ??
              item['custom_name_ar'] ??
              '')
          .toString();
      if (tradeAr.trim().isEmpty) continue;
      final conc = (item['concentration_text'] ?? '').toString();
      final meal = (item['meal_timing'] ?? 'AFTER_MEAL').toString();
      final schedTime = (item['scheduled_time'] ?? '08:00').toString();
      await saveMedication(
        medication: MedicationHiveModel(
          id: medId,
          tradeNameAr: tradeAr,
          tradeNameEn: tradeAr,
          concentrationText: conc,
          dosageForm: (item['dosage_form'] ?? 'TABLETS').toString(),
          doseQuantityPerIntake: 1,
          frequencyLabelAr: 'مرة يومياً',
          mealTiming: meal,
          remainingStockUnits: 30,
          isChronicContinuous: item['is_chronic_continuous'] as bool? ?? true,
          status: 'ACTIVE',
          atcCodes: List<String>.from((item['atc_codes'] as List?) ?? const []),
        ),
        schedules: [
          DoseScheduleHiveModel(
            id: 'sched_$medId',
            medicationId: medId,
            scheduledLocalTime: schedTime,
            periodLabelAr: 'صباحاً',
            isEnabled: true,
          ),
        ],
      );
    }
    return {'imported_count': confirmedItems.length, 'local_saved': true};
  }

  Map<String, dynamic> evaluateLocalVoiceCommand(String? transcriptText) {
    final text = (transcriptText ?? '').trim();
    if (text.isEmpty) {
      return {
        'intent': 'OFFLINE_FALLBACK',
        'tts_reply_ar': OfflineVoiceFallbackService.offlineServerRequiredReplyAr,
      };
    }
    final decision =
        OfflineVoiceFallbackService.evaluateOfflineUtterance(text);
    final intent = switch (decision.actionType) {
      OfflineVoiceActionType.triggerEmergencySos => 'TRIGGER_SOS',
      OfflineVoiceActionType.confirmCurrentDose => 'CONFIRM_DOSE',
      OfflineVoiceActionType.snoozeReminder15m => 'SNOOZE_DOSE',
      OfflineVoiceActionType.navigateToRoute =>
        (decision.targetRoute ?? '').contains('med')
            ? 'NAVIGATE_MEDS'
            : 'INQUIRY_NEXT_DOSE',
      OfflineVoiceActionType.serverRequiredFallback => 'INQUIRY_NEXT_DOSE',
    };
    return {
      'intent': intent,
      'tts_reply_ar': decision.spokenReplyAr,
    };
  }

  // ---------------------------------------------------------------------------
  // Vitals, CSS & BLE (100% Real Hive Records)
  // ---------------------------------------------------------------------------
  Future<List<VitalReadingHiveModel>> fetchVitalsHistory() async {
    if (_isExternalPatientContext) {
      final snap = _loadSnapshotMap(_clinicalPatientId!);
      final list = snap?['vitals'];
      if (list is List) {
        return list
            .whereType<Map>()
            .map((v) => _vitalFromJson(Map<String, dynamic>.from(v)))
            .toList()
          ..sort((a, b) => b.recordedAtIso.compareTo(a.recordedAtIso));
      }
      return const [];
    }
    if (!Hive.isBoxOpen(HiveBoxNames.vitals)) return const [];
    return Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals).values.toList()
      ..sort((a, b) => b.recordedAtIso.compareTo(a.recordedAtIso));
  }

  Future<Map<String, dynamic>> computeClinicalStabilityAnalytics() async {
    final vitals = await fetchVitalsHistory();
    if (vitals.isEmpty) return const <String, dynamic>{};

    int? latestSys;
    int? latestDia;
    int? latestHr;
    int? latestSpo2;
    double? latestTemp;
    int? latestGlucose;

    for (final v in vitals) {
      latestSys ??= v.systolicBp;
      latestDia ??= v.diastolicBp;
      latestHr ??= v.heartRateBpm;
      latestSpo2 ??= v.spo2Percent;
      latestTemp ??= v.temperatureCelsius;
      latestGlucose ??= v.glucoseMgDl;
    }

    final res = HealthVitalsBloc.computeCssV25(
      systolicBp: latestSys ?? 120,
      diastolicBp: latestDia ?? 80,
      heartRateBpm: latestHr ?? 72,
      spo2Percent: latestSpo2 ?? 98,
      tempCelsius: latestTemp ?? 36.6,
      glucoseMgDl: latestGlucose,
    );
    return {
      'css_score': res.$1,
      'stability_score_percent': res.$1,
      'status_ar': res.$2,
    };
  }

  Future<Map<String, dynamic>> recordVitalReading(
    VitalReadingHiveModel vital,
  ) async {
    if (_isExternalPatientContext) {
      final pid = _clinicalPatientId!;
      final snap = _loadSnapshotMap(pid) ?? <String, dynamic>{};
      final list = ((snap['vitals'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((v) => v['id']?.toString() != vital.id)
          .toList()
        ..add(_vitalToJson(vital));
      snap['vitals'] = list;
      await _saveSnapshotMap(pid, snap);
      return {'id': vital.id, 'local_saved': true};
    }
    if (Hive.isBoxOpen(HiveBoxNames.vitals)) {
      await Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals)
          .put(vital.id, vital);
    }
    return {'id': vital.id, 'local_saved': true};
  }

  Future<List<Map<String, dynamic>>> fetchBleDevices() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final devices = List<Map<String, dynamic>>.from(
      (domain['ble_devices'] as List?) ?? const [],
    );
    return devices
        .where((d) =>
            (d['user_id']?.toString() ?? uid) == uid)
        .toList();
  }

  Future<Map<String, dynamic>> registerBleDevice({
    required String deviceName,
    required String macAddress,
    required String gattServiceUuid,
  }) async {
    final uid = _loggedInUserId ?? '';
    final domain = _loadDomain();
    final devices = List<Map<String, dynamic>>.from(
      (domain['ble_devices'] as List?) ?? const [],
    );
    devices.removeWhere((d) =>
        (d['user_id']?.toString() ?? uid) == uid &&
        d['mac_address']?.toString() == macAddress);
    final id = 'ble_${_uuid.v7()}';
    final entry = {
      'id': id,
      'user_id': uid,
      'device_name': deviceName,
      'mac_address': macAddress,
      'gatt_service_uuid': gattServiceUuid,
    };
    devices.add(entry);
    domain['ble_devices'] = devices;
    await _saveDomain(domain);
    return entry;
  }

  Future<void> unpairBleDevice(String deviceId) async {
    final uid = _loggedInUserId;
    final domain = _loadDomain();
    final devices = List<Map<String, dynamic>>.from(
      (domain['ble_devices'] as List?) ?? const [],
    )..removeWhere((d) {
        final ownerMatch =
            uid == null || uid.isEmpty || (d['user_id']?.toString() ?? uid) == uid;
        return ownerMatch &&
            (d['id']?.toString() == deviceId ||
                d['mac_address']?.toString() == deviceId);
      });
    domain['ble_devices'] = devices;
    await _saveDomain(domain);
  }

  // ---------------------------------------------------------------------------
  // SOS, Care Circle, Chat, Routine, Directory & Portals (Real Registered Data)
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> triggerSos({
    required int sosLevel,
    double? latitude,
    double? longitude,
    String? addressAr,
    String triggeredVia = 'APP_BUTTON',
  }) async {
    final uid = _loggedInUserId ?? _clinicalPatientId ?? '';
    final id = 'local_sos_${_uuid.v7()}';
    final inc = {
      'id': id,
      'incident_id': id,
      if (uid.isNotEmpty) 'patient_id': uid,
      'sos_level': sosLevel,
      'triggered_via': triggeredVia,
      'status': 'ACTIVE',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      if (latitude != null) 'latitude': latitude,
      if (latitude != null) 'last_known_latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (longitude != null) 'last_known_longitude': longitude,
      if (addressAr != null && addressAr.isNotEmpty)
        'confirmed_address_ar': addressAr,
    };
    final domain = _loadDomain();
    final map =
        (domain['sos_incidents'] as Map?)?.cast<String, dynamic>() ?? {};
    map[id] = inc;
    domain['sos_incidents'] = map;
    await _saveDomain(domain);
    return inc;
  }

  Future<Map<String, dynamic>> getSosIncident(String incidentId) async {
    final domain = _loadDomain();
    final map =
        (domain['sos_incidents'] as Map?)?.cast<String, dynamic>() ?? {};
    if (incidentId == 'active') {
      final pid = _clinicalPatientId ?? _loggedInUserId;
      Map<String, dynamic>? latest;
      for (final value in map.values) {
        if (value is! Map) continue;
        final copy = Map<String, dynamic>.from(value);
        if ((copy['status'] ?? 'ACTIVE').toString().toUpperCase() != 'ACTIVE') {
          continue;
        }
        final incPid = copy['patient_id']?.toString();
        if (pid != null && pid.isNotEmpty && incPid != null && incPid != pid) {
          continue;
        }
        if (latest == null ||
            (copy['created_at']?.toString() ?? '')
                    .compareTo(latest['created_at']?.toString() ?? '') >
                0) {
          latest = copy;
        }
      }
      return latest ?? const <String, dynamic>{};
    }
    final item = map[incidentId];
    if (item is Map) return Map<String, dynamic>.from(item);
    return const <String, dynamic>{};
  }

  Future<void> updateSosStatus(String incidentId, String status) async {
    final domain = _loadDomain();
    final map =
        (domain['sos_incidents'] as Map?)?.cast<String, dynamic>() ?? {};
    final existing = map[incidentId];
    if (existing is Map) {
      final copy = Map<String, dynamic>.from(existing)..['status'] = status;
      map[incidentId] = copy;
      domain['sos_incidents'] = map;
      await _saveDomain(domain);
    }
  }

  Future<void> appendSosLocation({
    required String incidentId,
    required double latitude,
    required double longitude,
  }) async {
    final domain = _loadDomain();
    final map =
        (domain['sos_incidents'] as Map?)?.cast<String, dynamic>() ?? {};
    final existing = map[incidentId];
    if (existing is Map) {
      final copy = Map<String, dynamic>.from(existing)
        ..['last_known_latitude'] = latitude
        ..['last_known_longitude'] = longitude;
      map[incidentId] = copy;
      domain['sos_incidents'] = map;
      await _saveDomain(domain);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCareCircleMemberMaps() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final accounts = _loadAccounts();
    final links = List<Map<String, dynamic>>.from(
      (domain['care_links'] as List?) ?? const [],
    );
    return links.where((l) {
      return l['owner_user_id']?.toString() == uid;
    }).map((l) {
      final copy = Map<String, dynamic>.from(l);
      final existingPhone = (copy['phone_e164'] ?? '').toString().trim();
      if (existingPhone.isEmpty) {
        final memberId =
            (copy['member_user_id'] ?? copy['member_id'] ?? '').toString();
        final code = (copy['public_sanad_code'] ?? '').toString().toUpperCase();
        for (final a in accounts) {
          final matchesId =
              memberId.isNotEmpty && a['id']?.toString() == memberId;
          final matchesCode = code.isNotEmpty &&
              (a['public_sanad_code'] ?? '').toString().toUpperCase() == code;
          if (matchesId || matchesCode) {
            copy['phone_e164'] = (a['phone_e164'] ?? '').toString();
            break;
          }
        }
      }
      return copy;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> fetchLinkedPatients() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final links = List<Map<String, dynamic>>.from(
      (domain['care_links'] as List?) ?? const [],
    );
    final accounts = _loadAccounts();
    final patients = <Map<String, dynamic>>[];
    final currentYear = DateTime.now().year;
    final todayKey = todayLocalDateKey();

    for (final l in links) {
      if (l['member_user_id']?.toString() != uid) continue;
      final patientId = l['owner_user_id']?.toString() ?? '';
      Map<String, dynamic>? patAcc;
      for (final a in accounts) {
        if (a['id']?.toString() == patientId) {
          patAcc = a;
          break;
        }
      }
      if (patAcc == null) continue;

      final snap = _loadSnapshotMap(patientId) ?? const <String, dynamic>{};
      final meds = ((snap['medications'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => _medFromJson(Map<String, dynamic>.from(m)))
          .where((m) => m.status == 'ACTIVE')
          .toList();
      final scheds = ((snap['dose_schedules'] as List?) ?? const [])
          .whereType<Map>()
          .map((s) => _schedFromJson(Map<String, dynamic>.from(s)))
          .toList();
      final logs = ((snap['dose_logs'] as List?) ?? const [])
          .whereType<Map>()
          .map((d) => _doseLogFromJson(Map<String, dynamic>.from(d)))
          .where((d) => _doseLogMatchesDate(d, todayKey))
          .toList();
      final takenSchedIds = logs
          .where((d) => d.status == 'TAKEN')
          .map((d) => d.scheduleId)
          .toSet();

      var totalDoses = 0;
      var completedDoses = 0;
      for (final med in meds) {
        final enabled = scheds
            .where((s) => s.medicationId == med.id && s.isEnabled)
            .toList();
        if (enabled.isNotEmpty) {
          totalDoses += enabled.length;
          completedDoses +=
              enabled.where((s) => takenSchedIds.contains(s.id)).length;
        } else if (!med.frequencyLabelAr.contains('عند اللزوم')) {
          totalDoses += 1;
          if (logs.any((d) => d.medicationId == med.id && d.status == 'TAKEN')) {
            completedDoses += 1;
          }
        }
      }

      final vitals = ((snap['vitals'] as List?) ?? const [])
          .whereType<Map>()
          .map((v) => _vitalFromJson(Map<String, dynamic>.from(v)))
          .toList()
        ..sort((a, b) => b.recordedAtIso.compareTo(a.recordedAtIso));
      int? sys;
      int? dia;
      int? pulse;
      int? spo2;
      for (final v in vitals) {
        if (sys == null && v.systolicBp != null && v.diastolicBp != null) {
          sys = v.systolicBp;
          dia = v.diastolicBp;
        }
        pulse ??= v.heartRateBpm;
        spo2 ??= v.spo2Percent;
      }
      final bpLabel =
          (sys != null && dia != null) ? '$sys/$dia' : '--/--';
      final needsFollowUp = (totalDoses > 0 && completedDoses < totalDoses) ||
          (sys != null && (sys >= 150 || sys < 90)) ||
          (spo2 != null && spo2 < 92) ||
          (pulse != null && (pulse < 50 || pulse > 110));

      final birthYear = (patAcc['birth_year'] as num?)?.toInt() ?? 0;
      patients.add({
        'patient_id': patientId,
        'id': patientId,
        'full_name_ar': (patAcc['full_name_ar'] ?? '').toString(),
        'age_years': birthYear > 1900 ? (currentYear - birthYear) : 0,
        'gender': (patAcc['gender'] ?? 'MALE').toString(),
        'public_sanad_code': (patAcc['public_sanad_code'] ?? '').toString(),
        'phone_e164': (patAcc['phone_e164'] ?? '').toString(),
        'is_online': true,
        'last_sync_label_ar': 'محلياً على الجهاز',
        'completed_doses_today': completedDoses,
        'total_doses_today': totalDoses,
        'latest_bp_label': bpLabel,
        'latest_pulse_bpm': pulse ?? 0,
        'needs_follow_up': needsFollowUp,
      });
    }
    return patients;
  }

  Future<Map<String, dynamic>> generateCareCircleQrToken() async {
    final uid = _loggedInUserId ?? '';
    final token =
        'SANAD-LOCAL-QR-${_uuid.v7().substring(0, 8).toUpperCase()}';
    final domain = _loadDomain();
    final qrMap = (domain['qr_tokens'] as Map?)?.cast<String, dynamic>() ?? {};
    qrMap[token] = {
      'owner_user_id': uid,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    domain['qr_tokens'] = qrMap;
    await _saveDomain(domain);
    return {'qr_token': token, 'ttl_seconds': 300};
  }

  Future<Map<String, dynamic>> joinCareCircle({
    String? qrToken,
    String? publicSanadCode,
    String? kinshipWithPatient,
  }) async {
    final uid = _loggedInUserId ?? '';
    final domain = _loadDomain();
    final accounts = _loadAccounts();

    Map<String, dynamic>? callerAcc;
    for (final a in accounts) {
      if (a['id']?.toString() == uid) {
        callerAcc = a;
        break;
      }
    }

    Map<String, dynamic>? targetAcc;
    final cleanCode = (publicSanadCode ?? '').trim().toUpperCase();
    final cleanToken = (qrToken ?? '').trim();

    if (cleanCode.isNotEmpty) {
      targetAcc = _findAccount(accounts, cleanCode);
    }
    if (targetAcc == null && cleanToken.isNotEmpty) {
      final qrMap =
          (domain['qr_tokens'] as Map?)?.cast<String, dynamic>() ?? {};
      final tokenInfo = qrMap[cleanToken];
      if (tokenInfo is Map) {
        final ownerId = tokenInfo['owner_user_id']?.toString() ?? '';
        for (final a in accounts) {
          if (a['id']?.toString() == ownerId) {
            targetAcc = a;
            break;
          }
        }
      }
    }

    if (targetAcc == null) {
      throw _httpError(
        '/api/v1/care-circle/join',
        404,
        'لم يتم العثور على حساب مسجل بهذا الكود أو الرمز في قاعدة بيانات الجهاز.',
      );
    }

    final targetId = targetAcc['id'].toString();
    if (targetId == uid) {
      throw _httpError(
        '/api/v1/care-circle/join',
        400,
        'لا يمكنك ربط حسابك بنفسه.',
      );
    }

    final callerRole = (callerAcc?['role'] ?? 'PATIENT').toString().toUpperCase();
    final targetRole = (targetAcc['role'] ?? 'CAREGIVER').toString().toUpperCase();
    // Always store Patient as `owner_user_id` and Caregiver/Doctor/Pharmacy as `member_user_id`,
    // regardless of which side scanned the other side's QR code.
    final invertDirection = targetRole == 'PATIENT' && callerRole != 'PATIENT';
    final ownerUserId = invertDirection ? targetId : uid;
    final memberUserId = invertDirection ? uid : targetId;
    final memberAcc = invertDirection ? (callerAcc ?? targetAcc) : targetAcc;
    final memberRole =
        (memberAcc['role'] ?? 'CAREGIVER').toString().toUpperCase();

    final links = List<Map<String, dynamic>>.from(
      (domain['care_links'] as List?) ?? const [],
    );

    final existing = links.where((l) =>
        l['owner_user_id']?.toString() == ownerUserId &&
        l['member_user_id']?.toString() == memberUserId);
    if (existing.isNotEmpty) return existing.first;

    final linkId = 'link_${_uuid.v7()}';
    final resolvedKinship =
        (kinshipWithPatient != null && kinshipWithPatient.trim().isNotEmpty)
            ? kinshipWithPatient.trim()
            : (memberAcc['default_kinship']?.toString());
    final newLink = <String, dynamic>{
      'link_id': linkId,
      'id': linkId,
      'owner_user_id': ownerUserId,
      'member_id': memberUserId,
      'member_user_id': memberUserId,
      'public_sanad_code': memberAcc['public_sanad_code'] ?? '',
      'member_name_ar': memberAcc['full_name_ar'] ?? '',
      'counterparty_name_ar': targetAcc['full_name_ar'] ?? '',
      'role': memberRole,
      'member_role': memberRole,
      if (memberRole == 'DOCTOR' && memberAcc['specialty_title'] != null)
        'specialty_title': memberAcc['specialty_title'],
      if (resolvedKinship != null && resolvedKinship.trim().isNotEmpty)
        'kinship_with_patient': resolvedKinship.trim(),
      'phone_e164': memberAcc['phone_e164'] ?? '',
      'can_receive_med_alerts': true,
      'can_view_daily_vitals': true,
      'can_receive_sos_alerts': true,
      'can_edit_med_schedule': false,
    };

    links.add(newLink);
    domain['care_links'] = links;
    await _saveDomain(domain);
    return newLink;
  }

  Future<void> updateCareCirclePermissions(
    String linkId,
    Map<String, bool> permissions,
  ) async {
    final domain = _loadDomain();
    final links = List<Map<String, dynamic>>.from(
      (domain['care_links'] as List?) ?? const [],
    );
    for (var i = 0; i < links.length; i++) {
      if ((links[i]['link_id'] ?? links[i]['id'])?.toString() == linkId) {
        links[i] = {...links[i], ...permissions};
      }
    }
    domain['care_links'] = links;
    await _saveDomain(domain);
  }

  Future<void> revokeCareCircleLink(String linkId) async {
    final domain = _loadDomain();
    final links = List<Map<String, dynamic>>.from(
      (domain['care_links'] as List?) ?? const [],
    )..removeWhere(
        (m) => (m['link_id'] ?? m['id'])?.toString() == linkId,
      );
    domain['care_links'] = links;
    await _saveDomain(domain);
  }

  Future<List<Map<String, dynamic>>> fetchChatRooms() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final rooms = List<Map<String, dynamic>>.from(
      (domain['chat_rooms'] as List?) ?? const [],
    );
    return rooms.where((r) {
      final owner = r['owner_user_id']?.toString() ?? '';
      final part =
          (r['participant_user_id'] ?? r['participant_id'])?.toString() ?? '';
      return owner == uid || part == uid;
    }).toList();
  }

  Future<Map<String, dynamic>> createOrGetChatRoom({
    required String participantId,
    String? participantRole,
  }) async {
    final uid = _loggedInUserId ?? '';
    final domain = _loadDomain();
    final rooms = List<Map<String, dynamic>>.from(
      (domain['chat_rooms'] as List?) ?? const [],
    );
    for (final r in rooms) {
      final pId = (r['participant_user_id'] ?? r['participant_id'])?.toString();
      final oId = r['owner_user_id']?.toString();
      if ((oId == uid && pId == participantId) ||
          (oId == participantId && pId == uid)) {
        return r;
      }
    }

    Map<String, dynamic>? partAcc;
    for (final acc in _loadAccounts()) {
      if (acc['id']?.toString() == participantId) {
        partAcc = acc;
        break;
      }
    }

    final rid = 'room_${_uuid.v7()}';
    final resolvedRole =
        (partAcc?['role'] ?? participantRole ?? 'CAREGIVER').toString().toUpperCase();
    final room = {
      'room_id': rid,
      'owner_user_id': uid,
      'participant_id': participantId,
      'participant_user_id': participantId,
      'participant_name_ar': (partAcc?['full_name_ar'] ?? '').toString(),
      'participant_role': resolvedRole,
      'participant_phone': (partAcc?['phone_e164'] ?? '').toString(),
      'last_message_text': '',
      'last_message_time_ar': '',
      'unread_count': 0,
    };
    rooms.add(room);
    domain['chat_rooms'] = rooms;
    await _saveDomain(domain);
    return room;
  }

  Future<List<ChatMessageHiveModel>> fetchChatMessages(String roomId) async {
    if (!Hive.isBoxOpen(HiveBoxNames.chatMessages)) return const [];
    return Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages)
        .values
        .where((m) => m.roomId == roomId)
        .toList()
      ..sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
  }

  Future<Map<String, dynamic>> sendChatMessage({
    required String roomId,
    required String contentText,
    required String senderId,
  }) async {
    final msgId = _uuid.v7();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    if (Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
      await Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages).put(
        msgId,
        ChatMessageHiveModel(
          id: msgId,
          roomId: roomId,
          senderId: senderId,
          contentText: contentText,
          createdAtIso: nowIso,
          isOutgoing: true,
        ),
      );
    }
    final domain = _loadDomain();
    final rooms = List<Map<String, dynamic>>.from(
      (domain['chat_rooms'] as List?) ?? const [],
    );
    for (var i = 0; i < rooms.length; i++) {
      if (rooms[i]['room_id']?.toString() == roomId) {
        rooms[i] = {
          ...rooms[i],
          'last_message_text': contentText,
          'last_message_time_ar': nowIso.substring(11, 16),
        };
      }
    }
    domain['chat_rooms'] = rooms;
    await _saveDomain(domain);
    return {
      'id': msgId,
      'room_id': roomId,
      'content_text': contentText,
      'created_at': nowIso,
    };
  }

  Future<DailyRoutineHabitHiveModel> fetchTodayRoutineChecklist() async {
    final todayKey = todayLocalDateKey();
    if (Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      return Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine)
              .get(todayKey) ??
          DailyRoutineHabitHiveModel(routineDateLocal: todayKey);
    }
    return DailyRoutineHabitHiveModel(routineDateLocal: todayKey);
  }

  Future<List<Map<String, dynamic>>> fetchApprovedDoctorsDirectory() async {
    return _loadAccounts()
        .where((a) => (a['role'] ?? '').toString().toUpperCase() == 'DOCTOR')
        .map((a) => <String, dynamic>{
              'id': a['id'] ?? '',
              'public_sanad_code': a['public_sanad_code'] ?? '',
              'full_name_ar': a['full_name_ar'] ?? '',
              'specialty_title': a['specialty_title'] ?? '',
              'clinic_or_hospital_name': a['clinic_or_hospital_name'] ?? '',
              'phone_e164': a['phone_e164'] ?? '',
            })
        .toList();
  }

  Future<List<Map<String, dynamic>>> fetchApprovedPharmaciesDirectory() async {
    return _loadAccounts()
        .where((a) => (a['role'] ?? '').toString().toUpperCase() == 'PHARMACY')
        .map((a) => <String, dynamic>{
              'id': a['id'] ?? '',
              'public_sanad_code': a['public_sanad_code'] ?? '',
              'pharmacy_name_ar': a['full_name_ar'] ?? '',
              'district_address_ar': a['home_address_ar'] ?? '',
              'phone_e164': a['phone_e164'] ?? '',
            })
        .toList();
  }

  Future<Map<String, dynamic>> createPharmacyRefillOrder({
    required String medicationId,
    required String medicationNameAr,
    required String pharmacyId,
    required int requestedQuantityBoxes,
    String? pharmacyNoteAr,
  }) async {
    final domain = _loadDomain();
    final orders = List<Map<String, dynamic>>.from(
      (domain['pharmacy_orders'] as List?) ?? const [],
    );
    final order = {
      'id': 'ord_${_uuid.v7()}',
      'user_id': _loggedInUserId ?? '',
      'medication_id': medicationId,
      'medication_name_ar': medicationNameAr,
      'pharmacy_id': pharmacyId,
      'requested_quantity_boxes': requestedQuantityBoxes,
      if (pharmacyNoteAr != null) 'pharmacy_note_ar': pharmacyNoteAr,
      'status': 'SAVED_LOCALLY',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    orders.insert(0, order);
    domain['pharmacy_orders'] = orders;
    await _saveDomain(domain);
    return order;
  }

  Future<List<Map<String, dynamic>>> fetchPharmacyRefillOrders() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final all = List<Map<String, dynamic>>.from(
      (domain['pharmacy_orders'] as List?) ?? const [],
    );
    return all.where((o) => o['user_id']?.toString() == uid).toList();
  }

  Future<List<Map<String, dynamic>>> fetchAppointments() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final all = List<Map<String, dynamic>>.from(
      (domain['appointments'] as List?) ?? const [],
    );
    return all
        .where((a) =>
            a['patient_id']?.toString() == uid ||
            a['doctor_id']?.toString() == uid)
        .toList();
  }

  Future<Map<String, dynamic>> bookAppointment({
    required String doctorId,
    required String scheduledStartUtcIso,
    required String visitMode,
    required String appointmentTypeAr,
    String? accompanyingCaregiverName,
    int durationMinutes = 30,
  }) async {
    final uid = _loggedInUserId ?? '';
    final accounts = _loadAccounts();
    final docName = accounts
            .where((a) => a['id']?.toString() == doctorId)
            .firstOrNull?['full_name_ar']
            ?.toString() ??
        '';
    final patAcc =
        accounts.where((a) => a['id']?.toString() == uid).firstOrNull;
    final birthYear = (patAcc?['birth_year'] as num?)?.toInt() ?? 0;
    final appt = {
      'id': 'appt_${_uuid.v7()}',
      'doctor_id': doctorId,
      'doctor_name_ar': docName,
      'patient_id': uid,
      'patient_name_ar': (patAcc?['full_name_ar'] ?? '').toString(),
      'patient_age_years':
          birthYear > 1900 ? (DateTime.now().year - birthYear) : 0,
      'scheduled_start_utc': scheduledStartUtcIso,
      'visit_mode': visitMode,
      'appointment_type_ar': appointmentTypeAr,
      'duration_minutes': durationMinutes,
      if (accompanyingCaregiverName != null)
        'accompanying_caregiver_name': accompanyingCaregiverName,
      'status': 'UPCOMING',
    };
    final domain = _loadDomain();
    final appts = List<Map<String, dynamic>>.from(
      (domain['appointments'] as List?) ?? const [],
    );
    appts.insert(0, appt);
    domain['appointments'] = appts;
    await _saveDomain(domain);
    return appt;
  }

  Future<void> updateAppointmentStatus(
    String appointmentId,
    String status,
  ) async {
    final domain = _loadDomain();
    final appts = List<Map<String, dynamic>>.from(
      (domain['appointments'] as List?) ?? const [],
    );
    for (var i = 0; i < appts.length; i++) {
      if (appts[i]['id']?.toString() == appointmentId) {
        appts[i] = {...appts[i], 'status': status};
      }
    }
    domain['appointments'] = appts;
    await _saveDomain(domain);
  }

  Future<List<DoctorNoteHiveModel>> fetchDoctorNotes() async {
    final targetPid = _clinicalPatientId ?? _loggedInUserId;
    if (targetPid == null || targetPid.isEmpty) return const [];

    final byId = <String, DoctorNoteHiveModel>{};
    if (_isExternalPatientContext) {
      final snap = _loadSnapshotMap(targetPid);
      final snapNotes = snap?['doctor_notes'];
      if (snapNotes is List) {
        for (final n in snapNotes.whereType<Map>()) {
          final model = _noteFromJson(Map<String, dynamic>.from(n));
          byId[model.id] = model;
        }
      }
    } else if (Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      for (final n in Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes)
          .values) {
        byId[n.id] = n;
      }
    }

    final domain = _loadDomain();
    final byPatient =
        (domain['doctor_notes_by_patient'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
    final scopedList = byPatient[targetPid];
    if (scopedList is List) {
      for (final n in scopedList.whereType<Map>()) {
        final model = _noteFromJson(Map<String, dynamic>.from(n));
        byId[model.id] = model;
      }
    }

    return byId.values.toList()
      ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
  }

  Future<Map<String, dynamic>> createDoctorNote({
    required String noteTextAr,
    required String authorNameAr,
  }) async {
    final targetPid = _clinicalPatientId ?? _loggedInUserId ?? '';
    final id = 'note_${_uuid.v7()}';
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final note = DoctorNoteHiveModel(
      id: id,
      authorNameAr: authorNameAr,
      noteTextAr: noteTextAr,
      createdAtIso: nowIso,
    );

    if (targetPid.isNotEmpty) {
      final domain = _loadDomain();
      final byPatient =
          (domain['doctor_notes_by_patient'] as Map?)?.cast<String, dynamic>() ??
              <String, dynamic>{};
      final patientNotes = ((byPatient[targetPid] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
        ..insert(0, _noteToJson(note));
      byPatient[targetPid] = patientNotes;
      domain['doctor_notes_by_patient'] = byPatient;
      await _saveDomain(domain);
    }

    if (_isExternalPatientContext) {
      final snap = _loadSnapshotMap(targetPid) ?? <String, dynamic>{};
      final snapNotes = ((snap['doctor_notes'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
        ..insert(0, _noteToJson(note));
      snap['doctor_notes'] = snapNotes;
      await _saveSnapshotMap(targetPid, snap);
    } else if (Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      await Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes)
          .put(id, note);
    }
    return {'id': id, 'note_text_ar': noteTextAr, 'created_at': nowIso};
  }

  Future<List<Map<String, dynamic>>> fetchAttachments() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final all = List<Map<String, dynamic>>.from(
      (domain['attachments'] as List?) ?? const [],
    );
    return all.where((a) => a['user_id']?.toString() == uid).toList();
  }

  Future<Map<String, dynamic>> uploadMedicalAttachment({
    required File file,
    required String titleAr,
    required String category,
  }) async {
    final domain = _loadDomain();
    final list = List<Map<String, dynamic>>.from(
      (domain['attachments'] as List?) ?? const [],
    );
    final item = {
      'id': 'att_${_uuid.v7()}',
      'user_id': _loggedInUserId ?? '',
      'title_ar': titleAr,
      'category': category,
      'local_path': file.path,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    list.insert(0, item);
    domain['attachments'] = list;
    await _saveDomain(domain);
    return item;
  }

  Future<List<Map<String, dynamic>>> fetchNotifications() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final all = List<Map<String, dynamic>>.from(
      (domain['notifications'] as List?) ?? const [],
    );
    return all.where((n) => n['user_id']?.toString() == uid).toList();
  }

  Future<void> markNotificationRead(String notificationId) async {
    final domain = _loadDomain();
    final list = List<Map<String, dynamic>>.from(
      (domain['notifications'] as List?) ?? const [],
    );
    for (var i = 0; i < list.length; i++) {
      if (list[i]['id']?.toString() == notificationId) {
        list[i] = {...list[i], 'is_read': true};
      }
    }
    domain['notifications'] = list;
    await _saveDomain(domain);
  }

  Future<Map<String, dynamic>> submitSupportTicket({
    required String subjectAr,
    required String descriptionAr,
    required String ticketType,
  }) async {
    final domain = _loadDomain();
    final list = List<Map<String, dynamic>>.from(
      (domain['support_tickets'] as List?) ?? const [],
    );
    final ticket = {
      'id': 'tkt_${_uuid.v7()}',
      'user_id': _loggedInUserId ?? '',
      'subject_ar': subjectAr,
      'description_ar': descriptionAr,
      'ticket_type': ticketType,
      'status': 'SAVED_LOCALLY',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    list.insert(0, ticket);
    domain['support_tickets'] = list;
    await _saveDomain(domain);
    return ticket;
  }

  Future<List<Map<String, dynamic>>> fetchSupportTickets() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return const [];
    final domain = _loadDomain();
    final all = List<Map<String, dynamic>>.from(
      (domain['support_tickets'] as List?) ?? const [],
    );
    return all.where((t) => t['user_id']?.toString() == uid).toList();
  }

  Future<Map<String, dynamic>> getDoctorClinicSettings() async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) {
      return const <String, dynamic>{
        'on_call_enabled': false,
        'clinic_or_hospital_name': '',
        'backup_doctor_name_ar': '',
      };
    }
    for (final acc in _loadAccounts()) {
      if (acc['id']?.toString() == uid) {
        return {
          'on_call_enabled': acc['on_call_enabled'] as bool? ?? false,
          'clinic_or_hospital_name':
              (acc['clinic_or_hospital_name'] ?? '').toString(),
          'backup_doctor_name_ar':
              (acc['backup_doctor_name_ar'] ?? '').toString(),
        };
      }
    }
    return const <String, dynamic>{
      'on_call_enabled': false,
      'clinic_or_hospital_name': '',
      'backup_doctor_name_ar': '',
    };
  }

  Future<Map<String, dynamic>> updateDoctorClinicSettings(
    Map<String, dynamic> patch,
  ) async {
    final uid = _loggedInUserId;
    if (uid == null || uid.isEmpty) return patch;
    final accounts = _loadAccounts();
    for (final acc in accounts) {
      if (acc['id']?.toString() == uid) {
        acc.addAll(patch);
        await _saveAccounts(accounts);
        return {
          'on_call_enabled': acc['on_call_enabled'] as bool? ?? false,
          'clinic_or_hospital_name':
              (acc['clinic_or_hospital_name'] ?? '').toString(),
          'backup_doctor_name_ar':
              (acc['backup_doctor_name_ar'] ?? '').toString(),
        };
      }
    }
    return patch;
  }

  // ---------------------------------------------------------------------------
  // Hive Model JSON Serializers for Per-User Snapshots
  // ---------------------------------------------------------------------------
  Map<String, dynamic> _medToJson(MedicationHiveModel m) => {
        'id': m.id,
        'tradeNameAr': m.tradeNameAr,
        'tradeNameEn': m.tradeNameEn,
        'concentrationText': m.concentrationText,
        'dosageForm': m.dosageForm,
        'doseQuantityPerIntake': m.doseQuantityPerIntake,
        'frequencyLabelAr': m.frequencyLabelAr,
        'mealTiming': m.mealTiming,
        'remainingStockUnits': m.remainingStockUnits,
        'isChronicContinuous': m.isChronicContinuous,
        'status': m.status,
        'notesAr': m.notesAr,
        'atcCodes': m.atcCodes,
        'activeIngredientsAr': m.activeIngredientsAr,
        'geriatricMaxDailyMg': m.geriatricMaxDailyMg,
      };

  MedicationHiveModel _medFromJson(Map<String, dynamic> m) =>
      MedicationHiveModel(
        id: (m['id'] ?? '').toString(),
        tradeNameAr: (m['tradeNameAr'] ?? '').toString(),
        tradeNameEn: m['tradeNameEn']?.toString(),
        concentrationText: (m['concentrationText'] ?? '').toString(),
        dosageForm: (m['dosageForm'] ?? 'TABLETS').toString(),
        doseQuantityPerIntake:
            (m['doseQuantityPerIntake'] as num?)?.toInt() ?? 1,
        frequencyLabelAr: (m['frequencyLabelAr'] ?? '').toString(),
        mealTiming: (m['mealTiming'] ?? 'AFTER_MEAL').toString(),
        remainingStockUnits: (m['remainingStockUnits'] as num?)?.toInt() ?? 0,
        isChronicContinuous: m['isChronicContinuous'] as bool? ?? true,
        status: (m['status'] ?? 'ACTIVE').toString(),
        atcCodes: List<String>.from((m['atcCodes'] as List?) ?? const []),
        activeIngredientsAr: m['activeIngredientsAr']?.toString(),
        notesAr: m['notesAr']?.toString(),
        geriatricMaxDailyMg: (m['geriatricMaxDailyMg'] as num?)?.toDouble(),
      );

  Map<String, dynamic> _schedToJson(DoseScheduleHiveModel s) => {
        'id': s.id,
        'medicationId': s.medicationId,
        'scheduledLocalTime': s.scheduledLocalTime,
        'periodLabelAr': s.periodLabelAr,
        'isEnabled': s.isEnabled,
      };

  DoseScheduleHiveModel _schedFromJson(Map<String, dynamic> s) =>
      DoseScheduleHiveModel(
        id: (s['id'] ?? '').toString(),
        medicationId: (s['medicationId'] ?? '').toString(),
        scheduledLocalTime: (s['scheduledLocalTime'] ?? '08:00').toString(),
        periodLabelAr: (s['periodLabelAr'] ?? 'صباحاً').toString(),
        isEnabled: s['isEnabled'] as bool? ?? true,
      );

  Map<String, dynamic> _doseLogToJson(DoseLogHiveModel l) => {
        'id': l.id,
        'scheduleId': l.scheduleId,
        'medicationId': l.medicationId,
        'status': l.status,
        'takenAtIso': l.takenAtIso,
        'idempotencyKey': l.idempotencyKey,
        'scheduledDateLocal': l.scheduledDateLocal,
      };

  DoseLogHiveModel _doseLogFromJson(Map<String, dynamic> l) => DoseLogHiveModel(
        id: (l['id'] ?? '').toString(),
        scheduleId: (l['scheduleId'] ?? '').toString(),
        medicationId: (l['medicationId'] ?? '').toString(),
        status: (l['status'] ?? 'PENDING_CONFIRMATION').toString(),
        takenAtIso: l['takenAtIso']?.toString(),
        idempotencyKey: (l['idempotencyKey'] ?? '').toString(),
        scheduledDateLocal: l.scheduledDateLocalFromMap(),
      );

  Map<String, dynamic> _vitalToJson(VitalReadingHiveModel v) => {
        'id': v.id,
        'recordedAtIso': v.recordedAtIso,
        'systolicBp': v.systolicBp,
        'diastolicBp': v.diastolicBp,
        'heartRateBpm': v.heartRateBpm,
        'spo2Percent': v.spo2Percent,
        'temperatureCelsius': v.temperatureCelsius,
        'glucoseMgDl': v.glucoseMgDl,
        'glucoseContext': v.glucoseContext,
        'sourceType': v.sourceType,
      };

  VitalReadingHiveModel _vitalFromJson(Map<String, dynamic> v) =>
      VitalReadingHiveModel(
        id: (v['id'] ?? '').toString(),
        recordedAtIso: (v['recordedAtIso'] ?? '').toString(),
        systolicBp: (v['systolicBp'] as num?)?.toInt(),
        diastolicBp: (v['diastolicBp'] as num?)?.toInt(),
        heartRateBpm: (v['heartRateBpm'] as num?)?.toInt(),
        spo2Percent: (v['spo2Percent'] as num?)?.toInt(),
        temperatureCelsius: (v['temperatureCelsius'] as num?)?.toDouble(),
        glucoseMgDl: (v['glucoseMgDl'] as num?)?.toInt(),
        glucoseContext: v['glucoseContext']?.toString(),
        sourceType: (v['sourceType'] ?? 'MANUAL_INPUT').toString(),
      );

  Map<String, dynamic> _noteToJson(DoctorNoteHiveModel n) => {
        'id': n.id,
        'authorNameAr': n.authorNameAr,
        'noteTextAr': n.noteTextAr,
        'createdAtIso': n.createdAtIso,
      };

  DoctorNoteHiveModel _noteFromJson(Map<String, dynamic> n) =>
      DoctorNoteHiveModel(
        id: (n['id'] ?? '').toString(),
        authorNameAr: (n['authorNameAr'] ?? '').toString(),
        noteTextAr: (n['noteTextAr'] ?? '').toString(),
        createdAtIso: (n['createdAtIso'] ?? '').toString(),
      );

  Map<String, dynamic> _careMemberToJson(CareMemberHiveModel c) => {
        'id': c.id,
        'publicCode': c.publicCode,
        'fullNameAr': c.fullNameAr,
        'role': c.role,
        'subtitleAr': c.subtitleAr,
        'phone': c.phone,
        'canReceiveMedAlerts': c.canReceiveMedAlerts,
        'canViewDailyVitals': c.canViewDailyVitals,
        'canReceiveSosAlerts': c.canReceiveSosAlerts,
        'canEditMedSchedule': c.canEditMedSchedule,
      };

  CareMemberHiveModel _careMemberFromJson(Map<String, dynamic> c) =>
      CareMemberHiveModel(
        id: (c['id'] ?? '').toString(),
        publicCode: (c['publicCode'] ?? '').toString(),
        fullNameAr: (c['fullNameAr'] ?? '').toString(),
        role: (c['role'] ?? 'CAREGIVER').toString(),
        subtitleAr: (c['subtitleAr'] ?? '').toString(),
        phone: (c['phone'] ?? '').toString(),
        canReceiveMedAlerts: c['canReceiveMedAlerts'] as bool? ?? true,
        canViewDailyVitals: c['canViewDailyVitals'] as bool? ?? true,
        canReceiveSosAlerts: c['canReceiveSosAlerts'] as bool? ?? true,
        canEditMedSchedule: c['canEditMedSchedule'] as bool? ?? false,
      );

  Map<String, dynamic> _chatMsgToJson(ChatMessageHiveModel m) => {
        'id': m.id,
        'roomId': m.roomId,
        'senderId': m.senderId,
        'contentText': m.contentText,
        'createdAtIso': m.createdAtIso,
        'isOutgoing': m.isOutgoing,
      };

  ChatMessageHiveModel _chatMsgFromJson(Map<String, dynamic> m) =>
      ChatMessageHiveModel(
        id: (m['id'] ?? '').toString(),
        roomId: (m['roomId'] ?? '').toString(),
        senderId: (m['senderId'] ?? '').toString(),
        contentText: (m['contentText'] ?? '').toString(),
        createdAtIso: (m['createdAtIso'] ?? '').toString(),
        isOutgoing: m['isOutgoing'] as bool? ?? true,
      );

  Map<String, dynamic> _routineToJson(DailyRoutineHabitHiveModel r) => {
        'routineDateLocal': r.routineDateLocal,
        'waterCompleted': r.waterCompleted,
        'movementCompleted': r.movementCompleted,
        'restCompleted': r.restCompleted,
      };

  DailyRoutineHabitHiveModel _routineFromJson(Map<String, dynamic> r) =>
      DailyRoutineHabitHiveModel(
        routineDateLocal: (r['routineDateLocal'] ?? '').toString(),
        waterCompleted: r['waterCompleted'] as bool? ?? false,
        movementCompleted: r['movementCompleted'] as bool? ?? false,
        restCompleted: r['restCompleted'] as bool? ?? false,
      );
}

extension on Map<String, dynamic> {
  String? scheduledDateLocalFromMap() => this['scheduledDateLocal']?.toString();
}
