import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/data/local/drift_field_task_repository.dart';
import 'package:locator_field/src/data/local/field_database.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

void main() {
  late FieldDatabase database;

  setUp(() {
    database = FieldDatabase(NativeDatabase.memory());
  });

  tearDown(() => database.close());

  test('业务动作原子写入草稿、append event 和 outbox', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    final FieldWorkflowMachine machine = FieldWorkflowMachine.start(
      _task(),
      now: DateTime.utc(2026, 8, 19, 1),
    );
    machine.completeCurrentStage(
      evidenceSummary: '入口证据完成',
      now: DateTime.utc(2026, 8, 19, 1, 1),
    );

    await repository.saveDraft(machine.state);

    expect(await database.rowCount('field_tasks'), 1);
    expect(await database.rowCount('field_workspace'), 1);
    expect(await database.rowCount('field_events'), 2);
    expect(await database.rowCount('field_outbox'), 2);
  });

  test('数据库重新打开仓储后恢复原阶段、暂停和审计轨迹', () async {
    final DriftFieldTaskRepository first = DriftFieldTaskRepository(database);
    final FieldWorkflowMachine machine = FieldWorkflowMachine.start(
      _task(),
      now: DateTime.utc(2026, 8, 19, 2),
    );
    machine.completeCurrentStage(
      evidenceSummary: '已到入口',
      now: DateTime.utc(2026, 8, 19, 2, 1),
    );
    machine.pause('等待开门', now: DateTime.utc(2026, 8, 19, 2, 2));
    await first.saveDraft(machine.state);

    final DriftFieldTaskRepository reopened = DriftFieldTaskRepository(
      database,
    );
    final FieldWorkflowState? restored = await reopened.loadDraft(_task().id);

    expect(restored, isNotNull);
    expect(restored!.activeStage, FieldStage.enclosure);
    expect(restored.status, FieldTaskStatus.paused);
    expect(restored.pausedReason, '等待开门');
    expect(restored.auditTrail, hasLength(3));
    expect(restored.task.taskRevision, 5);
    expect(restored.task.assignmentEpoch, 2);
  });

  test('事务中途失败时工作区、事件和 outbox 一起回滚', () async {
    final FieldTask task = _task();
    final DriftFieldTaskRepository seed = DriftFieldTaskRepository(database);
    await seed.importTask(task);
    final DriftFieldTaskRepository failing = DriftFieldTaskRepository(
      database,
      transactionProbe: () async => throw StateError('injected write fault'),
    );
    final FieldWorkflowState state = FieldWorkflowMachine.start(
      task,
      now: DateTime.utc(2026, 8, 19, 3),
    ).state;

    await expectLater(failing.saveDraft(state), throwsStateError);

    expect(await database.rowCount('field_tasks'), 1);
    expect(await database.rowCount('field_workspace'), 0);
    expect(await database.rowCount('field_events'), 0);
    expect(await database.rowCount('field_outbox'), 0);
    expect((await seed.listTasks()).single.status, FieldTaskStatus.ready);
  });

  test('相同 event_id 的内容冲突不会被 INSERT OR IGNORE 吞掉', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    final FieldWorkflowState state = FieldWorkflowMachine.start(
      _task(),
      now: DateTime.utc(2026, 8, 19, 3, 30),
    ).state;
    await repository.saveDraft(state);
    await database.updateSql(
      'UPDATE field_events SET payload_json = ? WHERE task_id = ?',
      <Variable<Object>>[
        Variable<String>('{"summary":"tampered"}'),
        Variable<String>(_task().id),
      ],
    );

    await expectLater(
      repository.saveDraft(state),
      throwsA(
        isA<FieldPersistenceException>().having(
          (FieldPersistenceException value) => value.code,
          'code',
          'EVENT_IMMUTABILITY_CONFLICT',
        ),
      ),
    );
    expect(await database.rowCount('field_events'), 1);
    expect(await database.rowCount('field_outbox'), 1);
  });

  test('任务导入拒绝旧 revision 覆盖新 revision', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    await repository.importTask(_task(taskRevision: 6, assignmentEpoch: 3));

    await expectLater(
      repository.importTask(_task(taskRevision: 5, assignmentEpoch: 3)),
      throwsA(
        isA<FieldPersistenceException>().having(
          (FieldPersistenceException value) => value.code,
          'code',
          'STALE_ASSIGNMENT',
        ),
      ),
    );
    expect((await repository.listTasks()).single.taskRevision, 6);
  });

  test('存在未 ACK 证据时拒绝导入新 revision 或 assignment epoch', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    await repository.saveDraft(
      FieldWorkflowMachine.start(
        _task(),
        now: DateTime.utc(2026, 8, 19, 3, 40),
      ).state,
    );

    await expectLater(
      repository.importTask(_task(taskRevision: 6, assignmentEpoch: 3)),
      throwsA(
        isA<FieldPersistenceException>().having(
          (FieldPersistenceException value) => value.code,
          'code',
          'UNACKNOWLEDGED_EVIDENCE_CONFLICT',
        ),
      ),
    );
    expect((await repository.listTasks()).single.taskRevision, 5);
  });

  test('同 revision/epoch 的任务基线异内容拒绝覆盖', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    await repository.importTask(_task());

    await expectLater(
      repository.importTask(_task(address: '被篡改的另一地址')),
      throwsA(
        isA<FieldPersistenceException>().having(
          (FieldPersistenceException value) => value.code,
          'code',
          'TASK_BASELINE_CONFLICT',
        ),
      ),
    );
    expect((await repository.listTasks()).single.address, '测试路 99 号');
  });

  test('完全相同 ACK 可幂等重放且只把 outbox 标记 delivered', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    final FieldWorkflowState state = FieldWorkflowMachine.start(
      _task(),
      now: DateTime.utc(2026, 8, 19, 4),
    ).state;
    await repository.saveDraft(state);
    const String eventId = 'task-persist:r5:e2:1';

    await database.recordReceipt(
      eventId: eventId,
      receiptId: 'receipt-1',
      disposition: 'accepted',
      receivedAt: DateTime.utc(2026, 8, 19, 4, 1),
      receipt: <String, Object?>{'safe_to_clean': true},
    );
    await database.recordReceipt(
      eventId: eventId,
      receiptId: 'receipt-1',
      disposition: 'accepted',
      receivedAt: DateTime.utc(2026, 8, 19, 4, 1),
      receipt: <String, Object?>{'safe_to_clean': true},
    );

    expect(await database.rowCount('field_receipts'), 1);
    final rows = await database.selectRows(
      'SELECT event_id, delivery_state FROM field_outbox',
    );
    expect(
      rows
          .where(
            (row) =>
                row.read<String>('event_id') == eventId &&
                row.read<String>('delivery_state') == 'delivered',
          )
          .length,
      1,
    );
  });

  test('同 event_id 的不同 ACK 拒绝改写历史回执', () async {
    final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
      database,
    );
    await repository.saveDraft(
      FieldWorkflowMachine.start(
        _task(),
        now: DateTime.utc(2026, 8, 19, 5),
      ).state,
    );
    const String eventId = 'task-persist:r5:e2:1';
    final DateTime receivedAt = DateTime.utc(2026, 8, 19, 5, 1);
    await database.recordReceipt(
      eventId: eventId,
      receiptId: 'receipt-fixed',
      disposition: 'accepted',
      receivedAt: receivedAt,
      receipt: <String, Object?>{'safe_to_clean': false},
    );

    await expectLater(
      database.recordReceipt(
        eventId: eventId,
        receiptId: 'receipt-fixed',
        disposition: 'rejected',
        receivedAt: receivedAt,
        receipt: <String, Object?>{'safe_to_clean': false},
      ),
      throwsA(
        isA<FieldDatabaseException>().having(
          (FieldDatabaseException value) => value.code,
          'code',
          'ACK_RECEIPT_CONFLICT',
        ),
      ),
    );
    final rows = await database.selectRows(
      'SELECT event_id, disposition FROM field_receipts',
    );
    expect(rows.single.read<String>('event_id'), eventId);
    expect(rows.single.read<String>('disposition'), 'accepted');
  });
}

FieldTask _task({
  int taskRevision = 5,
  int assignmentEpoch = 2,
  String address = '测试路 99 号',
}) => FieldTask(
  id: 'task-persist',
  servicePointCode: '440100009999',
  customerDisplayName: '持**',
  address: address,
  villageName: '测试村',
  entranceHint: '蓝色门',
  enclosureHint: '一层表箱',
  slotHint: '第 1 行第 1 列',
  meterAssetCode: 'MTR999999',
  taskRevision: taskRevision,
  assignmentEpoch: assignmentEpoch,
  expiresAt: DateTime.utc(2027),
  priority: FieldTaskPriority.normal,
  status: FieldTaskStatus.ready,
  updatedAt: DateTime.utc(2026, 8, 19),
);
