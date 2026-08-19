enum FieldTaskPriority { normal, urgent }

enum FieldTaskStatus {
  ready,
  inProgress,
  paused,
  exceptionBlocked,
  conflictBlocked,
  completedPendingReturn,
}

final class FieldTask {
  const FieldTask({
    required this.id,
    required this.servicePointCode,
    required this.customerDisplayName,
    required this.address,
    required this.villageName,
    required this.entranceHint,
    required this.enclosureHint,
    required this.slotHint,
    required this.meterAssetCode,
    required this.taskRevision,
    required this.assignmentEpoch,
    required this.expiresAt,
    required this.priority,
    required this.status,
    required this.updatedAt,
  });

  final String id;
  final String servicePointCode;
  final String customerDisplayName;
  final String address;
  final String villageName;
  final String entranceHint;
  final String enclosureHint;
  final String slotHint;
  final String meterAssetCode;
  final int taskRevision;
  final int assignmentEpoch;
  final DateTime expiresAt;
  final FieldTaskPriority priority;
  final FieldTaskStatus status;
  final DateTime updatedAt;

  bool isExpiredAt(DateTime instant) => !expiresAt.isAfter(instant.toUtc());

  FieldTask copyWith({FieldTaskStatus? status, DateTime? updatedAt}) {
    return FieldTask(
      id: id,
      servicePointCode: servicePointCode,
      customerDisplayName: customerDisplayName,
      address: address,
      villageName: villageName,
      entranceHint: entranceHint,
      enclosureHint: enclosureHint,
      slotHint: slotHint,
      meterAssetCode: meterAssetCode,
      taskRevision: taskRevision,
      assignmentEpoch: assignmentEpoch,
      expiresAt: expiresAt,
      priority: priority,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
