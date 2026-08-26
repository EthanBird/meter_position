import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

void main() {
  group('FieldWorkflowMachine', () {
    test('按入口、表箱、槽位、身份顺序完成并进入待回传', () {
      final FieldWorkflowMachine machine = FieldWorkflowMachine.start(_task());

      expect(machine.state.activeStage, FieldStage.entrance);
      machine.completeCurrentStage(evidenceSummary: '入口特征一致');
      expect(machine.state.activeStage, FieldStage.enclosure);
      machine.completeCurrentStage(evidenceSummary: '表箱编号一致');
      expect(machine.state.activeStage, FieldStage.slot);
      machine.completeCurrentStage(evidenceSummary: '第 2 行第 3 列');
      expect(machine.state.activeStage, FieldStage.identity);
      machine.completeCurrentStage(evidenceSummary: '表号核验一致');

      expect(machine.state.activeStage, isNull);
      expect(machine.state.completedStages, FieldStage.values.toSet());
      expect(machine.state.status, FieldTaskStatus.completedPendingReturn);
      expect(machine.state.task.status, FieldTaskStatus.completedPendingReturn);
      expect(machine.state.auditTrail, hasLength(5));
    });

    test('暂停时禁止提交阶段，恢复后保持原阶段', () {
      final FieldWorkflowMachine machine = FieldWorkflowMachine.start(_task());
      machine.completeCurrentStage(evidenceSummary: '已到入口');
      machine.pause('等待开门');

      expect(machine.state.status, FieldTaskStatus.paused);
      expect(machine.state.activeStage, FieldStage.enclosure);
      expect(
        () => machine.completeCurrentStage(evidenceSummary: '表箱已找到'),
        throwsStateError,
      );

      machine.resume();
      expect(machine.state.status, FieldTaskStatus.inProgress);
      expect(machine.state.activeStage, FieldStage.enclosure);
      expect(machine.state.pausedReason, isNull);
    });

    test('冲突阻断当前阶段，处置后从原阶段继续', () {
      final FieldWorkflowMachine machine = FieldWorkflowMachine.start(_task());
      machine.reportConflict(title: '表号不一致', detail: '现场表号为 MTR-OTHER');

      expect(machine.state.status, FieldTaskStatus.conflictBlocked);
      expect(machine.state.blocker?.kind, FieldBlockerKind.conflict);
      expect(machine.state.activeStage, FieldStage.entrance);
      expect(
        () => machine.completeCurrentStage(evidenceSummary: '强行提交'),
        throwsStateError,
      );

      machine.resolveBlocker(resolution: '复核任务后继续采集入口证据');
      expect(machine.state.status, FieldTaskStatus.inProgress);
      expect(machine.state.blocker, isNull);
      expect(machine.state.activeStage, FieldStage.entrance);
    });

    test('拒绝空证据摘要和空暂停原因', () {
      final FieldWorkflowMachine machine = FieldWorkflowMachine.start(_task());

      expect(
        () => machine.completeCurrentStage(evidenceSummary: '  '),
        throwsArgumentError,
      );
      expect(() => machine.pause(''), throwsArgumentError);
    });

    test('异常类型和说明被写入阻断记录', () {
      final FieldWorkflowMachine machine = FieldWorkflowMachine.start(_task());
      machine.reportException(
        type: FieldExceptionType.unsafe,
        detail: '表房入口存在积水和裸露导线',
      );

      expect(machine.state.status, FieldTaskStatus.exceptionBlocked);
      expect(machine.state.blocker?.exceptionType, FieldExceptionType.unsafe);
      expect(machine.state.blocker?.title, '现场环境不安全');
      expect(machine.state.auditTrail.last.type, 'exception_reported');
    });
  });
}

FieldTask _task() {
  return FieldTask(
    id: 'test-task',
    servicePointCode: '440100000001',
    customerDisplayName: '测**',
    address: '测试路 1 号',
    villageName: '测试村',
    entranceHint: '蓝色门',
    enclosureHint: '一层表箱',
    slotHint: '第 2 行第 3 列',
    meterAssetCode: 'MTR000001',
    taskRevision: 1,
    assignmentEpoch: 1,
    expiresAt: DateTime.utc(2027),
    priority: FieldTaskPriority.normal,
    status: FieldTaskStatus.ready,
    updatedAt: DateTime(2026),
  );
}
