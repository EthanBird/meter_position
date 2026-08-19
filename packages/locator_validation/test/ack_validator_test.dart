import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

AckManifest ackWith(AckItem item) => AckManifest(
  protocolVersion: WireVersion.parse('1.0'),
  schemaVersion: WireVersion.parse('1.0'),
  packageId: PackageId('ACK-1'),
  packageRevision: 1,
  returnPackageId: PackageId('RETURN-1'),
  authorityId: OfficeId('OFFICE-1'),
  createdAt: DateTime.utc(2026, 8, 19),
  items: [item],
  attachments: const [],
);

void main() {
  test('accepted item with later cleanup time passes', () {
    final report = const AckValidator().validate(
      ackWith(
        AckItem(
          eventId: EventId('EVENT-1'),
          taskId: TaskId('TASK-1'),
          taskRevision: 1,
          assignmentEpoch: 1,
          disposition: AckDisposition.accepted,
          serverReceivedAt: DateTime.utc(2026, 8, 19),
          safeToCleanAfter: DateTime.utc(2026, 8, 26),
        ),
      ),
    );
    expect(report.isValid, isTrue, reason: report.issues.join('\n'));
  });

  test('quarantine requires reason and cannot authorize cleanup', () {
    final report = const AckValidator().validate(
      ackWith(
        AckItem(
          eventId: EventId('EVENT-1'),
          taskId: TaskId('TASK-1'),
          taskRevision: 1,
          assignmentEpoch: 1,
          disposition: AckDisposition.quarantined,
          serverReceivedAt: DateTime.utc(2026, 8, 19),
          safeToCleanAfter: DateTime.utc(2026, 8, 26),
        ),
      ),
    );
    expect(report.hasCode(ValidationCodes.ackReasonRequired), isTrue);
    expect(report.hasCode(ValidationCodes.ackCleanupTimeInvalid), isTrue);
  });

  test('duplicate event ACK is rejected', () {
    final item = AckItem(
      eventId: EventId('EVENT-1'),
      taskId: TaskId('TASK-1'),
      taskRevision: 1,
      assignmentEpoch: 1,
      disposition: AckDisposition.accepted,
      serverReceivedAt: DateTime.utc(2026),
    );
    final manifest = AckManifest(
      protocolVersion: WireVersion.parse('1.0'),
      schemaVersion: WireVersion.parse('1.0'),
      packageId: PackageId('ACK-1'),
      packageRevision: 1,
      returnPackageId: PackageId('RETURN-1'),
      authorityId: OfficeId('OFFICE-1'),
      createdAt: DateTime.utc(2026),
      items: [item, item],
      attachments: const [],
    );
    expect(
      const AckValidator()
          .validate(manifest)
          .hasCode(ValidationCodes.ackDuplicateEvent),
      isTrue,
    );
  });
}
