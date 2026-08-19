import 'package:locator_taskpack/locator_taskpack.dart';
import 'package:test/test.dart';

void main() {
  const limits = PackageSafetyLimits(
    maxFileCount: 2,
    maxTotalUncompressedBytes: 1000,
    maxSingleFileBytes: 800,
    maxCompressionRatio: 20,
    allowedMediaTypes: <String>{
      'application/json',
      'application/x-ndjson',
      'image/jpeg',
    },
  );
  const inspector = PackageSafetyInspector(limits);

  test('accepts bounded, normalized entries', () {
    final result = inspector.inspect(const <ArchiveEntryMetadata>[
      ArchiveEntryMetadata(
        path: 'records/tasks.jsonl',
        mediaType: 'application/x-ndjson',
        uncompressedBytes: 400,
        compressedBytes: 100,
      ),
      ArchiveEntryMetadata(
        path: 'attachments/a.jpg',
        mediaType: 'image/jpeg',
        uncompressedBytes: 500,
        compressedBytes: 400,
      ),
    ]);

    expect(result, isEmpty);
  });

  test('rejects traversal, links, duplicates and dangerous ratios', () {
    final result = inspector.inspect(const <ArchiveEntryMetadata>[
      ArchiveEntryMetadata(
        path: '../secret.json',
        mediaType: 'application/json',
        uncompressedBytes: 900,
        compressedBytes: 1,
        isSymbolicLink: true,
      ),
      ArchiveEntryMetadata(
        path: '../secret.json',
        mediaType: 'application/octet-stream',
        uncompressedBytes: 900,
        compressedBytes: 1,
      ),
      ArchiveEntryMetadata(
        path: 'third.json',
        mediaType: 'application/json',
        uncompressedBytes: 1,
        compressedBytes: 1,
      ),
    ]);

    expect(
      result.map((violation) => violation.code),
      containsAll(<PackageViolationCode>[
        PackageViolationCode.unsafePath,
        PackageViolationCode.symbolicLinkForbidden,
        PackageViolationCode.mediaTypeForbidden,
        PackageViolationCode.compressionRatioExceeded,
        PackageViolationCode.singleFileExceeded,
        PackageViolationCode.tooManyFiles,
        PackageViolationCode.totalSizeExceeded,
      ]),
    );
  });
}
