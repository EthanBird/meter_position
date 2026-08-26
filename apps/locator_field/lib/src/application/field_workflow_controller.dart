import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:locator_field/src/data/field_task_repository.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

enum FieldScreen { taskList, preparation, execution, completion }

enum PreparationCheck { packageIntegrity, deviceReady, safetyReady }

final class FieldWorkflowController extends ChangeNotifier {
  FieldWorkflowController({required FieldTaskRepository repository})
    : _repository = repository;

  final FieldTaskRepository _repository;
  final Set<PreparationCheck> _preparationChecks = <PreparationCheck>{};
  List<FieldTask> _tasks = <FieldTask>[];
  FieldWorkflowMachine? _machine;
  FieldTask? _selectedTask;
  FieldScreen _screen = FieldScreen.taskList;
  bool _isLoading = false;
  String? _errorMessage;

  List<FieldTask> get tasks => List<FieldTask>.unmodifiable(_tasks);
  FieldTask? get selectedTask => _selectedTask;
  FieldWorkflowState? get workflow => _machine?.state;
  FieldScreen get screen => _screen;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Set<PreparationCheck> get preparationChecks =>
      Set<PreparationCheck>.unmodifiable(_preparationChecks);
  bool get selectedTaskExpired =>
      _selectedTask?.isExpiredAt(DateTime.now().toUtc()) ?? false;
  bool get canStart =>
      _preparationChecks.length == PreparationCheck.values.length &&
      !selectedTaskExpired;

  Future<void> initialize() async {
    await refreshTasks();
  }

  Future<void> refreshTasks() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _tasks = await _repository.listTasks();
    } on Object catch (error) {
      _errorMessage = '任务加载失败：$error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> openTask(FieldTask task) async {
    _selectedTask = task;
    _preparationChecks.clear();
    _errorMessage = null;

    if (task.isExpiredAt(DateTime.now().toUtc()) &&
        task.status != FieldTaskStatus.completedPendingReturn) {
      _errorMessage = _expiredTaskMessage(task);
    }

    if (task.status == FieldTaskStatus.completedPendingReturn) {
      _machine = null;
      _screen = FieldScreen.completion;
      notifyListeners();
      return;
    }

    final FieldWorkflowState? draft = await _repository.loadDraft(task.id);
    if (draft != null) {
      _machine = FieldWorkflowMachine.restore(draft);
      _selectedTask = draft.task;
      _screen = FieldScreen.execution;
    } else {
      _machine = null;
      _screen = FieldScreen.preparation;
    }
    notifyListeners();
  }

  void setPreparationCheck(PreparationCheck check, {required bool checked}) {
    if (checked) {
      _preparationChecks.add(check);
    } else {
      _preparationChecks.remove(check);
    }
    notifyListeners();
  }

  Future<void> startTask() async {
    final FieldTask? task = _selectedTask;
    if (task == null) {
      throw StateError('尚未选择任务');
    }
    if (!canStart) {
      if (task.isExpiredAt(DateTime.now().toUtc())) {
        _errorMessage = _expiredTaskMessage(task);
        notifyListeners();
        return;
      }
      throw StateError('开始任务前必须完成全部准备检查');
    }
    _machine = FieldWorkflowMachine.start(task);
    _selectedTask = _machine!.state.task;
    _screen = FieldScreen.execution;
    await _persistAndNotify(
      rollbackScreen: FieldScreen.preparation,
      clearMachineOnFailure: true,
      rollbackTask: task,
    );
  }

  Future<void> completeCurrentStage(String evidenceSummary) async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.completeCurrentStage(evidenceSummary: evidenceSummary);
    _selectedTask = machine.state.task;
    if (machine.state.isFinished) {
      _screen = FieldScreen.completion;
    }
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> pause(String reason) async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.pause(reason);
    _selectedTask = machine.state.task;
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> resume() async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.resume();
    _selectedTask = machine.state.task;
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> reportException({
    required FieldExceptionType type,
    required String detail,
  }) async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.reportException(type: type, detail: detail);
    _selectedTask = machine.state.task;
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> reportConflict({
    required String title,
    required String detail,
  }) async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.reportConflict(title: title, detail: detail);
    _selectedTask = machine.state.task;
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> resolveBlocker(String resolution) async {
    final FieldWorkflowMachine machine = _requireMachine();
    final FieldWorkflowState rollbackState = machine.state;
    machine.resolveBlocker(resolution: resolution);
    _selectedTask = machine.state.task;
    await _persistAndNotify(
      rollbackState: rollbackState,
      rollbackScreen: FieldScreen.execution,
    );
  }

  Future<void> returnToTaskList() async {
    _screen = FieldScreen.taskList;
    _machine = null;
    _selectedTask = null;
    _preparationChecks.clear();
    await refreshTasks();
  }

  void backToTaskListFromPreparation() {
    _screen = FieldScreen.taskList;
    _selectedTask = null;
    _preparationChecks.clear();
    notifyListeners();
  }

  FieldWorkflowMachine _requireMachine() {
    final FieldWorkflowMachine? machine = _machine;
    if (machine == null) {
      throw StateError('当前没有正在执行的任务');
    }
    return machine;
  }

  Future<void> _persistAndNotify({
    FieldWorkflowState? rollbackState,
    required FieldScreen rollbackScreen,
    bool clearMachineOnFailure = false,
    FieldTask? rollbackTask,
  }) async {
    final FieldWorkflowState? state = _machine?.state;
    if (state != null) {
      try {
        await _repository.saveDraft(state);
        _errorMessage = null;
      } on Object catch (error) {
        _errorMessage = '本地草稿保存失败：$error';
        _screen = rollbackScreen;
        if (clearMachineOnFailure) {
          _machine = null;
        } else if (rollbackState != null) {
          _machine = FieldWorkflowMachine.restore(rollbackState);
        }
        _selectedTask = rollbackState?.task ?? rollbackTask ?? _selectedTask;
      }
    }
    notifyListeners();
  }

  static String _expiredTaskMessage(FieldTask task) {
    final String expiresAt = task.expiresAt.toUtc().toIso8601String();
    return '任务已于 $expiresAt 过期，请返回 PC 端重新分配任务包；'
        '禁止使用过期任务修订 ${task.taskRevision} 继续采集。';
  }
}
