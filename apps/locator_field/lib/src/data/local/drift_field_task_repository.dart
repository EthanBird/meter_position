import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:locator_field/src/data/field_task_repository.dart';
import 'package:locator_field/src/data/local/field_database.dart';
import 'package:locator_field/src/data/local/field_state_codec.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

final class FieldPersistenceException implements Exception {
  const FieldPersistenceException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

/// 外勤端唯一可写仓储。
///
/// 每次业务动作必须通过 [saveDraft] 在同一事务中更新工作区、追加不可变事件，
/// 并创建 outbox 项。任意一步失败时三者全部回滚。
final class DriftFieldTaskRepository implements FieldTaskRepository {
  DriftFieldTaskRepository(
    this.database, {
    FieldStateCodec codec = const FieldStateCodec(),
    Future<void> Function()? transactionProbe,
  }) : _codec = codec,
       _transactionProbe = transactionProbe;

  final FieldDatabase database;
  final FieldStateCodec _codec;
  final Future<void> Function()? _transactionProbe;

  @override
  Future<List<FieldTask>> listTasks() async {
    final List<QueryRow> rows = await database.selectRows(
      'SELECT task_json FROM field_tasks '
      'ORDER BY updated_at DESC, task_id ASC',
    );
    return rows
        .map((QueryRow row) => _codec.decodeTask(row.read<String>('task_json')))
        .toList(growable: false);
  }

  @override
  Future<FieldWorkflowState?> loadDraft(String taskId) async {
    final List<QueryRow> rows = await database.selectRows(
      'SELECT state_json FROM field_workspace WHERE task_id = ?',
      <Variable<Object>>[Variable<String>(taskId)],
    );
    if (rows.isEmpty) {
      return null;
    }
    return _codec.decodeWorkflow(rows.single.read<String>('state_json'));
  }

  Future<void> importTask(FieldTask task) {
    return database.transaction(() async {
      await _rejectStaleAssignment(task);
      final List<QueryRow> existingRows = await database.selectRows(
        'SELECT task_revision, assignment_epoch, task_json FROM field_tasks '
        'WHERE task_id = ?',
        <Variable<Object>>[Variable<String>(task.id)],
      );
      if (existingRows.isEmpty) {
        await _upsertTask(task);
        return;
      }

      final QueryRow row = existingRows.single;
      final int currentRevision = row.read<int>('task_revision');
      final int currentEpoch = row.read<int>('assignment_epoch');
      final FieldTask current = _codec.decodeTask(
        row.read<String>('task_json'),
      );
      final bool sameAssignment =
          task.taskRevision == currentRevision &&
          task.assignmentEpoch == currentEpoch;
      if (sameAssignment) {
        if (!_sameTaskBaseline(current, task)) {
          throw const FieldPersistenceException(
            'TASK_BASELINE_CONFLICT',
            '同一任务修订与分配纪元的基线字段不同，拒绝覆盖',
          );
        }
        return;
      }

      if (await _hasUnacknowledgedEvidence(task.id)) {
        throw const FieldPersistenceException(
          'UNACKNOWLEDGED_EVIDENCE_CONFLICT',
          '当前分配仍有未确认现场证据，禁止导入新修订或新分配纪元',
        );
      }
      await database.updateSql(
        'DELETE FROM field_workspace WHERE task_id = ?',
        <Variable<Object>>[Variable<String>(task.id)],
      );
      await _upsertTask(task);
    });
  }

  Future<void> seedIfEmpty(FieldTaskRepository source) async {
    if ((await database.rowCount('field_tasks')) != 0) {
      return;
    }
    final List<FieldTask> tasks = await source.listTasks();
    for (final FieldTask task in tasks) {
      final FieldWorkflowState? draft = await source.loadDraft(task.id);
      if (draft == null) {
        await importTask(task);
      } else {
        await saveDraft(draft);
      }
    }
  }

  @override
  Future<void> saveDraft(FieldWorkflowState state) {
    return database.transaction(() async {
      await _rejectStaleAssignment(state.task);
      await _validateImmutableEventPrefix(state);
      await _upsertTask(state.task);
      await database.insertSql(
        '''
        INSERT INTO field_workspace(
          task_id, task_revision, assignment_epoch, state_json, updated_at
        ) VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(task_id) DO UPDATE SET
          task_revision = excluded.task_revision,
          assignment_epoch = excluded.assignment_epoch,
          state_json = excluded.state_json,
          updated_at = excluded.updated_at
        ''',
        <Variable<Object>>[
          Variable<String>(state.task.id),
          Variable<int>(state.task.taskRevision),
          Variable<int>(state.task.assignmentEpoch),
          Variable<String>(_codec.encodeWorkflow(state)),
          Variable<String>(state.task.updatedAt.toUtc().toIso8601String()),
        ],
      );

      await _transactionProbe?.call();

      for (int index = 0; index < state.auditTrail.length; index += 1) {
        final FieldAuditEvent event = state.auditTrail[index];
        final int sequence = index + 1;
        final String eventId = _eventId(state.task, sequence);
        await database.insertSql(
          '''
          INSERT OR IGNORE INTO field_events(
            event_id, task_id, task_revision, assignment_epoch, sequence_no,
            event_type, occurred_at, payload_json
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          <Variable<Object>>[
            Variable<String>(eventId),
            Variable<String>(state.task.id),
            Variable<int>(state.task.taskRevision),
            Variable<int>(state.task.assignmentEpoch),
            Variable<int>(sequence),
            Variable<String>(event.type),
            Variable<String>(event.occurredAt.toUtc().toIso8601String()),
            Variable<String>(_eventPayload(state.task, event)),
          ],
        );
        await database.insertSql(
          '''
          INSERT OR IGNORE INTO field_outbox(
            outbox_id, event_id, delivery_state, attempt_count, created_at
          ) VALUES (?, ?, 'pending', 0, ?)
          ''',
          <Variable<Object>>[
            Variable<String>('outbox:$eventId'),
            Variable<String>(eventId),
            Variable<String>(event.occurredAt.toUtc().toIso8601String()),
          ],
        );
      }
    });
  }

  Future<void> _upsertTask(FieldTask task) {
    return database
        .insertSql(
          '''
      INSERT INTO field_tasks(
        task_id, task_revision, assignment_epoch, expires_at, status,
        task_json, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(task_id) DO UPDATE SET
        task_revision = excluded.task_revision,
        assignment_epoch = excluded.assignment_epoch,
        expires_at = excluded.expires_at,
        status = excluded.status,
        task_json = excluded.task_json,
        updated_at = excluded.updated_at
      ''',
          <Variable<Object>>[
            Variable<String>(task.id),
            Variable<int>(task.taskRevision),
            Variable<int>(task.assignmentEpoch),
            Variable<String>(task.expiresAt.toUtc().toIso8601String()),
            Variable<String>(task.status.name),
            Variable<String>(_codec.encodeTask(task)),
            Variable<String>(task.updatedAt.toUtc().toIso8601String()),
          ],
        )
        .then((int _) {});
  }

  Future<void> _rejectStaleAssignment(FieldTask incoming) async {
    final List<QueryRow> rows = await database.selectRows(
      'SELECT task_revision, assignment_epoch FROM field_tasks '
      'WHERE task_id = ?',
      <Variable<Object>>[Variable<String>(incoming.id)],
    );
    if (rows.isEmpty) {
      return;
    }
    final QueryRow row = rows.single;
    final int currentRevision = row.read<int>('task_revision');
    final int currentEpoch = row.read<int>('assignment_epoch');
    if (incoming.taskRevision < currentRevision ||
        incoming.assignmentEpoch < currentEpoch) {
      throw const FieldPersistenceException(
        'STALE_ASSIGNMENT',
        '禁止用旧任务修订或旧分配纪元覆盖本地任务',
      );
    }
  }

  Future<void> _validateImmutableEventPrefix(FieldWorkflowState state) async {
    final List<QueryRow> rows = await database.selectRows(
      'SELECT event_id, sequence_no, event_type, occurred_at, payload_json '
      'FROM field_events WHERE task_id = ? AND task_revision = ? '
      'AND assignment_epoch = ? ORDER BY sequence_no ASC',
      <Variable<Object>>[
        Variable<String>(state.task.id),
        Variable<int>(state.task.taskRevision),
        Variable<int>(state.task.assignmentEpoch),
      ],
    );
    if (rows.length > state.auditTrail.length) {
      throw const FieldPersistenceException(
        'EVENT_IMMUTABILITY_CONFLICT',
        '传入审计轨迹短于已落盘事件，禁止截断现场事实',
      );
    }
    for (int index = 0; index < rows.length; index += 1) {
      final QueryRow row = rows[index];
      final FieldAuditEvent expected = state.auditTrail[index];
      final int sequence = index + 1;
      final bool identical =
          row.read<int>('sequence_no') == sequence &&
          row.read<String>('event_id') == _eventId(state.task, sequence) &&
          row.read<String>('event_type') == expected.type &&
          row.read<String>('occurred_at') ==
              expected.occurredAt.toUtc().toIso8601String() &&
          row.read<String>('payload_json') ==
              _eventPayload(state.task, expected);
      if (!identical) {
        throw const FieldPersistenceException(
          'EVENT_IMMUTABILITY_CONFLICT',
          '已落盘事件不是传入审计轨迹的完全相同前缀',
        );
      }
    }
  }

  static String _eventPayload(FieldTask task, FieldAuditEvent event) {
    return jsonEncode(<String, Object?>{
      'summary': event.summary,
      'stage': event.stage?.name,
      'task_revision': task.taskRevision,
      'assignment_epoch': task.assignmentEpoch,
    });
  }

  Future<bool> _hasUnacknowledgedEvidence(String taskId) async {
    final List<QueryRow> rows = await database.selectRows(
      '''
      SELECT COUNT(*) AS conflict_count
      FROM field_events AS event
      LEFT JOIN field_outbox AS outbox ON outbox.event_id = event.event_id
      LEFT JOIN field_receipts AS receipt ON receipt.event_id = event.event_id
      WHERE event.task_id = ? AND (
        outbox.event_id IS NULL OR outbox.delivery_state <> 'delivered'
        OR receipt.event_id IS NULL
      )
      ''',
      <Variable<Object>>[Variable<String>(taskId)],
    );
    return rows.single.read<int>('conflict_count') > 0;
  }

  static bool _sameTaskBaseline(FieldTask first, FieldTask second) {
    return first.id == second.id &&
        first.servicePointCode == second.servicePointCode &&
        first.customerDisplayName == second.customerDisplayName &&
        first.address == second.address &&
        first.villageName == second.villageName &&
        first.entranceHint == second.entranceHint &&
        first.enclosureHint == second.enclosureHint &&
        first.slotHint == second.slotHint &&
        first.meterAssetCode == second.meterAssetCode &&
        first.taskRevision == second.taskRevision &&
        first.assignmentEpoch == second.assignmentEpoch &&
        first.expiresAt.isAtSameMomentAs(second.expiresAt) &&
        first.priority == second.priority;
  }

  static String _eventId(FieldTask task, int sequence) {
    return '${task.id}:r${task.taskRevision}:e${task.assignmentEpoch}:$sequence';
  }
}
