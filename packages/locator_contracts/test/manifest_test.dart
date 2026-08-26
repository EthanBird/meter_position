import 'dart:convert';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

TaskPackageManifest fixture() => TaskPackageManifest(
  protocolVersion: WireVersion.parse('1.0'),
  schemaVersion: WireVersion.parse('1.0'),
  packageId: PackageId('PKG-1'),
  packageRevision: 1,
  assignmentEpoch: 3,
  taskRevision: 7,
  baseSnapshotId: SnapshotId('SNAP-1'),
  dataWatermark: DateTime.utc(2026, 8, 18, 16),
  ruleSetVersion: 'risk-1.2.0',
  evidencePolicyVersion: 'evidence-1.0.0',
  minAppVersion: WireVersion.parse('1.0.0'),
  notBefore: DateTime.utc(2026, 8, 19),
  expiresAt: DateTime.utc(2026, 8, 22, 16),
  capabilitiesRequired: const {'CAMERA', 'BARCODE'},
  files: [
    ManifestFile(
      path: 'records/tasks.jsonl',
      mediaType: 'application/x-ndjson',
      size: 19231,
      digest: ContentDigest(
        algorithm: 'SHA-256',
        value: List<String>.filled(64, 'a').join(),
      ),
      recordCount: 25,
    ),
  ],
  limits: const TaskResourceLimits(
    maxPhotoCountPerTask: 12,
    maxAttachmentBytesPerTask: 52428800,
    maxPlaintextBytes: 268435456,
    maxFileCount: 1000,
  ),
);

void main() {
  test('task manifest survives encoded JSON round-trip', () {
    final original = fixture();
    final decoded = jsonDecode(jsonEncode(original.toJson()));
    final restored = TaskPackageManifest.fromJson(decoded);

    expect(restored.protocolVersion, WireVersion.parse('1.0'));
    expect(restored.packageId, original.packageId);
    expect(restored.packageRevision, 1);
    expect(restored.assignmentEpoch, 3);
    expect(restored.taskRevision, 7);
    expect(restored.files.single.recordCount, 25);
    expect(
      restored.capabilitiesRequired,
      unorderedEquals(['CAMERA', 'BARCODE']),
    );
  });

  test('rejects non-UTC timestamps and non-string capabilities', () {
    final json = fixture().toJson();
    json['expires_at'] = '2026-08-22T16:00:00';
    expect(() => TaskPackageManifest.fromJson(json), throwsFormatException);

    final json2 = fixture().toJson();
    json2['capabilities_required'] = ['CAMERA', 3];
    expect(() => TaskPackageManifest.fromJson(json2), throwsFormatException);

    final json3 = fixture().toJson();
    json3['expires_at'] = '2026-08-22T16:00:00+00:00';
    expect(() => TaskPackageManifest.fromJson(json3), throwsFormatException);
  });

  test(
    'version has numeric ordering and same-major compatibility primitive',
    () {
      expect(WireVersion.parse('1.10'), greaterThan(WireVersion.parse('1.2')));
      expect(
        WireVersion.parse('1.2').isSameMajor(WireVersion.parse('1.99')),
        isTrue,
      );
      expect(() => WireVersion.parse('01.2'), throwsFormatException);
    },
  );
}
