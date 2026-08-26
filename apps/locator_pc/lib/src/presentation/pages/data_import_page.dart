import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/import_wizard_controller.dart';
import '../../domain/snapshot_import_models.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class DataImportPage extends StatelessWidget {
  const DataImportPage({required this.wizard, super.key});

  final ImportWizardController wizard;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: wizard,
      builder: (BuildContext context, Widget? child) {
        return ListView(
          key: const PageStorageKey<String>('data-import-page'),
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            ModuleHeader(
              title: '数据接入',
              subtitle: '生产安全包与开发 JSON V1 分离；任何验签或解密条件缺失均失败关闭。',
              actions: <Widget>[
                OutlinedButton.icon(
                  onPressed: wizard.isBusy ? null : wizard.reset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('重置向导'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (wizard.errorMessage != null) ...<Widget>[
              _ImportMessage(
                message: wizard.errorMessage!,
                color: Theme.of(context).colorScheme.error,
                icon: Icons.error_outline,
              ),
              const SizedBox(height: 12),
            ],
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '正式安全任务包（生产入口）',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(wizard.productionPackageAvailabilityMessage),
                    const SizedBox(height: 8),
                    const Text(
                      '仅接受正式安全容器；必须依次通过可信发行方授权、签名验证、'
                      'AEAD 解密、manifest 与路径/资源限制、隔离暂存和原子激活。',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('import-production-task-package'),
                      onPressed: wizard.isBusy
                          ? null
                          : () => unawaited(
                              wizard.importProductionTaskPackage(),
                            ),
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('导入正式安全任务包'),
                    ),
                    if (wizard.productionPackageError case final String error)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: _ImportMessage(
                          message: error,
                          color: Theme.of(context).colorScheme.error,
                          icon: Icons.lock_outline,
                        ),
                      ),
                    if (wizard.lastProductionPackageResult != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: _ImportMessage(
                          message:
                              '安全任务包已通过完整验证并原子激活：'
                              '${wizard.lastProductionPackageResult!.packageId}',
                          color: Colors.green,
                          icon: Icons.verified_outlined,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '开发/受控联调：标准 JSON V1 快照',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: Stepper(
                currentStep: wizard.step.index,
                controlsBuilder:
                    (BuildContext context, ControlsDetails details) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            if (wizard.step != ImportWizardStep.ready)
                              FilledButton(
                                onPressed: wizard.canContinue
                                    ? wizard.continueStep
                                    : null,
                                child: Text(
                                  wizard.step == ImportWizardStep.preflight
                                      ? '确认预检结果'
                                      : '继续',
                                ),
                              ),
                            if (wizard.step != ImportWizardStep.selectSource)
                              TextButton(
                                onPressed: wizard.previousStep,
                                child: const Text('上一步'),
                              ),
                          ],
                        ),
                      );
                    },
                steps: <Step>[
                  Step(
                    title: const Text('选择数据源'),
                    subtitle: const Text('开发/受控联调入口，不等同于正式安全任务包'),
                    isActive: wizard.step.index >= 0,
                    state: _stepState(wizard.step, 0),
                    content: _SourceStep(wizard: wizard),
                  ),
                  Step(
                    title: const Text('字段映射'),
                    subtitle: const Text('标准 JSON V1 采用字段白名单，不执行宏或脚本'),
                    isActive: wizard.step.index >= 1,
                    state: _stepState(wizard.step, 1),
                    content: const _MappingStep(),
                  ),
                  Step(
                    title: const Text('质量预检'),
                    subtitle: const Text('检查结构、类型、标识、时间和资源上限'),
                    isActive: wizard.step.index >= 2,
                    state: _stepState(wizard.step, 2),
                    content: _PreflightStep(wizard: wizard),
                  ),
                  Step(
                    title: const Text('生成快照'),
                    subtitle: const Text('通过 SQLite 事务原子激活不可变快照'),
                    isActive: wizard.step.index >= 3,
                    state: _stepState(wizard.step, 3),
                    content: _ReadyStep(wizard: wizard),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SourceStep extends StatelessWidget {
  const _SourceStep({required this.wizard});

  final ImportWizardController wizard;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: <Widget>[
                const Icon(Icons.table_view_outlined, size: 36),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        wizard.selectedFileName ?? '尚未选择数据文件',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        wizard.isAvailable
                            ? '当前支持：标准快照 JSON V1（最大 32 MiB）'
                            : '当前运行入口未配置文件导入能力',
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('select-snapshot-json'),
                  onPressed: !wizard.isAvailable || wizard.isBusy
                      ? null
                      : () => unawaited(wizard.selectSnapshotSource()),
                  icon: wizard.activity == ImportWizardActivity.selectingSource
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.folder_open),
                  label: const Text('选择开发 JSON 快照'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MappingStep extends StatelessWidget {
  const _MappingStep();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Table(
          border: TableBorder.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          columnWidths: const <int, TableColumnWidth>{
            0: FlexColumnWidth(1.4),
            1: FlexColumnWidth(1.7),
            2: FlexColumnWidth(1.1),
          },
          children: const <TableRow>[
            TableRow(
              children: <Widget>[
                _TableCellText('源字段', header: true),
                _TableCellText('标准字段', header: true),
                _TableCellText('转换', header: true),
              ],
            ),
            TableRow(
              children: <Widget>[
                _TableCellText('source_records[].record_key'),
                _TableCellText('来源记录业务键'),
                _TableCellText('标识校验'),
              ],
            ),
            TableRow(
              children: <Widget>[
                _TableCellText('position_profiles[].meter_asset_code'),
                _TableCellText('当前电能表资产标识'),
                _TableCellText('白名单'),
              ],
            ),
            TableRow(
              children: <Widget>[
                _TableCellText('issues[].kind / severity'),
                _TableCellText('问题类型和严重程度'),
                _TableCellText('枚举校验'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TableCellText extends StatelessWidget {
  const _TableCellText(this.text, {this.header = false});

  final String text;
  final bool header;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Text(
        text,
        style: header
            ? Theme.of(context).textTheme.labelLarge
            : Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

class _PreflightStep extends StatelessWidget {
  const _PreflightStep({required this.wizard});

  final ImportWizardController wizard;

  @override
  Widget build(BuildContext context) {
    if (wizard.selectedFileName == null) {
      return const Text('尚未解析快照文件。');
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        StatusBadge(
          label: '来源记录 ${wizard.sourceRecordCount}',
          color: Colors.blueGrey,
        ),
        StatusBadge(label: '位置画像 ${wizard.profileCount}', color: Colors.green),
        StatusBadge(label: '问题记录 ${wizard.issueCount}', color: Colors.orange),
      ],
    );
  }
}

class _ReadyStep extends StatelessWidget {
  const _ReadyStep({required this.wizard});

  final ImportWizardController wizard;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('预检结果已冻结。事务完成前不会替换当前活动快照；失败时完整回滚。'),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('activate-snapshot'),
          onPressed: wizard.canImport
              ? () => unawaited(wizard.importSelectedSnapshot())
              : null,
          icon: wizard.activity == ImportWizardActivity.importing
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.play_arrow),
          label: const Text('校验并激活快照'),
        ),
        if (wizard.lastResult
            case final SnapshotImportResult result) ...<Widget>[
          const SizedBox(height: 12),
          _ImportMessage(
            message:
                '${_dispositionLabel(result.disposition)}：'
                '${result.activeSnapshotId}，画像 ${result.profileCount} 条，'
                '问题 ${result.issueCount} 条',
            color: Colors.green,
            icon: Icons.check_circle_outline,
          ),
        ],
      ],
    );
  }
}

class _ImportMessage extends StatelessWidget {
  const _ImportMessage({
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

String _dispositionLabel(SnapshotImportDisposition disposition) {
  return switch (disposition) {
    SnapshotImportDisposition.activated => '新快照已激活',
    SnapshotImportDisposition.alreadyActive => '快照已处于活动状态',
    SnapshotImportDisposition.alreadyImported => '快照此前已导入',
  };
}

StepState _stepState(ImportWizardStep current, int index) {
  if (current.index > index) {
    return StepState.complete;
  }
  if (current.index == index) {
    return StepState.editing;
  }
  return StepState.indexed;
}
