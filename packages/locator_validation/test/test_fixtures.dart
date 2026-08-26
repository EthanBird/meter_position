import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_domain/locator_domain.dart';
import 'package:locator_ids/locator_ids.dart';

String hash(String character) => List<String>.filled(64, character).join();

TaskPackageManifest validTaskManifest({
  String filePath = 'records/tasks.jsonl',
  int assignmentEpoch = 1,
  int taskRevision = 1,
}) => TaskPackageManifest(
  protocolVersion: WireVersion.parse('1.0'),
  schemaVersion: WireVersion.parse('1.0'),
  packageId: PackageId('PKG-1'),
  packageRevision: 1,
  assignmentEpoch: assignmentEpoch,
  taskRevision: taskRevision,
  baseSnapshotId: SnapshotId('SNAP-1'),
  dataWatermark: DateTime.utc(2026, 8, 18),
  ruleSetVersion: 'risk-1.0.0',
  evidencePolicyVersion: 'evidence-1.0.0',
  minAppVersion: WireVersion.parse('0.1.0'),
  notBefore: DateTime.utc(2026, 8, 19),
  expiresAt: DateTime.utc(2026, 8, 22),
  capabilitiesRequired: const ['CAMERA', 'BARCODE'],
  files: [
    ManifestFile(
      path: filePath,
      mediaType: 'application/x-ndjson',
      size: 128,
      digest: ContentDigest(algorithm: 'SHA-256', value: hash('a')),
      recordCount: 1,
    ),
  ],
  limits: const TaskResourceLimits(
    maxPhotoCountPerTask: 12,
    maxAttachmentBytesPerTask: 52428800,
    maxPlaintextBytes: 268435456,
    maxFileCount: 1000,
  ),
);

ReturnEvent validEvent({
  String eventId = 'EVENT-1',
  int sequence = 1,
  String? previousHash,
  String contentHashCharacter = 'b',
  JsonMap? payload,
}) => ReturnEvent(
  eventId: EventId(eventId),
  eventType: 'METER_IDENTITY_OBSERVED',
  eventSchemaVersion: WireVersion.parse('1.0'),
  deviceId: DeviceId('DEVICE-1'),
  deviceSequence: sequence,
  actorId: ActorId('EMP-1'),
  taskId: TaskId('TASK-1'),
  taskRevision: 1,
  assignmentEpoch: 1,
  baseProfileRevision: 0,
  capturedAtDevice: DateTime.utc(2026, 8, 19, 1),
  capturedMonotonicMilliseconds: 100,
  receivedAtApp: DateTime.utc(2026, 8, 19, 1, 0, 1),
  payload: payload ?? const {'scan_result': 'MATCHED'},
  attachmentDigests: const [],
  contentHashAlgorithm: 'SHA-256',
  previousEventHash: previousHash,
  contentHash: hash(contentHashCharacter),
);

Provenance provenance(String sourceRecordId) => Provenance(
  observedAt: DateTime.utc(2026, 1, 1),
  ingestedAt: DateTime.utc(2026, 1, 2),
  sourceSystem: 'METERING',
  sourceRecordId: sourceRecordId,
  recordVersion: 1,
  resolutionStatus: ResolutionStatus.confirmed,
);

MeterInstallation installation({
  required String id,
  required String meter,
  required DateTime from,
  DateTime? to,
  String? position,
  MeterInstallationStatus status = MeterInstallationStatus.active,
}) => MeterInstallation(
  id: MeterInstallationId(id),
  meterDeviceId: MeterDeviceId(meter),
  servicePointId: ServicePointId('SP-$id'),
  useSiteId: UseSiteId('SITE-1'),
  enclosureId: position == null ? null : EnclosureId('BOX-1'),
  meterPositionId: position == null ? null : MeterPositionId(position),
  validity: TimeRange(from: from, to: to),
  provenance: provenance(id),
  status: status,
  role: MeterInstallationRole.billing,
);
