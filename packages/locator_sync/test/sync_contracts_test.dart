import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:locator_sync/locator_sync.dart';
import 'package:test/test.dart';

void main() {
  test('return batch is immutable and requires an event', () {
    final events = <EventId>[EventId('EVENT-1')];
    final batch = ReturnBatch(
      returnPackageId: PackageId('RETURN-1'),
      taskId: TaskId('TASK-1'),
      taskRevision: 2,
      assignmentEpoch: 3,
      eventIds: events,
      attachmentDigests: <ContentDigest>[],
    );
    events.clear();

    expect(batch.eventIds, hasLength(1));
    expect(
      () => ReturnBatch(
        returnPackageId: PackageId('RETURN-2'),
        taskId: TaskId('TASK-1'),
        taskRevision: 2,
        assignmentEpoch: 3,
        eventIds: const <EventId>[],
        attachmentDigests: const <ContentDigest>[],
      ),
      throwsArgumentError,
    );
    expect(
      () => ReturnBatch(
        returnPackageId: PackageId('RETURN-2'),
        taskId: TaskId('TASK-1'),
        taskRevision: 2,
        assignmentEpoch: 3,
        eventIds: <EventId>[EventId('EVENT-1'), EventId('EVENT-1')],
        attachmentDigests: const <ContentDigest>[],
      ),
      throwsArgumentError,
    );
  });

  test('task import request requires UTC authority time', () {
    expect(
      () => TaskPackageImportRequest(
        source: PackageHandle(
          opaqueUri: 'content://controlled/package',
          kind: PackageKind.task,
          displayName: 'task.mltp',
        ),
        expectedRecipientId: 'DEVICE-1',
        authorityNow: DateTime(2026),
        currentAppVersion: WireVersion.parse('0.1.0'),
      ),
      throwsArgumentError,
    );
  });

  test('sync progress rejects impossible counters', () {
    expect(
      () => SyncProgress(
        operationId: 'SYNC-1',
        operation: SyncOperation.importTask,
        phase: SyncPhase.verifying,
        completedUnits: 3,
        totalUnits: 2,
        occurredAt: DateTime.utc(2026),
      ),
      throwsArgumentError,
    );
  });

  test('ACK result retains return binding and per-item cleanup data', () {
    final AckPackageImportResult result = AckPackageImportResult(
      status: SyncResultStatus.accepted,
      acknowledgement: AckManifest(
        protocolVersion: WireVersion.parse('1.0'),
        schemaVersion: WireVersion.parse('1.0'),
        packageId: PackageId('ACK-1'),
        packageRevision: 1,
        returnPackageId: PackageId('RETURN-1'),
        authorityId: OfficeId('OFFICE-1'),
        createdAt: DateTime.utc(2026),
        items: <AckItem>[
          AckItem(
            eventId: EventId('EVENT-1'),
            taskId: TaskId('TASK-1'),
            taskRevision: 2,
            assignmentEpoch: 3,
            disposition: AckDisposition.accepted,
            serverReceivedAt: DateTime.utc(2026),
            safeToCleanAfter: DateTime.utc(2026, 1, 2),
          ),
        ],
        attachments: const <AttachmentAckItem>[],
      ),
    );

    expect(result.returnPackageId, PackageId('RETURN-1'));
    expect(result.eventResults.single.safeToCleanAfter, isNotNull);
  });
}
