import '../snapshot_import_models.dart';

/// Converts a bounded selected source into the immutable import DTO.
abstract interface class SnapshotDocumentParser {
  SnapshotImportBatch parse(SelectedSnapshotSource source);
}
