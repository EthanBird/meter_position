import 'package:flutter/foundation.dart';

import '../domain/repositories/snapshot_document_parser.dart';
import '../domain/repositories/snapshot_source_picker.dart';
import '../domain/snapshot_import_models.dart';
import 'snapshot_import_service.dart';

enum ImportWizardStep { selectSource, fieldMapping, preflight, ready }

enum ImportWizardActivity { idle, selectingSource, importing }

final class ImportWizardController extends ChangeNotifier {
  ImportWizardController({
    SnapshotSourcePicker? sourcePicker,
    SnapshotDocumentParser? documentParser,
    SnapshotImportService? importService,
    VoidCallback? onSnapshotActivated,
  }) : _sourcePicker = sourcePicker,
       _documentParser = documentParser,
       _importService = importService,
       _onSnapshotActivated = onSnapshotActivated {
    final int dependencyCount = <Object?>[
      sourcePicker,
      documentParser,
      importService,
    ].whereType<Object>().length;
    if (dependencyCount != 0 && dependencyCount != 3) {
      throw ArgumentError(
        'sourcePicker, documentParser and importService must be supplied '
        'together',
      );
    }
  }

  final SnapshotSourcePicker? _sourcePicker;
  final SnapshotDocumentParser? _documentParser;
  final SnapshotImportService? _importService;
  final VoidCallback? _onSnapshotActivated;

  ImportWizardStep _step = ImportWizardStep.selectSource;
  ImportWizardActivity _activity = ImportWizardActivity.idle;
  SnapshotImportBatch? _batch;
  String? _selectedFileName;
  String? _errorMessage;
  SnapshotImportResult? _lastResult;

  ImportWizardStep get step => _step;
  ImportWizardActivity get activity => _activity;
  String? get selectedFileName => _selectedFileName;
  String? get errorMessage => _errorMessage;
  SnapshotImportResult? get lastResult => _lastResult;
  int get sourceRecordCount => _batch?.sourceRecords.length ?? 0;
  int get profileCount => _batch?.profiles.length ?? 0;
  int get issueCount => _batch?.issues.length ?? 0;
  bool get isBusy => _activity != ImportWizardActivity.idle;
  bool get isAvailable =>
      _sourcePicker != null &&
      _documentParser != null &&
      _importService != null;

  bool get canContinue {
    if (isBusy) {
      return false;
    }
    return switch (_step) {
      ImportWizardStep.selectSource => _batch != null,
      ImportWizardStep.fieldMapping => _batch != null,
      ImportWizardStep.preflight => _batch != null,
      ImportWizardStep.ready => false,
    };
  }

  bool get canImport =>
      !isBusy && _step == ImportWizardStep.ready && _batch != null;

  Future<void> selectSnapshotSource() async {
    final SnapshotSourcePicker? picker = _sourcePicker;
    final SnapshotDocumentParser? parser = _documentParser;
    if (picker == null || parser == null || isBusy) {
      return;
    }

    _activity = ImportWizardActivity.selectingSource;
    _errorMessage = null;
    _lastResult = null;
    notifyListeners();
    try {
      final SelectedSnapshotSource? selected = await picker.pickJsonSnapshot();
      if (selected == null) {
        return;
      }
      final SnapshotImportBatch parsed = parser.parse(selected);
      _batch = parsed;
      _selectedFileName = selected.fileName;
      _step = ImportWizardStep.selectSource;
    } on Object catch (error) {
      _batch = null;
      _selectedFileName = null;
      _errorMessage = _operatorMessage(error);
    } finally {
      _activity = ImportWizardActivity.idle;
      notifyListeners();
    }
  }

  Future<SnapshotImportResult?> importSelectedSnapshot() async {
    final SnapshotImportBatch? batch = _batch;
    final SnapshotImportService? service = _importService;
    if (batch == null || service == null || !canImport) {
      return null;
    }

    _activity = ImportWizardActivity.importing;
    _errorMessage = null;
    _lastResult = null;
    notifyListeners();
    try {
      final SnapshotImportResult result = await Future<SnapshotImportResult>(
        () => service.importAndActivate(batch),
      );
      _lastResult = result;
      try {
        _onSnapshotActivated?.call();
      } on Object catch (error) {
        _errorMessage = '快照已激活，但工作台刷新失败：${_operatorMessage(error)}';
      }
      return result;
    } on Object catch (error) {
      _errorMessage = _operatorMessage(error);
      return null;
    } finally {
      _activity = ImportWizardActivity.idle;
      notifyListeners();
    }
  }

  void continueStep() {
    if (!canContinue) {
      return;
    }
    switch (_step) {
      case ImportWizardStep.selectSource:
        _step = ImportWizardStep.fieldMapping;
        break;
      case ImportWizardStep.fieldMapping:
        _step = ImportWizardStep.preflight;
        break;
      case ImportWizardStep.preflight:
        _step = ImportWizardStep.ready;
        break;
      case ImportWizardStep.ready:
        return;
    }
    notifyListeners();
  }

  void previousStep() {
    if (_step == ImportWizardStep.selectSource || isBusy) {
      return;
    }
    _step = ImportWizardStep.values[_step.index - 1];
    notifyListeners();
  }

  void reset() {
    if (isBusy) {
      return;
    }
    _step = ImportWizardStep.selectSource;
    _batch = null;
    _selectedFileName = null;
    _errorMessage = null;
    _lastResult = null;
    notifyListeners();
  }

  String _operatorMessage(Object error) {
    return switch (error) {
      final InvalidSnapshotImport invalid => invalid.message,
      final SnapshotIdentityConflict conflict =>
        '快照 ${conflict.snapshotId} 已存在，但源文件或语义内容不同',
      _ => '导入失败：$error',
    };
  }
}
