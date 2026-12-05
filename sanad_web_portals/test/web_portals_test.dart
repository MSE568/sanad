import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_web_portals/core/web_portal_session.dart';
import 'package:sanad_web_portals/main_web.dart';

class _FakeSanadApiAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> capturedPayloads = [];
  bool force401OnOrders = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final method = options.method.toUpperCase();
    capturedPayloads.add({
      'method': method,
      'path': path,
      'data': options.data,
    });

    ResponseBody jsonBody(Object payload, {int status = 200}) =>
        ResponseBody.fromString(
          jsonEncode(payload),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );

    if (force401OnOrders && path.startsWith('/pharmacy/orders')) {
      return jsonBody({'detail': 'TOKEN_EXPIRED'}, status: 401);
    }

    if (method == 'POST' && path == '/auth/login') {
      final data = Map<String, dynamic>.from(options.data as Map? ?? const {});
      final id = (data['identifier'] ?? '').toString();
      if (id == 'unknown@sanad.health') {
        return jsonBody({'detail': 'INVALID_CREDENTIALS'}, status: 401);
      }
      if (id == 'reviewer@sanad.health') {
        return jsonBody({
          'requires_totp': true,
          'totp_enrolled': true,
          'pre_auth_token': 'pre_jwt_stage1',
          'role': 'ADMIN',
        });
      }
      return jsonBody({
        'access_token': 'pharm_jwt_token',
        'role': 'PHARMACY',
      });
    }

    if (method == 'POST' && path == '/auth/totp/verify') {
      return jsonBody({
        'totp_verified': true,
        'amr': ['pwd', 'totp'],
        'access_token': 'admin_full_totp_jwt',
        'role': 'ADMIN',
      });
    }

    if (method == 'GET' && path == '/admin/doctors/pending') {
      return jsonBody([
        {
          'doctor_id': 'doc-uuid-1',
          'full_name_ar': 'د. سلمى محمود',
          'specialty_title': 'طب المسنين',
          'university_graduation': 'جامعة القاهرة',
          'phone_e164': '+201000000001',
          'syndicate_license_number': 'EMS-2026-100',
          'verification_status': 'PENDING_AUDIT',
          'certificate_file_s3_key': 'certs/salma_cert.pdf',
          'certificate_preview_url': 'https://minio.local/presigned-cert.pdf',
        },
      ]);
    }

    if (method == 'GET' && path == '/admin/pharmacies/pending') {
      return jsonBody([]);
    }

    if (method == 'POST' && path.endsWith('/verify')) {
      return jsonBody({'audit_status': 'OK'});
    }

    if (method == 'GET' && path == '/pharmacy/orders') {
      return jsonBody([
        {
          'id': 'ord-uuid-1',
          'patient_id': 'pat-uuid-1',
          'patient_name_ar': 'مريض مسجل',
          'delivery_address_ar': 'القاهرة',
          'medication_id': 'med-uuid-1',
          'medication_name_ar': 'أملوديبين 5 ملجم',
          'pharmacy_id': 'ph-uuid-1',
          'pharmacy_name': 'صيدلية الشفاء',
          'requested_quantity_boxes': 1,
          'status': 'PENDING',
        },
      ]);
    }

    if (method == 'PATCH' && path.startsWith('/pharmacy/orders/')) {
      return jsonBody({'id': 'ord-uuid-1', 'status': 'DELIVERED'});
    }

    if (method == 'GET' && path == '/admin/sos-incidents') {
      return jsonBody([
        {
          'incident_id': 'sos-uuid-1',
          'patient_name_ar': 'أحمد محمود',
          'sos_level': 'LEVEL_1',
          'confirmed_address_ar': 'المعادي، القاهرة',
          'latitude': 29.9602,
          'longitude': 31.2569,
          'status': 'ACTIVE',
        },
      ]);
    }

    if (method == 'GET' && path == '/support/tickets') {
      return jsonBody([
        {
          'id': 'tkt-uuid-1',
          'subject_ar': 'مشكلة في مزامنة الجهاز',
          'description_ar': 'البلوتوث يحتاج إعادة إقران',
          'user_name_ar': 'فاطمة علي',
          'status': 'OPEN',
        },
      ]);
    }

    if (method == 'PATCH' && path.startsWith('/admin/support-tickets/')) {
      return jsonBody({'id': 'tkt-uuid-1', 'status': 'IN_PROGRESS'});
    }

    if (method == 'POST' && path.endsWith('/resolve')) {
      return jsonBody({'status': 'RESOLVED'});
    }

    return jsonBody({'detail': 'NOT_FOUND'}, status: 404);
  }
}

WebPortalSession _buildTestSession({
  WebPortalRole initialRole = WebPortalRole.none,
  bool initialTotpAmr = false,
  String? initialEmail,
  String? initialToken,
  _FakeSanadApiAdapter? adapter,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
  dio.httpClientAdapter = adapter ?? _FakeSanadApiAdapter();
  return WebPortalSession(
    dio: dio,
    initialRole: initialRole,
    initialTotpAmr: initialTotpAmr,
    initialEmail: initialEmail,
    initialToken: initialToken,
  );
}

void main() {
  testWidgets(
    'Unauthenticated direct access to /admin/verifications redirects to /admin/login and blocks blank submit',
    (tester) async {
      await tester.pumpWidget(
        SanadWebPortalsApp(
          key: const ValueKey('unauth_guard'),
          initialLocation: '/admin/verifications',
          session: _buildTestSession(),
        ),
      );
      await tester.pumpAndSettle();

      // Must be redirected to login gate (zero unauthorized access)
      expect(find.byKey(const Key('portal_login_submit_btn')), findsOneWidget);
      expect(find.text('✓ اعتماد وتفعيل الحساب'), findsNothing);

      // Submitting empty fields must stay blocked with inline validation errors
      await tester.ensureVisible(
        find.byKey(const Key('portal_login_submit_btn')),
      );
      await tester.tap(find.byKey(const Key('portal_login_submit_btn')));
      await tester.pumpAndSettle();
      expect(find.text('يرجى إدخال بريد إلكتروني صحيح'), findsOneWidget);
      expect(
        find.text('يرجى إدخال رمز TOTP صحيح مكون من 6 أرقام'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Screen 41: Two-stage Admin TOTP login loads pending doctors and submits approval/rejection',
    (tester) async {
      await tester.pumpWidget(
        SanadWebPortalsApp(
          key: const ValueKey('admin_full_flow'),
          initialLocation: '/admin/login',
          session: _buildTestSession(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('portal_email_field')),
        'reviewer@sanad.health',
      );
      await tester.enterText(
        find.byKey(const Key('portal_password_field')),
        'StrongPass#99',
      );
      await tester.enterText(
        find.byKey(const Key('portal_totp_field')),
        '654321',
      );
      await tester.ensureVisible(
        find.byKey(const Key('portal_login_submit_btn')),
      );
      await tester.tap(find.byKey(const Key('portal_login_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('د. سلمى محمود'), findsWidgets);
      expect(find.byKey(const Key('admin_approve_btn')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('admin_approve_btn')));
      await tester.tap(find.byKey(const Key('admin_approve_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('الحالة الحالية للطلب: APPROVED'), findsOneWidget);

      // Rejection must open mandatory reason dialog
      await tester.ensureVisible(find.byKey(const Key('admin_reject_btn')));
      await tester.tap(find.byKey(const Key('admin_reject_btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('admin_rejection_reason_field')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('admin_rejection_reason_field')),
        'صورة كارنيه النقابة غير واضحة',
      );
      await tester.tap(find.byKey(const Key('admin_confirm_reject_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('الحالة الحالية للطلب: REJECTED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Screen 47: Authenticated Pharmacy Portal loads live orders without admin escalation and advances lifecycle',
    (tester) async {
      final pharmacySession = _buildTestSession(
        initialRole: WebPortalRole.pharmacy,
        initialEmail: 'pharmacy@org.eg',
        initialToken: 'test_pharmacy_jwt',
      );
      await tester.pumpWidget(
        SanadWebPortalsApp(
          key: const ValueKey('pharmacy_47'),
          initialLocation: '/pharmacy/orders',
          session: pharmacySession,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('أملوديبين 5 ملجم'), findsOneWidget);
      expect(find.text('بوابة الإدارة (41)'), findsNothing);

      // Advance ord-uuid-1: PENDING -> READY_FOR_DELIVERY -> DELIVERED
      await tester.ensureVisible(find.byKey(const Key('prepare_ord-uuid-1')));
      await tester.tap(find.byKey(const Key('prepare_ord-uuid-1')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('deliver_ord-uuid-1')));
      await tester.tap(find.byKey(const Key('deliver_ord-uuid-1')));
      await tester.pumpAndSettle();
      expect(find.text('DELIVERED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('WebPortalSession auto-logs out on 401 and forwards licenseNumber + unitsPerBox', () async {
    final adapter = _FakeSanadApiAdapter();
    final adminSession = _buildTestSession(
      initialRole: WebPortalRole.admin,
      initialTotpAmr: true,
      initialEmail: 'reviewer@sanad.health',
      initialToken: 'admin_tok',
      adapter: adapter,
    );
    final verified = await adminSession.submitVerificationDecision(
      applicantId: 'doc-uuid-1',
      applicantType: 'DOCTOR',
      decision: 'APPROVED',
      licenseNumber: 'EMS-9988',
    );
    expect(verified, isTrue);
    final verifyCall = adapter.capturedPayloads.last;
    expect((verifyCall['data'] as Map)['syndicate_license_number'], 'EMS-9988');

    final pharmSession = _buildTestSession(
      initialRole: WebPortalRole.pharmacy,
      initialEmail: 'pharmacy@org.eg',
      initialToken: 'pharm_tok',
      adapter: adapter,
    );
    final updated = await pharmSession.updatePharmacyOrderStatus(
      orderId: 'ord-uuid-1',
      status: 'DELIVERED',
      pharmacyNoteAr: 'تم التسليم كاملة',
      unitsPerBox: 60,
    );
    expect(updated, isTrue);
    final orderCall = adapter.capturedPayloads.last;
    expect((orderCall['data'] as Map)['units_per_box'], 60);
    expect((orderCall['data'] as Map)['pharmacy_note_ar'], 'تم التسليم كاملة');

    adapter.force401OnOrders = true;
    await expectLater(pharmSession.fetchPharmacyOrders(), throwsException);
    expect(pharmSession.role, WebPortalRole.none);
    expect(pharmSession.accessToken, isNull);
    expect(pharmSession.lastError, contains('401'));
  });

  testWidgets(
    'Admin SOS & Support monitor loads coordinates and transitions ticket OPEN -> IN_PROGRESS -> RESOLVED',
    (tester) async {
      final adminSession = _buildTestSession(
        initialRole: WebPortalRole.admin,
        initialTotpAmr: true,
        initialEmail: 'reviewer@sanad.health',
        initialToken: 'admin_totp_jwt',
      );
      await tester.pumpWidget(
        SanadWebPortalsApp(
          key: const ValueKey('admin_sos_monitor'),
          initialLocation: '/admin/sos-monitor',
          session: adminSession,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('29.9602, 31.2569'), findsOneWidget);
      expect(find.text('قيد المتابعة'), findsOneWidget);

      await tester.tap(find.text('قيد المتابعة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('IN_PROGRESS'), findsOneWidget);

      await tester.tap(find.text('إغلاق وحل').last);
      await tester.pumpAndSettle();
      expect(find.text('تم الحل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Login 401 reports invalid/unregistered credentials instead of session expired',
    () async {
      final session = _buildTestSession();
      final err = await session.authenticatePharmacy(
        email: 'unknown@sanad.health',
        password: 'SomePassword123',
      );
      expect(err, contains('بيانات الدخول غير صحيحة'));
      expect(err, isNot(contains('انتهت صلاحية الجلسة')));
    },
  );
}
