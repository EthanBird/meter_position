import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/widgets/task_card.dart';

final class TaskListPage extends StatelessWidget {
  const TaskListPage({required this.controller, super.key});

  final FieldWorkflowController controller;

  @override
  Widget build(BuildContext context) {
    final List<FieldTask> tasks = controller.tasks;
    final int pending = tasks
        .where((FieldTask task) => task.status == FieldTaskStatus.ready)
        .length;
    final int active = tasks
        .where(
          (FieldTask task) =>
              task.status == FieldTaskStatus.inProgress ||
              task.status == FieldTaskStatus.paused ||
              task.status == FieldTaskStatus.exceptionBlocked ||
              task.status == FieldTaskStatus.conflictBlocked,
        )
        .length;
    final int completed = tasks
        .where(
          (FieldTask task) =>
              task.status == FieldTaskStatus.completedPendingReturn,
        )
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('表位定位'),
            Text(
              '离线外勤作业',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新任务',
            onPressed: controller.isLoading
                ? null
                : () => unawaited(controller.refreshTasks()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.refreshTasks,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: _TaskSummary(
                    pending: pending,
                    active: active,
                    completed: completed,
                  ),
                ),
              ),
              if (controller.errorMessage case final String message)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: MaterialBanner(
                      content: Text(message),
                      leading: const Icon(
                        Icons.error_outline_rounded,
                        color: FieldTheme.danger,
                      ),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => unawaited(controller.refreshTasks()),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (controller.isLoading && tasks.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (tasks.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyTasks(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: tasks.length,
                    itemBuilder: (BuildContext context, int index) {
                      final FieldTask task = tasks[index];
                      return TaskCard(
                        task: task,
                        onTap: () => unawaited(controller.openTask(task)),
                      );
                    },
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(height: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _TaskSummary extends StatelessWidget {
  const _TaskSummary({
    required this.pending,
    required this.active,
    required this.completed,
  });

  final int pending;
  final int active;
  final int completed;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: FieldTheme.primary,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _SummaryItem(value: pending, label: '待执行'),
            ),
            const _SummaryDivider(),
            Expanded(
              child: _SummaryItem(value: active, label: '处理中'),
            ),
            const _SummaryDivider(),
            Expanded(
              child: _SummaryItem(value: completed, label: '待回传'),
            ),
          ],
        ),
      ),
    );
  }
}

final class _SummaryDivider extends StatelessWidget {
  const _SummaryDivider();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 42,
      child: VerticalDivider(color: Colors.white54),
    );
  }
}

final class _SummaryItem extends StatelessWidget {
  const _SummaryItem({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          '$value',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white)),
      ],
    );
  }
}

final class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.task_alt_rounded, size: 64, color: Colors.black38),
          SizedBox(height: 12),
          Text('暂无外勤任务', style: TextStyle(fontSize: 18)),
        ],
      ),
    );
  }
}
