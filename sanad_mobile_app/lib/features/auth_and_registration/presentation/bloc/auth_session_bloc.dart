import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/firebase_client_service.dart';
import '../../../../core/services/hardware_biometric_channel.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../../../core/storage/hive/hive_initializer.dart';

enum SanadUserRole { patient, caregiver, doctor }

sealed class AuthSessionEvent extends Equatable {
  const AuthSessionEvent();
  @override
  List<Object?> get props => [];
}

class AuthSessionRestoreRequested extends AuthSessionEvent {
  const AuthSessionRestoreRequested();
}

class AuthRoleSelected extends AuthSessionEvent {
  final SanadUserRole role;
  const AuthRoleSelected(this.role);
  @override
  List<Object?> get props => [role];
}

class AuthLoginSubmitted extends AuthSessionEvent {
  final String identifier;
  final String password;
  final bool rememberMe;
  const AuthLoginSubmitted({
    required this.identifier,
    required this.password,
    this.rememberMe = true,
  });
  @override
  List<Object?> get props => [identifier, password, rememberMe];
}

class AuthBiometricLoginRequested extends AuthSessionEvent {
  final String? identifierHint;
  const AuthBiometricLoginRequested({this.identifierHint});
  @override
  List<Object?> get props => [identifierHint];
}

class AuthBiometricEnrollmentRequested extends AuthSessionEvent {
  const AuthBiometricEnrollmentRequested();
}

class AuthBiometricUnenrollRequested extends AuthSessionEvent {
  const AuthBiometricUnenrollRequested();
}

class AuthUserProfileSynced extends AuthSessionEvent {
  final String fullNameAr;
  final String? phoneE164;
  const AuthUserProfileSynced({required this.fullNameAr, this.phoneE164});
  @override
  List<Object?> get props => [fullNameAr, phoneE164];
}

class AuthRegistrationSubmitted extends AuthSessionEvent {
  final SanadUserRole role;
  final String fullName;
  final String contactIdentifier;
  final String? email;
  final String password;
  final String? confirmPassword;
  final int ageYears;
  final String gender;
  final String? bloodType;
  final String? addressAr;
  final List<String> chronicConditionsAr;
  final String? caregiverType;
  final String? kinship;
  final String? specialty;
  final String? university;
  final String? hospitalName;
  final String? licenseNumber;
  final String? uploadedDocumentName;
  final String? certificateFilePath;

  const AuthRegistrationSubmitted({
    required this.role,
    required this.fullName,
    required this.contactIdentifier,
    this.email,
    required this.password,
    this.confirmPassword,
    required this.ageYears,
    required this.gender,
    this.bloodType,
    this.addressAr,
    this.chronicConditionsAr = const [],
    this.caregiverType,
    this.kinship,
    this.specialty,
    this.university,
    this.hospitalName,
    this.licenseNumber,
    this.uploadedDocumentName,
    this.certificateFilePath,
  });

  @override
  List<Object?> get props => [
        role,
        fullName,
        contactIdentifier,
        email,
        ageYears,
        gender,
        bloodType,
        addressAr,
        chronicConditionsAr,
        caregiverType,
        kinship,
        specialty,
        university,
        hospitalName,
        licenseNumber,
        uploadedDocumentName,
        certificateFilePath,
      ];
}

class AuthOtpCompleted extends AuthSessionEvent {
  final SanadUserRole? roleOverride;
  final String? userFullName;
  const AuthOtpCompleted({this.roleOverride, this.userFullName});
  @override
  List<Object?> get props => [roleOverride, userFullName];
}

class AuthLogoutRequested extends AuthSessionEvent {
  const AuthLogoutRequested();
}

class AuthAccountPiiErasureRequested extends AuthSessionEvent {
  const AuthAccountPiiErasureRequested();
}

enum AuthStatus {
  unauthenticated,
  submitting,
  otpVerificationPending,
  doctorPendingAudit,
  authenticated,
  failure,
}

class AuthSessionState extends Equatable {
  final AuthStatus status;
  final SanadUserRole selectedRole;
  final String? userId;
  final String? publicSanadCode;
  final String? userFullName;
  final String? userPhoneE164;
  final String? maskedDestination;
  final String? pendingOtpUserId;
  final bool usesFirebasePhoneOtp;
  final bool biometricEnrolled;
  final String? errorMessageAr;

  const AuthSessionState({
    this.status = AuthStatus.unauthenticated,
    this.selectedRole = SanadUserRole.patient,
    this.userId,
    this.publicSanadCode,
    this.userFullName,
    this.userPhoneE164,
    this.maskedDestination,
    this.pendingOtpUserId,
    this.usesFirebasePhoneOtp = false,
    this.biometricEnrolled = false,
    this.errorMessageAr,
  });

  AuthSessionState copyWith({
    AuthStatus? status,
    SanadUserRole? selectedRole,
    String? userId,
    String? publicSanadCode,
    String? userFullName,
    String? userPhoneE164,
    String? maskedDestination,
    String? pendingOtpUserId,
    bool? usesFirebasePhoneOtp,
    bool? biometricEnrolled,
    String? errorMessageAr,
  }) {
    return AuthSessionState(
      status: status ?? this.status,
      selectedRole: selectedRole ?? this.selectedRole,
      userId: userId ?? this.userId,
      publicSanadCode: publicSanadCode ?? this.publicSanadCode,
      userFullName: userFullName ?? this.userFullName,
      userPhoneE164: userPhoneE164 ?? this.userPhoneE164,
      maskedDestination: maskedDestination ?? this.maskedDestination,
      pendingOtpUserId: pendingOtpUserId ?? this.pendingOtpUserId,
      usesFirebasePhoneOtp: usesFirebasePhoneOtp ?? this.usesFirebasePhoneOtp,
      biometricEnrolled: biometricEnrolled ?? this.biometricEnrolled,
      errorMessageAr: errorMessageAr,
    );
  }

  @override
  List<Object?> get props => [
        status,
        selectedRole,
        userId,
        publicSanadCode,
        userFullName,
        userPhoneE164,
        maskedDestination,
        pendingOtpUserId,
        usesFirebasePhoneOtp,
        biometricEnrolled,
        errorMessageAr,
      ];
}

/// [Bloc 04] AuthSessionBloc — Covers Screens 20, 19, 18, 1, 33, 42 (`droppable()`).
/// Connects directly to PostgreSQL backend auth + Firebase Phone OTP + hardware ECDSA P-256 biometrics.
class AuthSessionBloc extends Bloc<AuthSessionEvent, AuthSessionState> {
  static const _lastBioUserIdKey = 'sanad_last_biometric_user_id';
  static const _lastBioIdentifierKey = 'sanad_last_biometric_identifier';
  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  AuthSessionBloc() : super(const AuthSessionState()) {
    on<AuthSessionRestoreRequested>(_onRestoreRequested, transformer: droppable());
    on<AuthRoleSelected>(_onRoleSelected);
    on<AuthLoginSubmitted>(_onLoginSubmitted, transformer: droppable());
    on<AuthBiometricLoginRequested>(_onBiometricRequested, transformer: droppable());
    on<AuthBiometricEnrollmentRequested>(_onBiometricEnrollRequested, transformer: droppable());
    on<AuthBiometricUnenrollRequested>(_onBiometricUnenrollRequested);
    on<AuthUserProfileSynced>(_onUserProfileSynced);
    on<AuthRegistrationSubmitted>(_onRegistrationSubmitted, transformer: droppable());
    on<AuthOtpCompleted>(_onOtpCompleted);
    on<AuthLogoutRequested>(_onLogoutRequested);
    on<AuthAccountPiiErasureRequested>(_onEraseAccountPii, transformer: droppable());
  }

  static SanadUserRole _parseRole(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'DOCTOR':
        return SanadUserRole.doctor;
      case 'CAREGIVER':
        return SanadUserRole.caregiver;
      default:
        return SanadUserRole.patient;
    }
  }

  static String _asciiDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternArabic = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final aIdx = arabicIndic.indexOf(ch);
      if (aIdx >= 0) {
        buf.write(aIdx);
        continue;
      }
      final eIdx = easternArabic.indexOf(ch);
      if (eIdx >= 0) {
        buf.write(eIdx);
        continue;
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  static String normalizeEgyptPhoneE164(String raw) {
    final trimmed = _asciiDigits(raw).trim();
    if (trimmed.contains('@')) return trimmed;
    var digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    }
    // Handle common mistake where users enter "+20 01X XXXX XXXX" -> strip extra 0 after 20
    if (digits.startsWith('2001') && digits.length == 13) {
      digits = '20${digits.substring(3)}';
    }
    if (digits.startsWith('20') && digits.length == 12) return '+$digits';
    if (digits.startsWith('01') && digits.length == 11) {
      return '+20${digits.substring(1)}';
    }
    if (digits.startsWith('1') && digits.length == 10) return '+20$digits';
    return trimmed.startsWith('+') ? '+$digits' : '+$digits';
  }

  static String _maskContact(String raw) {
    final trimmed = raw.trim();
    if (trimmed.contains('@')) {
      final parts = trimmed.split('@');
      final head = parts.first.length >= 2 ? parts.first.substring(0, 2) : 'u';
      return '$head***@${parts.last}';
    }
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      final last4 = digits.substring(digits.length - 4);
      return '+20 1* *** $last4';
    }
    return trimmed;
  }

  String _extractDioErrorAr(Object e, String fallbackAr) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map) {
        final detail = data['detail'] ?? data['message_ar'] ?? data['message'];
        if (detail != null && detail.toString().trim().isNotEmpty) {
          return detail.toString();
        }
      }
      if (e.response == null) {
        return 'تعذر إتمام العملية حالياً. تحقق من البيانات وحاول مرة أخرى.';
      }
    }
    return fallbackAr;
  }

  Future<void> _onRestoreRequested(
    AuthSessionRestoreRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    final tokens = await repo.readStoredTokens();
    final bioFlag = await _secureStorage.read(key: _lastBioUserIdKey);

    if (tokens.accessToken == null || tokens.accessToken!.isEmpty) {
      if (bioFlag != null && bioFlag.isNotEmpty) {
        emit(state.copyWith(biometricEnrolled: true));
      }
      return;
    }

    SanadServiceLocator.currentJwtAccessToken = tokens.accessToken;
    SanadServiceLocator.currentRefreshToken = tokens.refreshToken;
    SanadServiceLocator.currentActivePatientId = tokens.activePatientId;

    UserProfileHiveModel? profile;
    try {
      profile = await repo.fetchMyProfile();
    } catch (_) {
      profile = repo.loadCachedUserProfile();
    }
    if (profile == null || profile.id.isEmpty) return;

    final role = _parseRole(profile.role);
    final isPendingDoctor =
        role == SanadUserRole.doctor && profile.verificationStatus != 'APPROVED';

    SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
    if (sl.isRegistered<FirebaseClientService>()) {
      await sl<FirebaseClientService>().syncFcmTokenWithBackend();
    }

    emit(state.copyWith(
      status: isPendingDoctor ? AuthStatus.doctorPendingAudit : AuthStatus.authenticated,
      selectedRole: role,
      userId: profile.id,
      publicSanadCode: profile.publicSanadCode,
      userFullName: profile.fullName,
      userPhoneE164: profile.phoneNumber,
      biometricEnrolled: bioFlag != null && bioFlag.isNotEmpty,
    ));
  }

  void _onRoleSelected(
    AuthRoleSelected event,
    Emitter<AuthSessionState> emit,
  ) {
    emit(state.copyWith(selectedRole: event.role));
  }

  Future<void> _onLoginSubmitted(
    AuthLoginSubmitted event,
    Emitter<AuthSessionState> emit,
  ) async {
    final id = event.identifier.trim();
    if (id.isEmpty || event.password.length < 6) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr:
            'يرجى إدخال رقم الهاتف أو البريد الإلكتروني وكلمة مرور صحيحة (6 أحرف على الأقل).',
      ));
      return;
    }
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    emit(state.copyWith(status: AuthStatus.submitting));

    try {
      final repo = sl<SanadOfflineFirstRepository>();
      final normalized = id.contains('@') ||
              id.toUpperCase().startsWith('SND-') ||
              id.toUpperCase().startsWith('DOC-') ||
              id.toUpperCase().startsWith('PHM-')
          ? id
          : normalizeEgyptPhoneE164(id);
      final data = await repo.loginWithPassword(
        identifier: normalized,
        password: event.password,
        persistLocally: event.rememberMe,
      );

      final userMap = (data['user'] as Map?)?.cast<String, dynamic>() ?? const {};
      final role = _parseRole(userMap['role']?.toString());
      final verificationStatus =
          (userMap['verification_status'] ?? 'APPROVED').toString().toUpperCase();
      final userId = (userMap['id'] ?? '').toString();
      final fullName =
          (userMap['full_name_ar'] ?? userMap['full_name'] ?? '').toString();
      final phone = (userMap['phone_e164'] ?? normalized).toString();
      final publicCode = (userMap['public_sanad_code'] ?? '').toString();

      if (!(role == SanadUserRole.doctor && verificationStatus != 'APPROVED')) {
        await _secureStorage.write(
          key: _lastBioIdentifierKey,
          value: normalized,
        );
      }

      if (data['requires_otp'] == true || data['otp_verified'] == false) {
        emit(state.copyWith(
          status: AuthStatus.otpVerificationPending,
          selectedRole: role,
          userId: userId,
          pendingOtpUserId: userId,
          userFullName: fullName,
          userPhoneE164: phone,
          maskedDestination: _maskContact(phone),
        ));
        return;
      }

      if (role == SanadUserRole.doctor && verificationStatus != 'APPROVED') {
        emit(state.copyWith(
          status: AuthStatus.doctorPendingAudit,
          selectedRole: SanadUserRole.doctor,
          userId: userId,
          publicSanadCode: publicCode,
          userFullName: fullName,
          userPhoneE164: phone,
        ));
        return;
      }

      SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
      if (sl.isRegistered<FirebaseClientService>()) {
        await sl<FirebaseClientService>().syncFcmTokenWithBackend();
      }
      await _autoEnrollBiometricKeyIfPossible(userId, repo);
      final bioUserId = await _secureStorage.read(key: _lastBioUserIdKey);

      emit(state.copyWith(
        status: AuthStatus.authenticated,
        selectedRole: role,
        userId: userId,
        publicSanadCode: publicCode,
        userFullName: fullName,
        userPhoneE164: phone,
        biometricEnrolled: bioUserId != null && bioUserId == userId,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: _extractDioErrorAr(
          e,
          'بيانات الدخول غير صحيحة أو الحساب غير مفعل.',
        ),
      ));
    }
  }

  Future<void> _autoEnrollBiometricKeyIfPossible(
    String userId,
    SanadOfflineFirstRepository repo,
  ) async {
    if (!sl.isRegistered<HardwareBiometricAndSosChannel>()) return;
    try {
      final bio = sl<HardwareBiometricAndSosChannel>();
      if (!await bio.isHardwareBiometricAvailable()) return;
      final existingUserId = await _secureStorage.read(key: _lastBioUserIdKey);
      if (existingUserId == userId) return;
      final enrolled = await bio.enrollBiometricPublicKey();
      final spki = enrolled['public_key_spki_base64'] ?? '';
      if (spki.isNotEmpty) {
        await repo.enrollBiometricPublicKey(publicKeySpkiBase64: spki);
        await _secureStorage.write(key: _lastBioUserIdKey, value: userId);
      }
    } catch (_) {}
  }

  Future<void> _onBiometricEnrollRequested(
    AuthBiometricEnrollmentRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    if (!sl.isRegistered<HardwareBiometricAndSosChannel>() ||
        !sl.isRegistered<SanadOfflineFirstRepository>() ||
        state.userId == null) {
      return;
    }
    try {
      final bio = sl<HardwareBiometricAndSosChannel>();
      if (!await bio.isHardwareBiometricAvailable()) {
        emit(state.copyWith(
          errorMessageAr: 'البصمة الحيوية غير مفعلة في إعدادات الهاتف.',
        ));
        return;
      }
      final enrolled = await bio.enrollBiometricPublicKey();
      final spki = enrolled['public_key_spki_base64'] ?? '';
      if (spki.isNotEmpty) {
        await sl<SanadOfflineFirstRepository>().enrollBiometricPublicKey(
          publicKeySpkiBase64: spki,
        );
        await _secureStorage.write(key: _lastBioUserIdKey, value: state.userId!);
        emit(state.copyWith(biometricEnrolled: true));
      }
    } catch (e) {
      emit(state.copyWith(
        errorMessageAr: _extractDioErrorAr(e, 'تعذر تفعيل البصمة الحيوية.'),
      ));
    }
  }

  Future<void> _onBiometricUnenrollRequested(
    AuthBiometricUnenrollRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    try {
      await _secureStorage.delete(key: _lastBioUserIdKey);
      await _secureStorage.delete(key: _lastBioIdentifierKey);
    } catch (_) {}
    emit(state.copyWith(biometricEnrolled: false));
  }

  void _onUserProfileSynced(
    AuthUserProfileSynced event,
    Emitter<AuthSessionState> emit,
  ) {
    emit(state.copyWith(
      userFullName: event.fullNameAr,
      userPhoneE164: event.phoneE164,
    ));
  }

  Future<void> _onBiometricRequested(
    AuthBiometricLoginRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    if (!sl.isRegistered<HardwareBiometricAndSosChannel>() ||
        !sl.isRegistered<SanadOfflineFirstRepository>()) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: 'البصمة الحيوية غير متوفرة على هذا الجهاز حالياً.',
      ));
      return;
    }
    final channel = sl<HardwareBiometricAndSosChannel>();
    final supported = await channel.isHardwareBiometricAvailable();
    if (!supported) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr:
            'يرجى تفعيل البصمة أو قفل الشاشة في إعدادات الجهاز أو تسجيل الدخول بكلمة المرور.',
      ));
      return;
    }

    final savedUserId = await _secureStorage.read(key: _lastBioUserIdKey);
    final savedIdentifier =
        event.identifierHint ?? await _secureStorage.read(key: _lastBioIdentifierKey);
    if ((savedUserId == null || savedUserId.isEmpty) &&
        (savedIdentifier == null || savedIdentifier.isEmpty)) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr:
            'يرجى تسجيل الدخول بكلمة المرور أولاً مرة واحدة لربط بصمة هذا الهاتف بحسابك بأمان.',
      ));
      return;
    }

    emit(state.copyWith(status: AuthStatus.submitting));
    try {
      final repo = sl<SanadOfflineFirstRepository>();
      final challengeRes = await repo.requestBiometricChallengeWithUser(
        identifier: savedUserId ?? savedIdentifier!,
      );
      final nonce = challengeRes.nonce;
      final resolvedUserId = challengeRes.userId.isNotEmpty
          ? challengeRes.userId
          : (savedUserId ?? '');
      if (nonce.isEmpty || resolvedUserId.isEmpty) {
        emit(state.copyWith(
          status: AuthStatus.failure,
          errorMessageAr: 'تعذر إصدار تحدي التحقق البيومتري من الخادم.',
        ));
        return;
      }

      final signed = await channel.signChallengeNonceDetailed(nonce);
      final sig = signed['signature_base64'] ?? '';
      if (sig.isEmpty) {
        emit(state.copyWith(
          status: AuthStatus.failure,
          errorMessageAr:
              'لم يتم التحقق من البصمة عبر شريحة الأمان — يرجى المحاولة مجدداً أو استخدام كلمة المرور.',
        ));
        return;
      }

      final data = await repo.loginWithBiometricSignature(
        userId: resolvedUserId,
        challengeNonce: nonce,
        signatureBase64: sig,
      );
      final userMap = (data['user'] as Map?)?.cast<String, dynamic>() ?? const {};
      final role = _parseRole(userMap['role']?.toString());
      final verificationStatus =
          (userMap['verification_status'] ?? 'APPROVED').toString().toUpperCase();
      final uid = (userMap['id'] ?? resolvedUserId).toString();

      if (role == SanadUserRole.doctor && verificationStatus != 'APPROVED') {
        emit(state.copyWith(
          status: AuthStatus.doctorPendingAudit,
          selectedRole: SanadUserRole.doctor,
          userId: uid,
          publicSanadCode: (userMap['public_sanad_code'] ?? '').toString(),
          userFullName:
              (userMap['full_name_ar'] ?? userMap['full_name'] ?? '').toString(),
          userPhoneE164: (userMap['phone_e164'] ?? '').toString(),
          biometricEnrolled: false,
        ));
        return;
      }

      await _secureStorage.write(key: _lastBioUserIdKey, value: resolvedUserId);
      SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
      if (sl.isRegistered<FirebaseClientService>()) {
        await sl<FirebaseClientService>().syncFcmTokenWithBackend();
      }
      emit(state.copyWith(
        status: AuthStatus.authenticated,
        selectedRole: role,
        userId: uid,
        publicSanadCode: (userMap['public_sanad_code'] ?? '').toString(),
        userFullName:
            (userMap['full_name_ar'] ?? userMap['full_name'] ?? '').toString(),
        userPhoneE164: (userMap['phone_e164'] ?? '').toString(),
        biometricEnrolled: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: _extractDioErrorAr(
          e,
          'فشل التحقق البيومتري؛ يرجى الدخول بكلمة المرور وإعادة ربط البصمة.',
        ),
      ));
    }
  }

  Future<void> _onRegistrationSubmitted(
    AuthRegistrationSubmitted event,
    Emitter<AuthSessionState> emit,
  ) async {
    final name = event.fullName.trim();
    final contact = event.contactIdentifier.trim();
    if (name.length < 3) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: 'يرجى كتابة الاسم الثلاثي بالكامل.',
      ));
      return;
    }
    if (contact.length < 6) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: 'يرجى إدخال رقم هاتف مصري أو بريد إلكتروني صحيح.',
      ));
      return;
    }
    if (event.password.length < 8) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: 'كلمة المرور يجب أن لا تقل عن 8 أحرف وأرقام.',
      ));
      return;
    }
    if (event.confirmPassword != null &&
        event.password != event.confirmPassword) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: 'كلمة المرور وتأكيد كلمة المرور غير متطابقتين.',
      ));
      return;
    }
    if (event.role == SanadUserRole.doctor &&
        ((event.uploadedDocumentName == null ||
                event.uploadedDocumentName!.trim().isEmpty) ||
            (event.certificateFilePath == null ||
                event.certificateFilePath!.trim().isEmpty))) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr:
            'يرجى اختيار ورفع صورة شهادة التخرج أو ترخيص نقابة الأطباء للمراجعة.',
      ));
      return;
    }

    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    emit(state.copyWith(status: AuthStatus.submitting));

    try {
      final repo = sl<SanadOfflineFirstRepository>();
      final phoneE164 = normalizeEgyptPhoneE164(contact);
      if (!RegExp(r'^\+201[0125]\d{8}$').hasMatch(phoneE164)) {
        emit(state.copyWith(
          status: AuthStatus.failure,
          errorMessageAr:
              'يرجى إدخال رقم هاتف مصري صحيح يبدأ بـ 010 أو 011 أو 012 أو 015.',
        ));
        return;
      }
      final currentYear = DateTime.now().year;
      final birthYear = event.ageYears > 0 ? (currentYear - event.ageYears) : 1960;

      final data = await repo.registerUser(
        role: event.role.name.toUpperCase(),
        fullNameAr: name,
        phoneE164: phoneE164,
        password: event.password,
        email: event.email,
        birthYear: birthYear,
        gender: event.gender,
        bloodType: event.bloodType,
        addressAr: event.addressAr,
        chronicConditionsAr: event.chronicConditionsAr,
        caregiverType: event.caregiverType,
        caregiverKinship: event.kinship,
        specialtyTitle: event.specialty,
        universityGraduation: event.university,
        clinicOrHospitalName: event.hospitalName,
        syndicateLicenseNumber: event.licenseNumber,
        certificateFilePath: event.certificateFilePath,
      );

      final userMap = (data['user'] as Map?)?.cast<String, dynamic>() ?? const {};
      final userId = (userMap['id'] ?? data['user_id'] ?? '').toString();
      final publicCode = (userMap['public_sanad_code'] ?? '').toString();

      if (event.role == SanadUserRole.doctor) {
        emit(state.copyWith(
          status: AuthStatus.doctorPendingAudit,
          selectedRole: SanadUserRole.doctor,
          userId: userId,
          publicSanadCode: publicCode,
          userFullName: name,
          userPhoneE164: phoneE164,
          maskedDestination: _maskContact(phoneE164),
        ));
        return;
      }

      await _secureStorage.write(key: _lastBioIdentifierKey, value: phoneE164);

      // Trigger Firebase Phone Auth SMS OTP only when OTP verification is enabled
      bool firebaseSent = false;
      if (SanadServiceLocator.kOtpVerificationEnabled &&
          !SanadServiceLocator.kLocalStandaloneMode &&
          sl.isRegistered<FirebaseClientService>() &&
          sl<FirebaseClientService>().isAvailable) {
        final fbRes = await sl<FirebaseClientService>().sendPhoneOtp(
          e164Phone: phoneE164,
        );
        firebaseSent = fbRes.sent;
        if (fbRes.autoIdToken != null) {
          await repo.exchangeFirebaseIdToken(
            firebaseIdToken: fbRes.autoIdToken!,
          );
          SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
          emit(state.copyWith(
            status: AuthStatus.authenticated,
            selectedRole: event.role,
            userId: userId,
            publicSanadCode: publicCode,
            userFullName: name,
            userPhoneE164: phoneE164,
          ));
          return;
        }
      }

      final otpRequiredByServer =
          data['otp_sent'] as bool? ?? SanadServiceLocator.kOtpVerificationEnabled;
      final hasLiveAccessToken =
          (data['access_token']?.toString().isNotEmpty ?? false) ||
              (SanadServiceLocator.currentJwtAccessToken?.isNotEmpty ?? false);
      if (!SanadServiceLocator.kOtpVerificationEnabled ||
          (!otpRequiredByServer && hasLiveAccessToken)) {
        await _autoEnrollBiometricKeyIfPossible(userId, repo);
        final bioUserId = await _secureStorage.read(key: _lastBioUserIdKey);
        SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
        if (sl.isRegistered<FirebaseClientService>()) {
          await sl<FirebaseClientService>().syncFcmTokenWithBackend();
        }
        emit(state.copyWith(
          status: AuthStatus.authenticated,
          selectedRole: event.role,
          userId: userId,
          publicSanadCode: publicCode,
          userFullName: name,
          userPhoneE164: phoneE164,
          biometricEnrolled: bioUserId != null && bioUserId == userId,
        ));
        return;
      }

      emit(state.copyWith(
        status: AuthStatus.otpVerificationPending,
        selectedRole: event.role,
        userId: userId,
        pendingOtpUserId: userId,
        publicSanadCode: publicCode,
        userFullName: name,
        userPhoneE164: phoneE164,
        maskedDestination: _maskContact(phoneE164),
        usesFirebasePhoneOtp: firebaseSent,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: AuthStatus.failure,
        errorMessageAr: _extractDioErrorAr(
          e,
          'تعذر إنشاء الحساب؛ قد يكون رقم الهاتف مسجلاً بالفعل.',
        ),
      ));
    }
  }

  Future<void> _onOtpCompleted(
    AuthOtpCompleted event,
    Emitter<AuthSessionState> emit,
  ) async {
    final role = event.roleOverride ?? state.selectedRole;
    UserProfileHiveModel? cachedProfile;
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      cachedProfile = repo.loadCachedUserProfile();
      if (state.userId != null) {
        await _autoEnrollBiometricKeyIfPossible(state.userId!, repo);
      }
    }
    final bioUserId = await _secureStorage.read(key: _lastBioUserIdKey);
    SanadServiceLocator.connectRealtimeSocketIfAuthenticated();
    if (sl.isRegistered<FirebaseClientService>()) {
      await sl<FirebaseClientService>().syncFcmTokenWithBackend();
    }
    emit(state.copyWith(
      status: AuthStatus.authenticated,
      selectedRole: role,
      userId: (cachedProfile?.id.isNotEmpty ?? false)
          ? cachedProfile!.id
          : state.userId,
      publicSanadCode: (cachedProfile?.publicSanadCode.isNotEmpty ?? false)
          ? cachedProfile!.publicSanadCode
          : state.publicSanadCode,
      userFullName: event.userFullName ??
          ((cachedProfile?.fullName.isNotEmpty ?? false)
              ? cachedProfile!.fullName
              : state.userFullName),
      biometricEnrolled: bioUserId != null &&
          bioUserId == (cachedProfile?.id ?? state.userId),
    ));
  }

  Future<void> _onLogoutRequested(
    AuthLogoutRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    await SanadServiceLocator.clearSessionTokens();
    emit(const AuthSessionState());
  }

  Future<void> _onEraseAccountPii(
    AuthAccountPiiErasureRequested event,
    Emitter<AuthSessionState> emit,
  ) async {
    try {
      await _secureStorage.delete(key: _lastBioUserIdKey);
      await _secureStorage.delete(key: _lastBioIdentifierKey);
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        await sl<SanadOfflineFirstRepository>().deleteMyAccountPii();
      } else {
        await SanadServiceLocator.clearSessionTokens(
          destroyEncryptionKey: true,
        );
      }
      SanadServiceLocator.currentJwtAccessToken = null;
      SanadServiceLocator.currentRefreshToken = null;
      SanadServiceLocator.currentActivePatientId = null;
      if (!SanadHiveInitializer.isReady) {
        await SanadHiveInitializer.init();
      }
    } catch (_) {}
    emit(const AuthSessionState());
  }
}
