enum BackgroundJobType {
  snapshotImport,
  issueRebuild,
  taskPackageExport,
  returnPackageImport,
}

enum BackgroundJobStatus { queued, running, succeeded, failed, cancelled }

class BackgroundJob {
  const BackgroundJob({
    required this.id,
    required this.type,
    required this.title,
    required this.status,
    required this.progress,
    required this.createdAt,
    required this.message,
  });

  final String id;
  final BackgroundJobType type;
  final String title;
  final BackgroundJobStatus status;
  final double progress;
  final DateTime createdAt;
  final String message;

  bool get isTerminal =>
      status == BackgroundJobStatus.succeeded ||
      status == BackgroundJobStatus.failed ||
      status == BackgroundJobStatus.cancelled;

  BackgroundJob copyWith({
    BackgroundJobStatus? status,
    double? progress,
    String? message,
  }) {
    return BackgroundJob(
      id: id,
      type: type,
      title: title,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      createdAt: createdAt,
      message: message ?? this.message,
    );
  }
}
