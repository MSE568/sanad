import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

enum WebPortalRole { none, admin, pharmacy }

/// Central fail-closed live API session bridge for `sanad_web_portals`.
///
/// Enforces:
/// - Admin routes (`/admin/verifications`, `/admin/sos-monitor`) strictly require
///   `role == WebPortalRole.admin` AND `hasTotpAmr == true` (`amr: ["pwd", "totp"]`).
/// - Pharmacy routes (`/pharmacy/orders`) strictly require `role == WebPortalRole.pharmacy`.
/// - Zero hardcoded credentials, bypasses, or mock records.
class WebPortalSession extends ChangeNotifier {
  final Dio _dio;
  final bool enableLiveApi;

  WebPortalRole _role = WebPortalRole.none;
  bool _hasTotpAmr = false;
  String? _accessToken;
  String? _email;
  String? _lastError;

  WebPortalSession({
    String apiBaseUrl = const String.fromEnvironment(
      'SANAD_API_URL',
      defaultValue: '/api/v1',
    ),
    this.enableLiveApi = const bool.fromEnvironment(
      'SANAD_WEB_LIVE_API',
      defaultValue: true,
    ),
    Dio? dio,
    WebPortalRole initialRole = WebPortalRole.none,
    bool initialTotpAmr = false,
    String? initialEmail,
    String? initialToken,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: apiBaseUrl,
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 15),
              ),
            ),
        _role = initialRole,
        _hasTotpAmr = initialTotpAmr,
        _email = initialEmail,
        _accessToken = initialToken;

  WebPortalRole get role => _role;
  bool get hasTotpAmr => _hasTotpAmr;
  String? get accessToken => _accessToken;
  String? get email => _email;
  String? get lastError => _lastError;

  bool get isAdminAuthenticatedWithTotp =>
      _role == WebPortalRole.admin &&
      _hasTotpAmr &&
      (_accessToken?.isNotEmpty ?? false);

  bool get isPharmacyAuthenticated =>
      _role == WebPortalRole.pharmacy && (_accessToken?.isNotEmpty ?? false);

  Options get _authOptions => Options(
        headers: {'Authorization': 'Bearer ${_accessToken ?? ''}'},
      );

  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _totpRe = RegExp(r'^\d{6}$');

  String _extractDioError(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final path = e.requestOptions.path;
    final detail = (data is Map && data['detail'] != null)
        ? data['detail'].toString()
        : (data?.toString() ?? e.message ?? 'تعذر الاتصال بالخادم.');
    if (status == 401) {
      if (path.contains('/auth/login')) {
        const msg =
            'بيانات الدخول غير صحيحة أو الحساب غير مسجّل في قاعدة البيانات.';
        _lastError = msg;
        return msg;
      }
      if (path.contains('/auth/totp/')) {
        const msg = 'رمز المصادقة الثنائية (TOTP) غير صحيح أو انتهت صلاحيته.';
        _lastError = msg;
        return msg;
      }
      logout(errorMessage: 'انتهت صلاحية الجلسة (401)؛ يرجى إعادة تسجيل الدخول.');
      return _lastError!;
    }
    if (status == 403 && detail.contains('TOTP_ALREADY_ENROLLED')) {
      const msg =
          'مفتاح TOTP مُفعّل مسبقاً لهذا الحساب؛ أدخل الرمز من تطبيق المصادقة أو استخدم المفتاح المطبوع عند إنشاء الحساب.';
      _lastError = msg;
      return msg;
    }
    _lastError = detail;
    return detail;
  }

  /// Authenticates an Admin reviewer via 2-stage flow:
  /// 1) `POST /auth/login` (password stage -> `pre_auth_token`)
  /// 2) `POST /auth/totp/verify` (TOTP stage -> `amr: ["pwd", "totp"]` JWT)
  Future<String?> authenticateAdmin({
    required String email,
    required String password,
    required String totpCode,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedTotp = totpCode.trim();
    if (!_emailRe.hasMatch(trimmedEmail)) {
      return 'يرجى إدخال بريد إلكتروني وظيفي صحيح.';
    }
    if (password.length < 8) {
      return 'كلمة المرور يجب أن لا تقل عن 8 أحرف.';
    }
    if (!_totpRe.hasMatch(trimmedTotp)) {
      return 'يرجى إدخال رمز المصادقة الثنائية (TOTP) المكون من 6 أرقام.';
    }

    try {
      final loginResp = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'identifier': trimmedEmail,
          'password': password,
        },
      );
      final loginData = loginResp.data ?? const {};
      final loginRole = (loginData['role'] ?? '').toString().toUpperCase();
      if (loginRole != 'ADMIN') {
        return 'هذا الحساب لا يمتلك صلاحية الإدارة الطبية (ADMIN).';
      }

      // Direct full JWT response (only accepted if backend already verified TOTP amr)
      final directToken = (loginData['access_token'] ?? '').toString();
      final directAmr =
          List<String>.from((loginData['amr'] as List?) ?? const []);
      if (directToken.isNotEmpty && directAmr.contains('totp')) {
        _role = WebPortalRole.admin;
        _hasTotpAmr = true;
        _email = trimmedEmail;
        _accessToken = directToken;
        notifyListeners();
        return null;
      }

      final preAuthToken = (loginData['pre_auth_token'] ?? '').toString();
      final totpEnrolled = loginData['totp_enrolled'] as bool? ?? true;
      if (preAuthToken.isEmpty) {
        return 'استجابة الخادم لم تتضمن رمز مرحلة التحقق الثنائي (pre_auth_token).';
      }
      if (!totpEnrolled) {
        return 'لم يتم تفعيل المصادقة الثنائية (TOTP) لهذا الحساب الإداري بعد — استخدم خيار تفعيل TOTP أولاً.';
      }

      final verifyResp = await _dio.post<Map<String, dynamic>>(
        '/auth/totp/verify',
        data: {
          'totp_code': trimmedTotp,
          'device_id': 'sanad-web-admin',
        },
        options: Options(headers: {'Authorization': 'Bearer $preAuthToken'}),
      );
      final verifyData = verifyResp.data ?? const {};
      final amr = List<String>.from((verifyData['amr'] as List?) ?? const []);
      final token = (verifyData['access_token'] ?? '').toString();
      if (!amr.contains('totp') || token.isEmpty) {
        return 'فشل استكمال التحقق الثنائي (TOTP AMR غير مؤكد).';
      }
      _role = WebPortalRole.admin;
      _hasTotpAmr = true;
      _email = trimmedEmail;
      _accessToken = token;
      notifyListeners();
      return null;
    } on DioException catch (e) {
      return 'فشل التحقق من الخادم: ${_extractDioError(e)}';
    }
  }

  /// Enrolls a first-time Admin TOTP secret via `POST /auth/login` + `POST /auth/totp/setup`.
  Future<({String? secretBase32, String? otpauthUri, String? error})>
      setupAdminTotpForAccount({
    required String email,
    required String password,
    String? currentTotpCode,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!_emailRe.hasMatch(trimmedEmail) || password.length < 8) {
      return (
        secretBase32: null,
        otpauthUri: null,
        error: 'أدخل البريد الإلكتروني الوظيفي وكلمة المرور (8 أحرف فأكثر) أولاً.',
      );
    }
    try {
      final loginResp = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'identifier': trimmedEmail, 'password': password},
      );
      final loginData = loginResp.data ?? const {};
      if ((loginData['role'] ?? '').toString().toUpperCase() != 'ADMIN') {
        return (
          secretBase32: null,
          otpauthUri: null,
          error: 'هذا الحساب لا يمتلك صلاحية الإدارة الطبية (ADMIN).',
        );
      }
      final preToken = (loginData['pre_auth_token'] ?? '').toString();
      if (preToken.isEmpty) {
        return (
          secretBase32: null,
          otpauthUri: null,
          error: 'تعذر الحصول على تصريح تفعيل TOTP من الخادم.',
        );
      }
      final setupResp = await _dio.post<Map<String, dynamic>>(
        '/auth/totp/setup',
        data: {
          if (currentTotpCode != null && currentTotpCode.trim().isNotEmpty)
            'current_totp_code': currentTotpCode.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $preToken'}),
      );
      final sData = setupResp.data ?? const {};
      return (
        secretBase32: sData['secret_base32']?.toString(),
        otpauthUri: sData['otpauth_uri']?.toString(),
        error: null,
      );
    } on DioException catch (e) {
      return (
        secretBase32: null,
        otpauthUri: null,
        error: 'تعذر إعداد TOTP: ${_extractDioError(e)}',
      );
    }
  }

  /// Authenticates a Certified Pharmacy account via `POST /auth/login`.
  Future<String?> authenticatePharmacy({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!_emailRe.hasMatch(trimmedEmail)) {
      return 'يرجى إدخال البريد الإلكتروني المعتمد للصيدلية.';
    }
    if (password.length < 8) {
      return 'كلمة المرور يجب أن لا تقل عن 8 أحرف.';
    }

    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'identifier': trimmedEmail, 'password': password},
      );
      final data = resp.data ?? const {};
      final roleStr = (data['role'] ?? '').toString().toUpperCase();
      final token = (data['access_token'] ?? '').toString();
      if (roleStr != 'PHARMACY' || token.isEmpty) {
        return 'هذا الحساب غير مصرح له بالدخول إلى بوابة الصيدلية.';
      }
      _role = WebPortalRole.pharmacy;
      _hasTotpAmr = false;
      _email = trimmedEmail;
      _accessToken = token;
      notifyListeners();
      return null;
    } on DioException catch (e) {
      return 'فشل التحقق من الخادم: ${_extractDioError(e)}';
    }
  }

  Future<List<Map<String, dynamic>>> fetchPendingVerifications(
    String applicantType,
  ) async {
    if (!isAdminAuthenticatedWithTotp) return const [];
    _lastError = null;
    final endpoint = applicantType == 'PHARMACY'
        ? '/admin/pharmacies/pending'
        : '/admin/doctors/pending';
    try {
      final resp = await _dio.get<List<dynamic>>(
        endpoint,
        options: _authOptions,
      );
      return (resp.data ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } on DioException catch (e) {
      throw Exception(_extractDioError(e));
    }
  }

  Future<bool> submitVerificationDecision({
    required String applicantId,
    required String applicantType,
    required String decision,
    String? rejectionReasonAr,
    String? licenseNumber,
  }) async {
    if (!isAdminAuthenticatedWithTotp) return false;
    _lastError = null;
    final endpoint = applicantType == 'PHARMACY'
        ? '/admin/pharmacies/$applicantId/verify'
        : '/admin/doctors/$applicantId/verify';
    final licenseField = applicantType == 'PHARMACY'
        ? 'eda_license_number'
        : 'syndicate_license_number';
    try {
      await _dio.post<void>(
        endpoint,
        data: {
          'decision': decision,
          if (licenseNumber != null && licenseNumber.trim().isNotEmpty)
            licenseField: licenseNumber.trim(),
          if (rejectionReasonAr != null && rejectionReasonAr.isNotEmpty)
            'review_notes_ar': rejectionReasonAr,
        },
        options: _authOptions,
      );
      return true;
    } on DioException catch (e) {
      _extractDioError(e);
      return false;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> submitDoctorDecision({
    required String doctorId,
    required String decision,
    String? rejectionReasonAr,
    String? licenseNumber,
  }) =>
      submitVerificationDecision(
        applicantId: doctorId,
        applicantType: 'DOCTOR',
        decision: decision,
        rejectionReasonAr: rejectionReasonAr,
        licenseNumber: licenseNumber,
      );

  Future<List<Map<String, dynamic>>> fetchAdminSosIncidents() async {
    if (!isAdminAuthenticatedWithTotp) return const [];
    _lastError = null;
    try {
      final resp = await _dio.get<List<dynamic>>(
        '/admin/sos-incidents',
        options: _authOptions,
      );
      return (resp.data ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } on DioException catch (e) {
      throw Exception(_extractDioError(e));
    }
  }

  Future<List<Map<String, dynamic>>> fetchAdminSupportTickets() async {
    if (!isAdminAuthenticatedWithTotp) return const [];
    _lastError = null;
    try {
      final resp = await _dio.get<List<dynamic>>(
        '/support/tickets',
        options: _authOptions,
      );
      return (resp.data ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } on DioException catch (e) {
      throw Exception(_extractDioError(e));
    }
  }

  Future<bool> resolveAdminSosIncident(String incidentId) async {
    if (!isAdminAuthenticatedWithTotp) return false;
    _lastError = null;
    try {
      await _dio.post<void>(
        '/sos/$incidentId/resolve',
        data: const {},
        options: _authOptions,
      );
      return true;
    } on DioException catch (e) {
      _extractDioError(e);
      return false;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> updateSupportTicketStatus({
    required String ticketId,
    required String status,
  }) async {
    if (!isAdminAuthenticatedWithTotp) return false;
    _lastError = null;
    try {
      await _dio.patch<void>(
        '/admin/support-tickets/$ticketId',
        data: {'status': status},
        options: _authOptions,
      );
      return true;
    } on DioException catch (e) {
      _extractDioError(e);
      return false;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchPharmacyOrders() async {
    if (!isPharmacyAuthenticated) return const [];
    _lastError = null;
    try {
      final resp = await _dio.get<List<dynamic>>(
        '/pharmacy/orders',
        options: _authOptions,
      );
      return (resp.data ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } on DioException catch (e) {
      throw Exception(_extractDioError(e));
    }
  }

  Future<bool> updatePharmacyOrderStatus({
    required String orderId,
    required String status,
    String? pharmacyNoteAr,
    int? unitsPerBox,
  }) async {
    if (!isPharmacyAuthenticated) return false;
    _lastError = null;
    try {
      await _dio.patch<void>(
        '/pharmacy/orders/$orderId',
        data: {
          'status': status,
          if (pharmacyNoteAr != null && pharmacyNoteAr.isNotEmpty)
            'pharmacy_note_ar': pharmacyNoteAr,
          if (unitsPerBox != null && unitsPerBox > 0)
            'units_per_box': unitsPerBox,
        },
        options: _authOptions,
      );
      return true;
    } on DioException catch (e) {
      _extractDioError(e);
      return false;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  void logout({String? errorMessage}) {
    _role = WebPortalRole.none;
    _hasTotpAmr = false;
    _accessToken = null;
    _email = null;
    _lastError = errorMessage;
    notifyListeners();
  }
}
