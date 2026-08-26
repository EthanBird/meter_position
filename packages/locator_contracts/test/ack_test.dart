import 'dart:convert';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

void main() {
  test('ACK explicitly correlates return package, task revision and epoch', () {
    final manifest = AckManifest(
      protocolVersion: WireVersion.parse('1.0'),
      schemaVersion: WireVersion.parse('1.0'),
      packageId: PackageId('ACK-PKG-1'),
      packageRevision: 1,
      returnPackageId: PackageId('RETURN-PKG-1'),
      authorityId: OfficeId('OFFICE-1'),
      createdAt: DateTime.utc(2026, 8, 19, 5),
      items: [
        AckItem(
          eventId: EventId('EVENT-1'),
          taskId: TaskId('TASK-1'),
          taskRevision: 7,
          assignmentEpoch: 3,
          disposition: AckDisposition.accepted,
          serverReceivedAt: DateTime.utc(2026, 8, 19, 5),
          safeToCleanAfter: DateTime.utc(2026, 8, 26, 5),
        ),
      ],
      attachments: const [],
    );

    final restored = AckManifest.fromJson(
      jsonDecode(jsonEncode(manifest.toJson())),
    );
    expect(restored.returnPackageId, PackageId('RETURN-PKG-1'));
    expect(restored.items.single.taskRevision, 7);
    expect(restored.items.single.assignmentEpoch, 3);
    expect(restored.items.single.disposition, AckDisposition.accepted);
  });

  test('unknown ACK disposition is never mapped to a default', () {
    final item = {
      'event_id': 'EVENT-1',
      'task_id': 'TASK-1',
      'task_revision': 1,
      'assignment_epoch': 1,
      'disposition': 'MAYBE',
      'server_received_at': '2026-08-19T05:00:00.000Z',
    };
    expect(() => AckItem.fromJson(item), throwsFormatException);
  });
}
