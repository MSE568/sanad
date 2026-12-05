import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/sanad_network_clients.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/storage/hive/adapters/sanad_hive_models.dart';
import '../../../../core/storage/hive/hive_box_names.dart';
import '../../../../core/storage/hive/hive_initializer.dart';

class ChatRoomSummary extends Equatable {
  final String roomId;
  final String participantId;
  final String participantNameAr;
  final String roleBadgeAr;
  final String lastMessageAr;
  final String timestampAr;
  final int unreadCount;
  final String accentKind; // DOCTOR | CAREGIVER | PHARMACY
  final String phone;

  const ChatRoomSummary({
    required this.roomId,
    this.participantId = '',
    required this.participantNameAr,
    required this.roleBadgeAr,
    required this.lastMessageAr,
    required this.timestampAr,
    this.unreadCount = 0,
    required this.accentKind,
    this.phone = '',
  });

  ChatRoomSummary copyWith({
    String? lastMessageAr,
    String? timestampAr,
    int? unreadCount,
  }) =>
      ChatRoomSummary(
        roomId: roomId,
        participantId: participantId,
        participantNameAr: participantNameAr,
        roleBadgeAr: roleBadgeAr,
        lastMessageAr: lastMessageAr ?? this.lastMessageAr,
        timestampAr: timestampAr ?? this.timestampAr,
        unreadCount: unreadCount ?? this.unreadCount,
        accentKind: accentKind,
        phone: phone,
      );

  @override
  List<Object?> get props => [
        roomId,
        participantId,
        participantNameAr,
        lastMessageAr,
        timestampAr,
        unreadCount,
      ];
}

class DirectChatBubble extends Equatable {
  final String id;
  final String senderLabelAr;
  final String textAr;
  final String timeAr;
  final bool isOutgoing;

  const DirectChatBubble({
    required this.id,
    required this.senderLabelAr,
    required this.textAr,
    required this.timeAr,
    required this.isOutgoing,
  });

  @override
  List<Object?> get props => [id, textAr, timeAr, isOutgoing];
}

sealed class HealthcareChatEvent extends Equatable {
  const HealthcareChatEvent();
  @override
  List<Object?> get props => [];
}

class ChatInboxHydrationRequested extends HealthcareChatEvent {
  const ChatInboxHydrationRequested();
}

class ChatResetRequested extends HealthcareChatEvent {
  const ChatResetRequested();
}

class ChatRoomOpened extends HealthcareChatEvent {
  final String roomId;
  const ChatRoomOpened(this.roomId);
  @override
  List<Object?> get props => [roomId];
}

class ChatDirectRoomWithUserRequested extends HealthcareChatEvent {
  final String participantUserId;
  final String? participantRole;
  const ChatDirectRoomWithUserRequested({
    required this.participantUserId,
    this.participantRole,
  });
  @override
  List<Object?> get props => [participantUserId, participantRole];
}

class ChatMessageSent extends HealthcareChatEvent {
  final String textAr;
  final String? roomId;
  final String messageType;
  final File? attachmentFile;
  const ChatMessageSent(
    this.textAr, {
    this.roomId,
    this.messageType = 'TEXT',
    this.attachmentFile,
  });
  @override
  List<Object?> get props => [textAr, roomId, messageType, attachmentFile?.path];
}

class ChatSearchFilterChanged extends HealthcareChatEvent {
  final String query;
  const ChatSearchFilterChanged(this.query);
  @override
  List<Object?> get props => [query];
}

class _IncomingChatMessageArrived extends HealthcareChatEvent {
  final Map<String, dynamic> payload;
  const _IncomingChatMessageArrived(this.payload);
  @override
  List<Object?> get props => [payload];
}

class HealthcareChatState extends Equatable {
  final String searchQuery;
  final String activeRoomId;
  final List<ChatRoomSummary> rooms;
  final Map<String, List<DirectChatBubble>> messagesByRoomId;
  final bool isLoading;
  final String? feedbackAr;
  final int feedbackNonce;

  const HealthcareChatState({
    this.searchQuery = '',
    this.activeRoomId = '',
    required this.rooms,
    required this.messagesByRoomId,
    this.isLoading = false,
    this.feedbackAr,
    this.feedbackNonce = 0,
  });

  factory HealthcareChatState.initial() => const HealthcareChatState(
        rooms: [],
        messagesByRoomId: {},
      );

  List<DirectChatBubble> messagesForRoom(String roomId) =>
      messagesByRoomId[roomId] ?? const [];

  ChatRoomSummary? roomById(String roomId) =>
      rooms.where((r) => r.roomId == roomId).firstOrNull;

  List<DirectChatBubble> get activeRoomMessages =>
      messagesForRoom(activeRoomId);

  List<ChatRoomSummary> get filteredRooms {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return rooms;
    return rooms
        .where((r) =>
            r.participantNameAr.toLowerCase().contains(q) ||
            r.lastMessageAr.toLowerCase().contains(q))
        .toList();
  }

  HealthcareChatState copyWith({
    String? searchQuery,
    String? activeRoomId,
    List<ChatRoomSummary>? rooms,
    Map<String, List<DirectChatBubble>>? messagesByRoomId,
    bool? isLoading,
    String? feedbackAr,
    int? feedbackNonce,
  }) =>
      HealthcareChatState(
        searchQuery: searchQuery ?? this.searchQuery,
        activeRoomId: activeRoomId ?? this.activeRoomId,
        rooms: rooms ?? this.rooms,
        messagesByRoomId: messagesByRoomId ?? this.messagesByRoomId,
        isLoading: isLoading ?? false,
        feedbackAr: feedbackAr,
        feedbackNonce: feedbackNonce ?? this.feedbackNonce,
      );

  @override
  List<Object?> get props => [
        searchQuery,
        activeRoomId,
        rooms,
        messagesByRoomId,
        isLoading,
        feedbackAr,
        feedbackNonce,
      ];
}

/// [Bloc 14] HealthcareChatBloc — Covers Screens 29, 31 (`sequential()`, live REST + Socket.IO + Hive).
class HealthcareChatBloc
    extends Bloc<HealthcareChatEvent, HealthcareChatState> {
  StreamSubscription<SanadSocketEvent>? _socketSub;

  HealthcareChatBloc() : super(HealthcareChatState.initial()) {
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      _socketSub = sl<SanadRealtimeSocketClient>().events.listen((evt) {
        if ((evt.eventName == 'chat:message_received' ||
                evt.eventName == 'chat_message_received') &&
            !isClosed) {
          add(_IncomingChatMessageArrived(evt.payload));
        }
      });
    }

    on<ChatInboxHydrationRequested>(_onHydrateRooms, transformer: restartable());
    on<ChatResetRequested>((_, emit) => emit(HealthcareChatState.initial()));
    on<ChatSearchFilterChanged>(
      (e, emit) => emit(state.copyWith(searchQuery: e.query)),
    );
    on<ChatRoomOpened>(_onRoomOpened, transformer: restartable());
    on<ChatDirectRoomWithUserRequested>(
      _onCreateOrOpenDirectRoom,
      transformer: droppable(),
    );
    on<ChatMessageSent>(_onMessageSent, transformer: sequential());
    on<_IncomingChatMessageArrived>(_onIncomingMessage);

    add(const ChatInboxHydrationRequested());
  }

  String? _myUserId() {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return null;
    return sl<SanadOfflineFirstRepository>().loadCachedUserProfile()?.id;
  }

  Future<void> _saveCachedRooms(List<ChatRoomSummary> rooms) async {
    if (!SanadHiveInitializer.isReady || !Hive.isBoxOpen(HiveBoxNames.localStore)) {
      return;
    }
    final key = 'sanad_chat_rooms_${_myUserId() ?? 'local'}';
    final encoded = jsonEncode(
      rooms
          .map((r) => {
                'room_id': r.roomId,
                'participant_id': r.participantId,
                'participant_name_ar': r.participantNameAr,
                'role_badge_ar': r.roleBadgeAr,
                'last_message_text': r.lastMessageAr,
                'last_message_time_ar': r.timestampAr,
                'unread_count': r.unreadCount,
                'accent_kind': r.accentKind,
                'participant_phone': r.phone,
              })
          .toList(),
    );
    await Hive.box<String>(HiveBoxNames.localStore).put(key, encoded);
  }

  List<ChatRoomSummary> _loadCachedRooms() {
    if (!SanadHiveInitializer.isReady || !Hive.isBoxOpen(HiveBoxNames.localStore)) {
      return const [];
    }
    final key = 'sanad_chat_rooms_${_myUserId() ?? 'local'}';
    final raw = Hive.box<String>(HiveBoxNames.localStore).get(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map>().map((e) {
        final m = Map<String, dynamic>.from(e);
        return ChatRoomSummary(
          roomId: (m['room_id'] ?? '').toString(),
          participantId: (m['participant_id'] ?? '').toString(),
          participantNameAr: (m['participant_name_ar'] ?? '').toString(),
          roleBadgeAr: (m['role_badge_ar'] ?? '').toString(),
          lastMessageAr: (m['last_message_text'] ?? '').toString(),
          timestampAr: (m['last_message_time_ar'] ?? '').toString(),
          unreadCount: (m['unread_count'] as num?)?.toInt() ?? 0,
          accentKind: (m['accent_kind'] ?? 'CAREGIVER').toString(),
          phone: (m['participant_phone'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _onHydrateRooms(
    ChatInboxHydrationRequested event,
    Emitter<HealthcareChatState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    emit(state.copyWith(isLoading: true));
    try {
      final rawRooms = await repo.fetchChatRooms();
      final rooms = <ChatRoomSummary>[];
      for (final r in rawRooms) {
        final rid = (r['room_id'] ?? r['id'] ?? '').toString();
        if (rid.isEmpty) continue;
        final role =
            (r['participant_role'] ?? 'CAREGIVER').toString().toUpperCase();
        rooms.add(ChatRoomSummary(
          roomId: rid,
          participantId:
              (r['participant_user_id'] ?? r['participant_id'] ?? '').toString(),
          participantNameAr:
              (r['participant_name_ar'] ?? r['title_ar'] ?? 'محادثة طبية')
                  .toString(),
          roleBadgeAr: role == 'DOCTOR'
              ? 'طبيب'
              : (role == 'PHARMACY' ? 'صيدلية معتمدة' : 'مرافق'),
          lastMessageAr: (r['last_message_text'] ?? '').toString(),
          timestampAr: (r['last_message_time_ar'] ?? '').toString(),
          unreadCount: (r['unread_count'] as num?)?.toInt() ?? 0,
          accentKind: role,
          phone: (r['participant_phone'] ?? '').toString(),
        ));
      }
      await _saveCachedRooms(rooms);
      emit(state.copyWith(
        rooms: rooms,
        activeRoomId: state.activeRoomId.isNotEmpty
            ? state.activeRoomId
            : (rooms.isNotEmpty ? rooms.first.roomId : ''),
      ));
    } catch (_) {
      final cached = state.rooms.isNotEmpty ? state.rooms : _loadCachedRooms();
      emit(state.copyWith(
        rooms: cached,
        feedbackAr: 'تعذر تحديث قائمة المحادثات حالياً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onCreateOrOpenDirectRoom(
    ChatDirectRoomWithUserRequested event,
    Emitter<HealthcareChatState> emit,
  ) async {
    if (!sl.isRegistered<SanadOfflineFirstRepository>()) return;
    final repo = sl<SanadOfflineFirstRepository>();
    if (!repo.localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      return;
    }
    try {
      final room = await repo.createOrGetChatRoom(
        participantId: event.participantUserId,
        participantRole: event.participantRole,
      );
      final rid = (room['room_id'] ?? room['id'] ?? '').toString();
      if (rid.isNotEmpty) {
        final role =
            (room['participant_role'] ?? event.participantRole ?? 'CAREGIVER')
                .toString()
                .toUpperCase();
        final summary = ChatRoomSummary(
          roomId: rid,
          participantId: (room['participant_user_id'] ??
                  room['participant_id'] ??
                  event.participantUserId)
              .toString(),
          participantNameAr:
              (room['participant_name_ar'] ?? room['title_ar'] ?? 'محادثة مباشرة')
                  .toString(),
          roleBadgeAr: role == 'DOCTOR'
              ? 'طبيب'
              : (role == 'PHARMACY' ? 'صيدلية معتمدة' : 'مرافق'),
          lastMessageAr: (room['last_message_text'] ?? '').toString(),
          timestampAr: (room['last_message_time_ar'] ?? '').toString(),
          unreadCount: 0,
          accentKind: role,
          phone: (room['participant_phone'] ?? '').toString(),
        );
        final exists = state.rooms.any((r) => r.roomId == rid);
        final nextRooms = exists ? state.rooms : [summary, ...state.rooms];
        await _saveCachedRooms(nextRooms);
        emit(state.copyWith(rooms: nextRooms, activeRoomId: rid));
        add(ChatRoomOpened(rid));
      }
    } catch (_) {
      emit(state.copyWith(
        feedbackAr: 'تعذر فتح المحادثة المباشرة حالياً.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  Future<void> _onRoomOpened(
    ChatRoomOpened event,
    Emitter<HealthcareChatState> emit,
  ) async {
    if (event.roomId.isEmpty) return;
    if (sl.isRegistered<SanadRealtimeSocketClient>()) {
      sl<SanadRealtimeSocketClient>().joinChatRoom(event.roomId);
    }

    final updatedRooms = state.rooms.map((r) {
      if (r.roomId != event.roomId) return r;
      return r.copyWith(unreadCount: 0);
    }).toList();

    final repo = sl.isRegistered<SanadOfflineFirstRepository>()
        ? sl<SanadOfflineFirstRepository>()
        : null;
    if (repo == null) {
      emit(state.copyWith(activeRoomId: event.roomId, rooms: updatedRooms));
      return;
    }

    // Immediate Hive messages
    final cached = repo.loadCachedChatMessages(event.roomId);
    final updatedMap =
        Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
    if (cached.isNotEmpty) {
      updatedMap[event.roomId] = cached
          .map((m) => DirectChatBubble(
                id: m.id,
                senderLabelAr: m.isOutgoing ? 'أنت' : 'المرسل',
                textAr: m.contentText,
                timeAr: m.createdAtIso.length >= 16
                    ? m.createdAtIso.substring(11, 16)
                    : '',
                isOutgoing: m.isOutgoing,
              ))
          .toList();
    }
    emit(state.copyWith(
      activeRoomId: event.roomId,
      rooms: updatedRooms,
      messagesByRoomId: updatedMap,
    ));

    if (repo.localStandaloneMode ||
        SanadServiceLocator.currentJwtAccessToken != null) {
      try {
        final msgs =
            await repo.fetchChatMessages(event.roomId, myUserId: _myUserId());
        final syncedMap =
            Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
        syncedMap[event.roomId] = msgs
            .map((m) => DirectChatBubble(
                  id: m.id,
                  senderLabelAr: m.isOutgoing ? 'أنت' : 'المرسل',
                  textAr: m.contentText,
                  timeAr: m.createdAtIso.length >= 16
                      ? m.createdAtIso.substring(11, 16)
                      : '',
                  isOutgoing: m.isOutgoing,
                ))
            .toList();
        emit(state.copyWith(
          activeRoomId: event.roomId,
          rooms: updatedRooms,
          messagesByRoomId: syncedMap,
        ));
      } catch (_) {}
    }
  }

  Future<void> _onMessageSent(
    ChatMessageSent event,
    Emitter<HealthcareChatState> emit,
  ) async {
    final trimmed = event.textAr.trim();
    if (trimmed.isEmpty && event.attachmentFile == null) return;
    final targetRoom =
        (event.roomId != null && event.roomId!.isNotEmpty)
            ? event.roomId!
            : state.activeRoomId;
    if (targetRoom.isEmpty) return;

    final hasRepo = sl.isRegistered<SanadOfflineFirstRepository>();
    final prevRooms = state.rooms;
    if (hasRepo &&
        !sl<SanadOfflineFirstRepository>().localStandaloneMode &&
        SanadServiceLocator.currentJwtAccessToken == null) {
      emit(state.copyWith(
        feedbackAr: 'يجب تسجيل الدخول والاتصال بالإنترنت لإرسال الرسائل.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
      return;
    }

    final msgId = 'msg_${DateTime.now().millisecondsSinceEpoch}';
    final displayBody =
        trimmed.isNotEmpty ? trimmed : 'مرفق طبي (${event.messageType})';
    final nextBubble = DirectChatBubble(
      id: msgId,
      senderLabelAr: 'أنت',
      textAr: displayBody,
      timeAr: hasRepo ? 'الآن ✓' : 'الآن ✓✓',
      isOutgoing: true,
    );

    final updatedMap =
        Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
    updatedMap[targetRoom] = [
      ...(updatedMap[targetRoom] ?? const []),
      nextBubble,
    ];

    final updatedRooms = state.rooms.map((r) {
      if (r.roomId != targetRoom) return r;
      return r.copyWith(
        lastMessageAr: displayBody,
        timestampAr: 'الآن',
        unreadCount: 0,
      );
    }).toList();

    emit(state.copyWith(
      activeRoomId: targetRoom,
      rooms: updatedRooms,
      messagesByRoomId: updatedMap,
    ));

    if (!hasRepo) {
      return;
    }

    try {
      final serverMsg = await sl<SanadOfflineFirstRepository>().sendChatMessage(
        roomId: targetRoom,
        contentText: displayBody,
        messageType: event.messageType,
        attachmentFile: event.attachmentFile,
      );
      final serverId = (serverMsg['id'] ?? '').toString();
      final finalId = serverId.isNotEmpty ? serverId : msgId;
      final reconciledMap =
          Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
      final roomList = List<DirectChatBubble>.from(
        reconciledMap[targetRoom] ?? const [],
      );
      final idx = roomList.indexWhere((m) => m.id == msgId);
      if (idx != -1) {
        roomList[idx] = DirectChatBubble(
          id: finalId,
          senderLabelAr: 'أنت',
          textAr: displayBody,
          timeAr: 'الآن ✓✓',
          isOutgoing: true,
        );
      }
      // Deduplicate if socket echo arrived while waiting for HTTP response.
      final seenIds = <String>{};
      reconciledMap[targetRoom] =
          roomList.where((m) => seenIds.add(m.id)).toList();

      if (SanadHiveInitializer.isReady &&
          Hive.isBoxOpen(HiveBoxNames.chatMessages)) {
        await Hive.box<ChatMessageHiveModel>(HiveBoxNames.chatMessages).put(
          finalId,
          ChatMessageHiveModel(
            id: finalId,
            roomId: targetRoom,
            senderId: _myUserId() ?? 'self',
            contentText: displayBody,
            createdAtIso: DateTime.now().toUtc().toIso8601String(),
            isOutgoing: true,
          ),
        );
      }

      await _saveCachedRooms(updatedRooms);
      emit(state.copyWith(
        activeRoomId: targetRoom,
        rooms: updatedRooms,
        messagesByRoomId: reconciledMap,
      ));
    } catch (_) {
      final revertedMap =
          Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
      revertedMap[targetRoom] = (revertedMap[targetRoom] ?? const [])
          .where((m) => m.id != msgId)
          .toList();
      emit(state.copyWith(
        rooms: prevRooms,
        messagesByRoomId: revertedMap,
        feedbackAr: 'تعذر إرسال الرسالة؛ تحقق من الاتصال وحاول مرة أخرى.',
        feedbackNonce: state.feedbackNonce + 1,
      ));
    }
  }

  void _onIncomingMessage(
    _IncomingChatMessageArrived event,
    Emitter<HealthcareChatState> emit,
  ) {
    final p = event.payload;
    final roomId = (p['room_id'] ?? '').toString();
    final id = (p['id'] ?? 'ws_${DateTime.now().millisecondsSinceEpoch}')
        .toString();
    final senderId = (p['sender_user_id'] ?? '').toString();
    final text = (p['content_text'] ?? '').toString();
    if (roomId.isEmpty || text.isEmpty) return;

    final existing = state.messagesForRoom(roomId);
    if (existing.any((m) => m.id == id)) return;
    final isOutgoing = senderId.isNotEmpty && senderId == _myUserId();
    final updatedMap =
        Map<String, List<DirectChatBubble>>.from(state.messagesByRoomId);
    updatedMap[roomId] = [
      ...existing,
      DirectChatBubble(
        id: id,
        senderLabelAr: isOutgoing ? 'أنت' : 'المرسل',
        textAr: text,
        timeAr: 'الآن',
        isOutgoing: isOutgoing,
      ),
    ];

    final updatedRooms = state.rooms.map((r) {
      if (r.roomId != roomId) return r;
      return r.copyWith(
        lastMessageAr: text,
        timestampAr: 'الآن',
        unreadCount:
            roomId == state.activeRoomId ? 0 : (r.unreadCount + 1),
      );
    }).toList();

    emit(state.copyWith(rooms: updatedRooms, messagesByRoomId: updatedMap));
  }

  @override
  Future<void> close() {
    _socketSub?.cancel();
    return super.close();
  }
}
