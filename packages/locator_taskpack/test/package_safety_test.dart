import 'package:locator_taskpack/locator_taskpack.dart';
import 'package:test/test.dart';

void main() {
  final limits = PackageSafetyLimits(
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
  final inspector = PackageSafetyInspector(limits);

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

  test('rejects Windows aliases, ADS, trailing dots, and Unicode paths', () {
    final result = inspector.inspect(const <ArchiveEntryMetadata>[
      ArchiveEntryMetadata(
        path: 'records/file.json:secret',
        mediaType: 'application/json',
        uncompressedBytes: 1,
        compressedBytes: 1,
      ),
      ArchiveEntryMetadata(
        path: 'records/CON.txt',
        mediaType: 'application/json',
        uncompressedBytes: 1,
        compressedBytes: 1,
      ),
      ArchiveEntryMetadata(
        path: 'records/name.',
        mediaType: 'application/json',
        uncompressedBytes: 1,
        compressedBytes: 1,
      ),
      ArchiveEntryMetadata(
        path: 'records/电表.json',
        mediaType: 'application/json',
        uncompressedBytes: 1,
        compressedBytes: 1,
      ),
    ]);

    expect(
      result.where(
        (PackageViolation violation) =>
            violation.code == PackageViolationCode.unsafePath,
      ),
      hasLength(4),
    );
  });

  test('validates limits at runtime and defensively copies media types', () {
    final Set<String> mediaTypes = <String>{'application/json'};
    final PackageSafetyLimits copied = PackageSafetyLimits(
      maxFileCount: 1,
      maxTotalUncompressedBytes: 10,
      maxSingleFileBytes: 10,
      maxCompressionRatio: 2,
      allowedMediaTypes: mediaTypes,
    );

    mediaTypes.add('image/jpeg');

    expect(copied.allowedMediaTypes, <String>{'application/json'});
    expect(
      () => copied.allowedMediaTypes.add('image/jpeg'),
      throwsUnsupportedError,
    );
    expect(
      () => PackageSafetyLimits(
        maxFileCount: 1,
        maxTotalUncompressedBytes: 10,
        maxSingleFileBytes: 10,
        maxCompressionRatio: double.infinity,
        allowedMediaTypes: const <String>{'application/json'},
      ),
      throwsArgumentError,
    );
    expect(
      () => PackageSafetyLimits(
        maxFileCount: 1,
        maxTotalUncompressedBytes: 10,
        maxSingleFileBytes: 10,
        maxCompressionRatio: double.nan,
        allowedMediaTypes: const <String>{'application/json'},
      ),
      throwsArgumentError,
    );
    expect(
      () => PackageSafetyLimits(
        maxFileCount: 1,
        maxTotalUncompressedBytes: 10,
        maxSingleFileBytes: 10,
        maxCompressionRatio: 2,
        allowedMediaTypes: const <String>{''},
      ),
      throwsArgumentError,
    );
    expect(
      () => PackageSafetyLimits(
        maxFileCount: 1,
        maxTotalUncompressedBytes: 10,
        maxSingleFileBytes: 10,
        maxCompressionRatio: 2,
        allowedMediaTypes: const <String>{'Application/JSON'},
      ),
      throwsArgumentError,
    );
  });
}
