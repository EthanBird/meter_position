import 'package:flutter/material.dart';

import '../../application/pc_workbench_controller.dart';
import '../../domain/workbench_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class ReviewCenterPage extends StatefulWidget {
  const ReviewCenterPage({required this.controller, super.key});

  final PcWorkbenchController controller;

  @override
  State<ReviewCenterPage> createState() => _ReviewCenterPageState();
}

class _ReviewCenterPageState extends State<ReviewCenterPage> {
  final Map<String, String> _decisions = <String, String>{};
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final List<ReviewCandidate> candidates =
        widget.controller.snapshot.reviewCandidates;
    final Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: ModuleHeader(
        title: '审核中心',
        subtitle: '现场结果以命题进入审核；只有审核通过后，才由回写作业更新对应主数据投影。',
        actions: <Widget>[
          StatusBadge(
            label: '${candidates.length} 条待审',
            color: Theme.of(context).colorScheme.primary,
            icon: Icons.pending_actions,
          ),
        ],
      ),
    );
    if (candidates.isEmpty) {
      return Column(
        children: <Widget>[
          header,
          const Expanded(child: _EmptyReviewState()),
        ],
      );
    }
    final int selectedIndex = _selectedIndex.clamp(0, candidates.length - 1);
    final ReviewCandidate selected = candidates[selectedIndex];
    return Column(
      children: <Widget>[
        header,
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool stacked = constraints.maxWidth < 900;
              final Widget queue = _ReviewQueue(
                candidates: candidates,
                selectedIndex: selectedIndex,
                decisions: _decisions,
                onSelected: (int index) =>
                    setState(() => _selectedIndex = index),
              );
              final Widget detail = _ReviewDetail(
                candidate: selected,
                decision: _decisions[selected.id],
                onDecision: _recordDecision,
              );
              if (stacked) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  children: <Widget>[queue, const SizedBox(height: 12), detail],
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(width: 340, child: queue),
                    const SizedBox(width: 12),
                    Expanded(child: detail),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _recordDecision(ReviewCandidate candidate, String decision) {
    setState(() => _decisions[candidate.id] = decision);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${candidate.id} 已标记为$decision（演示流程，不执行回写）')),
    );
  }
}

class _EmptyReviewState extends StatelessWidget {
  const _EmptyReviewState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.fact_check_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '暂无待审核命题',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '完成回传包检疫并生成 Claim 后，审核任务会出现在这里。',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewQueue extends StatelessWidget {
  const _ReviewQueue({
    required this.candidates,
    required this.selectedIndex,
    required this.decisions,
    required this.onSelected,
  });

  final List<ReviewCandidate> candidates;
  final int selectedIndex;
  final Map<String, String> decisions;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '待审核队列',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const Divider(),
          ...List<Widget>.generate(candidates.length, (int index) {
            final ReviewCandidate candidate = candidates[index];
            return ListTile(
              selected: selectedIndex == index,
              leading: Icon(
                decisions.containsKey(candidate.id)
                    ? Icons.check_circle
                    : Icons.pending_outlined,
              ),
              title: Text(candidate.siteCode),
              subtitle: Text('${candidate.claimType} · ${candidate.riskLabel}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onSelected(index),
            );
          }),
        ],
      ),
    );
  }
}

class _ReviewDetail extends StatelessWidget {
  const _ReviewDetail({
    required this.candidate,
    required this.decision,
    required this.onDecision,
  });

  final ReviewCandidate candidate;
  final String? decision;
  final void Function(ReviewCandidate candidate, String decision) onDecision;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        candidate.claimType,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text('${candidate.siteCode} · ${candidate.id}'),
                    ],
                  ),
                ),
                StatusBadge(
                  label: decision ?? candidate.riskLabel,
                  color: decision == null ? Colors.deepOrange : Colors.green,
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('三方比较', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            _CompareValue(
              label: '任务基线',
              value: candidate.baselineValue,
              description: '任务包导出时冻结的值',
              color: Colors.blueGrey,
            ),
            const SizedBox(height: 8),
            _CompareValue(
              label: '当前主数据',
              value: candidate.currentValue,
              description: '审核时最新投影，不一定与基线相同',
              color: Colors.indigo,
            ),
            const SizedBox(height: 8),
            _CompareValue(
              label: '现场命题',
              value: candidate.fieldValue,
              description: '由现场事件和 ${candidate.evidenceCount} 份证据支持',
              color: Colors.teal,
            ),
            const SizedBox(height: 20),
            Text('证据摘要', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Chip(
                  avatar: Icon(Icons.qr_code, size: 18),
                  label: Text('反向扫码'),
                ),
                Chip(
                  avatar: Icon(Icons.photo_camera, size: 18),
                  label: Text('表箱全景'),
                ),
                Chip(
                  avatar: Icon(Icons.location_on, size: 18),
                  label: Text('入口定位点'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => onDecision(candidate, '退回补充'),
                  icon: const Icon(Icons.undo),
                  label: const Text('退回补充'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => onDecision(candidate, '驳回'),
                  icon: const Icon(Icons.close),
                  label: const Text('驳回命题'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('approve-review'),
                  onPressed: () => onDecision(candidate, '审核通过'),
                  icon: const Icon(Icons.check),
                  label: const Text('审核通过'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompareValue extends StatelessWidget {
  const _CompareValue({
    required this.label,
    required this.value,
    required this.description,
    required this.color,
  });

  final String label;
  final String value;
  final String description;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 104,
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SelectableText(
                    value,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
