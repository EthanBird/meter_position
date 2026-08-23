import 'package:file_selector/file_selector.dart';

import '../../domain/repositories/snapshot_source_picker.dart';
import '../../domain/snapshot_import_models.dart';

/// Desktop adapter for selecting a bounded UTF-8 JSON snapshot document.
final class FileSelectorSnapshotSourcePicker implements SnapshotSourcePicker {
  const FileSelectorSnapshotSourcePicker({
    SnapshotImportLimits limits = SnapshotImportLimits.secureDefaults,
  }) : _limits = limits;

  final SnapshotImportLimits _limits;

  @override
  Future<SelectedSnapshotSource?> pickJsonSnapshot() async {
    const XTypeGroup typeGroup = XTypeGroup(
      label: '标准快照 JSON',
      extensions: <String>['json'],
      mimeTypes: <String>['application/json'],
      uniformTypeIdentifiers: <String>['public.json'],
      webWildCards: <String>['application/json'],
    );
    final XFile? selected = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[typeGroup],
    );
    if (selected == null) {
      return null;
    }

    final int selectedLength = await selected.length();
    if (selectedLength <= 0) {
      throw const InvalidSnapshotImport('selected source file is empty');
    }
    if (selectedLength > _limits.maxSourceBytes) {
      throw InvalidSnapshotImport(
        'source file size $selectedLength exceeds '
        '${_limits.maxSourceBytes} bytes',
      );
    }

    final List<int> bytes = await selected.readAsBytes();
    if (bytes.length != selectedLength) {
      throw const InvalidSnapshotImport(
        'selected source file changed while it was being read',
      );
    }
    return SelectedSnapshotSource(fileName: selected.name, bytes: bytes);
  }
}
