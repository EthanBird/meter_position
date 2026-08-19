import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/presentation/field_labels.dart';
import 'package:locator_field/src/presentation/field_theme.dart';

final class StatusBadge extends StatelessWidget {
  const StatusBadge({required this.status, super.key});

  final FieldTaskStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = switch (status) {
      FieldTaskStatus.ready => (const Color(0xFFE7F0FA), FieldTheme.primary),
      FieldTaskStatus.inProgress => (
        const Color(0xFFE7F0FA),
        FieldTheme.primary,
      ),
      FieldTaskStatus.paused => (
        const Color(0xFFFFF1C2),
        const Color(0xFF6B4E00),
      ),
      FieldTaskStatus.exceptionBlocked => (
        const Color(0xFFFFE2E0),
        FieldTheme.danger,
      ),
      FieldTaskStatus.conflictBlocked => (
        const Color(0xFFFFE2E0),
        FieldTheme.danger,
      ),
      FieldTaskStatus.completedPendingReturn => (
        const Color(0xFFDDF4E7),
        FieldTheme.success,
      ),
    };
    return Semantics(
      label: '任务状态：${status.label}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            status.label,
            style: TextStyle(
              color: foreground,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
