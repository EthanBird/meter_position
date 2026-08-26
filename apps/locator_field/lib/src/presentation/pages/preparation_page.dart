import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/presentation/field_labels.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/widgets/task_identity_card.dart';

final class PreparationPage extends StatelessWidget {
  const PreparationPage({required this.controller, super.key});

  final FieldWorkflowController controller;

  @override
  Widget build(BuildContext context) {
    final FieldTask? task = controller.selectedTask;
    if (task == null) {
      return const Scaffold(body: Center(child: Text('任务不存在')));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('任务准备'),
        leading: IconButton(
          tooltip: '返回任务列表',
          onPressed: controller.backToTaskListFromPreparation,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            TaskIdentityCard(task: task),
            if (controller.errorMessage case final String message) ...<Widget>[
              const SizedBox(height: 12),
              _PreparationError(message: message),
            ],
            const SizedBox(height: 16),
            Text(
              '出发前检查',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              '所有检查均在本机完成；未通过时不能开始作业。',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: PreparationCheck.values
                    .map((PreparationCheck check) {
                      final bool checked = controller.preparationChecks
                          .contains(check);
                      return CheckboxListTile(
                        key: ValueKey<String>('prepare-${check.name}'),
                        value: checked,
                        onChanged: (bool? value) =>
                            controller.setPreparationCheck(
                              check,
                              checked: value ?? false,
                            ),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          check.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(check.subtitle),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
            const SizedBox(height: 16),
            const _SafetyNotice(),
            const SizedBox(height: 104),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          key: const ValueKey<String>('start-task'),
          onPressed: controller.canStart
              ? () => unawaited(controller.startTask())
              : null,
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            controller.selectedTaskExpired
                ? '任务已过期，无法开始'
                : controller.canStart
                ? '开始四阶段定位'
                : '请先完成全部检查',
          ),
        ),
      ),
    );
  }
}

final class _PreparationError extends StatelessWidget {
  const _PreparationError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFE2E0),
        border: Border.all(color: FieldTheme.danger, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.event_busy_rounded, color: FieldTheme.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: FieldTheme.danger,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _SafetyNotice extends StatelessWidget {
  const _SafetyNotice();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1C2),
        border: Border.all(color: FieldTheme.warning, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.health_and_safety_rounded, color: Color(0xFF6B4E00)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                '安全优先：不得擅自开启带电设备、攀爬或进入未授权区域。发现积水、裸露导体等风险时立即上报异常。',
                style: TextStyle(
                  color: Color(0xFF4B3900),
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
