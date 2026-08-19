import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/widgets/status_badge.dart';

final class TaskCard extends StatelessWidget {
  const TaskCard({required this.task, required this.onTap, super.key});

  final FieldTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        key: ValueKey<String>('task-${task.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (task.priority == FieldTaskPriority.urgent) ...<Widget>[
                    const Icon(
                      Icons.priority_high_rounded,
                      color: FieldTheme.danger,
                      size: 21,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      '紧急',
                      style: TextStyle(
                        color: FieldTheme.danger,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      task.villageName,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StatusBadge(status: task.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                task.address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyLarge?.copyWith(
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  const Icon(Icons.person_outline_rounded, size: 19),
                  const SizedBox(width: 6),
                  Text(task.customerDisplayName),
                  const SizedBox(width: 18),
                  const Icon(Icons.numbers_rounded, size: 19),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      task.servicePointCode,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
