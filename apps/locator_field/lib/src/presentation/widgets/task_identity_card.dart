import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_task.dart';

final class TaskIdentityCard extends StatelessWidget {
  const TaskIdentityCard({required this.task, super.key});

  final FieldTask task;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              task.address,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            _InfoRow(label: '村社', value: task.villageName),
            _InfoRow(label: '用户', value: task.customerDisplayName),
            _InfoRow(label: '户号', value: task.servicePointCode),
            _InfoRow(label: '目标表号', value: task.meterAssetCode),
            _InfoRow(
              label: '任务版本',
              value: '修订 ${task.taskRevision} / 分配轮次 ${task.assignmentEpoch}',
            ),
          ],
        ),
      ),
    );
  }
}

final class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
