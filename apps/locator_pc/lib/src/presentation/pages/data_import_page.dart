import 'package:flutter/material.dart';

import '../../application/background_job_controller.dart';
import '../../application/import_wizard_controller.dart';
import '../../domain/background_job.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class DataImportPage extends StatelessWidget {
  const DataImportPage({required this.wizard, required this.jobs, super.key});

  final ImportWizardController wizard;
  final BackgroundJobController jobs;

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
              subtitle: '导入只进入暂存区；完成结构校验、字段映射与质量预检后才能生成新快照。',
              actions: <Widget>[
                OutlinedButton.icon(
                  onPressed: wizard.reset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('重置向导'),
                ),
              ],
            ),
            const SizedBox(height: 16),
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
                    subtitle: const Text('M1 使用示例 CSV，文件选择器将在 M2 接入'),
                    isActive: wizard.step.index >= 0,
                    state: _stepState(wizard.step, 0),
                    content: _SourceStep(wizard: wizard),
                  ),
                  Step(
                    title: const Text('字段映射'),
                    subtitle: const Text('映射采用白名单转换，不执行宏或任意脚本'),
                    isActive: wizard.step.index >= 1,
                    state: _stepState(wizard.step, 1),
                    content: const _MappingStep(),
                  ),
                  Step(
                    title: const Text('质量预检'),
                    subtitle: const Text('检查主键、类型、外部标识和安装时效'),
                    isActive: wizard.step.index >= 2,
                    state: _stepState(wizard.step, 2),
                    content: _PreflightStep(wizard: wizard),
                  ),
                  Step(
                    title: const Text('生成快照'),
                    subtitle: const Text('后台生成不可变快照与问题池投影'),
                    isActive: wizard.step.index >= 3,
                    state: _stepState(wizard.step, 3),
                    content: _ReadyStep(wizard: wizard, jobs: jobs),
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
                      const Text('支持的目标格式：CSV / XLSX / 标准快照包'),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('select-demo-snapshot'),
                  onPressed: wizard.selectDemoSnapshot,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('选择示例快照'),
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
                _TableCellText('customer_no'),
                _TableCellText('service_site.external_id'),
                _TableCellText('去除空格'),
              ],
            ),
            TableRow(
              children: <Widget>[
                _TableCellText('meter_asset'),
                _TableCellText('meter_device.asset_code'),
                _TableCellText('大写归一'),
              ],
            ),
            TableRow(
              children: <Widget>[
                _TableCellText('box_no'),
                _TableCellText('enclosure.external_id'),
                _TableCellText('原值'),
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
    if (wizard.sourceRows == 0) {
      return const Text('进入本步骤后将自动运行演示预检。');
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        StatusBadge(label: '总行数 ${wizard.sourceRows}', color: Colors.blueGrey),
        StatusBadge(label: '有效 ${wizard.validRows}', color: Colors.green),
        StatusBadge(label: '警告 ${wizard.warningRows}', color: Colors.orange),
        StatusBadge(label: '拒绝 ${wizard.rejectedRows}', color: Colors.red),
      ],
    );
  }
}

class _ReadyStep extends StatelessWidget {
  const _ReadyStep({required this.wizard, required this.jobs});

  final ImportWizardController wizard;
  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('预检结果已冻结。生成过程不会覆盖现有快照，可在完成后切换数据版本。'),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () {
            jobs.startJob(
              type: BackgroundJobType.snapshotImport,
              title: '生成数据快照 ${wizard.selectedFileName ?? ''}',
            );
          },
          icon: const Icon(Icons.play_arrow),
          label: const Text('提交后台生成'),
        ),
      ],
    );
  }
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
