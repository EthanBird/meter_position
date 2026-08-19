import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';
import 'package:locator_field/src/presentation/field_labels.dart';
import 'package:locator_field/src/presentation/field_theme.dart';

final class StageActionPanel extends StatefulWidget {
  const StageActionPanel({
    required this.stage,
    required this.task,
    required this.onComplete,
    super.key,
  });

  final FieldStage stage;
  final FieldTask task;
  final Future<void> Function(String evidenceSummary) onComplete;

  @override
  State<StageActionPanel> createState() => _StageActionPanelState();
}

final class _StageActionPanelState extends State<StageActionPanel> {
  final TextEditingController _evidenceController = TextEditingController();
  bool _confirmed = false;
  bool _submitting = false;

  bool get _identityMatches {
    if (widget.stage != FieldStage.identity) {
      return true;
    }
    return _normalized(_evidenceController.text) ==
        _normalized(widget.task.meterAssetCode);
  }

  bool get _canSubmit => _confirmed && _identityMatches && !_submitting;

  @override
  void didUpdateWidget(covariant StageActionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) {
      _evidenceController.clear();
      _confirmed = false;
      _submitting = false;
    }
  }

  @override
  void dispose() {
    _evidenceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FieldStage stage = widget.stage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              stage.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: FieldTheme.primary,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              stage.instruction,
              style: const TextStyle(fontSize: 16, height: 1.45),
            ),
            const SizedBox(height: 16),
            _CurrentHint(stage: stage, task: widget.task),
            const SizedBox(height: 16),
            TextField(
              key: ValueKey<String>('evidence-${stage.name}'),
              controller: _evidenceController,
              textCapitalization: stage == FieldStage.identity
                  ? TextCapitalization.characters
                  : TextCapitalization.sentences,
              autocorrect: stage != FieldStage.identity,
              maxLines: stage == FieldStage.identity ? 1 : 3,
              onChanged: (String value) {
                if (stage == FieldStage.identity) {
                  setState(() {
                    if (!_identityMatches) {
                      _confirmed = false;
                    }
                  });
                }
              },
              decoration: InputDecoration(
                labelText: stage == FieldStage.identity
                    ? '现场表号（手工录入）'
                    : '现场证据说明',
                hintText: stage.evidenceHint,
                prefixIcon: Icon(
                  stage == FieldStage.identity
                      ? Icons.qr_code_scanner_rounded
                      : Icons.edit_note_rounded,
                ),
                helperText: stage == FieldStage.identity
                    ? _identityHelperText()
                    : '可补充与任务提示不同的现场特征',
                helperMaxLines: 2,
              ),
            ),
            if (stage == FieldStage.identity) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'M1 使用手工录入模拟扫码；后续由设备适配层接入扫码能力。',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ],
            const SizedBox(height: 8),
            CheckboxListTile(
              key: ValueKey<String>('confirm-${stage.name}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _confirmed,
              onChanged: _identityMatches
                  ? (bool? value) => setState(() {
                      _confirmed = value ?? false;
                    })
                  : null,
              title: Text(
                stage.confirmationLabel,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: stage == FieldStage.identity && !_identityMatches
                  ? const Text(
                      '表号不一致时请记录冲突，不要强行完成。',
                      style: TextStyle(color: FieldTheme.danger),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: ValueKey<String>('complete-${stage.name}'),
                onPressed: _canSubmit ? () => unawaited(_submit()) : null,
                icon: _submitting
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  stage == FieldStage.identity ? '完成核验' : '确认并进入下一阶段',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _identityHelperText() {
    if (_evidenceController.text.trim().isEmpty) {
      return '目标表号：${widget.task.meterAssetCode}';
    }
    return _identityMatches ? '表号一致' : '表号不一致，请检查或上报冲突';
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
    });
    final String entered = _evidenceController.text.trim();
    final String summary = widget.stage == FieldStage.identity
        ? '现场表号核验一致：$entered'
        : entered.isEmpty
        ? widget.stage.confirmationLabel
        : entered;
    try {
      await widget.onComplete(summary);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('阶段提交失败：$error')));
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  static String _normalized(String value) =>
      value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
}

final class _CurrentHint extends StatelessWidget {
  const _CurrentHint({required this.stage, required this.task});

  final FieldStage stage;
  final FieldTask task;

  @override
  Widget build(BuildContext context) {
    final String hint = switch (stage) {
      FieldStage.entrance => task.entranceHint,
      FieldStage.enclosure => task.enclosureHint,
      FieldStage.slot => task.slotHint,
      FieldStage.identity => '目标表号：${task.meterAssetCode}',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE7F0FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF8AB4E0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(
              Icons.assistant_direction_rounded,
              color: FieldTheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hint,
                style: const TextStyle(
                  fontSize: 16,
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
