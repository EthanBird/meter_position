import 'package:locator_field/src/domain/field_task.dart';

enum FieldStage { entrance, enclosure, slot, identity }

enum FieldBlockerKind { exception, conflict }

enum FieldExceptionType {
  inaccessible,
  unsafe,
  enclosureMissing,
  meterMissing,
  other,
}

final class FieldBlocker {
  const FieldBlocker({
    required this.kind,
    required this.title,
    required this.detail,
    required this.reportedAt,
    this.exceptionType,
  });

  final FieldBlockerKind kind;
  final String title;
  final String detail;
  final DateTime reportedAt;
  final FieldExceptionType? exceptionType;
}

final class FieldAuditEvent {
  const FieldAuditEvent({
    required this.type,
    required this.summary,
    required this.occurredAt,
    this.stage,
  });

  final String type;
  final String summary;
  final DateTime occurredAt;
  final FieldStage? stage;
}

final class FieldWorkflowState {
  FieldWorkflowState({
    required this.task,
    required this.status,
    required this.activeStage,
    required Set<FieldStage> completedStages,
    required List<FieldAuditEvent> auditTrail,
    this.blocker,
    this.pausedReason,
  }) : completedStages = Set<FieldStage>.unmodifiable(completedStages),
       auditTrail = List<FieldAuditEvent>.unmodifiable(auditTrail);

  final FieldTask task;
  final FieldTaskStatus status;
  final FieldStage? activeStage;
  final Set<FieldStage> completedStages;
  final List<FieldAuditEvent> auditTrail;
  final FieldBlocker? blocker;
  final String? pausedReason;

  bool get isFinished => status == FieldTaskStatus.completedPendingReturn;

  FieldWorkflowState copyWith({
    FieldTask? task,
    FieldTaskStatus? status,
    FieldStage? activeStage,
    bool clearActiveStage = false,
    Set<FieldStage>? completedStages,
    List<FieldAuditEvent>? auditTrail,
    FieldBlocker? blocker,
    bool clearBlocker = false,
    String? pausedReason,
    bool clearPausedReason = false,
  }) {
    return FieldWorkflowState(
      task: task ?? this.task,
      status: status ?? this.status,
      activeStage: clearActiveStage ? null : activeStage ?? this.activeStage,
      completedStages: completedStages ?? this.completedStages,
      auditTrail: auditTrail ?? this.auditTrail,
      blocker: clearBlocker ? null : blocker ?? this.blocker,
      pausedReason: clearPausedReason
          ? null
          : pausedReason ?? this.pausedReason,
    );
  }
}

final class FieldWorkflowMachine {
  FieldWorkflowMachine.restore(FieldWorkflowState state) : _state = state;

  FieldWorkflowMachine._started(FieldTask task, DateTime occurredAt)
    : _state = FieldWorkflowState(
        task: task.copyWith(
          status: FieldTaskStatus.inProgress,
          updatedAt: occurredAt,
        ),
        status: FieldTaskStatus.inProgress,
        activeStage: FieldStage.entrance,
        completedStages: <FieldStage>{},
        auditTrail: <FieldAuditEvent>[
          FieldAuditEvent(
            type: 'workflow_started',
            summary: '开始现场定位',
            occurredAt: occurredAt,
            stage: FieldStage.entrance,
          ),
        ],
      );

  factory FieldWorkflowMachine.start(FieldTask task, {DateTime? now}) {
    final DateTime occurredAt = _timestamp(now);
    return FieldWorkflowMachine._started(task, occurredAt);
  }

  FieldWorkflowState _state;

  FieldWorkflowState get state => _state;

  void completeCurrentStage({required String evidenceSummary, DateTime? now}) {
    _requireInProgress();
    final FieldStage? stage = _state.activeStage;
    if (stage == null) {
      throw StateError('当前没有可完成的定位阶段');
    }
    if (evidenceSummary.trim().isEmpty) {
      throw ArgumentError.value(
        evidenceSummary,
        'evidenceSummary',
        '阶段证据摘要不能为空',
      );
    }

    final DateTime occurredAt = _timestamp(now);
    final Set<FieldStage> completed = <FieldStage>{
      ..._state.completedStages,
      stage,
    };
    final List<FieldAuditEvent> events = <FieldAuditEvent>[
      ..._state.auditTrail,
      FieldAuditEvent(
        type: 'stage_completed',
        summary: evidenceSummary.trim(),
        occurredAt: occurredAt,
        stage: stage,
      ),
    ];
    final int nextIndex = stage.index + 1;
    final bool finished = nextIndex >= FieldStage.values.length;
    final FieldTaskStatus nextStatus = finished
        ? FieldTaskStatus.completedPendingReturn
        : FieldTaskStatus.inProgress;
    final FieldTask nextTask = _state.task.copyWith(
      status: nextStatus,
      updatedAt: occurredAt,
    );

    _state = _state.copyWith(
      task: nextTask,
      status: nextStatus,
      activeStage: finished ? null : FieldStage.values[nextIndex],
      clearActiveStage: finished,
      completedStages: completed,
      auditTrail: events,
    );
  }

  void pause(String reason, {DateTime? now}) {
    _requireInProgress();
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', '暂停原因不能为空');
    }
    final DateTime occurredAt = _timestamp(now);
    _state = _state.copyWith(
      task: _state.task.copyWith(
        status: FieldTaskStatus.paused,
        updatedAt: occurredAt,
      ),
      status: FieldTaskStatus.paused,
      pausedReason: reason.trim(),
      auditTrail: <FieldAuditEvent>[
        ..._state.auditTrail,
        FieldAuditEvent(
          type: 'workflow_paused',
          summary: reason.trim(),
          occurredAt: occurredAt,
          stage: _state.activeStage,
        ),
      ],
    );
  }

  void resume({DateTime? now}) {
    if (_state.status != FieldTaskStatus.paused) {
      throw StateError('只有已暂停的任务可以恢复');
    }
    final DateTime occurredAt = _timestamp(now);
    _state = _state.copyWith(
      task: _state.task.copyWith(
        status: FieldTaskStatus.inProgress,
        updatedAt: occurredAt,
      ),
      status: FieldTaskStatus.inProgress,
      clearPausedReason: true,
      auditTrail: <FieldAuditEvent>[
        ..._state.auditTrail,
        FieldAuditEvent(
          type: 'workflow_resumed',
          summary: '恢复现场定位',
          occurredAt: occurredAt,
          stage: _state.activeStage,
        ),
      ],
    );
  }

  void reportException({
    required FieldExceptionType type,
    required String detail,
    DateTime? now,
  }) {
    _requireInProgress();
    _block(
      blocker: FieldBlocker(
        kind: FieldBlockerKind.exception,
        title: _exceptionTitle(type),
        detail: _requiredDetail(detail),
        reportedAt: _timestamp(now),
        exceptionType: type,
      ),
      status: FieldTaskStatus.exceptionBlocked,
    );
  }

  void reportConflict({
    required String title,
    required String detail,
    DateTime? now,
  }) {
    _requireInProgress();
    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', '冲突标题不能为空');
    }
    _block(
      blocker: FieldBlocker(
        kind: FieldBlockerKind.conflict,
        title: title.trim(),
        detail: _requiredDetail(detail),
        reportedAt: _timestamp(now),
      ),
      status: FieldTaskStatus.conflictBlocked,
    );
  }

  void resolveBlocker({required String resolution, DateTime? now}) {
    final FieldBlocker? blocker = _state.blocker;
    if (blocker == null ||
        (_state.status != FieldTaskStatus.exceptionBlocked &&
            _state.status != FieldTaskStatus.conflictBlocked)) {
      throw StateError('当前任务没有待处置的异常或冲突');
    }
    final String safeResolution = _requiredDetail(resolution);
    final DateTime occurredAt = _timestamp(now);
    _state = _state.copyWith(
      task: _state.task.copyWith(
        status: FieldTaskStatus.inProgress,
        updatedAt: occurredAt,
      ),
      status: FieldTaskStatus.inProgress,
      clearBlocker: true,
      auditTrail: <FieldAuditEvent>[
        ..._state.auditTrail,
        FieldAuditEvent(
          type: 'blocker_resolved',
          summary: '${blocker.title}：$safeResolution',
          occurredAt: occurredAt,
          stage: _state.activeStage,
        ),
      ],
    );
  }

  void _block({
    required FieldBlocker blocker,
    required FieldTaskStatus status,
  }) {
    _state = _state.copyWith(
      task: _state.task.copyWith(status: status, updatedAt: blocker.reportedAt),
      status: status,
      blocker: blocker,
      auditTrail: <FieldAuditEvent>[
        ..._state.auditTrail,
        FieldAuditEvent(
          type: blocker.kind == FieldBlockerKind.exception
              ? 'exception_reported'
              : 'conflict_reported',
          summary: '${blocker.title}：${blocker.detail}',
          occurredAt: blocker.reportedAt,
          stage: _state.activeStage,
        ),
      ],
    );
  }

  void _requireInProgress() {
    if (_state.status != FieldTaskStatus.inProgress) {
      throw StateError('当前任务状态不允许执行此操作：${_state.status.name}');
    }
  }

  static String _requiredDetail(String detail) {
    if (detail.trim().isEmpty) {
      throw ArgumentError.value(detail, 'detail', '说明不能为空');
    }
    return detail.trim();
  }

  static String _exceptionTitle(FieldExceptionType type) {
    return switch (type) {
      FieldExceptionType.inaccessible => '入口无法进入',
      FieldExceptionType.unsafe => '现场环境不安全',
      FieldExceptionType.enclosureMissing => '未找到目标表箱',
      FieldExceptionType.meterMissing => '槽位内未找到电能表',
      FieldExceptionType.other => '其他现场异常',
    };
  }

  static DateTime _timestamp(DateTime? instant) =>
      (instant ?? DateTime.now()).toUtc();
}
