import '../snapshot_import_models.dart';

abstract interface class SnapshotImportStore {
  SnapshotImportResult stageAndActivate(
    SnapshotImportBatch batch, {
    required String contentDigest,
  });
}
