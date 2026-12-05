import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';

import '../di/injection_container.dart';
import 'local_standalone_backend.dart';
import '../storage/hive/adapters/sanad_hive_models.dart';
import '../storage/hive/hive_box_names.dart';
import '../storage/hive/hive_initializer.dart';
import '../storage/hive/offline_sync_queue_manager.dart';

/// Offline-First Repository bridging all 12 encrypted `Hive CE` boxes,
/// a SINGLETON `UUIDv7` causal sync queue (`depends_on_action_id` preventing Head-of-Line Blocking),
/// `FlutterSecureStorage` session tokens, and live `Dio` REST endpoints under `/api/v1`.
class SanadOfflineFirstRepository {
  final Dio _dio;
  final Dio _refreshDio;
  final bool localStandaloneMode;
  final Uuid _uuid = const Uuid();
  OfflineSyncQueueManager? _cachedQueueManager;
  late final LocalStandaloneBackend _local = LocalStandaloneBackend(_uuid);

  static const _accessTokenKey = 'sanad_jwt_access_token';
  static const _refreshTokenKey = 'sanad_jwt_refresh_token';
  static const _activePatientIdKey = 'sanad_active_patient_id';

  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  SanadOfflineFirstRepository(
    this._dio, {
    Dio? refreshDio,
    this.localStandaloneMode = false,
  }) : _refreshDio = refreshDio ?? _dio;

  OfflineSyncQueueManager? _resolveQueueManager() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.offlineSyncQueue)) {
      return null;
    }
    final box =
        Hive.box<OfflineSyncActionHiveModel>(HiveBoxNames.offlineSyncQueue);
    final dlBox = Hive.isBoxOpen(HiveBoxNames.deadLetters)
        ? Hive.box<DeadLetterSyncHiveModel>(HiveBoxNames.deadLetters)
        : null;
    _cachedQueueManager ??= OfflineSyncQueueManager(box, _dio, dlBox);
    return _cachedQueueManager;
  }

  // ---------------------------------------------------------------------------
  // Secure Session Persistence (`FlutterSecureStorage` + `UserProfile` Hive)
  // ---------------------------------------------------------------------------
  Future<void> persistSessionTokens({
    required String accessToken,
    String? refreshToken,
    String? activePatientId,
    bool persistLocally = true,
  }) async {
    SanadServiceLocator.currentJwtAccessToken = accessToken;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      SanadServiceLocator.currentRefreshToken = refreshToken;
    }
    if (activePatientId != null && activePatientId.isNotEmpty) {
      SanadServiceLocator.currentActivePatientId = activePatientId;
    } else {
      SanadServiceLocator.currentActivePatientId = null;
    }
    if (!persistLocally) return;
    try {
      await _secureStorage.write(key: _accessTokenKey, value: accessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
      }
      if (activePatientId != null && activePatientId.isNotEmpty) {
        await _secureStorage.write(
          key: _activePatientIdKey,
          value: activePatientId,
        );
      } else {
        await _secureStorage.delete(key: _activePatientIdKey);
      }
    } catch (_) {}
  }

  Future<({String? accessToken, String? refreshToken, String? activePatientId})>
      readStoredTokens() async {
    try {
      final access = await _secureStorage.read(key: _accessTokenKey);
      final refresh = await _secureStorage.read(key: _refreshTokenKey);
      final patientId = await _secureStorage.read(key: _activePatientIdKey);
      return (
        accessToken: access,
        refreshToken: refresh,
        activePatientId: patientId,
      );
    } catch (_) {
      return (accessToken: null, refreshToken: null, activePatientId: null);
    }
  }

  List<Map<String, dynamic>> _extractListPayload(
    dynamic rawData,
    List<String> wrapperKeys,
  ) {
    List<dynamic> rawList = const [];
    if (rawData is List) {
      rawList = rawData;
    } else if (rawData is Map) {
      final map = Map<String, dynamic>.from(rawData);
      for (final key in wrapperKeys) {
        final candidate = map[key];
        if (candidate is List) {
          rawList = candidate;
          break;
        }
      }
      if (rawList.isEmpty && map['data'] is List) {
        rawList = map['data'] as List;
      }
    }
    return rawList
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<String?> refreshAccessToken() async {
    if (localStandaloneMode) {
      return SanadServiceLocator.currentJwtAccessToken;
    }
    final stored = await readStoredTokens();
    final rt = SanadServiceLocator.currentRefreshToken ?? stored.refreshToken;
    if (rt == null || rt.isEmpty) return null;
    try {
      final res = await _refreshDio.post<Map<String, dynamic>>(
        '/api/v1/auth/token/refresh',
        data: {'refresh_token': rt, 'device_id': 'sanad-mobile-client'},
      );
      final data = res.data ?? const <String, dynamic>{};
      final newAccess = data['access_token']?.toString();
      final newRefresh = data['refresh_token']?.toString() ?? rt;
      if (newAccess != null && newAccess.isNotEmpty) {
        await persistSessionTokens(
          accessToken: newAccess,
          refreshToken: newRefresh,
          activePatientId: SanadServiceLocator.currentActivePatientId,
        );
        return newAccess;
      }
    } catch (_) {}
    return null;
  }

  // ---------------------------------------------------------------------------
  // Hive Hydration / Local Read-Write Methods
  // ---------------------------------------------------------------------------
  UserProfileHiveModel? loadCachedUserProfile() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.userProfile)) {
      return null;
    }
    final box = Hive.box<UserProfileHiveModel>(HiveBoxNames.userProfile);
    return box.get('current_user') ??
        (box.values.isNotEmpty ? box.values.first : null);
  }

  Future<void> saveCachedUserProfile(UserProfileHiveModel profile) async {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.userProfile)) {
      return;
    }
    await Hive.box<UserProfileHiveModel>(HiveBoxNames.userProfile)
        .put('current_user', profile);
  }

  UserProfileHiveModel userProfileFromApiMap(
    Map<String, dynamic> map, {
    bool onboardingCompleted = true,
  }) {
    final profileMap = (map['profile'] as Map?)?.cast<String, dynamic>() ??
        (map['patient_profile'] as Map?)?.cast<String, dynamic>() ??
        (map['doctor_profile'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final rawRole = (map['role'] ?? 'PATIENT').toString().toUpperCase();
    return UserProfileHiveModel(
      id: (map['id'] ?? map['user_id'] ?? '').toString(),
      publicSanadCode: (map['public_sanad_code'] ?? '').toString(),
      role: rawRole,
      fullName: (map['full_name_ar'] ?? map['full_name'] ?? '').toString(),
      phoneNumber: (map['phone_e164'] ?? map['phone_number'] ?? '').toString(),
      email: map['email']?.toString(),
      birthYear: (map['birth_year'] as num?)?.toInt() ??
          (profileMap['birth_year'] as num?)?.toInt() ??
          0,
      gender: (map['gender'] ?? profileMap['gender'] ?? 'MALE').toString(),
      fontScalePreset:
          (map['font_scale_preset'] ?? 'LARGE').toString().toUpperCase(),
      onboardingCompleted: onboardingCompleted,
      bloodType: (map['blood_type'] ?? profileMap['blood_type'])?.toString(),
      addressAr: (map['home_address_ar'] ??
              map['district_address_ar'] ??
              profileMap['home_address_ar'])
          ?.toString(),
      chronicConditionsAr: List<String>.from(
        (map['chronic_conditions_ar'] as List?) ??
            (profileMap['chronic_conditions_ar'] as List?) ??
            const [],
      ),
      avatarUrl: map['avatar_url']?.toString(),
      verificationStatus:
          (map['verification_status'] ?? 'APPROVED').toString().toUpperCase(),
      specialtyAr:
          (map['specialty_title'] ?? profileMap['specialty_title'])?.toString(),
      hospitalNameAr: (map['clinic_or_hospital_name'] ??
              profileMap['clinic_or_hospital_name'])
          ?.toString(),
      emergencyContactName: (map['emergency_contact_name'] ??
              profileMap['emergency_contact_name'])
          ?.toString(),
      emergencyContactPhone: (map['emergency_contact_phone'] ??
              profileMap['emergency_contact_phone'])
          ?.toString(),
    );
  }

  List<MedicationHiveModel> loadCachedMedications() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.medications)) {
      return const [];
    }
    return Hive.box<MedicationHiveModel>(HiveBoxNames.medications).values.toList();
  }

  List<DoseScheduleHiveModel> loadCachedSchedules() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
      return const [];
    }
    return Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules)
        .values
        .toList();
  }

  List<DoseLogHiveModel> loadCachedDoseLogs() {
    if (!SanadHiveInitializer.isReady || !Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      return const [];
    }
    return Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs).values.toList();
  }

  List<VitalReadingHiveModel> loadCachedVitals() {
    if (!SanadHiveInitializer.isReady || !Hive.isBoxOpen(HiveBoxNames.vitals)) {
      return const [];
    }
    return Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals).values.toList()
      ..sort((a, b) => b.recordedAtIso.compareTo(a.recordedAtIso));
  }

  List<DailyRoutineHabitHiveModel> loadCachedRoutineHabits() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      return const [];
    }
    return Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine)
        .values
        .toList();
  }

  List<CareMemberHiveModel> loadCachedCareMembers() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.careCircle)) {
      return const [];
    }
    return Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle).values.toList();
  }

  List<DoctorNoteHiveModel> loadCachedDoctorNotes() {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      return const [];
    }
    return Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes)
        .values
        .toList()
      ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
  }

  List<ChatMessageHiveModel> loadCachedChatMessages(String roomId) {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
      return const [];
    }
    return Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages)
        .values
        .where((m) => m.roomId == roomId)
        .toList()
      ..sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
  }

  List<DeadLetterSyncHiveModel> loadDeadLetters() {
    final qm = _resolveQueueManager();
    if (qm != null) return qm.loadDeadLetters();
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.deadLetters)) {
      return const [];
    }
    return Hive.box<DeadLetterSyncHiveModel>(HiveBoxNames.deadLetters)
        .values
        .toList();
  }

  int get pendingOfflineQueueCount => _resolveQueueManager()?.pendingCount ?? 0;

  Future<void> dismissDeadLetter(String actionId) async {
    final qm = _resolveQueueManager();
    final serverDeadLetterId = qm?.getDeadLetter(actionId)?.deadLetterId;
    final targetId = (serverDeadLetterId != null &&
            serverDeadLetterId.trim().isNotEmpty)
        ? serverDeadLetterId.trim()
        : actionId;
    if (qm != null) await qm.dismissDeadLetter(actionId);
    if (localStandaloneMode) return;
    try {
      await _dio.post<void>(
        '/api/v1/sync/dead-letter/$targetId/resolve',
        data: {'resolution_action': 'DISMISS'},
      );
    } catch (_) {}
  }

  Future<void> retryDeadLetter(String actionId) async {
    final qm = _resolveQueueManager();
    if (qm != null) {
      await qm.retryDeadLetter(actionId);
      await flushSyncQueue();
    }
  }

  // ---------------------------------------------------------------------------
  // Authentication & Registration REST APIs
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> loginWithPassword({
    required String identifier,
    required String password,
    String? totpCode,
    bool persistLocally = true,
  }) async {
    if (localStandaloneMode) {
      final data = await _local.loginWithPassword(
        identifier: identifier,
        password: password,
      );
      await _applyAuthResponse(data, persistLocally: persistLocally);
      return data;
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {
        'identifier': identifier.trim(),
        'password': password,
        'device_id': 'sanad-mobile-client',
        if (totpCode != null && totpCode.trim().isNotEmpty)
          'totp_code': totpCode.trim(),
      },
    );
    final data = res.data ?? const <String, dynamic>{};
    await _applyAuthResponse(data, persistLocally: persistLocally);
    return data;
  }

  Future<Map<String, dynamic>> exchangeFirebaseIdToken({
    required String firebaseIdToken,
    String deviceId = 'sanad-mobile-client',
  }) async {
    if (localStandaloneMode) {
      final profile = loadCachedUserProfile();
      final data = await _local.loginWithBiometric(profile?.id ?? '');
      await _applyAuthResponse(data);
      return data;
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/firebase/exchange',
      data: {
        'firebase_id_token': firebaseIdToken,
        'device_id': deviceId,
      },
    );
    final data = res.data ?? const <String, dynamic>{};
    await _applyAuthResponse(data);
    return data;
  }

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
    String? firebaseIdToken,
  }) async {
    if (localStandaloneMode) {
      final data = await _local.registerUser(
        role: role,
        fullNameAr: fullNameAr,
        phoneE164: phoneE164,
        password: password,
        email: email,
        birthYear: birthYear,
        gender: gender,
        bloodType: bloodType,
        addressAr: addressAr,
        chronicConditionsAr: chronicConditionsAr,
        caregiverType: caregiverType,
        caregiverKinship: caregiverKinship,
        specialtyTitle: specialtyTitle,
        universityGraduation: universityGraduation,
        clinicOrHospitalName: clinicOrHospitalName,
        syndicateLicenseNumber: syndicateLicenseNumber,
        certificateFilePath: certificateFilePath,
      );
      await _applyAuthResponse(data);
      return data;
    }
    final normalizedRole = role.toUpperCase();
    File? verifiedCertFile;
    if (normalizedRole == 'DOCTOR' &&
        certificateFilePath != null &&
        certificateFilePath.trim().isNotEmpty) {
      final candidate = File(certificateFilePath.trim());
      if (!await candidate.exists()) {
        throw ArgumentError('ملف شهادة المزاولة أو كارنيه النقابة غير موجود على الجهاز.');
      }
      verifiedCertFile = candidate;
    }

    final payload = <String, dynamic>{
      'role': normalizedRole,
      'full_name_ar': fullNameAr.trim(),
      'phone_e164': phoneE164.trim(),
      'password': password,
      'device_id': 'sanad-mobile-client',
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (birthYear != null && birthYear > 1900) 'birth_year': birthYear,
      if (gender != null) 'gender': gender,
      if (bloodType != null && bloodType.isNotEmpty) 'blood_type': bloodType,
      if (addressAr != null && addressAr.isNotEmpty)
        'home_address_ar': addressAr,
      if (chronicConditionsAr != null && chronicConditionsAr.isNotEmpty)
        'chronic_conditions_ar': chronicConditionsAr,
      if (caregiverKinship != null && caregiverKinship.isNotEmpty)
        'default_kinship': caregiverKinship,
      if (specialtyTitle != null && specialtyTitle.isNotEmpty)
        'specialty_title': specialtyTitle,
      if (universityGraduation != null && universityGraduation.trim().isNotEmpty)
        'university_graduation': universityGraduation.trim(),
      if (clinicOrHospitalName != null && clinicOrHospitalName.isNotEmpty)
        'clinic_or_hospital_name': clinicOrHospitalName,
      if (syndicateLicenseNumber != null && syndicateLicenseNumber.isNotEmpty)
        'syndicate_license_number': syndicateLicenseNumber,
      if (firebaseIdToken != null && firebaseIdToken.isNotEmpty)
        'firebase_id_token': firebaseIdToken,
    };

    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/register',
      data: payload,
    );
    final data = res.data ?? const <String, dynamic>{};
    await _applyAuthResponse(data);

    // Upload Doctor syndicate verification document to MinIO via backend
    if (normalizedRole == 'DOCTOR' && verifiedCertFile != null) {
      final uploadToken =
          (data['verification_upload_token'] ?? data['access_token'])
              ?.toString();
      await uploadDoctorVerificationDocument(
        file: verifiedCertFile,
        specialtyTitle: specialtyTitle,
        universityGraduation: universityGraduation,
        clinicOrHospitalName: clinicOrHospitalName,
        syndicateLicenseNumber: syndicateLicenseNumber,
        overrideBearerToken: uploadToken,
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> uploadDoctorVerificationDocument({
    required File file,
    String? specialtyTitle,
    String? universityGraduation,
    String? clinicOrHospitalName,
    String? syndicateLicenseNumber,
    String? overrideBearerToken,
  }) async {
    if (localStandaloneMode) {
      return _local.updateDoctorVerificationDocument(file);
    }
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.uri.pathSegments.last,
      ),
      if (specialtyTitle != null && specialtyTitle.isNotEmpty)
        'specialty_title': specialtyTitle,
      if (universityGraduation != null && universityGraduation.isNotEmpty)
        'university_graduation': universityGraduation,
      if (clinicOrHospitalName != null && clinicOrHospitalName.isNotEmpty)
        'clinic_or_hospital_name': clinicOrHospitalName,
      if (syndicateLicenseNumber != null && syndicateLicenseNumber.isNotEmpty)
        'syndicate_license_number': syndicateLicenseNumber,
    });
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/doctors/me/verification-documents',
      data: form,
      options: (overrideBearerToken != null && overrideBearerToken.isNotEmpty)
          ? Options(headers: {'Authorization': 'Bearer $overrideBearerToken'})
          : null,
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> verifyOtpCode({
    required String userId,
    required String otpCode,
  }) async {
    if (localStandaloneMode) {
      final data = await _local.verifyOtpCode(
        userId: userId,
        otpCode: otpCode,
      );
      await _applyAuthResponse(data);
      return data;
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/otp/verify',
      data: {
        'user_id': userId,
        'otp_code': otpCode.trim(),
        'device_id': 'sanad-mobile-client',
      },
    );
    final data = res.data ?? const <String, dynamic>{};
    await _applyAuthResponse(data);
    return data;
  }

  Future<bool> verifyStandaloneDoctorAudit({String? userId}) async {
    if (!localStandaloneMode) return false;
    return _local.verifyLocalDoctorAuditIfComplete(activeUserId: userId);
  }

  Future<List<Map<String, dynamic>>> fetchPairedBleDevices() async {
    if (localStandaloneMode) {
      return _local.fetchBleDevices();
    }
    return const [];
  }

  Future<Map<String, dynamic>> resendOtpCode({
    String? userId,
    String? phoneE164,
  }) async {
    if (localStandaloneMode) {
      final target = (phoneE164 ?? '').trim().isNotEmpty
          ? phoneE164!.trim()
          : (userId ?? '').trim();
      if (target.isNotEmpty && !_local.accountExistsByIdentifier(target)) {
        // Also check by user_id before failing
        if (userId == null || userId.isEmpty) {
          final req = RequestOptions(path: '/api/v1/auth/otp/resend');
          throw DioException(
            requestOptions: req,
            response: Response<Map<String, dynamic>>(
              requestOptions: req,
              statusCode: 404,
              data: {'detail': 'الحساب غير مسجل على هذا الجهاز.'},
            ),
            type: DioExceptionType.badResponse,
          );
        }
      }
      return {'sent': true, 'cooldown_seconds': 60, 'max_per_hour': 3};
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/otp/resend',
      data: {
        if (userId != null && userId.isNotEmpty) 'user_id': userId,
        if (phoneE164 != null && phoneE164.isNotEmpty) 'phone_e164': phoneE164,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> notifyCaregiverForRecovery(
    String phoneE164,
  ) async {
    if (localStandaloneMode) {
      return {'notified': true};
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/forgot-password/notify-caregiver',
      data: {'phone_e164': phoneE164.trim()},
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> resetPasswordWithOtpOrFirebase({
    required String phoneE164,
    required String newPassword,
    String? otpCode,
    String? firebaseIdToken,
  }) async {
    if (localStandaloneMode) {
      return _local.resetPassword(
        phoneE164: phoneE164,
        newPassword: newPassword,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/password/reset',
      data: {
        'phone_e164': phoneE164.trim(),
        'new_password': newPassword,
        if (otpCode != null && otpCode.isNotEmpty) 'otp_code': otpCode.trim(),
        if (firebaseIdToken != null && firebaseIdToken.isNotEmpty)
          'firebase_id_token': firebaseIdToken,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (localStandaloneMode) {
      await _local.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        activeUserId: loadCachedUserProfile()?.id,
      );
      return;
    }
    await _dio.post<void>(
      '/api/v1/auth/password/change',
      data: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
  }

  Future<void> enrollBiometricPublicKey({
    required String publicKeySpkiBase64,
    String deviceId = 'sanad-mobile-client',
  }) async {
    if (localStandaloneMode) return;
    await _dio.post<void>(
      '/api/v1/auth/biometric/enroll',
      data: {
        'device_id': deviceId,
        'public_key_b64': publicKeySpkiBase64,
      },
    );
  }

  Future<({String nonce, String userId})> requestBiometricChallengeWithUser({
    required String identifier,
    String deviceId = 'sanad-mobile-client',
  }) async {
    if (localStandaloneMode) {
      return _local.requestBiometricChallenge(identifier);
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/biometric/challenge',
      data: {'identifier': identifier.trim(), 'device_id': deviceId},
    );
    return (
      nonce: (res.data?['challenge_nonce'] ?? '').toString(),
      userId: (res.data?['user_id'] ?? '').toString(),
    );
  }

  Future<String> requestBiometricChallenge({
    required String identifier,
    String deviceId = 'sanad-mobile-client',
  }) async {
    final res = await requestBiometricChallengeWithUser(
      identifier: identifier,
      deviceId: deviceId,
    );
    return res.nonce;
  }

  Future<Map<String, dynamic>> loginWithBiometricSignature({
    required String userId,
    required String challengeNonce,
    required String signatureBase64,
    String deviceId = 'sanad-mobile-client',
  }) async {
    if (localStandaloneMode) {
      final data = await _local.loginWithBiometric(userId);
      await _applyAuthResponse(data);
      return data;
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/biometric/login',
      data: {
        'user_id': userId,
        'device_id': deviceId,
        'challenge_nonce': challengeNonce,
        'signature_b64': signatureBase64,
      },
    );
    final data = res.data ?? const <String, dynamic>{};
    await _applyAuthResponse(data);
    return data;
  }

  Future<UserProfileHiveModel?> fetchMyProfile() async {
    if (localStandaloneMode) {
      final profile = await _local.getCurrentProfile(loadCachedUserProfile());
      if (profile != null) {
        if (profile.role == 'PATIENT' && profile.id.isNotEmpty) {
          SanadServiceLocator.currentActivePatientId = profile.id;
        }
        await saveCachedUserProfile(profile);
      }
      return profile;
    }
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/users/me');
    final data = res.data;
    if (data == null) return null;
    final userObj = (data['user'] as Map?)?.cast<String, dynamic>() ?? data;
    final profile = userProfileFromApiMap(userObj);
    if (profile.role == 'PATIENT' && profile.id.isNotEmpty) {
      SanadServiceLocator.currentActivePatientId = profile.id;
    }
    await saveCachedUserProfile(profile);
    return profile;
  }

  Future<UserProfileHiveModel> updateMyProfile(
    Map<String, dynamic> patch,
  ) async {
    if (localStandaloneMode) {
      final profile = await _local.updateCurrentProfile(
        patch,
        loadCachedUserProfile(),
      );
      await saveCachedUserProfile(profile);
      return profile;
    }
    final res = await _dio.patch<Map<String, dynamic>>(
      '/api/v1/users/me',
      data: patch,
    );
    final data = res.data ?? const <String, dynamic>{};
    final userObj = (data['user'] as Map?)?.cast<String, dynamic>() ?? data;
    final profile = userProfileFromApiMap(userObj);
    await saveCachedUserProfile(profile);
    return profile;
  }

  Future<void> deleteMyAccountPii() async {
    if (localStandaloneMode) {
      await _local.clearAccountsForErasure();
      await clearAllSessionCaches(destroyEncryptionKey: true);
      return;
    }
    await _dio.delete<void>(
      '/api/v1/users/me/erase',
      data: {'confirm_erasure': true},
    );
    await clearAllSessionCaches(destroyEncryptionKey: true);
  }

  Future<void> _applyAuthResponse(
    Map<String, dynamic> data, {
    bool persistLocally = true,
  }) async {
    final accessToken = data['access_token']?.toString();
    final refreshToken = data['refresh_token']?.toString();
    final userMap = (data['user'] as Map?)?.cast<String, dynamic>();
    String? patientId;
    if (userMap != null) {
      final profile = userProfileFromApiMap(userMap);
      await saveCachedUserProfile(profile);
      if (profile.role == 'PATIENT' && profile.id.isNotEmpty) {
        patientId = profile.id;
      }
    }
    if (accessToken != null && accessToken.isNotEmpty) {
      await persistSessionTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        activePatientId: patientId,
        persistLocally: persistLocally,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Medications, Doses, 3-Gate DDI, OCR & Voice AI
  // ---------------------------------------------------------------------------
  Future<List<MedicationHiveModel>> fetchMedications() async {
    if (localStandaloneMode) {
      return _local.fetchMedications();
    }
    final res = await _dio.get<dynamic>('/api/v1/medications');
    final rawList =
        _extractListPayload(res.data, const ['items', 'medications']);
    final meds = <MedicationHiveModel>[];
    final schedules = <DoseScheduleHiveModel>[];
    for (final m in rawList) {
      final med = MedicationHiveModel(
        id: (m['id'] ?? _uuid.v7()).toString(),
        tradeNameAr: (m['custom_name_ar'] ?? m['trade_name_ar'] ?? '').toString(),
        tradeNameEn: m['trade_name_en']?.toString(),
        concentrationText:
            (m['concentration_text'] ?? m['dosage_text_ar'] ?? '').toString(),
        dosageForm: (m['dosage_form'] ?? 'TABLETS').toString(),
        doseQuantityPerIntake:
            (m['dose_quantity_per_intake'] as num?)?.toInt() ?? 1,
        frequencyLabelAr:
            (m['frequency_label_ar'] ?? 'مرة يومياً').toString(),
        mealTiming: (m['meal_timing'] ??
                m['instructions_timing'] ??
                'AFTER_MEAL')
            .toString(),
        remainingStockUnits:
            (m['stock_pills_remaining'] as num?)?.toInt() ?? 0,
        isChronicContinuous: m['is_chronic_continuous'] as bool? ?? true,
        status: (m['status'] ??
                ((m['is_active'] as bool? ?? true)
                    ? 'ACTIVE'
                    : 'PAUSED_TEMPORARILY'))
            .toString(),
        atcCodes: List<String>.from((m['atc_codes'] as List?) ?? const []),
        activeIngredientsAr: m['active_ingredients_ar']?.toString(),
        geriatricMaxDailyMg: (m['daily_total_mg'] as num?)?.toDouble(),
      );
      meds.add(med);
      for (final rawSched in (m['schedules'] as List?) ?? const []) {
        if (rawSched is! Map) continue;
        final s = Map<String, dynamic>.from(rawSched);
        schedules.add(
          DoseScheduleHiveModel(
            id: (s['id'] ?? _uuid.v7()).toString(),
            medicationId: med.id,
            scheduledLocalTime: (s['scheduled_time'] ??
                    s['scheduled_time_local'] ??
                    '08:00')
                .toString(),
            periodLabelAr: (s['period_label_ar'] ?? 'صباحاً').toString(),
            isEnabled: s['is_enabled'] as bool? ?? true,
          ),
        );
      }
    }
    if (SanadHiveInitializer.isReady) {
      if (Hive.isBoxOpen(HiveBoxNames.medications)) {
        final box = Hive.box<MedicationHiveModel>(HiveBoxNames.medications);
        await box.clear();
        for (final med in meds) {
          await box.put(med.id, med);
        }
      }
      if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
        final sBox =
            Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
        await sBox.clear();
        for (final s in schedules) {
          await sBox.put(s.id, s);
        }
      }
    }
    return meds;
  }

  Future<List<Map<String, dynamic>>> fetchTodayDoseTimeline() async {
    if (localStandaloneMode) {
      return _local.fetchTodayDoseTimeline();
    }
    final res = await _dio.get<dynamic>('/api/v1/medications/doses/today');
    final items = _extractListPayload(res.data, const ['doses', 'items']);

    if (SanadHiveInitializer.isReady && Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      final box = Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs);
      for (final d in items) {
        final id = (d['id'] ?? d['dose_log_id'] ?? '').toString();
        if (id.isEmpty) continue;
        await box.put(
          id,
          DoseLogHiveModel(
            id: id,
            scheduleId: (d['schedule_id'] ?? '').toString(),
            medicationId: (d['medication_id'] ?? '').toString(),
            status: (d['status'] ?? 'PENDING_CONFIRMATION').toString(),
            takenAtIso: (d['taken_at'] ?? d['taken_at_utc'])?.toString(),
            idempotencyKey: _uuid.v7(),
            scheduledDateLocal: d['scheduled_date_local']?.toString(),
          ),
        );
      }
    }
    return items;
  }

  Future<List<Map<String, dynamic>>> searchDrugCatalogRemote(
    String query,
  ) async {
    if (localStandaloneMode) {
      return _local.searchDrugCatalog(query);
    }
    final res = await _dio.get<dynamic>(
      '/api/v1/medications/catalog/search',
      queryParameters: {'q': query.trim()},
    );
    return _extractListPayload(res.data, const ['items', 'drugs']);
  }

  Future<Map<String, dynamic>> checkMedicationSafety({
    required List<String> candidateAtcCodes,
    double? candidateDailyMg,
    String? customNameAr,
    int? ageYears,
  }) async {
    if (localStandaloneMode) {
      return _local.checkMedicationSafety(
        candidateAtcCodes: candidateAtcCodes,
        candidateDailyMg: candidateDailyMg,
        customNameAr: customNameAr,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/medications/safety-check',
      data: {
        'candidate_atc_codes': candidateAtcCodes,
        if (candidateDailyMg != null) 'candidate_daily_mg': candidateDailyMg,
        if (customNameAr != null) 'custom_name_ar': customNameAr,
        if (ageYears != null) 'age_years': ageYears,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> createMedicationOnlineFirst({
    required MedicationHiveModel medication,
    required List<DoseScheduleHiveModel> schedules,
    double? dailyTotalMg,
    bool overrideDdiWarning = false,
  }) async {
    if (localStandaloneMode) {
      return _local.saveMedication(
        medication: medication,
        schedules: schedules,
      );
    }
    final dosageTextAr = medication.concentrationText.isNotEmpty
        ? medication.concentrationText
        : '${medication.doseQuantityPerIntake} ${medication.dosageForm == 'TABLETS' ? 'قرص' : 'وحدة'}';
    final payload = {
      'id': medication.id,
      'custom_name_ar': medication.tradeNameAr,
      'trade_name_ar': medication.tradeNameAr,
      if (medication.tradeNameEn != null)
        'trade_name_en': medication.tradeNameEn,
      'concentration_text': medication.concentrationText,
      'dosage_text_ar': dosageTextAr,
      'dosage_form': medication.dosageForm,
      'dose_quantity_per_intake': medication.doseQuantityPerIntake,
      'frequency_label_ar': medication.frequencyLabelAr,
      'meal_timing': medication.mealTiming,
      'instructions_timing': medication.mealTiming,
      'stock_pills_remaining': medication.remainingStockUnits,
      'is_chronic_continuous': medication.isChronicContinuous,
      'atc_codes': medication.atcCodes,
      'candidate_atc_codes': medication.atcCodes,
      'candidate_daily_mg': dailyTotalMg ?? 0.0,
      if (dailyTotalMg != null) 'daily_total_mg': dailyTotalMg,
      if (overrideDdiWarning) 'override_ddi_warning': true,
      'schedules': schedules
          .map((s) => {
                'id': s.id,
                'scheduled_time': s.scheduledLocalTime,
                'period_label_ar': s.periodLabelAr,
                'days_of_week': const [1, 2, 3, 4, 5, 6, 7],
              })
          .toList(),
    };

    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/medications',
        data: payload,
      );
      final data = res.data ?? const <String, dynamic>{};
      final serverMedMap = (data['medication'] is Map)
          ? Map<String, dynamic>.from(data['medication'] as Map)
          : data;
      final serverMedId = (serverMedMap['id'] ?? medication.id).toString();
      final persistedMed = MedicationHiveModel(
        id: serverMedId,
        tradeNameAr: medication.tradeNameAr,
        tradeNameEn: medication.tradeNameEn,
        concentrationText: medication.concentrationText,
        dosageForm: medication.dosageForm,
        doseQuantityPerIntake: medication.doseQuantityPerIntake,
        frequencyLabelAr: medication.frequencyLabelAr,
        mealTiming: medication.mealTiming,
        remainingStockUnits:
            (serverMedMap['stock_pills_remaining'] as num?)?.toInt() ??
                medication.remainingStockUnits,
        isChronicContinuous: medication.isChronicContinuous,
        status: (serverMedMap['status'] ?? medication.status).toString(),
        atcCodes: medication.atcCodes,
        activeIngredientsAr: medication.activeIngredientsAr,
        geriatricMaxDailyMg: medication.geriatricMaxDailyMg,
      );

      final rawServerSchedules = (data['schedules'] as List?) ??
          (serverMedMap['schedules'] as List?);
      final persistedSchedules = <DoseScheduleHiveModel>[];
      if (rawServerSchedules != null && rawServerSchedules.isNotEmpty) {
        for (final rawS in rawServerSchedules) {
          if (rawS is! Map) continue;
          final sm = Map<String, dynamic>.from(rawS);
          persistedSchedules.add(
            DoseScheduleHiveModel(
              id: (sm['id'] ?? _uuid.v7()).toString(),
              medicationId: serverMedId,
              scheduledLocalTime: (sm['scheduled_time'] ??
                      sm['scheduled_time_local'] ??
                      '08:00')
                  .toString(),
              periodLabelAr: (sm['period_label_ar'] ?? 'صباحاً').toString(),
              isEnabled: sm['is_enabled'] as bool? ?? true,
            ),
          );
        }
      } else {
        for (final s in schedules) {
          persistedSchedules.add(
            DoseScheduleHiveModel(
              id: s.id,
              medicationId: serverMedId,
              scheduledLocalTime: s.scheduledLocalTime,
              periodLabelAr: s.periodLabelAr,
              isEnabled: s.isEnabled,
            ),
          );
        }
      }

      if (SanadHiveInitializer.isReady) {
        if (Hive.isBoxOpen(HiveBoxNames.medications)) {
          final mBox = Hive.box<MedicationHiveModel>(HiveBoxNames.medications);
          if (serverMedId != medication.id) {
            await mBox.delete(medication.id);
          }
          await mBox.put(serverMedId, persistedMed);
        }
        if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
          final sBox =
              Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
          for (final s in schedules) {
            await sBox.delete(s.id);
          }
          for (final s in persistedSchedules) {
            await sBox.put(s.id, s);
          }
        }
      }
      return data;
    } on DioException catch (e) {
      // Offline / transport timeout -> queue in Hive Causal Sync Queue;
      // HTTP 4xx safety rejections (409 DDI / 422 Geriatric) MUST propagate!
      if (e.response == null) {
        await saveMedicationOfflineFirst(
          medication: medication,
          schedules: schedules,
          dailyTotalMg: dailyTotalMg,
        );
        return {
          'queued_offline': true,
          'medication': {'id': medication.id},
        };
      }
      rethrow;
    }
  }

  Future<void> discontinueMedication(String medicationId) async {
    if (localStandaloneMode) {
      await _local.discontinueMedication(medicationId);
      return;
    }
    await _dio.delete<void>('/api/v1/medications/$medicationId');
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.medications)) {
      await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
          .delete(medicationId);
    }
  }

  Future<Map<String, dynamic>> recordDoseActionOnlineFirst({
    required String doseLogId,
    required String medicationId,
    required String scheduleId,
    required String action,
    String confirmedVia = 'TOUCH_BUTTON',
  }) async {
    if (localStandaloneMode) {
      return _local.recordDoseAction(
        doseLogId: doseLogId,
        medicationId: medicationId,
        scheduleId: scheduleId,
        action: action,
      );
    }
    final normalizedAction = switch (action.trim().toUpperCase()) {
      'SNOOZE' => 'SNOOZED_15M',
      'TAKE' => 'TAKEN',
      'SKIP' => 'SKIPPED',
      _ => action.trim().toUpperCase(),
    };
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/medications/doses/action',
        data: {
          'dose_log_id': doseLogId,
          'medication_id': medicationId,
          'schedule_id': scheduleId,
          'action': normalizedAction,
          'confirmed_via': confirmedVia,
        },
      );
      if (SanadHiveInitializer.isReady &&
          Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
        await Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs).put(
          doseLogId,
          DoseLogHiveModel(
            id: doseLogId,
            scheduleId: scheduleId,
            medicationId: medicationId,
            status: normalizedAction,
            takenAtIso: DateTime.now().toUtc().toIso8601String(),
            idempotencyKey: _uuid.v7(),
            scheduledDateLocal: LocalStandaloneBackend.todayLocalDateKey(),
          ),
        );
      }
      return res.data ?? const <String, dynamic>{};
    } on DioException catch (e) {
      if (e.response == null && normalizedAction == 'TAKEN') {
        await confirmDoseTakenOfflineFirst(
          doseLogId: doseLogId,
          medicationId: medicationId,
          scheduleId: scheduleId,
          confirmedVia: confirmedVia,
        );
        return {'queued_offline': true, 'status': 'TAKEN'};
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchPrescriptionOcrJob(String jobId) async {
    if (localStandaloneMode) {
      return _local.fetchPrescriptionOcrJob(jobId);
    }
    final res = await _dio
        .get<Map<String, dynamic>>('/api/v1/ocr/prescriptions/$jobId');
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> scanPrescriptionOcr(File imageFile) async {
    if (localStandaloneMode) {
      return _local.scanPrescriptionOcr(imageFile);
    }
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        imageFile.path,
        filename: imageFile.uri.pathSegments.last,
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ocr/prescriptions/scan',
      data: form,
      options: Options(receiveTimeout: const Duration(seconds: 60)),
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> confirmOcrMedications({
    required String jobId,
    required List<Map<String, dynamic>> confirmedItems,
    bool overrideDdiWarning = false,
  }) async {
    if (localStandaloneMode) {
      return _local.confirmOcrMedications(confirmedItems);
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/ocr/prescriptions/$jobId/confirm',
      data: {
        'confirmed_items': confirmedItems,
        if (overrideDdiWarning) 'override_ddi_warning': true,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> sendVoiceCommand({
    File? audioFile,
    String? transcriptText,
  }) async {
    if (localStandaloneMode) {
      return _local.evaluateLocalVoiceCommand(transcriptText);
    }
    final trimmedTranscript = transcriptText?.trim();
    final dynamic payload;
    if (audioFile != null && await audioFile.exists()) {
      payload = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          audioFile.path,
          filename: audioFile.uri.pathSegments.last,
        ),
        if (trimmedTranscript != null && trimmedTranscript.isNotEmpty)
          'transcript': trimmedTranscript,
      });
    } else {
      payload = {
        'transcript': trimmedTranscript ?? '',
        'text': trimmedTranscript ?? '',
      };
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/voice/command',
      data: payload,
      options: Options(receiveTimeout: const Duration(seconds: 45)),
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<String?> synthesizeArabicTtsBase64(String textAr) async {
    if (localStandaloneMode) return null;
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/voice/tts',
      data: {'text_ar': textAr},
      options: Options(receiveTimeout: const Duration(seconds: 30)),
    );
    return (res.data?['audio_wav_base64'] ??
            res.data?['tts_audio_base64'] ??
            res.data?['audio_base64'])
        ?.toString();
  }

  // ---------------------------------------------------------------------------
  // Offline-First Mutations & Causal Sync Queue Enqueueing (Existing Contracts)
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> updateMedicationOnlineFirst({
    required MedicationHiveModel medication,
    required List<DoseScheduleHiveModel> schedules,
    double? dailyTotalMg,
  }) async {
    if (localStandaloneMode) {
      return _local.saveMedication(
        medication: medication,
        schedules: schedules,
      );
    }
    final dosageTextAr = medication.concentrationText.isNotEmpty
        ? medication.concentrationText
        : '${medication.doseQuantityPerIntake} ${medication.dosageForm == 'TABLETS' ? 'قرص' : 'وحدة'}';
    final payload = {
      'custom_name_ar': medication.tradeNameAr,
      if (medication.tradeNameEn != null)
        'trade_name_en': medication.tradeNameEn,
      'concentration_text': medication.concentrationText,
      'dosage_text_ar': dosageTextAr,
      'dosage_form': medication.dosageForm,
      'dose_quantity_per_intake': medication.doseQuantityPerIntake,
      'frequency_label_ar': medication.frequencyLabelAr,
      'meal_timing': medication.mealTiming,
      'instructions_timing': medication.mealTiming,
      'stock_pills_remaining': medication.remainingStockUnits,
      'is_chronic_continuous': medication.isChronicContinuous,
      'is_active': medication.status == 'ACTIVE',
      'status': medication.status,
      'atc_codes': medication.atcCodes,
      if (dailyTotalMg != null) 'daily_total_mg': dailyTotalMg,
      'schedules': schedules
          .map((s) => {
                'id': s.id,
                'scheduled_time': s.scheduledLocalTime,
                'period_label_ar': s.periodLabelAr,
                'is_enabled': s.isEnabled,
                'days_of_week': const [1, 2, 3, 4, 5, 6, 7],
              })
          .toList(),
    };
    try {
      final res = await _dio.patch<Map<String, dynamic>>(
        '/api/v1/medications/${medication.id}',
        data: payload,
      );
      if (SanadHiveInitializer.isReady) {
        if (Hive.isBoxOpen(HiveBoxNames.medications)) {
          await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
              .put(medication.id, medication);
        }
        if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
          final sBox =
              Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
          final toRemove = sBox.values
              .where((s) => s.medicationId == medication.id)
              .map((s) => s.id)
              .toList();
          for (final sid in toRemove) {
            await sBox.delete(sid);
          }
          for (final s in schedules) {
            await sBox.put(s.id, s);
          }
        }
      }
      return res.data ?? const <String, dynamic>{};
    } on DioException catch (e) {
      if (e.response == null) {
        if (SanadHiveInitializer.isReady) {
          if (Hive.isBoxOpen(HiveBoxNames.medications)) {
            await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
                .put(medication.id, medication);
          }
          if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
            final sBox =
                Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
            for (final s in schedules) {
              await sBox.put(s.id, s);
            }
          }
        }
        final qm = _resolveQueueManager();
        if (qm != null) {
          await qm.enqueue(
            OfflineSyncActionHiveModel(
              actionId: _uuid.v7(),
              idempotencyKey: _uuid.v7(),
              entityType: 'MEDICATION_UPDATE',
              operation: 'UPDATE',
              payloadJson: {
                'medication_id': medication.id,
                ...payload,
              },
              clientTimestampIso: DateTime.now().toUtc().toIso8601String(),
            ),
          );
        }
        return {
          'queued_offline': true,
          'medication': {'id': medication.id},
        };
      }
      rethrow;
    }
  }

  Future<String> saveMedicationOfflineFirst({
    required MedicationHiveModel medication,
    required List<DoseScheduleHiveModel> schedules,
    double? dailyTotalMg,
  }) async {
    final createActionId = _uuid.v7();

    if (SanadHiveInitializer.isReady) {
      if (Hive.isBoxOpen(HiveBoxNames.medications)) {
        await Hive.box<MedicationHiveModel>(HiveBoxNames.medications)
            .put(medication.id, medication);
      }
      if (Hive.isBoxOpen(HiveBoxNames.doseSchedules)) {
        final schedBox =
            Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules);
        for (final s in schedules) {
          await schedBox.put(s.id, s);
        }
      }
    }

    final dosageTextAr = medication.concentrationText.isNotEmpty
        ? medication.concentrationText
        : '${medication.doseQuantityPerIntake} ${medication.dosageForm == 'TABLETS' ? 'قرص' : 'وحدة'}';
    final qm = _resolveQueueManager();
    if (qm != null) {
      await qm.enqueue(
        OfflineSyncActionHiveModel(
          actionId: createActionId,
          idempotencyKey: _uuid.v7(),
          entityType: 'MEDICATION',
          operation: 'CREATE',
          payloadJson: {
            'id': medication.id,
            'custom_name_ar': medication.tradeNameAr,
            if (medication.tradeNameEn != null)
              'trade_name_en': medication.tradeNameEn,
            'dosage_text_ar': dosageTextAr,
            'concentration_text': medication.concentrationText,
            'dosage_form': medication.dosageForm,
            'dose_quantity_per_intake': medication.doseQuantityPerIntake,
            'frequency_label_ar': medication.frequencyLabelAr,
            'meal_timing': medication.mealTiming,
            'instructions_timing': medication.mealTiming,
            'is_chronic_continuous': medication.isChronicContinuous,
            'atc_codes': medication.atcCodes,
            'candidate_atc_codes': medication.atcCodes,
            'candidate_daily_mg': dailyTotalMg ?? 0.0,
            if (dailyTotalMg != null) 'daily_total_mg': dailyTotalMg,
            'stock_pills_remaining': medication.remainingStockUnits,
            'schedules': schedules
                .map((s) => {
                      'id': s.id,
                      'scheduled_time': s.scheduledLocalTime,
                      'period_label_ar': s.periodLabelAr,
                      'days_of_week': const [1, 2, 3, 4, 5, 6, 7],
                    })
                .toList(),
          },
          clientTimestampIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    return createActionId;
  }

  Future<void> confirmDoseTakenOfflineFirst({
    required String doseLogId,
    required String medicationId,
    required String scheduleId,
    String confirmedVia = 'TOUCH_BUTTON',
    String? dependsOnActionId,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final idemKey = _uuid.v7();

    if (SanadHiveInitializer.isReady && Hive.isBoxOpen(HiveBoxNames.doseLogs)) {
      await Hive.box<DoseLogHiveModel>(HiveBoxNames.doseLogs).put(
        doseLogId,
        DoseLogHiveModel(
          id: doseLogId,
          scheduleId: scheduleId,
          medicationId: medicationId,
          status: 'TAKEN',
          takenAtIso: nowIso,
          idempotencyKey: idemKey,
          scheduledDateLocal: LocalStandaloneBackend.todayLocalDateKey(),
        ),
      );
    }

    final qm = _resolveQueueManager();
    if (qm != null) {
      await qm.enqueue(
        OfflineSyncActionHiveModel(
          actionId: _uuid.v7(),
          dependsOnActionId: dependsOnActionId,
          idempotencyKey: idemKey,
          entityType: 'DOSE_LOG',
          operation: 'CONFIRM_TAKEN',
          payloadJson: {
            'dose_log_id': doseLogId,
            'medication_id': medicationId,
            'schedule_id': scheduleId,
            'action': 'TAKEN',
            'confirmed_via': confirmedVia,
          },
          clientTimestampIso: nowIso,
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Vitals, CSS & BLE Medical Devices
  // ---------------------------------------------------------------------------
  Future<List<VitalReadingHiveModel>> fetchVitalsHistory({int limit = 50}) async {
    if (localStandaloneMode) {
      final list = await _local.fetchVitalsHistory();
      return list.take(limit).toList();
    }
    final res = await _dio.get<dynamic>(
      '/api/v1/vitals',
      queryParameters: {'limit': limit},
    );
    final rawList = _extractListPayload(res.data, const ['items', 'vitals']);
    final vitals = <VitalReadingHiveModel>[];
    for (final v in rawList) {
      vitals.add(
        VitalReadingHiveModel(
          id: (v['id'] ?? _uuid.v7()).toString(),
          recordedAtIso: (v['recorded_at'] ??
                  v['recorded_at_iso'] ??
                  DateTime.now().toUtc().toIso8601String())
              .toString(),
          systolicBp: (v['systolic_bp'] as num?)?.toInt(),
          diastolicBp: (v['diastolic_bp'] as num?)?.toInt(),
          heartRateBpm: (v['heart_rate_bpm'] as num?)?.toInt(),
          spo2Percent: (v['spo2_percent'] as num?)?.toInt(),
          temperatureCelsius: (v['temperature_celsius'] as num?)?.toDouble(),
          glucoseMgDl: (v['glucose_mg_dl'] as num?)?.toInt(),
          glucoseContext: v['glucose_context']?.toString(),
          sourceType: (v['source_type'] ?? 'MANUAL_INPUT').toString(),
        ),
      );
    }
    if (SanadHiveInitializer.isReady && Hive.isBoxOpen(HiveBoxNames.vitals)) {
      final box = Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals);
      await box.clear();
      for (final item in vitals) {
        await box.put(item.id, item);
      }
    }
    return vitals;
  }

  Future<Map<String, dynamic>> fetchClinicalStabilityAnalytics() async {
    if (localStandaloneMode) {
      return _local.computeClinicalStabilityAnalytics();
    }
    final res =
        await _dio.get<Map<String, dynamic>>('/api/v1/vitals/analytics');
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> recordVitalReadingOnlineFirst(
    VitalReadingHiveModel vital,
  ) async {
    if (localStandaloneMode) {
      return _local.recordVitalReading(vital);
    }
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/vitals',
        data: {
          'id': vital.id,
          if (vital.systolicBp != null) 'systolic_bp': vital.systolicBp,
          if (vital.diastolicBp != null) 'diastolic_bp': vital.diastolicBp,
          if (vital.heartRateBpm != null) 'heart_rate_bpm': vital.heartRateBpm,
          if (vital.spo2Percent != null) 'spo2_percent': vital.spo2Percent,
          if (vital.temperatureCelsius != null)
            'temperature_celsius': vital.temperatureCelsius,
          if (vital.glucoseMgDl != null) 'glucose_mg_dl': vital.glucoseMgDl,
          if (vital.glucoseContext != null)
            'glucose_context': vital.glucoseContext,
          'source_type': vital.sourceType,
          'recorded_at': vital.recordedAtIso,
        },
      );
      if (SanadHiveInitializer.isReady && Hive.isBoxOpen(HiveBoxNames.vitals)) {
        await Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals)
            .put(vital.id, vital);
      }
      return res.data ?? const <String, dynamic>{};
    } on DioException catch (e) {
      if (e.response == null) {
        await recordVitalReadingOfflineFirst(vital);
        return {'queued_offline': true};
      }
      rethrow;
    }
  }

  Future<void> recordVitalReadingOfflineFirst(
    VitalReadingHiveModel vital,
  ) async {
    if (SanadHiveInitializer.isReady && Hive.isBoxOpen(HiveBoxNames.vitals)) {
      await Hive.box<VitalReadingHiveModel>(HiveBoxNames.vitals)
          .put(vital.id, vital);
    }
    final qm = _resolveQueueManager();
    if (qm != null) {
      await qm.enqueue(
        OfflineSyncActionHiveModel(
          actionId: _uuid.v7(),
          idempotencyKey: _uuid.v7(),
          entityType: 'VITAL_RECORD',
          operation: 'RECORD',
          payloadJson: {
            'id': vital.id,
            'systolic_bp': vital.systolicBp,
            'diastolic_bp': vital.diastolicBp,
            'heart_rate_bpm': vital.heartRateBpm,
            'spo2_percent': vital.spo2Percent,
            'temperature_celsius': vital.temperatureCelsius,
            'glucose_mg_dl': vital.glucoseMgDl,
            'glucose_context': vital.glucoseContext,
            'source_type': vital.sourceType,
          },
          clientTimestampIso: vital.recordedAtIso,
        ),
      );
    }
  }

  Future<Map<String, dynamic>> registerBleDevice({
    required String deviceName,
    required String macAddress,
    required String gattServiceUuid,
  }) async {
    if (localStandaloneMode) {
      return _local.registerBleDevice(
        deviceName: deviceName,
        macAddress: macAddress,
        gattServiceUuid: gattServiceUuid,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/vitals/ble-devices',
      data: {
        'device_name': deviceName,
        'mac_address': macAddress,
        'gatt_service_uuid': gattServiceUuid,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> unpairBleDevice(String deviceId) async {
    if (localStandaloneMode) {
      await _local.unpairBleDevice(deviceId);
      return;
    }
    await _dio.delete<void>('/api/v1/vitals/ble-devices/$deviceId');
  }

  // ---------------------------------------------------------------------------
  // Emergency SOS REST APIs
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> triggerSos({
    required int sosLevel,
    double? latitude,
    double? longitude,
    String? addressAr,
    String triggeredVia = 'APP_BUTTON',
  }) async {
    if (localStandaloneMode) {
      return _local.triggerSos(
        sosLevel: sosLevel,
        latitude: latitude,
        longitude: longitude,
        addressAr: addressAr,
        triggeredVia: triggeredVia,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/sos/trigger',
      data: {
        'sos_level': sosLevel,
        'triggered_via': triggeredVia,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (addressAr != null && addressAr.isNotEmpty)
          'confirmed_address_ar': addressAr,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getSosIncident(String incidentId) async {
    if (localStandaloneMode) {
      return _local.getSosIncident(incidentId);
    }
    final res =
        await _dio.get<Map<String, dynamic>>('/api/v1/sos/$incidentId');
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> appendSosLocationBreadcrumb({
    required String incidentId,
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  }) async {
    if (localStandaloneMode) {
      await _local.appendSosLocation(
        incidentId: incidentId,
        latitude: latitude,
        longitude: longitude,
      );
      return;
    }
    await _dio.post<void>(
      '/api/v1/sos/$incidentId/location',
      data: {
        'latitude': latitude,
        'longitude': longitude,
        if (accuracyMeters != null) 'accuracy_meters': accuracyMeters,
      },
    );
  }

  Future<void> acknowledgeSosIncident(String incidentId) async {
    if (localStandaloneMode) {
      await _local.updateSosStatus(incidentId, 'ACKNOWLEDGED');
      return;
    }
    await _dio.post<void>('/api/v1/sos/$incidentId/acknowledge');
  }

  Future<void> resolveSosIncident(String incidentId) async {
    if (localStandaloneMode) {
      await _local.updateSosStatus(incidentId, 'RESOLVED');
      return;
    }
    await _dio.post<void>('/api/v1/sos/$incidentId/resolve');
  }

  Future<void> cancelSosFalseAlarm(String incidentId) async {
    if (localStandaloneMode) {
      await _local.updateSosStatus(incidentId, 'CANCELLED');
      return;
    }
    await _dio.post<void>('/api/v1/sos/$incidentId/cancel');
  }

  // ---------------------------------------------------------------------------
  // Care Circle, QR Invites, Chat, Routine, Pharmacy, Directory & Doctor Portal
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchCareCircleMemberMaps({
    bool updateHiveCache = false,
  }) async {
    if (localStandaloneMode) {
      final rawList = await _local.fetchCareCircleMemberMaps();
      if (updateHiveCache) {
        await _cacheCareCircleMembers(rawList);
      }
      return rawList;
    }
    final res = await _dio.get<dynamic>('/api/v1/care-circle/members');
    final rawList = _extractListPayload(res.data, const ['members', 'items']);
    if (updateHiveCache) {
      await _cacheCareCircleMembers(rawList);
    }
    return rawList;
  }

  Future<void> _cacheCareCircleMembers(
    List<Map<String, dynamic>> rawList,
  ) async {
    if (!SanadHiveInitializer.isReady ||
        !Hive.isBoxOpen(HiveBoxNames.careCircle)) {
      return;
    }
    final box = Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle);
    await box.clear();
    for (final m in rawList) {
      final item = CareMemberHiveModel(
        id: (m['link_id'] ?? m['id'] ?? '').toString(),
        publicCode: (m['public_sanad_code'] ?? '').toString(),
        fullNameAr:
            (m['member_name_ar'] ?? m['full_name_ar'] ?? '').toString(),
        role: (m['role'] ?? m['member_role'] ?? 'CAREGIVER').toString(),
        subtitleAr: (m['kinship_with_patient'] ??
                m['specialty_title'] ??
                m['phone_e164'] ??
                '')
            .toString(),
        phone: (m['phone_e164'] ?? '').toString(),
        canReceiveMedAlerts: m['can_receive_med_alerts'] as bool? ?? true,
        canViewDailyVitals: m['can_view_daily_vitals'] as bool? ?? true,
        canReceiveSosAlerts: m['can_receive_sos_alerts'] as bool? ?? true,
        canEditMedSchedule: m['can_edit_med_schedule'] as bool? ?? false,
      );
      await box.put(item.id, item);
    }
  }

  Future<List<CareMemberHiveModel>> fetchCareCircleMembers() async {
    final rawList = await fetchCareCircleMemberMaps(updateHiveCache: true);
    final members = <CareMemberHiveModel>[];
    for (final m in rawList) {
      members.add(
        CareMemberHiveModel(
          id: (m['link_id'] ?? m['id'] ?? '').toString(),
          publicCode: (m['public_sanad_code'] ?? '').toString(),
          fullNameAr:
              (m['member_name_ar'] ?? m['full_name_ar'] ?? '').toString(),
          role: (m['role'] ?? m['member_role'] ?? 'CAREGIVER').toString(),
          subtitleAr: (m['kinship_with_patient'] ??
                  m['specialty_title'] ??
                  m['phone_e164'] ??
                  '')
              .toString(),
          phone: (m['phone_e164'] ?? '').toString(),
          canReceiveMedAlerts: m['can_receive_med_alerts'] as bool? ?? true,
          canViewDailyVitals: m['can_view_daily_vitals'] as bool? ?? true,
          canReceiveSosAlerts: m['can_receive_sos_alerts'] as bool? ?? true,
          canEditMedSchedule: m['can_edit_med_schedule'] as bool? ?? false,
        ),
      );
    }
    return members;
  }

  Future<List<Map<String, dynamic>>> fetchLinkedPatientsForMember() async {
    if (localStandaloneMode) {
      return _local.fetchLinkedPatients();
    }
    final res = await _dio.get<dynamic>('/api/v1/care-circle/patients');
    return _extractListPayload(res.data, const ['patients', 'items']);
  }

  Future<Map<String, dynamic>> generateCareCircleQrToken({
    int ttlSeconds = 300,
  }) async {
    if (localStandaloneMode) {
      return _local.generateCareCircleQrToken();
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/care-circle/qr-token',
      data: {'ttl_seconds': ttlSeconds},
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> joinCareCircle({
    String? qrToken,
    String? publicSanadCode,
    String? kinshipWithPatient,
  }) async {
    if (localStandaloneMode) {
      return _local.joinCareCircle(
        qrToken: qrToken,
        publicSanadCode: publicSanadCode,
        kinshipWithPatient: kinshipWithPatient,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/care-circle/join',
      data: {
        if (qrToken != null && qrToken.isNotEmpty) 'qr_token': qrToken.trim(),
        if (publicSanadCode != null && publicSanadCode.isNotEmpty)
          'public_sanad_code': publicSanadCode.trim(),
        if (kinshipWithPatient != null && kinshipWithPatient.isNotEmpty)
          'kinship_with_patient': kinshipWithPatient.trim(),
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> updateCareCirclePermissions({
    required String linkId,
    required Map<String, bool> permissions,
  }) async {
    if (localStandaloneMode) {
      await _local.updateCareCirclePermissions(linkId, permissions);
      return;
    }
    await _dio.patch<void>(
      '/api/v1/care-circle/links/$linkId',
      data: permissions,
    );
  }

  Future<void> revokeCareCircleLink(String linkId) async {
    if (localStandaloneMode) {
      await _local.revokeCareCircleLink(linkId);
      if (SanadHiveInitializer.isReady &&
          Hive.isBoxOpen(HiveBoxNames.careCircle)) {
        await Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle)
            .delete(linkId);
      }
      return;
    }
    await _dio.delete<void>('/api/v1/care-circle/links/$linkId');
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.careCircle)) {
      await Hive.box<CareMemberHiveModel>(HiveBoxNames.careCircle).delete(linkId);
    }
  }

  Future<List<Map<String, dynamic>>> fetchChatRooms() async {
    if (localStandaloneMode) {
      return _local.fetchChatRooms();
    }
    final res = await _dio.get<dynamic>('/api/v1/chat/rooms');
    return _extractListPayload(res.data, const ['rooms', 'items']);
  }

  Future<Map<String, dynamic>> createOrGetChatRoom({
    required String participantId,
    String? participantRole,
  }) async {
    if (localStandaloneMode) {
      return _local.createOrGetChatRoom(
        participantId: participantId,
        participantRole: participantRole,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/chat/rooms',
      data: {
        'participant_id': participantId,
        if (participantRole != null) 'participant_role': participantRole,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<ChatMessageHiveModel>> fetchChatMessages(
    String roomId, {
    String? myUserId,
  }) async {
    if (localStandaloneMode) {
      return _local.fetchChatMessages(roomId);
    }
    final res = await _dio.get<dynamic>('/api/v1/chat/rooms/$roomId/messages');
    final rawList = _extractListPayload(res.data, const ['messages', 'items']);
    final msgs = <ChatMessageHiveModel>[];
    for (final m in rawList) {
      final senderId = (m['sender_user_id'] ?? m['sender_id'] ?? '').toString();
      msgs.add(
        ChatMessageHiveModel(
          id: (m['id'] ?? _uuid.v7()).toString(),
          roomId: roomId,
          senderId: senderId,
          contentText: (m['content_text'] ?? '').toString(),
          createdAtIso: (m['created_at'] ??
                  m['created_at_iso'] ??
                  DateTime.now().toUtc().toIso8601String())
              .toString(),
          isOutgoing: myUserId != null && senderId == myUserId,
        ),
      );
    }
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
      final box = Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages);
      for (final msg in msgs) {
        await box.put(msg.id, msg);
      }
    }
    return msgs;
  }

  Future<Map<String, dynamic>> sendChatMessage({
    required String roomId,
    required String contentText,
    String messageType = 'TEXT',
    File? attachmentFile,
  }) async {
    if (localStandaloneMode) {
      return _local.sendChatMessage(
        roomId: roomId,
        contentText: contentText,
        senderId: loadCachedUserProfile()?.id ?? 'local_user',
      );
    }
    String? mediaBase64;
    if (attachmentFile != null && await attachmentFile.exists()) {
      mediaBase64 = base64Encode(await attachmentFile.readAsBytes());
    }
    final idemKey = _uuid.v7();
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/chat/rooms/$roomId/messages',
      data: {
        'content_text': contentText,
        'message_type': messageType,
        'idempotency_key': idemKey,
        if (mediaBase64 != null) 'media_base64': mediaBase64,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<DailyRoutineHabitHiveModel> fetchTodayRoutineChecklist() async {
    if (localStandaloneMode) {
      return _local.fetchTodayRoutineChecklist();
    }
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/routine/today');
    final data = res.data ?? const <String, dynamic>{};
    final todayKey = (data['routine_date_local'] ??
            DateTime.now().toIso8601String().substring(0, 10))
        .toString();
    final habits = (data['habits'] as Map?)?.cast<String, dynamic>() ?? data;
    final model = DailyRoutineHabitHiveModel(
      routineDateLocal: todayKey,
      waterCompleted: habits['water_completed'] as bool? ??
          habits['WATER'] as bool? ??
          false,
      movementCompleted: habits['movement_completed'] as bool? ??
          habits['MOVEMENT'] as bool? ??
          false,
      restCompleted: habits['rest_completed'] as bool? ??
          habits['REST'] as bool? ??
          false,
    );
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      await Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine)
          .put(todayKey, model);
    }
    return model;
  }

  Future<void> logRoutineHabit({
    required String habitType,
    required bool completed,
  }) async {
    final todayKey = DateTime.now().toIso8601String().substring(0, 10);
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.dailyRoutine)) {
      final box =
          Hive.box<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine);
      final current = box.get(todayKey) ??
          DailyRoutineHabitHiveModel(routineDateLocal: todayKey);
      await box.put(
        todayKey,
        DailyRoutineHabitHiveModel(
          routineDateLocal: todayKey,
          waterCompleted:
              habitType == 'WATER' ? completed : current.waterCompleted,
          movementCompleted:
              habitType == 'MOVEMENT' ? completed : current.movementCompleted,
          restCompleted: habitType == 'REST' ? completed : current.restCompleted,
        ),
      );
    }
    if (localStandaloneMode) return;
    final habitField = switch (habitType.trim().toUpperCase()) {
      'WATER' => 'water_completed',
      'MOVEMENT' => 'movement_completed',
      'REST' => 'rest_completed',
      _ => '${habitType.trim().toLowerCase()}_completed',
    };
    await _dio.post<void>(
      '/api/v1/routine/logs',
      data: {
        habitField: completed,
        'routine_date_local': todayKey,
      },
    );
  }

  Future<List<Map<String, dynamic>>> fetchApprovedDoctorsDirectory() async {
    if (localStandaloneMode) {
      return _local.fetchApprovedDoctorsDirectory();
    }
    final res = await _dio.get<dynamic>('/api/v1/doctors/directory');
    return _extractListPayload(res.data, const ['doctors', 'items']);
  }

  Future<List<Map<String, dynamic>>> fetchApprovedPharmaciesDirectory() async {
    if (localStandaloneMode) {
      return _local.fetchApprovedPharmaciesDirectory();
    }
    final res = await _dio.get<dynamic>('/api/v1/pharmacy/directory');
    return _extractListPayload(res.data, const ['pharmacies', 'items']);
  }

  Future<Map<String, dynamic>> createPharmacyRefillOrder({
    required String medicationId,
    required String medicationNameAr,
    required String pharmacyId,
    int requestedQuantityBoxes = 1,
    String? pharmacyNoteAr,
  }) async {
    if (localStandaloneMode) {
      return _local.createPharmacyRefillOrder(
        medicationId: medicationId,
        medicationNameAr: medicationNameAr,
        pharmacyId: pharmacyId,
        requestedQuantityBoxes: requestedQuantityBoxes,
        pharmacyNoteAr: pharmacyNoteAr,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/pharmacy/orders',
      data: {
        'medication_id': medicationId,
        'medication_name_ar': medicationNameAr,
        'pharmacy_id': pharmacyId,
        'requested_quantity_boxes': requestedQuantityBoxes,
        if (pharmacyNoteAr != null && pharmacyNoteAr.isNotEmpty)
          'pharmacy_note_ar': pharmacyNoteAr,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchPharmacyRefillOrders() async {
    if (localStandaloneMode) {
      return _local.fetchPharmacyRefillOrders();
    }
    final res = await _dio.get<dynamic>('/api/v1/pharmacy/orders');
    return _extractListPayload(res.data, const ['orders', 'items']);
  }

  Future<List<Map<String, dynamic>>> fetchAppointments() async {
    if (localStandaloneMode) {
      return _local.fetchAppointments();
    }
    final res = await _dio.get<dynamic>('/api/v1/appointments');
    return _extractListPayload(res.data, const ['appointments', 'items']);
  }

  Future<Map<String, dynamic>> bookAppointment({
    required String doctorId,
    required String scheduledStartUtcIso,
    String visitMode = 'CLINIC_VISIT',
    String appointmentTypeAr = 'متابعة دورية',
    String? accompanyingCaregiverName,
    int durationMinutes = 30,
  }) async {
    if (localStandaloneMode) {
      return _local.bookAppointment(
        doctorId: doctorId,
        scheduledStartUtcIso: scheduledStartUtcIso,
        visitMode: visitMode,
        appointmentTypeAr: appointmentTypeAr,
        accompanyingCaregiverName: accompanyingCaregiverName,
        durationMinutes: durationMinutes,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/appointments',
      data: {
        'doctor_id': doctorId,
        'scheduled_start_utc': scheduledStartUtcIso,
        'visit_mode': visitMode,
        'appointment_type_ar': appointmentTypeAr,
        'duration_minutes': durationMinutes,
        if (accompanyingCaregiverName != null &&
            accompanyingCaregiverName.isNotEmpty)
          'accompanying_caregiver_name': accompanyingCaregiverName,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> updateAppointmentStatus({
    required String appointmentId,
    required String status,
  }) async {
    if (localStandaloneMode) {
      await _local.updateAppointmentStatus(appointmentId, status);
      return;
    }
    await _dio.patch<void>(
      '/api/v1/appointments/$appointmentId',
      data: {'status': status},
    );
  }

  Future<List<DoctorNoteHiveModel>> fetchDoctorNotes() async {
    if (localStandaloneMode) {
      return _local.fetchDoctorNotes();
    }
    final res = await _dio.get<dynamic>('/api/v1/doctor-notes');
    final rawList = _extractListPayload(res.data, const ['notes', 'items']);
    final notes = <DoctorNoteHiveModel>[];
    for (final n in rawList) {
      notes.add(
        DoctorNoteHiveModel(
          id: (n['id'] ?? _uuid.v7()).toString(),
          authorNameAr:
              (n['doctor_name_ar'] ?? n['author_name_ar'] ?? 'الطبيب المعالج')
                  .toString(),
          noteTextAr:
              (n['note_text_ar'] ?? n['plan_recommendations_ar'] ?? '')
                  .toString(),
          createdAtIso: (n['created_at'] ??
                  n['created_at_iso'] ??
                  DateTime.now().toUtc().toIso8601String())
              .toString(),
        ),
      );
    }
    if (SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.doctorNotes)) {
      final box = Hive.box<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes);
      await box.clear();
      for (final note in notes) {
        await box.put(note.id, note);
      }
    }
    return notes;
  }

  Future<Map<String, dynamic>> createDoctorNote({
    required String noteTextAr,
    String? assessmentAr,
    bool isPinnedClinicalRecommendation = false,
  }) async {
    if (localStandaloneMode) {
      return _local.createDoctorNote(
        noteTextAr: noteTextAr,
        authorNameAr: loadCachedUserProfile()?.fullName ?? 'الطبيب المعالج',
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/doctor-notes',
      data: {
        'note_text_ar': noteTextAr,
        if (assessmentAr != null) 'assessment_ar': assessmentAr,
        'is_pinned_clinical_recommendation': isPinnedClinicalRecommendation,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchAttachments() async {
    if (localStandaloneMode) {
      return _local.fetchAttachments();
    }
    final res = await _dio.get<dynamic>('/api/v1/attachments');
    return _extractListPayload(res.data, const ['attachments', 'items']);
  }

  Future<Map<String, dynamic>> uploadMedicalAttachment({
    required File file,
    required String titleAr,
    String category = 'LAB_REPORT',
  }) async {
    if (localStandaloneMode) {
      return _local.uploadMedicalAttachment(
        file: file,
        titleAr: titleAr,
        category: category,
      );
    }
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.uri.pathSegments.last,
      ),
      'title_ar': titleAr,
      'category': category,
    });
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/attachments',
      data: form,
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchNotifications() async {
    if (localStandaloneMode) {
      return _local.fetchNotifications();
    }
    final res = await _dio.get<dynamic>('/api/v1/notifications');
    return _extractListPayload(res.data, const ['notifications', 'items']);
  }

  Future<void> markNotificationRead(String notificationId) async {
    if (localStandaloneMode) {
      await _local.markNotificationRead(notificationId);
      return;
    }
    await _dio.patch<void>('/api/v1/notifications/$notificationId/read');
  }

  Future<Map<String, dynamic>> submitSupportTicket({
    required String subjectAr,
    required String descriptionAr,
    String ticketType = 'TECHNICAL',
  }) async {
    if (localStandaloneMode) {
      return _local.submitSupportTicket(
        subjectAr: subjectAr,
        descriptionAr: descriptionAr,
        ticketType: ticketType,
      );
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/support/tickets',
      data: {
        'subject_ar': subjectAr,
        'description_ar': descriptionAr,
        'ticket_type': ticketType,
      },
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchSupportTickets() async {
    if (localStandaloneMode) {
      return _local.fetchSupportTickets();
    }
    final res = await _dio.get<dynamic>('/api/v1/support/tickets');
    return _extractListPayload(res.data, const ['tickets', 'items']);
  }

  Future<Map<String, dynamic>> getDoctorClinicSettings() async {
    if (localStandaloneMode) {
      return _local.getDoctorClinicSettings();
    }
    final res = await _dio
        .get<Map<String, dynamic>>('/api/v1/doctors/me/clinic-settings');
    return res.data ?? const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateDoctorClinicSettings(
    Map<String, dynamic> patch,
  ) async {
    if (localStandaloneMode) {
      return _local.updateDoctorClinicSettings(patch);
    }
    final res = await _dio.patch<Map<String, dynamic>>(
      '/api/v1/doctors/me/clinic-settings',
      data: patch,
    );
    return res.data ?? const <String, dynamic>{};
  }

  Future<void> flushSyncQueue({String deviceId = 'sanad-mobile-client'}) async {
    if (localStandaloneMode) return;
    final qm = _resolveQueueManager();
    if (qm != null) {
      try {
        await qm.flushPendingQueue(deviceId);
      } catch (_) {}
    }
  }

  Future<void> clearAllSessionCaches({bool destroyEncryptionKey = false}) async {
    _cachedQueueManager = null;
    if (localStandaloneMode && !destroyEncryptionKey) {
      await _local.snapshotCurrentUserBeforeLogout(loadCachedUserProfile()?.id);
    }
    try {
      await _secureStorage.delete(key: _accessTokenKey);
      await _secureStorage.delete(key: _refreshTokenKey);
      await _secureStorage.delete(key: _activePatientIdKey);
    } catch (_) {}
    await SanadHiveInitializer.clearAllSensitiveUserData(
      destroyEncryptionKey: destroyEncryptionKey,
    );
  }
}
