import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_workflow.dart';
import 'package:locator_field/src/presentation/field_labels.dart';
import 'package:locator_field/src/presentation/field_theme.dart';

final class StageProgress extends StatelessWidget {
  const StageProgress({
    required this.activeStage,
    required this.completedStages,
    super.key,
  });

  final FieldStage? activeStage;
  final Set<FieldStage> completedStages;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: activeStage == null ? '四阶段定位已完成' : '当前阶段：${activeStage!.label}',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: FieldStage.values
                .map((FieldStage stage) {
                  final bool completed = completedStages.contains(stage);
                  final bool active = activeStage == stage;
                  return Expanded(
                    child: Column(
                      children: <Widget>[
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: completed
                                ? FieldTheme.success
                                : active
                                ? FieldTheme.primary
                                : const Color(0xFFE1E5EA),
                            shape: BoxShape.circle,
                            border: active
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                            boxShadow: active
                                ? const <BoxShadow>[
                                    BoxShadow(
                                      color: Color(0x55004F9E),
                                      blurRadius: 0,
                                      spreadRadius: 3,
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: completed
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 21,
                                )
                              : Text(
                                  '${stage.index + 1}',
                                  style: TextStyle(
                                    color: active
                                        ? Colors.white
                                        : Colors.black54,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          stage.label,
                          style: TextStyle(
                            color: active ? FieldTheme.primary : Colors.black87,
                            fontWeight: active || completed
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ),
      ),
    );
  }
}
