import 'package:flutter/material.dart';

import '../../application/background_job_controller.dart';
import '../../application/pc_workbench_controller.dart';
import '../../domain/background_job.dart';
import '../../domain/pc_module.dart';
import '../../domain/workbench_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    required this.controller,
    required this.jobs,
    super.key,
  });

  final PcWorkbenchController controller;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    final WorkbenchSummary summary = controller.snapshot.summary;
    return CustomScrollView(
      key: const PageStorageKey<String>('dashboard-page'),
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          sliver: SliverToBoxAdapter(
            child: ModuleHeader(
              title: '工作概览',
              subtitle: '先处理高风险问题，再组织同表箱任务，避免重复进场。',
              actions: <Widget>[
                FilledButton.icon(
                  onPressed: () =>
                      controller.selectModule(PcModule.taskPlanning),
                  icon: const Icon(Icons.add_task),
                  label: const Text('新建任务计划'),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 320,
              mainAxisExtent: 156,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            delegate: SliverChildListDelegate(<Widget>[
              _ActionMetricCard(
                label: '待处理问题',
                value: '${summary.pendingIssues}',
                detail: '其中 9 项为身份冲突',
                icon: Icons.rule_outlined,
                color: Colors.deepOrange,
                onTap: () => controller.selectModule(PcModule.issuePool),
              ),
              _ActionMetricCard(
                label: '待审核命题',
                value: '${summary.pendingReviews}',
                detail: '现场回传尚未进入主数据',
                icon: Icons.fact_check_outlined,
                color: Colors.indigo,
                onTap: () => controller.selectModule(PcModule.review),
              ),
              _ActionMetricCard(
                label: '开放任务计划',
                value: '${summary.openTasks}',
                detail: '2 个计划等待导出任务包',
                icon: Icons.assignment_outlined,
                color: Colors.teal,
                onTap: () => controller.selectModule(PcModule.taskPlanning),
              ),
              _ActionMetricCard(
                label: '可查找性覆盖率',
                value:
                    '${(summary.findabilityCoverage * 100).toStringAsFixed(1)}%',
                detail: '${summary.profileCount} 个表位画像',
                icon: Icons.location_searching,
                color: Theme.of(context).colorScheme.primary,
                onTap: () => controller.selectModule(PcModule.positionProfiles),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          sliver: SliverToBoxAdapter(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool stacked = constraints.maxWidth < 900;
                final List<Widget> panels = <Widget>[
                  Expanded(
                    flex: 3,
                    child: _PriorityPanel(controller: controller),
                  ),
                  const SizedBox(width: 12, height: 12),
                  Expanded(flex: 2, child: _BackgroundJobsPanel(jobs: jobs)),
                ];
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _PriorityPanel(controller: controller),
                      const SizedBox(height: 12),
                      _BackgroundJobsPanel(jobs: jobs),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: panels,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionMetricCard extends StatelessWidget {
  const _ActionMetricCard({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const Icon(Icons.arrow_forward, size: 18),
                ],
              ),
              const Spacer(),
              Text(
                value,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriorityPanel extends StatelessWidget {
  const _PriorityPanel({required this.controller});

  final PcWorkbenchController controller;

  @override
  Widget build(BuildContext context) {
    final List<IssueRecord> issues = controller.snapshot.issues;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '优先处理',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => controller.selectModule(PcModule.issuePool),
                  child: const Text('查看问题池'),
                ),
              ],
            ),
            const Divider(),
            ...issues
                .take(3)
                .map(
                  (IssueRecord issue) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: StatusBadge(
                      label: _severityLabel(issue.severity),
                      color: _severityColor(issue.severity),
                    ),
                    title: Text(issue.summary),
                    subtitle: Text('${issue.siteCode} · ${issue.id}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => controller.selectModule(PcModule.issuePool),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _BackgroundJobsPanel extends StatelessWidget {
  const _BackgroundJobsPanel({required this.jobs});

  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '后台作业',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (jobs.jobs.any((BackgroundJob job) => job.isTerminal))
                  IconButton(
                    tooltip: '清除已完成',
                    onPressed: jobs.clearTerminalJobs,
                    icon: const Icon(Icons.cleaning_services_outlined),
                  ),
              ],
            ),
            const Divider(),
            if (jobs.jobs.isEmpty) ...<Widget>[
              const SizedBox(height: 8),
              const Icon(Icons.task_alt, size: 34),
              const SizedBox(height: 8),
              const Text('暂无运行中的后台作业', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => jobs.startJob(
                  type: BackgroundJobType.issueRebuild,
                  title: '重新计算问题池',
                ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('演示规则重算'),
              ),
            ] else
              ...jobs.jobs
                  .take(4)
                  .map(
                    (BackgroundJob job) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            job.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          LinearProgressIndicator(
                            value: job.status == BackgroundJobStatus.queued
                                ? null
                                : job.progress,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            job.message,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
          ],
        ),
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
