import 'package:flutter/material.dart';

import '../../application/pc_workbench_controller.dart';
import '../../domain/workbench_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class PositionProfilesPage extends StatelessWidget {
  const PositionProfilesPage({required this.controller, super.key});

  final PcWorkbenchController controller;

  @override
  Widget build(BuildContext context) {
    final List<PositionProfileSummary> profiles = controller.visibleProfiles;
    return ListView(
      key: const PageStorageKey<String>('position-profiles-page'),
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        const ModuleHeader(
          title: '表位画像',
          subtitle: '身份、当前安装关系、空间位置和可查找性分别治理；本页展示用于检索的只读投影。',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('profile-search'),
                    decoration: const InputDecoration(
                      labelText: '检索表位画像',
                      hintText: '输入用电点、地址、表箱或电能表资产编号',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: controller.updateSearchQuery,
                  ),
                ),
                const SizedBox(width: 12),
                StatusBadge(
                  label: '${profiles.length} 条演示结果',
                  color: Theme.of(context).colorScheme.primary,
                  icon: Icons.filter_alt_outlined,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Widget table = _ProfilesTable(
              profiles: profiles,
              selected: controller.selectedProfile,
              onSelected: controller.inspectProfile,
            );
            final PositionProfileSummary? selected = controller.selectedProfile;
            if (constraints.maxWidth < 1050 || selected == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  table,
                  if (selected != null) ...<Widget>[
                    const SizedBox(height: 12),
                    _ProfileInspector(profile: selected),
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(flex: 3, child: table),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: _ProfileInspector(profile: selected)),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ProfilesTable extends StatelessWidget {
  const _ProfilesTable({
    required this.profiles,
    required this.selected,
    required this.onSelected,
  });

  final List<PositionProfileSummary> profiles;
  final PositionProfileSummary? selected;
  final ValueChanged<PositionProfileSummary?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: profiles.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('没有匹配的表位画像')),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                showCheckboxColumn: false,
                columns: const <DataColumn>[
                  DataColumn(label: Text('用电点')),
                  DataColumn(label: Text('客户')),
                  DataColumn(label: Text('地址')),
                  DataColumn(label: Text('表箱 / 槽位')),
                  DataColumn(label: Text('电能表资产')),
                  DataColumn(label: Text('可查找性'), numeric: true),
                ],
                rows: profiles
                    .map(
                      (PositionProfileSummary profile) => DataRow(
                        selected: selected == profile,
                        onSelectChanged: (bool? value) =>
                            onSelected((value ?? false) ? profile : null),
                        cells: <DataCell>[
                          DataCell(Text(profile.serviceSiteCode)),
                          DataCell(Text(profile.customerNameMasked)),
                          DataCell(
                            SizedBox(
                              width: 180,
                              child: Text(
                                profile.address,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          DataCell(
                            Text('${profile.boxCode} / ${profile.slotLabel}'),
                          ),
                          DataCell(Text(profile.meterAssetCode)),
                          DataCell(
                            Text(
                              (profile.findabilityScore * 100).toStringAsFixed(
                                0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
    );
  }
}

class _ProfileInspector extends StatelessWidget {
  const _ProfileInspector({required this.profile});

  final PositionProfileSummary profile;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '画像摘要',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusBadge(
                  label: '修订 r${profile.revision}',
                  color: Colors.blueGrey,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _FactRow(label: '用电点', value: profile.serviceSiteCode),
            _FactRow(label: '地址', value: profile.address),
            _FactRow(label: '表箱', value: profile.boxCode),
            _FactRow(label: '槽位', value: profile.slotLabel),
            _FactRow(label: '当前资产', value: profile.meterAssetCode),
            const Divider(height: 24),
            Text('四阶段可查找性', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 10),
            const _StageProgress(label: '1. 到达用电点入口', value: 0.92),
            const _StageProgress(label: '2. 找到目标表箱', value: 0.84),
            const _StageProgress(label: '3. 找到目标槽位', value: 0.76),
            _StageProgress(label: '4. 核验当前安装', value: profile.findabilityScore),
          ],
        ),
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}

class _StageProgress extends StatelessWidget {
  const _StageProgress({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(label)),
              Text('${(value * 100).round()}%'),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: value),
        ],
      ),
    );
  }
}
