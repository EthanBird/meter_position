import 'package:locator_contracts/locator_contracts.dart';

import 'validation_issue.dart';

/// Local hard limits. Manifest-declared limits cannot raise these ceilings.
final class ResourceCeilings {
  const ResourceCeilings({
    this.maxPackageBytes = 2147483648,
    this.maxFileCount = 10000,
    this.maxSingleFileBytes = 536870912,
    this.maxTotalFileBytes = 2147483648,
    this.maxJsonLineBytes = 1048576,
    this.maxRecordCount = 1000000,
    this.maxDirectoryDepth = 8,
    this.maxImagePixels = 80000000,
    this.maxExpandedBytes = 4294967296,
    this.maxCompressionRatio = 100,
    this.maxPhotoCountPerTask = 50,
    this.maxAttachmentBytesPerTask = 524288000,
    this.maxPayloadDepth = 32,
    this.maxPayloadNodes = 100000,
    this.maxPayloadBytes = 1048576,
    this.maxAttachmentsPerEvent = 64,
  });

  final int maxPackageBytes;
  final int maxFileCount;
  final int maxSingleFileBytes;
  final int maxTotalFileBytes;
  final int maxJsonLineBytes;
  final int maxRecordCount;
  final int maxDirectoryDepth;
  final int maxImagePixels;
  final int maxExpandedBytes;
  final double maxCompressionRatio;
  final int maxPhotoCountPerTask;
  final int maxAttachmentBytesPerTask;
  final int maxPayloadDepth;
  final int maxPayloadNodes;
  final int maxPayloadBytes;
  final int maxAttachmentsPerEvent;
}

/// Measurements made by the streaming container reader, not values trusted from
/// the package itself.
final class ObservedResourceUsage {
  const ObservedResourceUsage({
    required this.packageBytes,
    required this.expandedBytes,
    required this.fileCount,
    required this.largestFileBytes,
    required this.largestJsonLineBytes,
    required this.recordCount,
    required this.deepestDirectory,
    required this.largestImagePixels,
  });

  final int packageBytes;
  final int expandedBytes;
  final int fileCount;
  final int largestFileBytes;
  final int largestJsonLineBytes;
  final int recordCount;
  final int deepestDirectory;
  final int largestImagePixels;

  double get compressionRatio =>
      packageBytes <= 0 ? double.infinity : expandedBytes / packageBytes;
}

final class ResourceValidator {
  const ResourceValidator({this.ceilings = const ResourceCeilings()});

  final ResourceCeilings ceilings;

  ValidationReport validateObserved(ObservedResourceUsage usage) {
    final issues = <ValidationIssue>[];
    void check(bool violated, String code, String path, String message) {
      if (violated) {
        issues.add(ValidationIssue(code: code, path: path, message: message));
      }
    }

    final values = [
      usage.packageBytes,
      usage.expandedBytes,
      usage.fileCount,
      usage.largestFileBytes,
      usage.largestJsonLineBytes,
      usage.recordCount,
      usage.deepestDirectory,
      usage.largestImagePixels,
    ];
    check(
      values.any((value) => value < 0),
      ValidationCodes.limitInvalid,
      r'$.resource_usage',
      'observed resource counts must be non-negative',
    );
    check(
      usage.packageBytes > ceilings.maxPackageBytes,
      ValidationCodes.packageSizeExceeded,
      r'$.resource_usage.package_bytes',
      'container exceeds the local package-byte ceiling',
    );
    check(
      usage.fileCount > ceilings.maxFileCount,
      ValidationCodes.fileCountExceeded,
      r'$.resource_usage.file_count',
      'container has too many files',
    );
    check(
      usage.largestFileBytes > ceilings.maxSingleFileBytes,
      ValidationCodes.singleFileSizeExceeded,
      r'$.resource_usage.largest_file_bytes',
      'a file exceeds the local single-file ceiling',
    );
    check(
      usage.largestJsonLineBytes > ceilings.maxJsonLineBytes,
      ValidationCodes.jsonLineSizeExceeded,
      r'$.resource_usage.largest_json_line_bytes',
      'a JSONL record exceeds the local line ceiling',
    );
    check(
      usage.recordCount > ceilings.maxRecordCount,
      ValidationCodes.recordCountExceeded,
      r'$.resource_usage.record_count',
      'record count exceeds the local ceiling',
    );
    check(
      usage.deepestDirectory > ceilings.maxDirectoryDepth,
      ValidationCodes.directoryDepthExceeded,
      r'$.resource_usage.deepest_directory',
      'directory depth exceeds the local ceiling',
    );
    check(
      usage.largestImagePixels > ceilings.maxImagePixels,
      ValidationCodes.imagePixelsExceeded,
      r'$.resource_usage.largest_image_pixels',
      'decoded image dimensions exceed the local pixel ceiling',
    );
    check(
      usage.expandedBytes > ceilings.maxExpandedBytes,
      ValidationCodes.expandedSizeExceeded,
      r'$.resource_usage.expanded_bytes',
      'expanded payload exceeds the local ceiling',
    );
    check(
      usage.compressionRatio > ceilings.maxCompressionRatio,
      ValidationCodes.compressionRatioExceeded,
      r'$.resource_usage.compression_ratio',
      'compression ratio exceeds the local ceiling',
    );
    return ValidationReport(issues);
  }

  ValidationReport validateDeclaredFiles(Iterable<ManifestFile> files) {
    final issues = <ValidationIssue>[];
    final paths = <String>{};
    var totalBytes = 0;
    var totalRecords = 0;
    var index = 0;
    for (final file in files) {
      final path =
          r'$.files['
          '$index]';
      if (!_isSafeRelativePath(file.path)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.unsafeFilePath,
            path: '$path.path',
            message: 'path must be a normalized relative POSIX path',
          ),
        );
      }
      if (!paths.add(file.path)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.duplicateFilePath,
            path: '$path.path',
            message: 'duplicate manifest path',
          ),
        );
      }
      if (file.size < 0 ||
          (file.recordCount != null && file.recordCount! < 0)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.fileMetadataInvalid,
            path: path,
            message: 'size and record count must be non-negative',
          ),
        );
      } else {
        totalBytes += file.size;
        totalRecords += file.recordCount ?? 0;
      }
      if (file.path.length > 512 ||
          file.mediaType.length < 3 ||
          file.mediaType.length > 128 ||
          !RegExp(
            r'^[a-z0-9!#$&^_.+-]+/[a-z0-9!#$&^_.+-]+$',
          ).hasMatch(file.mediaType)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.fileMetadataInvalid,
            path: path,
            message: 'path or media_type violates protocol bounds',
          ),
        );
      }
      if (file.size > ceilings.maxSingleFileBytes) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.singleFileSizeExceeded,
            path: '$path.size',
            message: 'declared file size exceeds the local ceiling',
          ),
        );
      }
      if (!_isDigestValid(file.digest)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.digestInvalid,
            path: '$path.digest',
            message: 'unsupported algorithm or malformed hexadecimal digest',
          ),
        );
      }
      index++;
    }
    if (index > ceilings.maxFileCount) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.fileCountExceeded,
          path: r'$.files',
          message: 'declared file count exceeds the local ceiling',
        ),
      );
    }
    if (totalBytes > ceilings.maxTotalFileBytes) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.totalFileSizeExceeded,
          path: r'$.files',
          message: 'declared total file bytes exceed the local ceiling',
        ),
      );
    }
    if (totalRecords > ceilings.maxRecordCount) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.recordCountExceeded,
          path: r'$.files',
          message: 'declared record count exceeds the local ceiling',
        ),
      );
    }
    return ValidationReport(issues);
  }

  bool isDigestValid(ContentDigest digest) => _isDigestValid(digest);

  bool isDigestPartsValid(String algorithm, String value) =>
      _isDigestPartsValid(algorithm, value);

  static bool _isSafeRelativePath(String path) {
    if (path.isEmpty || path.startsWith('/') || path.startsWith('\\'))
      return false;
    if (path.contains('\\') ||
        path.contains('\u0000') ||
        RegExp(r'^[A-Za-z]:').hasMatch(path)) {
      return false;
    }
    final segments = path.split('/');
    return segments.every(
      (segment) => segment.isNotEmpty && segment != '.' && segment != '..',
    );
  }

  static bool _isDigestValid(ContentDigest digest) {
    return _isDigestPartsValid(digest.algorithm, digest.value);
  }

  static bool _isDigestPartsValid(String algorithmValue, String digestValue) {
    final expectedLength = switch (algorithmValue) {
      'SHA-256' => 64,
      'SM3' => 64,
      _ => -1,
    };
    return digestValue.length == expectedLength &&
        RegExp(r'^[0-9a-f]+$').hasMatch(digestValue);
  }
}
