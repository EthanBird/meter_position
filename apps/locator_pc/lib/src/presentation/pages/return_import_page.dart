import 'package:flutter/material.dart';

import '../../application/background_job_controller.dart';
import '../../domain/background_job.dart';
import '../widgets/module_header.dart';
import '../widgets/status_badge.dart';

class ReturnImportPage extends StatelessWidget {
  const ReturnImportPage({required this.jobs, super.key});

  final BackgroundJobController jobs;

  @override
  Widget build(BuildContext context) {
    final List<BackgroundJob> returnJobs = jobs.jobs
        .where(
          (BackgroundJob job) =>
              job.type == BackgroundJobType.returnPackageImport,
        )
        .toList(growable: false);
    return ListView(
      key: const PageStorageKey<String>('return-import-page'),
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        const ModuleHeader(
          title: '回传管理',
          subtitle: '先验签、解密、检查协议与幂等键，再把现场事件写入检疫区；导入不等于接受命题。',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: <Widget>[
                Icon(
                  Icons.move_to_inbox_outlined,
                  size: 48,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 10),
                Text(
                  '导入现场回传包（.mlrp）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text('M1 通过演示按钮模拟文件选择；M2 将使用系统文件选择器和流式校验。'),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: const Key('import-demo-return'),
                      onPressed: () => jobs.startJob(
                        type: BackgroundJobType.returnPackageImport,
                        title: '导入回传包 return-SP-0819-01.mlrp',
                      ),
                      icon: const Icon(Icons.file_open),
                      label: const Text('导入演示回传包'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => jobs.startJob(
                        type: BackgroundJobType.returnPackageImport,
                        title: '检疫异常包 return-invalid-demo.mlrp',
                        failForDemo: true,
                      ),
                      icon: const Icon(Icons.bug_report_outlined),
                      label: const Text('演示异常包'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final List<Widget> panels = <Widget>[
              const Expanded(child: _QuarantineChecklist()),
              const SizedBox(width: 12, height: 12),
              Expanded(
                child: _ReturnJobList(jobs: returnJobs, onRetry: jobs.retryJob),
              ),
            ];
            if (constraints.maxWidth < 880) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const _QuarantineChecklist(),
                  const SizedBox(height: 12),
                  _ReturnJobList(jobs: returnJobs, onRetry: jobs.retryJob),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: panels,
            );
          },
        ),
      ],
    );
  }
}

class _QuarantineChecklist extends StatelessWidget {
  const _QuarantineChecklist();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('检疫流水线', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            const _CheckItem(
              index: 1,
              title: '容器与大小限制',
              detail: '拒绝路径穿越、压缩炸弹和超限附件',
            ),
            const _CheckItem(
              index: 2,
              title: '设备签名与证书',
              detail: '验证设备身份、密钥状态与包摘要',
            ),
            const _CheckItem(
              index: 3,
              title: '协议和规则版本',
              detail: '不兼容版本进入隔离区，不静默降级',
            ),
            const _CheckItem(
              index: 4,
              title: '幂等与事件连续性',
              detail: 'package_id + event_id 防止重复写入',
            ),
            const _CheckItem(
              index: 5,
              title: '三方差异检测',
              detail: '比较任务基线、当前主数据与现场命题',
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckItem extends StatelessWidget {
  const _CheckItem({
    required this.index,
    required this.title,
    required this.detail,
  });

  final int index;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CircleAvatar(radius: 14, child: Text('$index')),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                Text(detail, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReturnJobList extends StatelessWidget {
  const _ReturnJobList({required this.jobs, required this.onRetry});

  final List<BackgroundJob> jobs;
  final ValueChanged<String> onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('最近回传', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (jobs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('暂无回传包处理记录', textAlign: TextAlign.center),
              )
            else
              ...jobs.map(
                (BackgroundJob job) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: StatusBadge(
                    label: _jobStatusLabel(job.status),
                    color: _jobStatusColor(job.status),
                  ),
                  title: Text(job.title),
                  subtitle: Text(job.message),
                  trailing: job.status == BackgroundJobStatus.failed
                      ? IconButton(
                          tooltip: '重试',
                          onPressed: () => onRetry(job.id),
                          icon: const Icon(Icons.refresh),
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _jobStatusLabel(BackgroundJobStatus status) {
  return switch (status) {
    BackgroundJobStatus.queued => '排队',
    BackgroundJobStatus.running => '检疫中',
    BackgroundJobStatus.succeeded => '已导入',
    BackgroundJobStatus.failed => '已隔离',
    BackgroundJobStatus.cancelled => '已取消',
  };
}

Color _jobStatusColor(BackgroundJobStatus status) {
  return switch (status) {
    BackgroundJobStatus.queued => Colors.blueGrey,
    BackgroundJobStatus.running => Colors.blue,
    BackgroundJobStatus.succeeded => Colors.green,
    BackgroundJobStatus.failed => Colors.red,
    BackgroundJobStatus.cancelled => Colors.grey,
  };
}
