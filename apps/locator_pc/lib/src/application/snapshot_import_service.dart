import '../domain/repositories/snapshot_import_store.dart';
import '../domain/snapshot_import_models.dart';
import '../domain/snapshot_semantic_digest.dart';

/// Coordinates a PC-side snapshot import.
///
/// File decoding and contract validation happen before this boundary. The
/// store owns the atomic staging-to-active transition so application code can
/// never expose a partially imported snapshot.
final class SnapshotImportService {
  const SnapshotImportService({
    required SnapshotImportStore store,
    SnapshotImportLimits limits = SnapshotImportLimits.secureDefaults,
  }) : _store = store,
       _limits = limits;

  final SnapshotImportStore _store;
  final SnapshotImportLimits _limits;

  SnapshotImportResult importAndActivate(SnapshotImportBatch batch) {
    _validate(batch);
    final String contentDigest = SnapshotSemanticDigest.calculate(
      batch,
      limits: _limits,
    );
    return _store.stageAndActivate(batch, contentDigest: contentDigest);
  }

  void _validate(SnapshotImportBatch batch) {
    if (batch.snapshotId.trim().isEmpty) {
      throw const InvalidSnapshotImport('snapshotId must not be empty');
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(batch.sourceDigest)) {
      throw const InvalidSnapshotImport(
        'sourceDigest must be a canonical lowercase SHA-256 digest',
      );
    }
    for (final SnapshotSourceRecord record in batch.sourceRecords) {
      if (record.recordType.trim().isEmpty || record.recordKey.trim().isEmpty) {
        throw const InvalidSnapshotImport(
          'source record type and key must not be empty',
        );
      }
    }
    final Set<(String, String)> sourceKeys = <(String, String)>{};
    for (final SnapshotSourceRecord record in batch.sourceRecords) {
      if (!sourceKeys.add((record.recordType, record.recordKey))) {
        throw InvalidSnapshotImport(
          'duplicate source record key: '
          '${record.recordType}/${record.recordKey}',
        );
      }
    }
    _ensureUnique(
      batch.profiles.map((profile) => profile.serviceSiteCode),
      label: 'position profile',
    );
    _ensureUnique(batch.issues.map((issue) => issue.id), label: 'issue');
  }

  void _ensureUnique(Iterable<String> keys, {required String label}) {
    final Set<String> seen = <String>{};
    for (final String key in keys) {
      if (!seen.add(key)) {
        throw InvalidSnapshotImport('duplicate $label key: $key');
      }
    }
  }
}
