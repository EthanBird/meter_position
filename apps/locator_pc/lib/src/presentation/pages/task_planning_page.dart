import 'package:flutter/material.dart';

import '../../application/background_job_controller.dart';
import '../../application/pc_workbench_controller.dart';
import '../../domain/background_job.dart';
import '../../domain/workbench_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class TaskPlanningPage extends StatelessWidget {
  const TaskPlanningPage({
    required this.controller,
    required this.jobs,
    super.key,
  });

  final PcWorkbenchController controller;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey<String>('task-planning-page'),
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        ModuleHeader(
          title: '任务编排',
          subtitle: '按片区和表箱聚合问题，生成包含基线修订与适应性证据策略的只读任务包。',
          actions: <Widget>[
            FilledButton.icon(
              onPressed: () => _showCreatePlanDialog(context),
              icon: const Icon(Icons.add),
              label: const Text('新建计划'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool stack = constraints.maxWidth < 930;
            final Widget planList = _PlanList(
              plans: controller.snapshot.taskPlans,
              onExport: _exportPlan,
            );
            const Widget policy = _PlanningPolicyCard();
            if (stack) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  planList,
                  const SizedBox(height: 12),
                  policy,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: 3, child: planList),
                const SizedBox(width: 12),
                const Expanded(flex: 2, child: policy),
              ],
            );
          },
        ),
      ],
    );
  }

  void _exportPlan(TaskPlanSummary plan) {
    jobs.startJob(
      type: BackgroundJobType.taskPackageExport,
      title: '导出任务包 ${plan.id}',
    );
  }

  void _showCreatePlanDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('新建任务计划'),
        content: const SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                decoration: InputDecoration(
                  labelText: '计划名称',
                  hintText: '例如：石牌东片低可信补采',
                ),
              ),
              SizedBox(height: 12),
              TextField(
                decoration: InputDecoration(
                  labelText: '片区筛选',
                  hintText: 'M2 将接入地图框选与规则筛选',
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('保存草稿'),
          ),
        ],
      ),
    );
  }
}

class _PlanList extends StatelessWidget {
  const _PlanList({required this.plans, required this.onExport});

  final List<TaskPlanSummary> plans;
  final ValueChanged<TaskPlanSummary> onExport;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('计划列表', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...plans.map(
              (TaskPlanSummary plan) => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: <Widget>[
                        CircleAvatar(child: Text('${plan.targetCount}')),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      plan.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusBadge(
                                    label: plan.statusLabel,
                                    color: Colors.blueGrey,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${plan.areaName} · ${plan.boxCount} 个表箱 · ${plan.id}',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => onExport(plan),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('生成任务包'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanningPolicyCard extends StatelessWidget {
  const _PlanningPolicyCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('当前编排策略', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            const _PolicyItem(
              icon: Icons.all_inbox_outlined,
              title: '同表箱聚合',
              description: '同一表箱的问题尽量进入同一任务，减少重复开箱。',
            ),
            const _PolicyItem(
              icon: Icons.priority_high,
              title: '身份冲突优先',
              description: '身份冲突、安装关系过期优先于一般位置补采。',
            ),
            const _PolicyItem(
              icon: Icons.photo_camera_outlined,
              title: '适应性证据',
              description: '根据问题命题下发必拍类型，不要求无意义的固定照片数。',
            ),
            const _PolicyItem(
              icon: Icons.lock_clock_outlined,
              title: '基线锁定',
              description: '任务包携带实体修订与数据水位，回传时进行三方比较。',
            ),
          ],
        ),
      ),
    );
  }
}

class _PolicyItem extends StatelessWidget {
  const _PolicyItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(description),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
