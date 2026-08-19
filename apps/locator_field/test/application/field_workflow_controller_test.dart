import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/data/field_task_repository.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

void main() {
  test('过期任务即使完成准备检查也不能启动', () async {
    final FieldTask task = _expiredTask();
    final _MemoryRepository repository = _MemoryRepository(task);
    final FieldWorkflowController controller = FieldWorkflowController(
      repository: repository,
    );

    await controller.initialize();
    await controller.openTask(task);
    for (final PreparationCheck check in PreparationCheck.values) {
      controller.setPreparationCheck(check, checked: true);
    }

    expect(controller.selectedTaskExpired, isTrue);
    expect(controller.canStart, isFalse);
    await controller.startTask();

    expect(controller.screen, FieldScreen.preparation);
    expect(controller.workflow, isNull);
    expect(controller.errorMessage, contains('任务已于'));
    expect(controller.errorMessage, contains('重新分配任务包'));
    expect(repository.savedDraft, isNull);
  });

  test('持久化失败时开始动作回滚，不进入未落盘的执行态', () async {
    final FieldTask task = _readyTask();
    final _MemoryRepository repository = _MemoryRepository(
      task,
      failWrites: true,
    );
    final FieldWorkflowController controller = FieldWorkflowController(
      repository: repository,
    );
    await controller.initialize();
    await controller.openTask(task);
    for (final PreparationCheck check in PreparationCheck.values) {
      controller.setPreparationCheck(check, checked: true);
    }

    await controller.startTask();

    expect(controller.screen, FieldScreen.preparation);
    expect(controller.workflow, isNull);
    expect(controller.selectedTask?.status, FieldTaskStatus.ready);
    expect(controller.errorMessage, contains('本地草稿保存失败'));
  });
}

final class _MemoryRepository implements FieldTaskRepository {
  _MemoryRepository(this.task, {this.failWrites = false});

  final FieldTask task;
  final bool failWrites;
  FieldWorkflowState? savedDraft;

  @override
  Future<FieldWorkflowState?> loadDraft(String taskId) async => null;

  @override
  Future<List<FieldTask>> listTasks() async => <FieldTask>[task];

  @override
  Future<void> saveDraft(FieldWorkflowState state) async {
    if (failWrites) {
      throw StateError('disk full');
    }
    savedDraft = state;
  }
}

FieldTask _readyTask() {
  final DateTime now = DateTime.now().toUtc();
  return FieldTask(
    id: 'ready-task',
    servicePointCode: '440100000010',
    customerDisplayName: '准**',
    address: '测试路 10 号',
    villageName: '测试村',
    entranceHint: '入口提示',
    enclosureHint: '表箱提示',
    slotHint: '槽位提示',
    meterAssetCode: 'MTR000010',
    taskRevision: 1,
    assignmentEpoch: 1,
    expiresAt: now.add(const Duration(days: 1)),
    priority: FieldTaskPriority.normal,
    status: FieldTaskStatus.ready,
    updatedAt: now,
  );
}

FieldTask _expiredTask() {
  final DateTime now = DateTime.now().toUtc();
  return FieldTask(
    id: 'expired-task',
    servicePointCode: '440100000009',
    customerDisplayName: '过**',
    address: '测试路 9 号',
    villageName: '测试村',
    entranceHint: '入口提示',
    enclosureHint: '表箱提示',
    slotHint: '槽位提示',
    meterAssetCode: 'MTR000009',
    taskRevision: 3,
    assignmentEpoch: 2,
    expiresAt: now.subtract(const Duration(minutes: 1)),
    priority: FieldTaskPriority.normal,
    status: FieldTaskStatus.ready,
    updatedAt: now.subtract(const Duration(hours: 1)),
  );
}
