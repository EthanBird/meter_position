import 'dart:collection';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';

enum PackageKind { task, fieldReturn, acknowledgement }

enum TransportChannel { controlledFile, secureGateway }

enum SyncOperation { importTask, exportReturn, importAcknowledgement }

enum SyncPhase {
  selecting,
  quarantining,
  verifying,
  staging,
  activating,
  exporting,
  completed,
}

enum SyncResultStatus {
  accepted,
  duplicate,
  stale,
  quarantined,
  rejected,
  cancelled,
}

enum SyncFailureCode {
  packageUnreadable,
  recipientMismatch,
  signatureInvalid,
  digestMismatch,
  schemaInvalid,
  versionUnsupported,
  capabilityMissing,
  resourceLimitExceeded,
  stagingFailed,
  activationFailed,
  acknowledgementInvalid,
  transportUnavailable,
}

final class SyncFailure implements Exception {
  const SyncFailure({
    required this.operation,
    required this.code,
    required this.message,
    this.correlationId,
  });

  final SyncOperation operation;
  final SyncFailureCode code;
  final String message;
  final String? correlationId;

  @override
  String toString() => '${operation.name}/${code.name}: $message';
}

final class PackageHandle {
  PackageHandle({
    required this.opaqueUri,
    required this.kind,
    required this.displayName,
    this.declaredSizeBytes,
  }) {
    if (opaqueUri.trim().isEmpty || displayName.trim().isEmpty) {
      throw ArgumentError('package URI and display name must not be blank');
    }
    if (declaredSizeBytes != null && declaredSizeBytes! < 0) {
      throw ArgumentError.value(
        declaredSizeBytes,
        'declaredSizeBytes',
        'must be non-negative',
      );
    }
  }

  final String opaqueUri;
  final PackageKind kind;
  final String displayName;
  final int? declaredSizeBytes;
}

final class TaskPackageImportRequest {
  TaskPackageImportRequest({
    required this.source,
    required this.expectedRecipientId,
    required this.authorityNow,
    required this.currentAppVersion,
  }) {
    if (expectedRecipientId.trim().isEmpty) {
      throw ArgumentError.value(
        expectedRecipientId,
        'expectedRecipientId',
        'must not be blank',
      );
    }
    if (!authorityNow.isUtc) {
      throw ArgumentError.value(authorityNow, 'authorityNow', 'must be UTC');
    }
    if (source.kind != PackageKind.task) {
      throw ArgumentError.value(
        source.kind,
        'source.kind',
        'must be PackageKind.task',
      );
    }
  }

  final PackageHandle source;
  final String expectedRecipientId;
  final DateTime authorityNow;
  final WireVersion currentAppVersion;
}

final class TaskPackageImportResult {
  TaskPackageImportResult({
    required this.status,
    required this.packageId,
    required this.packageRevision,
    required this.taskCount,
    required Iterable<String> warningCodes,
  }) : warningCodes = UnmodifiableListView<String>(
         List<String>.of(warningCodes),
       ) {
    if (packageRevision < 1 || taskCount < 0) {
      throw ArgumentError('package revision and task count are invalid');
    }
  }

  final SyncResultStatus status;
  final PackageId packageId;
  final int packageRevision;
  final int taskCount;
  final List<String> warningCodes;
}

final class ReturnBatch {
  ReturnBatch({
    required this.returnPackageId,
    required this.taskId,
    required this.taskRevision,
    required this.assignmentEpoch,
    required Iterable<EventId> eventIds,
    required Iterable<ContentDigest> attachmentDigests,
  }) : eventIds = _canonicalEventIds(eventIds),
       attachmentDigests = _canonicalAttachmentDigests(attachmentDigests) {
    if (taskRevision < 1 || assignmentEpoch < 1 || this.eventIds.isEmpty) {
      throw ArgumentError(
        'return batch requires events and a positive task revision/epoch',
      );
    }
  }

  final PackageId returnPackageId;
  final TaskId taskId;
  final int taskRevision;
  final int assignmentEpoch;
  final List<EventId> eventIds;
  final List<ContentDigest> attachmentDigests;
}

final class ReturnPackageExportResult {
  ReturnPackageExportResult({
    required this.status,
    required this.packageId,
    required this.exportedEventCount,
    required this.destination,
  }) {
    if (exportedEventCount < 0) {
      throw ArgumentError.value(
        exportedEventCount,
        'exportedEventCount',
        'must be non-negative',
      );
    }
  }

  final SyncResultStatus status;
  final PackageId packageId;
  final int exportedEventCount;
  final PackageHandle destination;
}

final class AckPackageImportResult {
  AckPackageImportResult({
    required this.status,
    required this.acknowledgement,
  }) {
    if (acknowledgement.items.isEmpty && acknowledgement.attachments.isEmpty) {
      throw ArgumentError(
        'an acknowledgement result must identify at least one event or '
        'attachment disposition',
      );
    }
  }

  final SyncResultStatus status;
  final AckManifest acknowledgement;

  PackageId get ackPackageId => acknowledgement.packageId;

  PackageId get returnPackageId => acknowledgement.returnPackageId;

  List<AckItem> get eventResults => acknowledgement.items;

  List<AttachmentAckItem> get attachmentResults => acknowledgement.attachments;

  int get acknowledgedEventCount => acknowledgement.items.length;

  int get acknowledgedAttachmentCount => acknowledgement.attachments.length;
}

final class SyncProgress {
  SyncProgress({
    required this.operationId,
    required this.operation,
    required this.phase,
    required this.completedUnits,
    required this.totalUnits,
    required this.occurredAt,
  }) {
    if (operationId.trim().isEmpty) {
      throw ArgumentError.value(
        operationId,
        'operationId',
        'must not be blank',
      );
    }
    if (completedUnits < 0 || totalUnits < 0 || completedUnits > totalUnits) {
      throw ArgumentError('sync progress unit counts are invalid');
    }
    if (!occurredAt.isUtc) {
      throw ArgumentError.value(occurredAt, 'occurredAt', 'must be UTC');
    }
  }

  final String operationId;
  final SyncOperation operation;
  final SyncPhase phase;
  final int completedUnits;
  final int totalUnits;
  final DateTime occurredAt;
}

abstract interface class SyncTransport {
  TransportChannel get channel;

  Stream<SyncProgress> get progress;

  Future<TaskPackageImportResult> importTaskPackage(
    TaskPackageImportRequest request,
  );

  Future<ReturnPackageExportResult> exportReturnPackage(ReturnBatch batch);

  Future<AckPackageImportResult> importAcknowledgement(PackageHandle source);
}

List<EventId> _canonicalEventIds(Iterable<EventId> values) {
  final List<EventId> result = List<EventId>.of(values);
  if (result.toSet().length != result.length) {
    throw ArgumentError.value(
      values,
      'eventIds',
      'must not contain duplicates',
    );
  }
  result.sort(
    (EventId left, EventId right) => left.value.compareTo(right.value),
  );
  return UnmodifiableListView<EventId>(result);
}

List<ContentDigest> _canonicalAttachmentDigests(
  Iterable<ContentDigest> values,
) {
  final List<ContentDigest> result = List<ContentDigest>.of(values);
  if (result.toSet().length != result.length) {
    throw ArgumentError.value(
      values,
      'attachmentDigests',
      'must not contain duplicates',
    );
  }
  result.sort((ContentDigest left, ContentDigest right) {
    final int algorithmOrder = left.algorithm.compareTo(right.algorithm);
    return algorithmOrder == 0
        ? left.value.compareTo(right.value)
        : algorithmOrder;
  });
  return UnmodifiableListView<ContentDigest>(result);
}
