import 'workbench_models.dart';

enum SnapshotImportDisposition { activated, alreadyActive, alreadyImported }

enum SnapshotImportJobStatus { staging, active, superseded }

final class SnapshotSourceRecord {
  factory SnapshotSourceRecord({
    required String recordType,
    required String recordKey,
    required Map<String, Object?> payload,
  }) {
    return SnapshotSourceRecord._(
      recordType: recordType,
      recordKey: recordKey,
      payload: _deepFreezeJsonObject(payload),
    );
  }

  const SnapshotSourceRecord._({
    required this.recordType,
    required this.recordKey,
    required this.payload,
  });

  final String recordType;
  final String recordKey;
  final Map<String, Object?> payload;
}

final class SnapshotImportLimits {
  const SnapshotImportLimits({
    this.maxRecords = 50000,
    this.maxSourceBytes = 32 * 1024 * 1024,
    this.maxCanonicalJsonBytes = 32 * 1024 * 1024,
    this.maxJsonDepth = 32,
    this.maxStringLength = 256 * 1024,
  }) : assert(maxRecords > 0),
       assert(maxSourceBytes > 0),
       assert(maxCanonicalJsonBytes > 0),
       assert(maxJsonDepth > 0),
       assert(maxStringLength > 0);

  static const SnapshotImportLimits secureDefaults = SnapshotImportLimits();

  /// Combined count of source records, profiles and issues.
  final int maxRecords;

  /// Maximum number of bytes accepted from a selected source document.
  final int maxSourceBytes;

  /// Exact UTF-8 size of the canonical semantic JSON document.
  final int maxCanonicalJsonBytes;

  /// Maximum nesting depth of the canonical semantic JSON document.
  final int maxJsonDepth;

  /// Maximum UTF-16 code-unit length of every JSON key and string value.
  final int maxStringLength;
}

final class SelectedSnapshotSource {
  SelectedSnapshotSource({required this.fileName, required List<int> bytes})
    : bytes = List<int>.unmodifiable(bytes);

  final String fileName;
  final List<int> bytes;
}

final class SnapshotImportBatch {
  SnapshotImportBatch({
    required this.snapshotId,
    required this.sourceDigest,
    required this.createdAt,
    required Iterable<SnapshotSourceRecord> sourceRecords,
    required Iterable<PositionProfileSummary> profiles,
    required Iterable<IssueRecord> issues,
  }) : sourceRecords = List<SnapshotSourceRecord>.unmodifiable(sourceRecords),
       profiles = List<PositionProfileSummary>.unmodifiable(profiles),
       issues = List<IssueRecord>.unmodifiable(issues);

  final String snapshotId;
  final String sourceDigest;
  final DateTime createdAt;
  final List<SnapshotSourceRecord> sourceRecords;
  final List<PositionProfileSummary> profiles;
  final List<IssueRecord> issues;
}

final class SnapshotImportResult {
  const SnapshotImportResult({
    required this.snapshotId,
    required this.activeSnapshotId,
    required this.disposition,
    required this.sourceRecordCount,
    required this.profileCount,
    required this.issueCount,
  });

  final String snapshotId;
  final String activeSnapshotId;
  final SnapshotImportDisposition disposition;
  final int sourceRecordCount;
  final int profileCount;
  final int issueCount;
}

final class SnapshotIdentityConflict implements Exception {
  const SnapshotIdentityConflict({
    required this.snapshotId,
    required this.expectedSourceDigest,
    required this.actualSourceDigest,
    required this.expectedContentDigest,
    required this.actualContentDigest,
  });

  final String snapshotId;
  final String expectedSourceDigest;
  final String actualSourceDigest;
  final String expectedContentDigest;
  final String actualContentDigest;

  @override
  String toString() =>
      'SnapshotIdentityConflict(snapshotId: $snapshotId, '
      'expectedSourceDigest: $expectedSourceDigest, '
      'actualSourceDigest: $actualSourceDigest, '
      'expectedContentDigest: $expectedContentDigest, '
      'actualContentDigest: $actualContentDigest)';
}

final class InvalidSnapshotImport implements Exception {
  const InvalidSnapshotImport(this.message);

  final String message;

  @override
  String toString() => 'InvalidSnapshotImport: $message';
}

Map<String, Object?> _deepFreezeJsonObject(Map<String, Object?> source) {
  final Set<Object> ancestors = Set<Object>.identity();
  return _freezeJsonValue(source, ancestors: ancestors, depth: 0)
      as Map<String, Object?>;
}

Object? _freezeJsonValue(
  Object? value, {
  required Set<Object> ancestors,
  required int depth,
}) {
  if (depth > 64) {
    throw ArgumentError.value(value, 'payload', 'JSON nesting exceeds 64');
  }
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) {
      throw ArgumentError.value(
        value,
        'payload',
        'JSON numbers must be finite',
      );
    }
    return value;
  }
  if (value is List<Object?>) {
    if (!ancestors.add(value)) {
      throw ArgumentError.value(value, 'payload', 'JSON must be acyclic');
    }
    try {
      return List<Object?>.unmodifiable(
        value.map(
          (Object? item) =>
              _freezeJsonValue(item, ancestors: ancestors, depth: depth + 1),
        ),
      );
    } finally {
      ancestors.remove(value);
    }
  }
  if (value is Map<Object?, Object?>) {
    if (!ancestors.add(value)) {
      throw ArgumentError.value(value, 'payload', 'JSON must be acyclic');
    }
    try {
      final Map<String, Object?> frozen = <String, Object?>{};
      for (final MapEntry<Object?, Object?> entry in value.entries) {
        final Object? key = entry.key;
        if (key is! String) {
          throw ArgumentError.value(
            key,
            'payload',
            'JSON keys must be strings',
          );
        }
        frozen[key] = _freezeJsonValue(
          entry.value,
          ancestors: ancestors,
          depth: depth + 1,
        );
      }
      return Map<String, Object?>.unmodifiable(frozen);
    } finally {
      ancestors.remove(value);
    }
  }
  throw ArgumentError.value(
    value,
    'payload',
    'Only null, bool, finite number, string, list and object are valid JSON',
  );
}
