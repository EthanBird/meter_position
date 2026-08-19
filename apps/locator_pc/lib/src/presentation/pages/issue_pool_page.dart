import 'package:flutter/material.dart';

import '../../application/pc_workbench_controller.dart';
import '../../domain/pc_module.dart';
import '../../domain/workbench_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class IssuePoolPage extends StatelessWidget {
  const IssuePoolPage({required this.controller, super.key});

  final PcWorkbenchController controller;

  @override
  Widget build(BuildContext context) {
    final List<IssueRecord> issues = controller.visibleIssues;
    return ListView(
      key: const PageStorageKey<String>('issue-pool-page'),
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        ModuleHeader(
          title: '问题池',
          subtitle: '规则只产生候选问题；身份冲突和安装关系变化必须进入现场核验或人工审核。',
          actions: <Widget>[
            FilledButton.icon(
              key: const Key('issues-to-task-plan'),
              onPressed: () => controller.selectModule(PcModule.taskPlanning),
              icon: const Icon(Icons.playlist_add_check),
              label: const Text('生成任务草稿'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Text('严重程度', style: Theme.of(context).textTheme.labelLarge),
                ChoiceChip(
                  label: const Text('全部'),
                  selected: controller.issueSeverity == null,
                  onSelected: (bool selected) {
                    if (selected) {
                      controller.setIssueSeverity(null);
                    }
                  },
                ),
                ...IssueSeverity.values.map(
                  (IssueSeverity severity) => ChoiceChip(
                    label: Text(_severityLabel(severity)),
                    selected: controller.issueSeverity == severity,
                    onSelected: (bool selected) {
                      controller.setIssueSeverity(selected ? severity : null);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                StatusBadge(
                  label: '${issues.length} 条演示问题',
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const <DataColumn>[
                DataColumn(label: Text('级别')),
                DataColumn(label: Text('问题编号')),
                DataColumn(label: Text('用电点')),
                DataColumn(label: Text('类型')),
                DataColumn(label: Text('问题摘要')),
                DataColumn(label: Text('负责人')),
                DataColumn(label: Text('操作')),
              ],
              rows: issues
                  .map(
                    (IssueRecord issue) => DataRow(
                      cells: <DataCell>[
                        DataCell(
                          StatusBadge(
                            label: _severityLabel(issue.severity),
                            color: _severityColor(issue.severity),
                          ),
                        ),
                        DataCell(SelectableText(issue.id)),
                        DataCell(Text(issue.siteCode)),
                        DataCell(Text(_kindLabel(issue.kind))),
                        DataCell(
                          SizedBox(
                            width: 250,
                            child: Text(
                              issue.summary,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(Text(issue.assignee ?? '未分派')),
                        DataCell(
                          TextButton(
                            onPressed: () => _showIssueDetail(context, issue),
                            child: const Text('查看'),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }

  void _showIssueDetail(BuildContext context, IssueRecord issue) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(issue.id),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(issue.summary),
              const SizedBox(height: 12),
              Text('用电点：${issue.siteCode}'),
              Text('问题类型：${_kindLabel(issue.kind)}'),
              const SizedBox(height: 12),
              const Text('建议动作：加入同表箱任务，现场完成反向扫码并补充适应性证据。'),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              controller.selectModule(PcModule.taskPlanning);
            },
            child: const Text('加入任务'),
          ),
        ],
      ),
    );
  }
}

String _severityLabel(IssueSeverity severity) {
  return switch (severity) {
    IssueSeverity.critical => '严重',
    IssueSeverity.high => '高',
    IssueSeverity.medium => '中',
    IssueSeverity.low => '低',
  };
}

Color _severityColor(IssueSeverity severity) {
  return switch (severity) {
    IssueSeverity.critical => Colors.red,
    IssueSeverity.high => Colors.deepOrange,
    IssueSeverity.medium => Colors.amber.shade800,
    IssueSeverity.low => Colors.blueGrey,
  };
}

String _kindLabel(IssueKind kind) {
  return switch (kind) {
    IssueKind.identityConflict => '身份冲突',
    IssueKind.installationExpired => '安装关系过期',
    IssueKind.missingEntrance => '缺入口/微路径',
    IssueKind.missingBoxPosition => '缺表箱位置',
    IssueKind.lowFindability => '可查找性偏低',
    IssueKind.evidenceInsufficient => '证据不足',
  };
}
