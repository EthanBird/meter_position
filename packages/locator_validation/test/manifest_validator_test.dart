import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

import 'test_fixtures.dart';

void main() {
  const capabilities = {'CAMERA', 'BARCODE'};

  test('valid task manifest passes semantic and resource checks', () {
    final report =
        ManifestValidator(
          currentAppVersion: WireVersion.parse('0.1.0'),
          availableCapabilities: capabilities,
        ).validateTask(
          validTaskManifest(),
          authorityNow: DateTime.utc(2026, 8, 20),
        );
    expect(report.isValid, isTrue, reason: report.issues.join('\n'));
  });

  test(
    'unsafe paths, missing capability, expiry and invalid revision use stable codes',
    () {
      final manifest = TaskPackageManifest(
        protocolVersion: WireVersion.parse('1.0'),
        schemaVersion: WireVersion.parse('1.0'),
        packageId: validTaskManifest().packageId,
        packageRevision: 0,
        assignmentEpoch: 0,
        taskRevision: 0,
        baseSnapshotId: validTaskManifest().baseSnapshotId,
        dataWatermark: DateTime.utc(2026, 8, 18),
        ruleSetVersion: 'risk-1',
        evidencePolicyVersion: 'evidence-1',
        minAppVersion: WireVersion.parse('0.1.0'),
        notBefore: DateTime.utc(2026, 8, 19),
        expiresAt: DateTime.utc(2026, 8, 22),
        capabilitiesRequired: const ['CAMERA', 'BARCODE'],
        files: [
          ManifestFile(
            path: '../escape.jsonl',
            mediaType: 'application/x-ndjson',
            size: 1,
            digest: ContentDigest(algorithm: 'SHA-256', value: hash('a')),
          ),
        ],
        limits: validTaskManifest().limits,
      );
      final report = ManifestValidator(
        availableCapabilities: const {'CAMERA'},
      ).validateTask(manifest, authorityNow: DateTime.utc(2026, 8, 23));

      expect(report.hasCode(ValidationCodes.revisionInvalid), isTrue);
      expect(report.hasCode(ValidationCodes.unsafeFilePath), isTrue);
      expect(report.hasCode(ValidationCodes.capabilityMissing), isTrue);
      expect(report.hasCode(ValidationCodes.expired), isTrue);
      expect(report.isValid, isFalse);
    },
  );

  test('package-declared limits cannot raise local hard ceilings', () {
    final original = validTaskManifest();
    final manifest = TaskPackageManifest(
      protocolVersion: original.protocolVersion,
      schemaVersion: original.schemaVersion,
      packageId: original.packageId,
      packageRevision: original.packageRevision,
      assignmentEpoch: original.assignmentEpoch,
      taskRevision: original.taskRevision,
      baseSnapshotId: original.baseSnapshotId,
      dataWatermark: original.dataWatermark,
      ruleSetVersion: original.ruleSetVersion,
      evidencePolicyVersion: original.evidencePolicyVersion,
      minAppVersion: original.minAppVersion,
      notBefore: original.notBefore,
      expiresAt: original.expiresAt,
      capabilitiesRequired: original.capabilitiesRequired,
      files: original.files,
      limits: const TaskResourceLimits(
        maxPhotoCountPerTask: 999,
        maxAttachmentBytesPerTask: 999999999,
        maxPlaintextBytes: 9999999999,
        maxFileCount: 999999,
      ),
    );
    final report = ManifestValidator(
      availableCapabilities: capabilities,
    ).validateTask(manifest);
    expect(report.hasCode(ValidationCodes.limitInvalid), isTrue);
  });

  test(
    'observed expanded size and compression ratio are independently limited',
    () {
      final report =
          const ResourceValidator(
            ceilings: ResourceCeilings(
              maxExpandedBytes: 100,
              maxCompressionRatio: 2,
            ),
          ).validateObserved(
            const ObservedResourceUsage(
              packageBytes: 10,
              expandedBytes: 101,
              fileCount: 1,
              largestFileBytes: 50,
              largestJsonLineBytes: 10,
              recordCount: 1,
              deepestDirectory: 1,
              largestImagePixels: 0,
            ),
          );
      expect(report.hasCode(ValidationCodes.expandedSizeExceeded), isTrue);
      expect(report.hasCode(ValidationCodes.compressionRatioExceeded), isTrue);
    },
  );

  test('digest must use canonical lowercase hexadecimal', () {
    final file = ManifestFile(
      path: 'records/tasks.jsonl',
      mediaType: 'application/x-ndjson',
      size: 1,
      digest: ContentDigest(
        algorithm: 'SHA-256',
        value: List<String>.filled(64, 'A').join(),
      ),
    );
    final report = const ResourceValidator().validateDeclaredFiles([file]);
    expect(report.hasCode(ValidationCodes.digestInvalid), isTrue);
  });
}
