import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';

class MemberAbacPermissions extends Equatable {
  final bool allowMedAlerts;
  final bool allowVitalsView;
  final bool allowSosAlerts;

  const MemberAbacPermissions({
    this.allowMedAlerts = true,
    this.allowVitalsView = true,
    this.allowSosAlerts = true,
  });

  MemberAbacPermissions copyWith({
    bool? allowMedAlerts,
    bool? allowVitalsView,
    bool? allowSosAlerts,
  }) =>
      MemberAbacPermissions(
        allowMedAlerts: allowMedAlerts ?? this.allowMedAlerts,
        allowVitalsView: allowVitalsView ?? this.allowVitalsView,
        allowSosAlerts: allowSosAlerts ?? this.allowSosAlerts,
      );

  @override
  List<Object?> get props => [allowMedAlerts, allowVitalsView, allowSosAlerts];
}

class CareCircleDirectoryEntry extends Equatable {
  final String id; // Link UUID when connected, User UUID in directory
  final String? linkId;
  final String? userId; // Actual User UUID for chat/appointments
  final String nameAr;
  final String roleCategory; // DOCTOR | CAREGIVER | PHARMACY
  final String roleBadgeAr;
  final String subtitleAr;
  final String publicCode;
  final String phone;
  final String chatRoomId;
  final bool isConnected;
  final bool isPending;

  const CareCircleDirectoryEntry({
    required this.id,
    this.linkId,
    this.userId,
    required this.nameAr,
    required this.roleCategory,
    required this.roleBadgeAr,
    required this.subtitleAr,
    required this.publicCode,
    this.phone = '',
    this.chatRoomId = '',
    this.isConnected = false,
    this.isPending = false,
  });

  CareCircleDirectoryEntry copyWith({
    String? linkId,
    String? userId,
    String? phone,
    bool? isConnected,
    bool? isPending,
    String? chatRoomId,
  }) =>
      CareCircleDirectoryEntry(
        id: id,
        linkId: linkId ?? this.linkId,
        userId: userId ?? this.userId,
        nameAr: nameAr,
        roleCategory: roleCategory,
        roleBadgeAr: roleBadgeAr,
        subtitleAr: subtitleAr,
        publicCode: publicCode,
        phone: phone ?? this.phone,
        chatRoomId: chatRoomId ?? this.chatRoomId,
        isConnected: isConnected ?? this.isConnected,
        isPending: isPending ?? this.isPending,
      );

  @override
  List<Object?> get props => [
        id,
        linkId,
        userId,
        nameAr,
        roleCategory,
        publicCode,
        phone,
        isConnected,
        isPending,
      ];
}

sealed class CareCircleQrEvent extends Equatable {
  const CareCircleQrEvent();
  @override
  List<Object?> get props => [];
}

class CareCircleHydrationRequested extends CareCircleQrEvent {
  const CareCircleHydrationRequested();
}

class CareCircleResetRequested extends CareCircleQrEvent {
  const CareCircleResetRequested();
}

class CareDirectoryFilterChanged extends CareCircleQrEvent {
  final String category; // ALL | DOCTOR | CAREGIVER | PHARMACY
  const CareDirectoryFilterChanged(this.category);
  @override
  List<Object?> get props => [category];
}

class CareDirectorySearchUpdated extends CareCircleQrEvent {
  final String query;
  const CareDirectorySearchUpdated(this.query);
  @override
  List<Object?> get props => [query];
}

class CareConnectionRequested extends CareCircleQrEvent {
  final String entryId;
  const CareConnectionRequested(this.entryId);
  @override
  List<Object?> get props => [entryId];
}

class CareQrTokenRequested extends CareCircleQrEvent {
  const CareQrTokenRequested();
}

class CareQrScannedOrCodeJoined extends CareCircleQrEvent {
  final String? qrToken;
  final String? publicSanadCode;
  final String? kinshipAr;
  const CareQrScannedOrCodeJoined({
    this.qrToken,
    this.publicSanadCode,
    this.kinshipAr,
  });
  @override
  List<Object?> get props => [qrToken, publicSanadCode, kinshipAr];
}

class QrPreviewTabChanged extends CareCircleQrEvent {
  final String previewMode; // NEW_DOCTOR | ALREADY_LINKED | PENDING_REQUEST
  const QrPreviewTabChanged(this.previewMode);
  @override
  List<Object?> get props => [previewMode];
}

class LinkedMemberRoleSwitched extends CareCircleQrEvent {
  final String roleView; // DOCTOR | CAREGIVER
  const LinkedMemberRoleSwitched(this.roleView);
  @override
  List<Object?> get props => [roleView];
}

class LinkedMemberPermissionToggled extends CareCircleQrEvent {
  final String permissionKey; // MED_ALERTS | VITALS_VIEW | SOS_ALERTS
  final String? memberId;
  const LinkedMemberPermissionToggled(this.permissionKey, {this.memberId});
  @override
  List<Object?> get props => [permissionKey, memberId];
}

class LinkedMemberRevoked extends CareCircleQrEvent {
  final String memberId;
  const LinkedMemberRevoked(this.memberId);
  @override
  List<Object?> get props => [memberId];
}

class CareCircleQrState extends Equatable {
  final String selectedCategory;
  final String searchQuery;
  final List<CareCircleDirectoryEntry> directoryEntries;
  final String qrPreviewMode;
  final String? activeQrToken;
  final String activeLinkedRoleView; // DOCTOR | CAREGIVER
  final Map<String, MemberAbacPermissions> permissionsByMemberId;
  final bool isLoading;
  final String? feedbackAr;
  final int feedbackNonce;

  const CareCircleQrState({
    this.selectedCategory = 'ALL',
    this.searchQuery = '',
    required this.directoryEntries,
    this.qrPreviewMode = 'NEW_DOCTOR',
    this.activeQrToken,
    this.activeLinkedRoleView = 'DOCTOR',
    this.permissionsByMemberId = const {},
    this.isLoading = false,
    this.feedbackAr,
    this.feedbackNonce = 0,
  });

  factory CareCircleQrState.initial() => const CareCircleQrState(
        directoryEntries: [],
      );

  MemberAbacPermissions permissionsFor(String memberId) =>
      permissionsByMemberId[memberId] ?? const MemberAbacPermissions();

  String? get _activePrimaryMemberId {
    final matching = directoryEntries.where(
      (e) => e.roleCategory == activeLinkedRoleView && e.isConnected,
    );
    return matching.firstOrNull?.id;
  }

  bool get allowMedAlerts => _activePrimaryMemberId != null
      ? permissionsFor(_activePrimaryMemberId!).allowMedAlerts
      : false;
  bool get allowVitalsView => _activePrimaryMemberId != null
      ? permissionsFor(_activePrimaryMemberId!).allowVitalsView
      : false;
  bool get allowSosAlerts => _activePrimaryMemberId != null
      ? permissionsFor(_activePrimaryMemberId!).allowSosAlerts
      : false;

  List<CareCircleDirectoryEntry> get filteredEntries {
    return directoryEntries.where((e) {
      final matchesCat =
          selectedCategory == 'ALL' || e.roleCategory == selectedCategory;
      final q = searchQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          e.nameAr.toLowerCase().contains(q) ||
          e.publicCode.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();
  }

  CareCircleQrState copyWith({
    String? selectedCategory,
    String? searchQuery,
    List<CareCircleDirectoryEntry>? directoryEntries,
    String? qrPreviewMode,
    String? activeQrToken,
    String? activeLinkedRoleView,
    Map<String, MemberAbacPermissions>? permissionsByMemberId,
    bool? isLoading,
    String? feedbackAr,
    int? feedbackNonce,
  }) =>
      CareCircleQrState(
        selectedCategory: selectedCategory ?? this.selectedCategory,
        searchQuery: searchQuery ?? this.searchQuery,
        directoryEntries: directoryEntries ?? this.directoryEntries,
        qrPreviewMode: qrPreviewMode ?? this.qrPreviewMode,
        activeQrToken: activeQrToken ?? this.activeQrToken,
        activeLinkedRoleView: activeLinkedRoleView ?? this.activeLinkedRoleView,
        permissionsByMemberId:
            permissionsByMemberId ?? this.permissionsByMemberId,
        isLoading: isLoading ?? false,
        feedbackAr: feedbackAr,
        feedbackNonce: feedbackNonce ?? this.feedbackNonce,
      );

  @override
  List<Object?> get props => [
        selectedCategory,
        searchQuery,
        directoryEntries,
        qrPreviewMode,
        activeQrToken,
        activeLinkedRoleView,
        permissionsByMemberId,
        isLoading,
        feedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 13] CareCircleQrBloc — Covers Screens 26, 30, 25 (`droppable()` + live RS256 QR invites + ABAC persistence).
class CareCircleQrBloc extends Bloc<CareCircleQrEvent, CareCircleQrState> {
  StreamSubscription<SanadSocketEvent>? _socketSub;

  CareCircleQrBloc() : super(CareCircleQrState.initial()) {
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSub = sl<SanadRealtimeSocketClient>().events.listen((evt) {
        if (isClosed) return;
        if (evt.eventName == 'session:care_link_revoked') {
          add(const CareCircleHydrationRequested());
        }
      });
    }
    on<CareCircleHydrationRequested>(_onHydrate, transformer: restartable());
    on<CareCircleResetRequested>(
        (_, emit) => emit(CareCircleQrState.initial()));
    on<CareDirectoryFilterChanged>(
      (e, emit) => emit(state.copyWith(selectedCategory: e.category)),
    );
    on<CareDirectorySearchUpdated>(
      (e, emit) => emit(state.copyWith(searchQuery: e.query)),
    );
    on<CareConnectionRequested>(_onConnectionRequested,
        transformer: droppable());
    on<CareQrTokenRequested>(_onGenerateQrToken, transformer: droppable());
    on<CareQrScannedOrCodeJoined>(_onJoinViaQrOrCode, transformer: droppable());
    on<QrPreviewTabChanged>(
      (e, emit) => emit(state.copyWith(qrPreviewMode: e.previewMode)),
    );
    on<LinkedMemberRoleSwitched>(
      (e, emit) => emit(state.copyWith(activeLinkedRoleView: e.roleView)),
    );
    on<LinkedMemberPermissionToggled>(_onPermissionToggled,
        transformer: droppable());
    on<LinkedMemberRevoked>(_onRevoked, transformer: droppable());

    add(const CareCircleHydrationRequested());
  }

  Future<void> _onHydrate(
    CareCircleHydrationRequested event,
    Emitter<CareCircleQrState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    emit(state.copyWith(isLoading: true));

    final entries = <CareCircleDirectoryEntry>[];
    final perms = <String, MemberAbacPermissions>{};
    final connectedCodes = <String>{};

    if (repo.localStandaloneMode ||
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        final rawMembers =
            await repo.fetchCareCircleMemberMaps(updateHiveCache: true);
        for (final m in rawMembers) {
          final linkId = (m['link_id'] ?? m['id'] ?? '').toString();
          final memberUserId =
              (m['member_id'] ?? m['member_user_id'] ?? linkId).toString();
          final code = (m['public_sanad_code'] ?? '').toString();
          final role = (m['role'] ?? m['member_role'] ?? 'CAREGIVER')
              .toString()
              .toUpperCase();
          if (linkId.isEmpty) continue;
          connectedCodes.add(code);
          entries.add(CareCircleDirectoryEntry(
            id: linkId,
            linkId: linkId,
            userId: memberUserId,
            nameAr: (m['member_name_ar'] ?? m['full_name_ar'] ?? '').toString(),
            roleCategory: role,
            roleBadgeAr: role == 'DOCTOR' ? 'طبيب مرتبط' : 'مرافق عائلي',
            subtitleAr: (m['kinship_with_patient'] ??
                    m['specialty_title'] ??
                    m['phone_e164'] ??
                    '')
                .toString(),
            publicCode: code,
            phone: (m['phone_e164'] ?? '').toString(),
            chatRoomId: (m['chat_room_id'] ?? '').toString(),
            isConnected: true,
          ));
          perms[linkId] = MemberAbacPermissions(
            allowMedAlerts: m['can_receive_med_alerts'] as bool? ?? true,
            allowVitalsView: m['can_view_daily_vitals'] as bool? ?? true,
            allowSosAlerts: m['can_receive_sos_alerts'] as bool? ?? true,
          );
        }
      } catch (_) {
        for (final m in repo.loadCachedCareMembers()) {
          connectedCodes.add(m.publicCode);
          entries.add(CareCircleDirectoryEntry(
            id: m.id,
            linkId: m.id,
            nameAr: m.fullNameAr,
            roleCategory: m.role.toUpperCase(),
            roleBadgeAr:
                m.role.toUpperCase() == 'DOCTOR' ? 'طبيب مرتبط' : 'مرافق عائلي',
            subtitleAr: m.subtitleAr,
            publicCode: m.publicCode,
            phone: m.phone,
            isConnected: true,
          ));
          perms[m.id] = MemberAbacPermissions(
            allowMedAlerts: m.canReceiveMedAlerts,
            allowVitalsView: m.canViewDailyVitals,
            allowSosAlerts: m.canReceiveSosAlerts,
          );
        }
      }

      try {
        final doctors = await repo.fetchApprovedDoctorsDirectory();
        for (final d in doctors) {
          final code = (d['public_sanad_code'] ?? '').toString();
          if (connectedCodes.contains(code)) continue;
          final uid = (d['id'] ?? '').toString();
          entries.add(CareCircleDirectoryEntry(
            id: uid,
            userId: uid,
            nameAr: (d['full_name_ar'] ?? '').toString(),
            roleCategory: 'DOCTOR',
            roleBadgeAr: 'طبيب موثق',
            subtitleAr:
                '${d['specialty_title'] ?? "طبيب"} — ${d['clinic_or_hospital_name'] ?? ""}',
            publicCode: code,
            phone: (d['phone_e164'] ?? '').toString(),
            isConnected: false,
          ));
        }
      } catch (_) {}

      try {
        final pharmacies = await repo.fetchApprovedPharmaciesDirectory();
        for (final p in pharmacies) {
          final uid = (p['id'] ?? '').toString();
          final code = (p['public_sanad_code'] ?? '').toString();
          if (code.isNotEmpty && connectedCodes.contains(code)) continue;
          entries.add(CareCircleDirectoryEntry(
            id: uid,
            userId: uid,
            nameAr:
                (p['pharmacy_name_ar'] ?? p['full_name_ar'] ?? '').toString(),
            roleCategory: 'PHARMACY',
            roleBadgeAr: 'صيدلية معتمدة',
            subtitleAr: (p['district_address_ar'] ?? 'صيدلية معتمدة في سَنَد')
                .toString(),
            publicCode: code,
            phone: (p['phone_e164'] ?? '').toString(),
            isConnected: false,
          ));
        }
      } catch (_) {}
    } else {
      for (final m in repo.loadCachedCareMembers()) {
        entries.add(CareCircleDirectoryEntry(
          id: m.id,
          linkId: m.id,
          nameAr: m.fullNameAr,
          roleCategory: m.role.toUpperCase(),
          roleBadgeAr:
              m.role.toUpperCase() == 'DOCTOR' ? 'طبيب مرتبط' : 'مرافق عائلي',
          subtitleAr: m.subtitleAr,
          publicCode: m.publicCode,
          phone: m.phone,
          isConnected: true,
        ));
        perms[m.id] = MemberAbacPermissions(
          allowMedAlerts: m.canReceiveMedAlerts,
          allowVitalsView: m.canViewDailyVitals,
          allowSosAlerts: m.canReceiveSosAlerts,
        );
      }
    }

    emit(state.copyWith(
      directoryEntries: entries,
      permissionsByMemberId: perms,
    ));
  }

  Future<void> _onGenerateQrToken(
    CareQrTokenRequested event,
    Emitter<CareCircleQrState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    try {
      final res =
          await sl<SanadOfflineFirstRepository>().generateCareCircleQrToken();
      final token = (res['qr_token'] ?? '').toString();
      emit(state.copyWith(
        activeQrToken: token,
        feedbackAr:
            'تم إصدار رمز دعوة RS256 صالح لمدة 5 دقائق (للاستخدام مرة واحدة).',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } catch (_) {
      emit(state.copyWith(
        feedbackAr: 'تعذر إصدار رمز QR من الخادم الآن.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onConnectionRequested(
    CareConnectionRequested event,
    Emitter<CareCircleQrState> emit,
  ) async {
    final target =
        state.directoryEntries.where((e) => e.id == event.entryId).firstOrNull;
    if (target == null || !sl.isRegistered<SanadOfflineFirstRepository>()) {
      return;
    }
    try {
      await sl<SanadOfflineFirstRepository>().joinCareCircle(
        publicSanadCode: target.publicCode,
      );
      add(const CareCircleHydrationRequested());
      emit(state.copyWith(
        feedbackAr: 'تم ربط ${target.nameAr} بدائرة رعايتك بنجاح.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? (e.response?.data['detail'] ?? 'تعذر الربط الآن.').toString()
          : 'تعذر الربط الآن.';
      emit(state.copyWith(
        feedbackAr: msg,
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onJoinViaQrOrCode(
    CareQrScannedOrCodeJoined event,
    Emitter<CareCircleQrState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    emit(state.copyWith(isLoading: true));
    try {
      await sl<SanadOfflineFirstRepository>().joinCareCircle(
        qrToken: event.qrToken,
        publicSanadCode: event.publicSanadCode,
        kinshipWithPatient: event.kinshipAr,
      );
      add(const CareCircleHydrationRequested());
      emit(state.copyWith(
        feedbackAr: 'تم الربط في دائرة الرعاية بنجاح بتوقيع RS256 موثق.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    } on DioException catch (e) {
      final detail = (e.response?.data is Map)
          ? (e.response?.data['detail'] ?? 'الرمز غير صالح أو منتهي الصلاحية.')
              .toString()
          : 'تعذر إتمام الربط الآن.';
      emit(state.copyWith(
        feedbackAr: detail,
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onPermissionToggled(
    LinkedMemberPermissionToggled event,
    Emitter<CareCircleQrState> emit,
  ) async {
    final key = event.memberId ?? _activePrimaryMemberIdFrom(state);
    if (key == null) return;
    final current = state.permissionsFor(key);
    final updatedPerm = switch (event.permissionKey) {
      'MED_ALERTS' => current.copyWith(allowMedAlerts: !current.allowMedAlerts),
      'VITALS_VIEW' =>
        current.copyWith(allowVitalsView: !current.allowVitalsView),
      'SOS_ALERTS' => current.copyWith(allowSosAlerts: !current.allowSosAlerts),
      _ => current,
    };

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      final repo = sl<SanadOfflineFirstRepository>();
      if (!repo.localStandaloneMode &&
          SanadServiceLocator.currentJwtAccessToken == null) {
        emit(state.copyWith(
          feedbackAr: 'يجب تسجيل الدخول لتعديل صلاحيات الوصول (ABAC).',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }

      try {
        await repo.updateCareCirclePermissions(
          linkId: key,
          permissions: {
            'can_receive_med_alerts': updatedPerm.allowMedAlerts,
            'can_view_daily_vitals': updatedPerm.allowVitalsView,
            'can_receive_sos_alerts': updatedPerm.allowSosAlerts,
          },
        );
      } catch (_) {
        emit(state.copyWith(
          feedbackAr: 'تعذر تحديث صلاحيات الوصول على الخادم؛ تحقق من اتصالك.',
          feedbackNonce: state.feedbackNonce + 1,
        ));
        return;
      }
    }

    final nextMap =
        Map<String, MemberAbacPermissions>.from(state.permissionsByMemberId)
          ..[key] = updatedPerm;
    emit(state.copyWith(
      permissionsByMemberId: nextMap,
      feedbackAr: 'تم تحديث صلاحيات الوصول (ABAC) بنجاح.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  String? _activePrimaryMemberIdFrom(CareCircleQrState s) {
    final m = s.directoryEntries.where(
        (e) => e.roleCategory == s.activeLinkedRoleView && e.isConnected);
    return m.firstOrNull?.id;
  }

  Future<void> _onRevoked(
    LinkedMemberRevoked event,
    Emitter<CareCircleQrState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        feedbackAr: 'يجب تسجيل الدخول لإلغاء ربط العضو على الخادم.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    try {
      await repo.revokeCareCircleLink(event.memberId);
    } catch (_) {
      emit(state.copyWith(
        feedbackAr: 'تعذر إلغاء ربط الحساب على الخادم؛ حاول مرة أخرى.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }
    final updated = state.directoryEntries
        .where((item) => item.id != event.memberId)
        .toList();
    emit(state.copyWith(
      directoryEntries: updated,
      feedbackAr: 'تم إلغاء ربط الحساب وإيقاف جميع صلاحيات الوصول فوراً.',
      feedbackNonce: state.feedbackNonce + 1,
    ));
  }

  @override
  Future<void> close() {
    _socketSub?.cancel();
    return super.close();
  }
}
