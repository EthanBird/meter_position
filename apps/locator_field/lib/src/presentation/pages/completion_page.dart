import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/widgets/task_identity_card.dart';

final class CompletionPage extends StatelessWidget {
  const CompletionPage({required this.controller, super.key});

  final FieldWorkflowController controller;

  @override
  Widget build(BuildContext context) {
    final FieldTask? task = controller.selectedTask;
    if (task == null) {
      return const Scaffold(body: Center(child: Text('任务不存在')));
    }
    final int eventCount = controller.workflow?.auditTrail.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('完成待回传'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            const _CompletionHero(),
            const SizedBox(height: 16),
            TaskIdentityCard(task: task),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '本地回传记录',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _ResultRow(label: '四阶段状态', value: '全部完成'),
                    _ResultRow(
                      label: '审计事件',
                      value: eventCount == 0 ? '已保存在任务包记录中' : '$eventCount 条',
                    ),
                    const _ResultRow(label: '回传状态', value: '等待生成回传包'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFE7F0FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF8AB4E0)),
              ),
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.offline_pin_rounded, color: FieldTheme.primary),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '现场结果已落入本地草稿。M1 不直接修改主数据；后续由回传包经过 PC 端检疫、审核和 ACK 后完成闭环。',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          key: const ValueKey<String>('completion-back'),
          onPressed: () => unawaited(controller.returnToTaskList()),
          icon: const Icon(Icons.list_alt_rounded),
          label: const Text('返回任务列表'),
        ),
      ),
    );
  }
}

final class _CompletionHero extends StatelessWidget {
  const _CompletionHero();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFDDF4E7),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: <Widget>[
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: FieldTheme.success,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 44,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '现场定位已完成',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: FieldTheme.success,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            const Text('结果已安全保存在本机，等待回传。'),
          ],
        ),
      ),
    );
  }
}

final class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 100,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
