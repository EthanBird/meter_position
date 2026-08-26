import 'dart:collection';

enum PackageViolationCode {
  tooManyFiles,
  totalSizeExceeded,
  singleFileExceeded,
  compressedSizeInvalid,
  compressionRatioExceeded,
  unsafePath,
  pathLengthExceeded,
  directoryDepthExceeded,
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
  PackageSafetyLimits({
    required this.maxFileCount,
    required this.maxTotalUncompressedBytes,
    required this.maxSingleFileBytes,
    required this.maxCompressionRatio,
    required Iterable<String> allowedMediaTypes,
    this.maxPathLength = 512,
    this.maxDirectoryDepth = 8,
  }) : allowedMediaTypes = Set<String>.unmodifiable(allowedMediaTypes) {
    if (maxFileCount < 1 ||
        maxTotalUncompressedBytes < 1 ||
        maxSingleFileBytes < 1 ||
        maxSingleFileBytes > maxTotalUncompressedBytes ||
        !maxCompressionRatio.isFinite ||
        maxCompressionRatio < 1 ||
        maxPathLength < 1 ||
        maxDirectoryDepth < 0) {
      throw ArgumentError('Package safety limits are invalid.');
    }
    if (this.allowedMediaTypes.isEmpty ||
        this.allowedMediaTypes.any(
          (String mediaType) =>
              mediaType.isEmpty ||
              mediaType.trim() != mediaType ||
              mediaType != mediaType.toLowerCase() ||
              mediaType.length > 128 ||
              !_mediaTypePattern.hasMatch(mediaType),
        )) {
      throw ArgumentError.value(
        allowedMediaTypes,
        'allowedMediaTypes',
        'Must contain canonical, non-empty media types.',
      );
    }
  }

  final int maxFileCount;
  final int maxTotalUncompressedBytes;
  final int maxSingleFileBytes;
  final double maxCompressionRatio;
  final Set<String> allowedMediaTypes;
  final int maxPathLength;
  final int maxDirectoryDepth;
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
    var totalCompressedBytes = 0;

    for (final entry in entries) {
      fileCount += 1;

      if (!_isSafeRelativePath(entry.path)) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.unsafePath,
            path: entry.path,
            message: 'Entry path must be a normalized relative path.',
          ),
        );
      } else if (!normalizedPaths.add(entry.path.toLowerCase())) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.duplicatePath,
            path: entry.path,
            message: 'Duplicate entry path.',
          ),
        );
      }

      if (entry.path.length > limits.maxPathLength) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.pathLengthExceeded,
            path: entry.path,
            message: 'Entry path exceeds the local character limit.',
          ),
        );
      }
      final int directoryDepth = entry.path.split('/').length - 1;
      if (directoryDepth > limits.maxDirectoryDepth) {
        violations.add(
          PackageViolation(
            code: PackageViolationCode.directoryDepthExceeded,
            path: entry.path,
            message: 'Entry path exceeds the local directory-depth limit.',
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

      totalUncompressedBytes += entry.uncompressedBytes;
      totalCompressedBytes += entry.compressedBytes;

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
    final double aggregateRatio = totalCompressedBytes == 0
        ? (totalUncompressedBytes == 0 ? 1 : double.infinity)
        : totalUncompressedBytes / totalCompressedBytes;
    if (aggregateRatio > limits.maxCompressionRatio) {
      violations.add(
        const PackageViolation(
          code: PackageViolationCode.compressionRatioExceeded,
          path: null,
          message: 'Package exceeds the aggregate compression ratio limit.',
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
        path.contains(':') ||
        !_safeAsciiPathPattern.hasMatch(path)) {
      return false;
    }
    final segments = path.split('/');
    return segments.every(
      (String segment) =>
          segment.isNotEmpty &&
          segment != '.' &&
          segment != '..' &&
          !segment.endsWith('.') &&
          !segment.endsWith(' ') &&
          !_windowsReservedNames.contains(
            segment.split('.').first.toUpperCase(),
          ),
    );
  }
}

final RegExp _mediaTypePattern = RegExp(
  r'^[a-z0-9!#$&^_.+-]+/[a-z0-9!#$&^_.+-]+$',
);

/// V1 paths intentionally use an ASCII subset. This avoids Unicode NFC/NFD and
/// case-folding aliases across Windows, Android and Linux staging adapters.
final RegExp _safeAsciiPathPattern = RegExp(r'^[A-Za-z0-9_@./-]+$');

const Set<String> _windowsReservedNames = <String>{
  'CON',
  'PRN',
  'AUX',
  'NUL',
  'CLOCK\$',
  'COM1',
  'COM2',
  'COM3',
  'COM4',
  'COM5',
  'COM6',
  'COM7',
  'COM8',
  'COM9',
  'LPT1',
  'LPT2',
  'LPT3',
  'LPT4',
  'LPT5',
  'LPT6',
  'LPT7',
  'LPT8',
  'LPT9',
};
