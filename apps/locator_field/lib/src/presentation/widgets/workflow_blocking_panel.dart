import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_workflow.dart';
import 'package:locator_field/src/presentation/field_theme.dart';

final class WorkflowBlockingPanel extends StatelessWidget {
  const WorkflowBlockingPanel({
    required this.blocker,
    required this.onResolve,
    required this.onReturnToList,
    super.key,
  });

  final FieldBlocker blocker;
  final Future<void> Function(String resolution) onResolve;
  final Future<void> Function() onReturnToList;

  @override
  Widget build(BuildContext context) {
    final bool isConflict = blocker.kind == FieldBlockerKind.conflict;
    return Card(
      color: const Color(0xFFFFE2E0),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  isConflict
                      ? Icons.compare_arrows_rounded
                      : Icons.report_problem_rounded,
                  color: FieldTheme.danger,
                  size: 30,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    blocker.title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: FieldTheme.danger,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              blocker.detail,
              style: const TextStyle(fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 12),
            const Text(
              '本阶段已锁定，必须明确处置后才能继续。不要为了完成任务而覆盖现场事实。',
              style: TextStyle(fontWeight: FontWeight.w700, height: 1.4),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => unawaited(_requestResolution(context)),
                icon: const Icon(Icons.rule_rounded),
                label: const Text('记录处置结果并继续'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(onReturnToList()),
                icon: const Icon(Icons.list_alt_rounded),
                label: const Text('返回任务列表，稍后处置'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestResolution(BuildContext context) async {
    final String? resolution = await showTextEntryDialog(
      context: context,
      title: '处置结果',
      hintText: '例如：复核任务包后确认以现场表号为准，已保留照片证据',
      confirmLabel: '保存并继续',
    );
    if (resolution != null) {
      await onResolve(resolution);
    }
  }
}

final class PausedWorkflowPanel extends StatelessWidget {
  const PausedWorkflowPanel({
    required this.reason,
    required this.onResume,
    required this.onReturnToList,
    super.key,
  });

  final String reason;
  final Future<void> Function() onResume;
  final Future<void> Function() onReturnToList;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFF1C2),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.pause_circle_rounded,
                  color: Color(0xFF6B4E00),
                  size: 30,
                ),
                const SizedBox(width: 10),
                Text(
                  '任务已暂停',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF4B3900),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(reason, style: const TextStyle(fontSize: 16, height: 1.4)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => unawaited(onResume()),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('恢复任务'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(onReturnToList()),
                icon: const Icon(Icons.list_alt_rounded),
                label: const Text('返回任务列表'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> showTextEntryDialog({
  required BuildContext context,
  required String title,
  required String hintText,
  required String confirmLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) => _TextEntryDialog(
      title: title,
      hintText: hintText,
      confirmLabel: confirmLabel,
    ),
  );
}

final class _TextEntryDialog extends StatefulWidget {
  const _TextEntryDialog({
    required this.title,
    required this.hintText,
    required this.confirmLabel,
  });

  final String title;
  final String hintText;
  final String confirmLabel;

  @override
  State<_TextEntryDialog> createState() => _TextEntryDialogState();
}

final class _TextEntryDialogState extends State<_TextEntryDialog> {
  String _value = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        autofocus: true,
        maxLines: 3,
        onChanged: (String value) => setState(() {
          _value = value;
        }),
        decoration: InputDecoration(hintText: widget.hintText),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _value.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_value.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
