import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';
import 'package:locator_field/src/presentation/field_labels.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/widgets/stage_action_panel.dart';
import 'package:locator_field/src/presentation/widgets/stage_progress.dart';
import 'package:locator_field/src/presentation/widgets/status_badge.dart';
import 'package:locator_field/src/presentation/widgets/task_identity_card.dart';
import 'package:locator_field/src/presentation/widgets/workflow_blocking_panel.dart';

enum _TaskMenuAction { pause, exception, conflict }

final class ExecutionPage extends StatelessWidget {
  const ExecutionPage({required this.controller, super.key});

  final FieldWorkflowController controller;

  @override
  Widget build(BuildContext context) {
    final FieldWorkflowState? workflow = controller.workflow;
    final FieldTask? task = controller.selectedTask;
    if (workflow == null || task == null) {
      return const Scaffold(body: Center(child: Text('现场任务草稿不存在')));
    }
    final bool actionsEnabled = workflow.status == FieldTaskStatus.inProgress;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(task.villageName),
            Text(
              workflow.activeStage == null
                  ? '定位已完成'
                  : '当前：${workflow.activeStage!.label}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        leading: IconButton(
          tooltip: '返回任务列表',
          onPressed: () => unawaited(_handleBack(context, workflow)),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        actions: <Widget>[
          PopupMenuButton<_TaskMenuAction>(
            enabled: actionsEnabled,
            tooltip: '任务操作',
            onSelected: (_TaskMenuAction action) =>
                unawaited(_handleMenuAction(context, action)),
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<_TaskMenuAction>>[
                  PopupMenuItem<_TaskMenuAction>(
                    value: _TaskMenuAction.pause,
                    child: ListTile(
                      leading: Icon(Icons.pause_circle_outline_rounded),
                      title: Text('暂停任务'),
                    ),
                  ),
                  PopupMenuItem<_TaskMenuAction>(
                    value: _TaskMenuAction.exception,
                    child: ListTile(
                      leading: Icon(Icons.report_problem_outlined),
                      title: Text('上报异常'),
                    ),
                  ),
                  PopupMenuItem<_TaskMenuAction>(
                    value: _TaskMenuAction.conflict,
                    child: ListTile(
                      leading: Icon(Icons.compare_arrows_rounded),
                      title: Text('记录冲突'),
                    ),
                  ),
                ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '户号 ${task.servicePointCode}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                StatusBadge(status: workflow.status),
              ],
            ),
            const SizedBox(height: 12),
            StageProgress(
              activeStage: workflow.activeStage,
              completedStages: workflow.completedStages,
            ),
            const SizedBox(height: 12),
            if (workflow.status == FieldTaskStatus.paused)
              PausedWorkflowPanel(
                reason: workflow.pausedReason ?? '未填写暂停原因',
                onResume: controller.resume,
                onReturnToList: controller.returnToTaskList,
              )
            else if (workflow.blocker case final FieldBlocker blocker)
              WorkflowBlockingPanel(
                blocker: blocker,
                onResolve: controller.resolveBlocker,
                onReturnToList: controller.returnToTaskList,
              )
            else if (workflow.activeStage case final FieldStage stage)
              StageActionPanel(
                key: ValueKey<FieldStage>(stage),
                stage: stage,
                task: task,
                onComplete: controller.completeCurrentStage,
              ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              title: const Text(
                '查看完整任务信息',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              children: <Widget>[TaskIdentityCard(task: task)],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
      floatingActionButton: actionsEnabled
          ? FloatingActionButton.extended(
              backgroundColor: FieldTheme.warning,
              foregroundColor: const Color(0xFF322600),
              onPressed: () => unawaited(_showException(context)),
              icon: const Icon(Icons.report_problem_rounded),
              label: const Text(
                '现场异常',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          : null,
    );
  }

  Future<void> _handleBack(
    BuildContext context,
    FieldWorkflowState workflow,
  ) async {
    if (workflow.status == FieldTaskStatus.inProgress) {
      final bool? shouldPause = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('暂停并返回？'),
          content: const Text('当前进度会作为本地草稿保留，下次可继续。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('继续作业'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('暂停并返回'),
            ),
          ],
        ),
      );
      if (shouldPause != true) {
        return;
      }
      await controller.pause('作业人员主动返回任务列表');
    }
    await controller.returnToTaskList();
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    _TaskMenuAction action,
  ) async {
    switch (action) {
      case _TaskMenuAction.pause:
        await _showPause(context);
      case _TaskMenuAction.exception:
        await _showException(context);
      case _TaskMenuAction.conflict:
        await _showConflict(context);
    }
  }

  Future<void> _showPause(BuildContext context) async {
    final String? reason = await showTextEntryDialog(
      context: context,
      title: '暂停任务',
      hintText: '例如：等待物业开门、天气原因或需要补充工具',
      confirmLabel: '暂停',
    );
    if (reason != null) {
      await controller.pause(reason);
    }
  }

  Future<void> _showException(BuildContext context) async {
    final FieldExceptionType? type =
        await showModalBottomSheet<FieldExceptionType>(
          context: context,
          showDragHandle: true,
          builder: (BuildContext context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const ListTile(
                  title: Text(
                    '选择现场异常',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                  subtitle: Text('异常会阻断当前阶段，防止错误确认。'),
                ),
                ...FieldExceptionType.values.map(
                  (FieldExceptionType item) => ListTile(
                    leading: const Icon(Icons.warning_amber_rounded),
                    title: Text(_exceptionLabel(item)),
                    onTap: () => Navigator.of(context).pop(item),
                  ),
                ),
              ],
            ),
          ),
        );
    if (type == null || !context.mounted) {
      return;
    }
    final String? detail = await showTextEntryDialog(
      context: context,
      title: _exceptionLabel(type),
      hintText: '请写明看到的现场事实和已采取的安全措施',
      confirmLabel: '上报并锁定阶段',
    );
    if (detail != null) {
      await controller.reportException(type: type, detail: detail);
    }
  }

  Future<void> _showConflict(BuildContext context) async {
    final String? detail = await showTextEntryDialog(
      context: context,
      title: '记录数据冲突',
      hintText: '例如：现场表号与目标表号不一致；请同时说明现场表号',
      confirmLabel: '记录并锁定阶段',
    );
    if (detail != null) {
      await controller.reportConflict(title: '任务数据与现场不一致', detail: detail);
    }
  }

  static String _exceptionLabel(FieldExceptionType type) {
    return switch (type) {
      FieldExceptionType.inaccessible => '入口无法进入',
      FieldExceptionType.unsafe => '现场环境不安全',
      FieldExceptionType.enclosureMissing => '未找到目标表箱',
      FieldExceptionType.meterMissing => '槽位内未找到电能表',
      FieldExceptionType.other => '其他现场异常',
    };
  }
}
