import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/background_job.dart';

typedef Clock = DateTime Function();

/// PC 端后台作业的 M1 调度器。
///
/// 真正的导入、规则重算与包处理将在 isolate/原生 worker 中运行；该控制器
/// 已先固化可观察的作业生命周期，页面不会直接持有 Future 或进度变量。
final class BackgroundJobController extends ChangeNotifier {
  BackgroundJobController({
    Duration tickInterval = const Duration(milliseconds: 500),
    Clock? clock,
    bool autoTick = true,
  }) : _tickInterval = tickInterval,
       _clock = clock ?? DateTime.now,
       _autoTick = autoTick;

  final Duration _tickInterval;
  final Clock _clock;
  final bool _autoTick;
  final List<BackgroundJob> _jobs = <BackgroundJob>[];
  final Set<String> _failureTargets = <String>{};

  Timer? _timer;
  int _nextSequence = 1;

  List<BackgroundJob> get jobs => List<BackgroundJob>.unmodifiable(_jobs);

  int get activeCount => _jobs
      .where(
        (BackgroundJob job) =>
            job.status == BackgroundJobStatus.queued ||
            job.status == BackgroundJobStatus.running,
      )
      .length;

  BackgroundJob startJob({
    required BackgroundJobType type,
    required String title,
    bool failForDemo = false,
  }) {
    final String id = 'JOB-${_nextSequence.toString().padLeft(4, '0')}';
    _nextSequence += 1;
    final BackgroundJob job = BackgroundJob(
      id: id,
      type: type,
      title: title,
      status: BackgroundJobStatus.queued,
      progress: 0,
      createdAt: _clock(),
      message: '等待执行',
    );
    _jobs.insert(0, job);
    if (failForDemo) {
      _failureTargets.add(id);
    }
    _ensureTimer();
    notifyListeners();
    return job;
  }

  /// 公开单步推进，既便于无 Flutter SDK 环境下验证状态模型，也让单元测试
  /// 不依赖真实计时器。
  void advanceOneTick() {
    bool changed = false;
    for (int index = 0; index < _jobs.length; index += 1) {
      final BackgroundJob job = _jobs[index];
      if (job.status == BackgroundJobStatus.queued) {
        _jobs[index] = job.copyWith(
          status: BackgroundJobStatus.running,
          progress: 0.08,
          message: '正在准备输入数据',
        );
        changed = true;
        continue;
      }
      if (job.status != BackgroundJobStatus.running) {
        continue;
      }

      final double nextProgress = (job.progress + 0.16)
          .clamp(0.0, 1.0)
          .toDouble();
      if (_failureTargets.contains(job.id) && nextProgress >= 0.56) {
        _jobs[index] = job.copyWith(
          status: BackgroundJobStatus.failed,
          progress: nextProgress,
          message: '演示失败：输入文件校验未通过',
        );
        _failureTargets.remove(job.id);
      } else if (nextProgress >= 1) {
        _jobs[index] = job.copyWith(
          status: BackgroundJobStatus.succeeded,
          progress: 1,
          message: '处理完成',
        );
      } else {
        _jobs[index] = job.copyWith(
          progress: nextProgress,
          message: '处理中 ${(nextProgress * 100).round()}%',
        );
      }
      changed = true;
    }

    _stopTimerIfIdle();
    if (changed) {
      notifyListeners();
    }
  }

  void cancelJob(String id) {
    final int index = _jobs.indexWhere((BackgroundJob job) => job.id == id);
    if (index < 0 || _jobs[index].isTerminal) {
      return;
    }
    _jobs[index] = _jobs[index].copyWith(
      status: BackgroundJobStatus.cancelled,
      message: '已取消',
    );
    _failureTargets.remove(id);
    _stopTimerIfIdle();
    notifyListeners();
  }

  void retryJob(String id) {
    final int index = _jobs.indexWhere((BackgroundJob job) => job.id == id);
    if (index < 0 || _jobs[index].status != BackgroundJobStatus.failed) {
      return;
    }
    _jobs[index] = _jobs[index].copyWith(
      status: BackgroundJobStatus.queued,
      progress: 0,
      message: '等待重试',
    );
    _ensureTimer();
    notifyListeners();
  }

  void clearTerminalJobs() {
    _jobs.removeWhere((BackgroundJob job) => job.isTerminal);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _ensureTimer() {
    if (!_autoTick || _timer != null) {
      return;
    }
    _timer = Timer.periodic(_tickInterval, (Timer timer) => advanceOneTick());
  }

  void _stopTimerIfIdle() {
    if (activeCount != 0) {
      return;
    }
    _timer?.cancel();
    _timer = null;
  }
}
