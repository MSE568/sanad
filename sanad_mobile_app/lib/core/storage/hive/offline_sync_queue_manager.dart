import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';
import 'package:uuid/uuid.dart';
import 'adapters/sanad_hive_models.dart';

class OfflineSyncQueueManager {
  final Box<OfflineSyncActionHiveModel> _queueBox;
  final Dio _dio;
  final Box<DeadLetterSyncHiveModel>? _deadLetterBox;
  bool _isSyncing = false;
  final Uuid _uuid = const Uuid();

  OfflineSyncQueueManager(
    this._queueBox,
    this._dio, [
    this._deadLetterBox,
  ]);

  int get pendingCount => _queueBox.length;
  int get deadLetterCount => _deadLetterBox?.length ?? 0;

  List<DeadLetterSyncHiveModel> loadDeadLetters() {
    if (_deadLetterBox == null || !_deadLetterBox.isOpen) return const [];
    return _deadLetterBox.values.toList()
      ..sort((a, b) => b.quarantinedAtIso.compareTo(a.quarantinedAtIso));
  }

  DeadLetterSyncHiveModel? getDeadLetter(String actionId) {
    if (_deadLetterBox == null || !_deadLetterBox.isOpen) return null;
    return _deadLetterBox.get(actionId);
  }

  Future<void> dismissDeadLetter(String actionId) async {
    if (_deadLetterBox != null && _deadLetterBox.isOpen) {
      await _deadLetterBox.delete(actionId);
    }
  }

  Future<void> retryDeadLetter(String actionId) async {
    if (_deadLetterBox == null || !_deadLetterBox.isOpen) return;
    final dead = _deadLetterBox.get(actionId);
    if (dead == null) return;
    await _deadLetterBox.delete(actionId);
    final newActionId = _uuid.v7();
    await _queueBox.put(
      newActionId,
      OfflineSyncActionHiveModel(
        actionId: newActionId,
        idempotencyKey: _uuid.v7(),
        entityType: dead.entityType,
        operation: dead.operation,
        payloadJson: dead.payloadJson,
        clientTimestampIso: DateTime.now().toUtc().toIso8601String(),
      ),
    );
  }

  Future<void> enqueue(OfflineSyncActionHiveModel action) async {
    await _queueBox.put(action.actionId, action);
  }

  /// Flushes UUIDv7-ordered causal operations and quarantines rejected items + dependents
  /// into [_deadLetterBox] without blocking independent operations (No Head-of-Line Blocking).
  Future<({int committed, int quarantined})> flushPendingQueue(
    String deviceId,
  ) async {
    if (_isSyncing || _queueBox.isEmpty) {
      return (committed: 0, quarantined: 0);
    }
    _isSyncing = true;
    try {
      final pending = _queueBox.values.toList()
        ..sort((a, b) => a.actionId.compareTo(b.actionId));

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/sync/offline-batch',
        data: {
          'device_id': deviceId,
          'operations': pending
              .map((item) => {
                    'action_id': item.actionId,
                    'depends_on_action_id': item.dependsOnActionId,
                    'idempotency_key': item.idempotencyKey,
                    'entity_type': item.entityType,
                    'operation': item.operation,
                    'payload': item.payloadJson,
                    'client_timestamp': item.clientTimestampIso,
                  })
              .toList(),
        },
      );

      final data = response.data ?? {};
      final committed =
          Set<String>.from((data['committed_action_ids'] as List?) ?? const []);
      final rawQuarantined =
          (data['quarantined_dead_letters'] as List?) ?? const [];
      final quarantinedById = <String, Map<String, dynamic>>{};
      for (final raw in rawQuarantined) {
        if (raw is Map) {
          final m = Map<String, dynamic>.from(raw);
          final id = m['action_id']?.toString() ?? '';
          if (id.isNotEmpty) quarantinedById[id] = m;
        }
      }

      final nowIso = DateTime.now().toUtc().toIso8601String();
      for (final item in pending) {
        if (committed.contains(item.actionId)) {
          await _queueBox.delete(item.actionId);
        } else if (quarantinedById.containsKey(item.actionId)) {
          final reason = quarantinedById[item.actionId]!;
          if (_deadLetterBox != null && _deadLetterBox.isOpen) {
            final failCode =
                (reason['failure_reason_code'] ?? reason['reason_code'] ?? 'CONFLICT')
                    .toString();
            await _deadLetterBox.put(
              item.actionId,
              DeadLetterSyncHiveModel(
                actionId: item.actionId,
                deadLetterId: reason['dead_letter_id']?.toString(),
                entityType: item.entityType,
                operation: item.operation,
                reasonCode: failCode,
                reasonAr: (reason['reason_ar'] ??
                        reason['detail'] ??
                        failCode)
                    .toString(),
                payloadJson: item.payloadJson,
                quarantinedAtIso: nowIso,
              ),
            );
          }
          await _queueBox.delete(item.actionId);
        }
      }
      return (committed: committed.length, quarantined: quarantinedById.length);
    } finally {
      _isSyncing = false;
    }
  }
}
