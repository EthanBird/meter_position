import 'dart:collection';

enum PackageViolationCode {
  tooManyFiles,
  totalSizeExceeded,
  singleFileExceeded,
  compressedSizeInvalid,
  compressionRatioExceeded,
  unsafePath,
  duplicatePath,
  symbolicLinkForbidden,
  mediaTypeForbidden,
}

final class PackageViolation {
  const PackageViolation({
    required this.code,
    required this.path,
    required this.message,
  });

  final PackageViolationCode code;
  final String? path;
  final String message;
}

final class PackageSafetyLimits {
  const PackageSafetyLimits({
    required this.maxFileCount,
    required this.maxTotalUncompressedBytes,
    required this.maxSingleFileBytes,
    required this.maxCompressionRatio,
    required this.allowedMediaTypes,
  }) : assert(maxFileCount > 0),
       assert(maxTotalUncompressedBytes > 0),
       assert(maxSingleFileBytes > 0),
       assert(maxCompressionRatio >= 1);

  final int maxFileCount;
  final int maxTotalUncompressedBytes;
  final int maxSingleFileBytes;
  final double maxCompressionRatio;
  final Set<String> allowedMediaTypes;
}

final class ArchiveEntryMetadata {
  const ArchiveEntryMetadata({
    required this.path,
    required this.mediaType,
    required this.uncompressedBytes,
    required this.compressedBytes,
    this.isSymbolicLink = false,
  });

  final String path;
  final String mediaType;
  final int uncompressedBytes;
  final int compressedBytes;
  final bool isSymbolicLink;
}

final class PackageSafetyInspector {
  const PackageSafetyInspector(this.limits);

  final PackageSafetyLimits limits;

  List<PackageViolation> inspect(Iterable<ArchiveEntryMetadata> entries) {
    final violations = <PackageViolation>[];
    final normalizedPaths = HashSet<String>();
    var fileCount = 0;
    var totalUncompressedBytes = 0;

    for (final entry in entries) {
      fileCount += 1;
      totalUncompressedBytes += entry.uncompressedBytes;

      if (!_isSafeRelativePath(entry.path)) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.unsafePath,
            path: entry.path,
            message: 'Entry path must be a normalized relative path.',
          ),
        );
      } else if (!normalizedPaths.add(entry.path)) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.duplicatePath,
            path: entry.path,
            message: 'Duplicate entry path.',
          ),
        );
      }

      if (entry.isSymbolicLink) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.symbolicLinkForbidden,
            path: entry.path,
            message: 'Symbolic links are forbidden.',
          ),
        );
      }

      if (!limits.allowedMediaTypes.contains(entry.mediaType)) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.mediaTypeForbidden,
            path: entry.path,
            message: 'Media type is not allowed: ${entry.mediaType}.',
          ),
        );
      }

      if (entry.uncompressedBytes < 0 || entry.compressedBytes < 0) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.compressedSizeInvalid,
            path: entry.path,
            message: 'Entry sizes cannot be negative.',
          ),
        );
        continue;
      }

      if (entry.uncompressedBytes > limits.maxSingleFileBytes) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.singleFileExceeded,
            path: entry.path,
            message: 'Entry exceeds the single-file byte limit.',
          ),
        );
      }

      final ratio = entry.compressedBytes == 0
          ? (entry.uncompressedBytes == 0 ? 1.0 : double.infinity)
          : entry.uncompressedBytes / entry.compressedBytes;
      if (ratio > limits.maxCompressionRatio) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.compressionRatioExceeded,
            path: entry.path,
            message: 'Entry exceeds the compression ratio limit.',
          ),
        );
      }
    }

    if (fileCount > limits.maxFileCount) {
      violations.add(
        const PackageViolation(
          code: PackageViolationCode.tooManyFiles,
          path: null,
          message: 'Package exceeds the file-count limit.',
        ),
      );
    }
    if (totalUncompressedBytes > limits.maxTotalUncompressedBytes) {
      violations.add(
        const PackageViolation(
          code: PackageViolationCode.totalSizeExceeded,
          path: null,
          message: 'Package exceeds the total plaintext byte limit.',
        ),
      );
    }

    return List<PackageViolation>.unmodifiable(violations);
  }

  static bool _isSafeRelativePath(String path) {
    if (path.isEmpty ||
        path.contains('\u0000') ||
        path.contains(r'\') ||
        path.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(path)) {
      return false;
    }
    final segments = path.split('/');
    return segments.every(
      (segment) => segment.isNotEmpty && segment != '.' && segment != '..',
    );
  }
}
