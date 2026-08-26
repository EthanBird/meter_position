import 'package:locator_field/src/data/field_task_repository.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

final class DemoFieldTaskRepository implements FieldTaskRepository {
  DemoFieldTaskRepository._(this._tasks, this._drafts);

  factory DemoFieldTaskRepository.seeded() {
    final DateTime now = DateTime.now().toUtc();
    final List<FieldTask> tasks = <FieldTask>[
      FieldTask(
        id: 'task-001',
        servicePointCode: '440106001832',
        customerDisplayName: '陈**',
        address: '龙洞街道迎龙路 38 号后巷',
        villageName: '迎龙村',
        entranceHint: '从便利店右侧窄巷进入，第二个蓝色雨棚左转',
        enclosureHint: '楼梯间一层，灰色 12 表位表箱',
        slotHint: '第 2 行第 3 列',
        meterAssetCode: 'MTR440106873501',
        taskRevision: 7,
        assignmentEpoch: 2,
        expiresAt: now.add(const Duration(days: 2)),
        priority: FieldTaskPriority.urgent,
        status: FieldTaskStatus.ready,
        updatedAt: now.subtract(const Duration(minutes: 8)),
      ),
      FieldTask(
        id: 'task-002',
        servicePointCode: '440106001967',
        customerDisplayName: '李**',
        address: '龙洞西街 17 号之一',
        villageName: '龙洞村',
        entranceHint: '牌坊向北 60 米，绿色铁门旁公共楼梯',
        enclosureHint: '二层走廊尽头，表箱编号 BX-17-02',
        slotHint: '第 1 行第 4 列',
        meterAssetCode: 'MTR440106774219',
        taskRevision: 4,
        assignmentEpoch: 1,
        expiresAt: now.add(const Duration(days: 1)),
        priority: FieldTaskPriority.normal,
        status: FieldTaskStatus.paused,
        updatedAt: now.subtract(const Duration(hours: 1, minutes: 12)),
      ),
      FieldTask(
        id: 'task-003',
        servicePointCode: '440106002041',
        customerDisplayName: '周**',
        address: '渔沙坦渔中路 91 号',
        villageName: '渔沙坦村',
        entranceHint: '市场入口向东，红色消防栓旁巷口',
        enclosureHint: '首层公共区域，表箱编号 YST-091-A',
        slotHint: '第 3 行第 2 列',
        meterAssetCode: 'MTR440106665082',
        taskRevision: 9,
        assignmentEpoch: 3,
        expiresAt: now.add(const Duration(days: 2)),
        priority: FieldTaskPriority.normal,
        status: FieldTaskStatus.completedPendingReturn,
        updatedAt: now.subtract(const Duration(minutes: 21)),
      ),
      FieldTask(
        id: 'task-004',
        servicePointCode: '440106002155',
        customerDisplayName: '黄**',
        address: '柯木塱南路 26 号内街',
        villageName: '柯木塱村',
        entranceHint: '篮球场东南角，沿黄色墙面进入内街',
        enclosureHint: '26 号与 28 号共用表房',
        slotHint: '自由布局，参考表号末六位 103688',
        meterAssetCode: 'MTR440106103688',
        taskRevision: 2,
        assignmentEpoch: 1,
        expiresAt: now.add(const Duration(days: 3)),
        priority: FieldTaskPriority.normal,
        status: FieldTaskStatus.ready,
        updatedAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    final FieldWorkflowMachine pausedMachine = FieldWorkflowMachine.start(
      tasks[1],
      now: now.subtract(const Duration(hours: 1)),
    );
    pausedMachine.completeCurrentStage(
      evidenceSummary: '已按巷口特征到达绿色铁门入口',
      now: now.subtract(const Duration(minutes: 54)),
    );
    pausedMachine.pause(
      '现场临时封闭，等待物业开门',
      now: now.subtract(const Duration(minutes: 48)),
    );
    tasks[1] = pausedMachine.state.task;

    return DemoFieldTaskRepository._(tasks, <String, FieldWorkflowState>{
      tasks[1].id: pausedMachine.state,
    });
  }

  final List<FieldTask> _tasks;
  final Map<String, FieldWorkflowState> _drafts;

  @override
  Future<List<FieldTask>> listTasks() async {
    return List<FieldTask>.unmodifiable(_tasks);
  }

  @override
  Future<FieldWorkflowState?> loadDraft(String taskId) async {
    return _drafts[taskId];
  }

  @override
  Future<void> saveDraft(FieldWorkflowState state) async {
    _drafts[state.task.id] = state;
    final int index = _tasks.indexWhere(
      (FieldTask task) => task.id == state.task.id,
    );
    if (index >= 0) {
      _tasks[index] = state.task;
    }
  }
}
