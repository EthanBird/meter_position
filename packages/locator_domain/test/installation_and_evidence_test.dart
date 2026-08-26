import 'package:locator_domain/locator_domain.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

Provenance provenance() => Provenance(
  observedAt: DateTime.utc(2026, 8, 18),
  ingestedAt: DateTime.utc(2026, 8, 19),
  sourceSystem: 'METERING',
  sourceRecordId: 'row-1',
  recordVersion: 1,
  resolutionStatus: ResolutionStatus.confirmed,
);

void main() {
  test('installation can represent an unknown physical slot', () {
    final installation = MeterInstallation(
      id: MeterInstallationId('INSTALL-1'),
      meterDeviceId: MeterDeviceId('METER-1'),
      servicePointId: ServicePointId('SP-1'),
      useSiteId: UseSiteId('SITE-1'),
      validity: TimeRange(from: DateTime.utc(2026, 1, 1)),
      provenance: provenance(),
      status: MeterInstallationStatus.active,
      role: MeterInstallationRole.billing,
    );

    expect(installation.meterPositionId, isNull);
    expect(installation.isEffectiveAt(DateTime.utc(2026, 8, 19)), isTrue);
  });

  test('slot requires enclosure and removed installation requires an end', () {
    expect(
      () => MeterInstallation(
        id: MeterInstallationId('INSTALL-1'),
        meterDeviceId: MeterDeviceId('METER-1'),
        servicePointId: ServicePointId('SP-1'),
        useSiteId: UseSiteId('SITE-1'),
        meterPositionId: MeterPositionId('SLOT-1'),
        validity: TimeRange(from: DateTime.utc(2026, 1, 1)),
        provenance: provenance(),
        status: MeterInstallationStatus.active,
        role: MeterInstallationRole.billing,
      ),
      throwsA(isA<DomainInvariantViolation>()),
    );
    expect(
      () => MeterInstallation(
        id: MeterInstallationId('INSTALL-2'),
        meterDeviceId: MeterDeviceId('METER-2'),
        servicePointId: ServicePointId('SP-2'),
        useSiteId: UseSiteId('SITE-1'),
        validity: TimeRange(from: DateTime.utc(2026, 1, 1)),
        provenance: provenance(),
        status: MeterInstallationStatus.removed,
        role: MeterInstallationRole.billing,
      ),
      throwsA(isA<DomainInvariantViolation>()),
    );
  });

  test('evidence may describe a candidate before installation is known', () {
    final evidence = Evidence(
      id: EvidenceId('EVID-CANDIDATE'),
      eventId: EventId('EVENT-CANDIDATE'),
      visitId: VisitId('VISIT-1'),
      taskId: TaskId('TASK-1'),
      type: EvidenceType.meterBarcodeScan,
      capturedAtDevice: DateTime.utc(2026, 8, 19),
      capturedAtMonotonicMilliseconds: 100,
      capturedBy: ActorId('EMP-1'),
      deviceId: DeviceId('DEVICE-1'),
      appVersion: '1.0.0',
      contentHashAlgorithm: 'SHA-256',
      contentHash: 'ab12',
      integrityLevel: EvidenceIntegrityLevel.normal,
    );
    expect(evidence.targetInstallationId, isNull);
  });

  test('evidence metadata is immutable and validates monotonic time', () {
    final evidence = Evidence(
      id: EvidenceId('EVID-1'),
      eventId: EventId('EVENT-1'),
      visitId: VisitId('VISIT-1'),
      taskId: TaskId('TASK-1'),
      targetInstallationId: MeterInstallationId('INSTALL-1'),
      type: EvidenceType.meterBarcodeScan,
      capturedAtDevice: DateTime.utc(2026, 8, 19),
      capturedAtMonotonicMilliseconds: 100,
      capturedBy: ActorId('EMP-1'),
      deviceId: DeviceId('DEVICE-1'),
      appVersion: '1.0.0',
      contentHashAlgorithm: 'SHA-256',
      contentHash: 'ab12',
      integrityLevel: EvidenceIntegrityLevel.high,
      qualityFlags: const ['READABLE'],
    );
    expect(evidence.qualityFlags, contains('READABLE'));
    expect(() => evidence.qualityFlags.add('MUTATE'), throwsUnsupportedError);
  });

  test('claim requires evidence and cannot supersede itself', () {
    expect(
      () => Claim(
        id: ClaimId('CLAIM-1'),
        taskId: TaskId('TASK-1'),
        subjectType: ClaimSubjectType.installation,
        subjectId: MeterInstallationId('INSTALL-1'),
        predicate: 'located_at',
        objectType: ClaimObjectType.entityReference,
        objectValue: 'SLOT-1',
        polarity: ClaimPolarity.supports,
        createdAt: DateTime.utc(2026, 8, 19),
        evidenceIds: const [],
      ),
      throwsA(
        isA<DomainInvariantViolation>().having(
          (error) => error.code,
          'code',
          'DOMAIN_CLAIM_EVIDENCE_REQUIRED',
        ),
      ),
    );

    expect(
      () => Claim(
        id: ClaimId('CLAIM-1'),
        taskId: TaskId('TASK-1'),
        subjectType: ClaimSubjectType.installation,
        subjectId: MeterInstallationId('INSTALL-1'),
        predicate: 'located_at',
        objectType: ClaimObjectType.entityReference,
        objectValue: 'SLOT-1',
        polarity: ClaimPolarity.supports,
        createdAt: DateTime.utc(2026, 8, 19),
        evidenceIds: [EvidenceId('EVID-1')],
        supersedesClaimId: ClaimId('CLAIM-1'),
      ),
      throwsA(isA<DomainInvariantViolation>()),
    );
  });
}
