import 'package:flutter/material.dart';

import '../../application/background_job_controller.dart';
import '../../application/import_wizard_controller.dart';
import '../../application/pc_workbench_controller.dart';
import '../../domain/background_job.dart';
import '../../domain/pc_module.dart';
import '../../domain/workbench_models.dart';
import '../pages/dashboard_page.dart';
import '../pages/data_import_page.dart';
import '../pages/issue_pool_page.dart';
import '../pages/position_profiles_page.dart';
import '../pages/return_import_page.dart';
import '../pages/review_center_page.dart';
import '../pages/task_planning_page.dart';
import '../widgets/status_badge.dart';

class PcWorkbenchShell extends StatelessWidget {
  const PcWorkbenchShell({
    required this.workbenchController,
    required this.backgroundJobController,
    required this.importWizardController,
    super.key,
  });

  final PcWorkbenchController workbenchController;
  final BackgroundJobController backgroundJobController;
  final ImportWizardController importWizardController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: workbenchController,
      builder: (BuildContext context, Widget? child) {
        return AnimatedBuilder(
          animation: backgroundJobController,
          builder: (BuildContext context, Widget? child) {
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool compact = constraints.maxWidth < 760;
                final bool expandedRail = constraints.maxWidth >= 1180;
                final bool showInspector = constraints.maxWidth >= 1480;
                return Scaffold(
                  drawer: compact
                      ? Drawer(
                          child: SafeArea(
                            child: _CompactNavigation(
                              selectedModule:
                                  workbenchController.selectedModule,
                              onSelected: (PcModule module) {
                                workbenchController.selectModule(module);
                                Navigator.of(context).pop();
                              },
                            ),
                          ),
                        )
                      : null,
                  body: Row(
                    children: <Widget>[
                      if (!compact)
                        _DesktopNavigationRail(
                          expanded: expandedRail,
                          selectedModule: workbenchController.selectedModule,
                          onSelected: workbenchController.selectModule,
                        ),
                      Expanded(
                        child: Column(
                          children: <Widget>[
                            _WorkspaceTopBar(
                              compact: compact,
                              controller: workbenchController,
                              jobs: backgroundJobController,
                            ),
                            const Divider(),
                            Expanded(
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: IndexedStack(
                                      index: workbenchController
                                          .selectedModule
                                          .index,
                                      children: <Widget>[
                                        DashboardPage(
                                          controller: workbenchController,
                                          jobs: backgroundJobController,
                                        ),
                                        DataImportPage(
                                          wizard: importWizardController,
                                          jobs: backgroundJobController,
                                        ),
                                        PositionProfilesPage(
                                          controller: workbenchController,
                                        ),
                                        IssuePoolPage(
                                          controller: workbenchController,
                                        ),
                                        TaskPlanningPage(
                                          controller: workbenchController,
                                          jobs: backgroundJobController,
                                        ),
                                        ReturnImportPage(
                                          jobs: backgroundJobController,
                                        ),
                                        ReviewCenterPage(
                                          controller: workbenchController,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (showInspector) ...<Widget>[
                                    const VerticalDivider(),
                                    SizedBox(
                                      width: 292,
                                      child: _ContextInspector(
                                        workbench: workbenchController,
                                        jobs: backgroundJobController,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const Divider(),
                            _WorkspaceStatusBar(
                              controller: workbenchController,
                              jobs: backgroundJobController,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _DesktopNavigationRail extends StatelessWidget {
  const _DesktopNavigationRail({
    required this.expanded,
    required this.selectedModule,
    required this.onSelected,
  });

  final bool expanded;
  final PcModule selectedModule;
  final ValueChanged<PcModule> onSelected;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      extended: expanded,
      minExtendedWidth: 224,
      labelType: expanded
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      selectedIndex: selectedModule.index,
      onDestinationSelected: (int index) => onSelected(PcModule.values[index]),
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                Icons.electric_meter_outlined,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            if (expanded) ...<Widget>[
              const SizedBox(width: 12),
              Text('表位工作台', style: Theme.of(context).textTheme.titleMedium),
            ],
          ],
        ),
      ),
      destinations: PcModule.values
          .map(
            (PcModule module) => NavigationRailDestination(
              icon: Icon(_moduleIcon(module, selected: false)),
              selectedIcon: Icon(_moduleIcon(module, selected: true)),
              label: Text(module.label),
              padding: const EdgeInsets.symmetric(vertical: 3),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _CompactNavigation extends StatelessWidget {
  const _CompactNavigation({
    required this.selectedModule,
    required this.onSelected,
  });

  final PcModule selectedModule;
  final ValueChanged<PcModule> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 16, 12),
          child: Text(
            '电能表定位工作台',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Expanded(
          child: NavigationDrawer(
            selectedIndex: selectedModule.index,
            onDestinationSelected: (int index) =>
                onSelected(PcModule.values[index]),
            children: PcModule.values
                .map(
                  (PcModule module) => NavigationDrawerDestination(
                    icon: Icon(_moduleIcon(module, selected: false)),
                    selectedIcon: Icon(_moduleIcon(module, selected: true)),
                    label: Text(module.label),
                  ),
                )
                .toList(growable: false),
          ),
        ),
      ],
    );
  }
}

class _WorkspaceTopBar extends StatelessWidget {
  const _WorkspaceTopBar({
    required this.compact,
    required this.controller,
    required this.jobs,
  });

  final bool compact;
  final PcWorkbenchController controller;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: <Widget>[
            if (compact)
              Builder(
                builder: (BuildContext context) => IconButton(
                  tooltip: '打开导航',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu),
                ),
              ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    controller.selectedModule.label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (!compact)
                    Text(
                      controller.selectedModule.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (!compact)
              SizedBox(
                width: 360,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: '搜索用电点、表箱或资产编号',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: controller.updateSearchQuery,
                  onSubmitted: (String value) {
                    controller.selectModule(PcModule.positionProfiles);
                  },
                ),
              ),
            const SizedBox(width: 12),
            Tooltip(
              message: '后台作业 ${jobs.activeCount} 个运行中',
              child: Badge(
                isLabelVisible: jobs.activeCount > 0,
                label: Text('${jobs.activeCount}'),
                child: const Icon(Icons.sync),
              ),
            ),
            const SizedBox(width: 16),
            const CircleAvatar(radius: 17, child: Text('管')),
          ],
        ),
      ),
    );
  }
}

class _ContextInspector extends StatelessWidget {
  const _ContextInspector({required this.workbench, required this.jobs});

  final PcWorkbenchController workbench;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surface,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('上下文检查器', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          Text('当前数据版本', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          SelectableText(
            workbench.snapshot.summary.snapshotRevision,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          StatusBadge(
            label:
                '覆盖率 ${(workbench.snapshot.summary.findabilityCoverage * 100).toStringAsFixed(1)}%',
            color: colors.primary,
            icon: Icons.fact_check_outlined,
          ),
          const SizedBox(height: 20),
          Text('后台作业', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          if (jobs.jobs.isEmpty)
            Text(
              '暂无作业。导入、重算和包处理将在这里持续显示。',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            ...jobs.jobs
                .take(4)
                .map(
                  (BackgroundJob job) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: _JobStatusIcon(status: job.status),
                    title: Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: LinearProgressIndicator(
                      value:
                          job.status == BackgroundJobStatus.running ||
                              job.status == BackgroundJobStatus.succeeded
                          ? job.progress
                          : null,
                    ),
                  ),
                ),
          const SizedBox(height: 20),
          FilledButton.tonalIcon(
            onPressed: () => jobs.startJob(
              type: BackgroundJobType.issueRebuild,
              title: '重新计算问题池',
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text('启动演示作业'),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceStatusBar extends StatelessWidget {
  const _WorkspaceStatusBar({required this.controller, required this.jobs});

  final PcWorkbenchController controller;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    final WorkbenchSummary summary = controller.snapshot.summary;
    return SizedBox(
      height: 28,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.storage_outlined,
              size: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              summary.snapshotRevision,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const Spacer(),
            Text(
              jobs.activeCount == 0 ? '后台作业空闲' : '${jobs.activeCount} 个后台作业运行中',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(width: 16),
            Text('M1 · 演示数据', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _JobStatusIcon extends StatelessWidget {
  const _JobStatusIcon({required this.status});

  final BackgroundJobStatus status;

  @override
  Widget build(BuildContext context) {
    final (IconData, Color) presentation = switch (status) {
      BackgroundJobStatus.queued => (
        Icons.schedule,
        Theme.of(context).colorScheme.outline,
      ),
      BackgroundJobStatus.running => (
        Icons.sync,
        Theme.of(context).colorScheme.primary,
      ),
      BackgroundJobStatus.succeeded => (Icons.check_circle, Colors.green),
      BackgroundJobStatus.failed => (Icons.error, Colors.red),
      BackgroundJobStatus.cancelled => (Icons.cancel, Colors.grey),
    };
    return Icon(presentation.$1, color: presentation.$2, size: 20);
  }
}

IconData _moduleIcon(PcModule module, {required bool selected}) {
  return switch (module) {
    PcModule.dashboard => selected ? Icons.home : Icons.home_outlined,
    PcModule.dataImport =>
      selected ? Icons.file_download : Icons.file_download_outlined,
    PcModule.positionProfiles =>
      selected ? Icons.location_on : Icons.location_on_outlined,
    PcModule.issuePool => selected ? Icons.rule : Icons.rule_outlined,
    PcModule.taskPlanning =>
      selected ? Icons.assignment : Icons.assignment_outlined,
    PcModule.returnImport =>
      selected ? Icons.move_to_inbox : Icons.move_to_inbox_outlined,
    PcModule.review => selected ? Icons.approval : Icons.approval_outlined,
  };
}
