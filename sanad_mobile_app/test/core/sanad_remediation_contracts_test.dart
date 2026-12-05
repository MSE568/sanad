import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/core/network/sanad_network_clients.dart';
import 'package:sanad_healthcare/core/repositories/sanad_offline_first_repository.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/care_circle_qr_bloc.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/caregiver_portal_bloc.dart';
import 'package:sanad_healthcare/features/care_circle_qr_and_chat/presentation/bloc/healthcare_chat_bloc.dart';
import 'package:sanad_healthcare/features/doctor_clinical_portal/presentation/bloc/doctor_portal_bloc.dart';
import 'package:sanad_healthcare/features/profile_settings_and_support/presentation/bloc/profile_settings_bloc.dart';

class _ContractMockAdapter implements HttpClientAdapter {
  bool returnWrappedEnvelopes = false;
  bool failFirstProtectedWith401 = false;
  int protectedCalls = 0;
  int refreshCalls = 0;
  final List<String> seenAuthHeaders = [];
  final List<String> requestedPaths = [];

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
    requestedPaths.add('$method $path');

    ResponseBody jsonBody(Object payload, {int status = 200}) =>
        ResponseBody.fromString(
          jsonEncode(payload),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );

    if (path == '/api/v1/auth/token/refresh') {
      refreshCalls++;
      return jsonBody({
        'access_token': 'refreshed_jwt_token',
        'refresh_token': 'rotated_refresh_token',
      });
    }

    seenAuthHeaders.add((options.headers['Authorization'] ?? '').toString());

    if (failFirstProtectedWith401 &&
        path == '/api/v1/medications' &&
        protectedCalls == 0) {
      protectedCalls++;
      return jsonBody({'detail': 'EXPIRED'}, status: 401);
    }

    if (method == 'GET') {
      Object wrapList(String key, List<Map<String, dynamic>> items) =>
          returnWrappedEnvelopes ? {key: items, 'count': items.length} : items;

      return switch (path) {
        '/api/v1/medications' => jsonBody(wrapList('medications', [
            {
              'id': 'med-1',
              'trade_name_ar': 'كونكور',
              'concentration_ar': '5 ملجم',
              'form_ar': 'أقراص',
              'schedules': [
                {
                  'id': 'sch-1',
                  'scheduled_time_local': '08:00',
                  'meal_timing': 'AFTER_FOOD',
                  'dose_status': 'PENDING',
                }
              ],
            }
          ])),
        '/api/v1/vitals' => jsonBody(wrapList('items', [
            {
              'id': 'vit-1',
              'systolic_bp': 125,
              'diastolic_bp': 80,
              'heart_rate_bpm': 72,
              'spo2_percent': 98,
              'recorded_at': '2026-12-01T08:00:00Z',
            }
          ])),
        '/api/v1/doctor-notes' => jsonBody(wrapList('notes', [
            {
              'id': 'note-1',
              'note_text_ar': 'مراجعة الضغط أسبوعياً',
              'created_at': '2026-12-01T08:00:00Z',
            }
          ])),
        '/api/v1/care-circle/members' => jsonBody(wrapList('members', [
            {
              'id': 'link-uuid-1',
              'member_id': 'doc-user-uuid-1',
              'public_sanad_code': 'DOC-100',
              'member_name_ar': 'د. أحمد الهاشمي',
              'phone_e164': '+201012345678',
              'member_role': 'DOCTOR',
              'can_receive_med_alerts': true,
              'can_view_daily_vitals': true,
              'can_receive_sos_alerts': true,
            }
          ])),
        '/api/v1/care-circle/patients' => jsonBody(wrapList('patients', [
            {'patient_id': 'pat-1', 'full_name_ar': 'والدي'}
          ])),
        '/api/v1/doctors/directory' => jsonBody(wrapList('doctors', [
            {'id': 'doc-2', 'full_name_ar': 'د. سلمى'}
          ])),
        '/api/v1/pharmacy/directory' => jsonBody(wrapList('pharmacies', [
            {'id': 'ph-1', 'pharmacy_name_ar': 'صيدلية النور'}
          ])),
        '/api/v1/chat/rooms' => jsonBody(wrapList('rooms', [
            {'room_id': 'rm-1', 'participant_name_ar': 'د. أحمد'}
          ])),
        '/api/v1/chat/rooms/rm-1/messages' => jsonBody(wrapList('messages', [
            {
              'id': 'msg-1',
              'sender_user_id': 'doc-user-uuid-1',
              'content_text': 'أهلاً بك',
              'created_at': '2026-12-01T09:00:00Z',
            }
          ])),
        '/api/v1/notifications' => jsonBody(wrapList('notifications', [
            {'id': 'nt-1', 'title_ar': 'تنبيه دواء', 'category': 'MEDS'}
          ])),
        '/api/v1/appointments' => jsonBody(wrapList('appointments', [
            {'id': 'ap-1', 'doctor_name_ar': 'د. أحمد'}
          ])),
        '/api/v1/pharmacy/orders' => jsonBody(wrapList('orders', [
            {'id': 'ord-1', 'status': 'PENDING'}
          ])),
        _ => jsonBody([]),
      };
    }

    return jsonBody({'ok': true});
  }
}

void main() {
  group('SANAD Mobile Remediated Contracts & Security Interceptors', () {
    test('SanadRealtimeSocketClient canonicalEvents match 6 server event names', () {
      expect(
        SanadRealtimeSocketClient.canonicalEvents,
        containsAll(const [
          'sos:location_update',
          'sos:critical_family_alert',
          'dose:missed_escalation',
          'session:care_link_revoked',
          'vitals:abnormal_doctor_alert',
          'chat:message_received',
        ]),
      );
    });

    test('Repository parses both raw JSON Lists and wrapped Map envelopes across endpoints', () async {
      final adapter = _ContractMockAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = adapter;
      final refreshDio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = adapter;
      final repo = SanadOfflineFirstRepository(dio, refreshDio: refreshDio);

      for (final wrapped in [false, true]) {
        adapter.returnWrappedEnvelopes = wrapped;

        final meds = await repo.fetchMedications();
        expect(meds.length, 1);
        expect(meds.first.tradeNameAr, 'كونكور');
        expect(meds.first.mealTiming, 'AFTER_MEAL');

        final vitals = await repo.fetchVitalsHistory();
        expect(vitals.length, 1);
        expect(vitals.first.systolicBp, 125);

        final doses = await repo.fetchTodayDoseTimeline();
        expect(doses, isEmpty);

        final notes = await repo.fetchDoctorNotes();
        expect(notes.length, 1);

        final rawMembers = await repo.fetchCareCircleMemberMaps();
        expect(rawMembers.length, 1);
        expect(rawMembers.first['id'], 'link-uuid-1');
        expect(rawMembers.first['member_id'], 'doc-user-uuid-1');

        final patients = await repo.fetchLinkedPatientsForMember();
        expect(patients.length, 1);

        final docs = await repo.fetchApprovedDoctorsDirectory();
        expect(docs.length, 1);

        final phs = await repo.fetchApprovedPharmaciesDirectory();
        expect(phs.length, 1);

        final rooms = await repo.fetchChatRooms();
        expect(rooms.length, 1);

        final msgs = await repo.fetchChatMessages('rm-1', myUserId: 'pat-1');
        expect(msgs.length, 1);

        final notifs = await repo.fetchNotifications();
        expect(notifs.length, 1);

        final appts = await repo.fetchAppointments();
        expect(appts.length, 1);

        final orders = await repo.fetchPharmacyRefillOrders();
        expect(orders.length, 1);
      }
    });

    test('401 Interceptor deduplicates refresh using dedicated refreshDio without infinite loop', () async {
      final adapter = _ContractMockAdapter()..failFirstProtectedWith401 = true;
      var currentToken = 'stale_jwt_token';

      final refreshDio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = adapter;
      final mainDio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = adapter;

      mainDio.interceptors.add(
        SanadIdempotencyAndAbacInterceptor(
          () => currentToken,
          () => 'pat-1',
          refreshAccessToken: () async {
            final res = await refreshDio.post<Map<String, dynamic>>(
              '/api/v1/auth/token/refresh',
              data: {'refresh_token': 'rt_old'},
            );
            currentToken = (res.data?['access_token'] ?? '').toString();
            return currentToken;
          },
          retryDio: refreshDio,
        ),
      );

      final res = await mainDio.get<dynamic>('/api/v1/medications');
      expect(res.statusCode, 200);
      expect(adapter.refreshCalls, 1);
      expect(currentToken, 'refreshed_jwt_token');
    });

    test('CareCircleDirectoryEntry, HealthcareChatState, CaregiverPortalBloc & DoctorPortalBloc contracts', () {
      const entry = CareCircleDirectoryEntry(
        id: 'link-uuid-1',
        linkId: 'link-uuid-1',
        userId: 'doc-user-uuid-1',
        nameAr: 'د. أحمد',
        roleCategory: 'DOCTOR',
        roleBadgeAr: 'طبيب مرتبط',
        subtitleAr: 'قلب وأوعية',
        publicCode: 'DOC-100',
        phone: '+201012345678',
        isConnected: true,
      );
      expect(entry.linkId, isNot(equals(entry.userId)));
      expect(entry.userId, 'doc-user-uuid-1');

      const chatRoom = ChatRoomSummary(
        roomId: 'rm-1',
        participantId: 'doc-user-uuid-1',
        participantNameAr: 'د. أحمد',
        roleBadgeAr: 'طبيب',
        lastMessageAr: 'أهلاً',
        timestampAr: '10:00',
        accentKind: 'DOCTOR',
      );
      expect(chatRoom.participantId, 'doc-user-uuid-1');

      final chatState = HealthcareChatState.initial().copyWith(
        rooms: const [chatRoom],
        feedbackAr: 'تم الإرسال',
        feedbackNonce: 1,
      );
      expect(chatState.feedbackNonce, 1);
      expect(chatState.roomById('rm-1')?.participantId, 'doc-user-uuid-1');

      final careBloc = CaregiverPortalBloc();
      expect(careBloc.state.linkedSeniors, isEmpty);
      careBloc.close();

      final docBloc = DoctorPortalBloc();
      expect(docBloc.state.noteForPatient('missing'), contains('لا توجد ملاحظات'));
      docBloc.close();

      final profState = ProfileSettingsState.initial();
      expect(profState.notifications, isEmpty);
    });
  });
}
