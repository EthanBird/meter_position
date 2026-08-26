import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

void main() {
  group('strong IDs', () {
    test('round-trip as a JSON string', () {
      final id = TaskId('TASK-20260819-001');
      expect(TaskId.fromJson(id.toJson()), id);
      expect(id.toString(), 'TASK-20260819-001');
    });

    test('different ID types are never equal', () {
      expect(TaskId('ABC'), isNot(equals(EventId('ABC'))));
    });

    test('reject unsafe, blank, non-string and overlong values', () {
      for (final value in <Object?>['', ' leading', 'a/b', '../x', null, 42]) {
        expect(
          () => TaskId.fromJson(value),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              startsWith(locatorIdInvalidCode),
            ),
          ),
        );
      }
      expect(
        () => TaskId(List<String>.filled(129, 'A').join()),
        throwsFormatException,
      );
    });

    test('supports all declared strong types', () {
      final ids = <LocatorId>[
        AccountId('A-1'),
        ServicePointId('SP-1'),
        UseSiteId('SITE-1'),
        AccessAnchorId('ANCHOR-1'),
        LocatorRouteId('ROUTE-1'),
        EnclosureId('BOX-1'),
        MeterPositionId('SLOT-1'),
        MeterDeviceId('METER-1'),
        MeterInstallationId('INSTALL-1'),
        EvidenceId('EVID-1'),
        ClaimId('CLAIM-1'),
        ReviewDecisionId('REVIEW-1'),
        TaskId('TASK-1'),
        VisitId('VISIT-1'),
        EventId('EVENT-1'),
        PackageId('PKG-1'),
        DeviceId('DEVICE-1'),
        ActorId('ACTOR-1'),
        AttachmentId('ATT-1'),
        SnapshotId('SNAP-1'),
        PolicyId('POLICY-1'),
        CustomerId('CUSTOMER-1'),
        LocationObservationId('LOC-OBS-1'),
        CorrectionProposalId('PROPOSAL-1'),
        OfficeId('OFFICE-1'),
      ];
      expect(ids.map((id) => id.value).toSet(), hasLength(ids.length));
    });
  });
}
