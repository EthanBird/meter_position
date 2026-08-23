import '../snapshot_import_models.dart';

/// Selects a source document without exposing a Flutter plugin to application
/// or domain code.
abstract interface class SnapshotSourcePicker {
  Future<SelectedSnapshotSource?> pickJsonSnapshot();
}
