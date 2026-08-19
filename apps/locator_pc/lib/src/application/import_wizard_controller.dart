import 'package:flutter/foundation.dart';

enum ImportWizardStep { selectSource, fieldMapping, preflight, ready }

final class ImportWizardController extends ChangeNotifier {
  ImportWizardStep _step = ImportWizardStep.selectSource;
  String? _selectedFileName;
  int _sourceRows = 0;
  int _validRows = 0;
  int _warningRows = 0;
  int _rejectedRows = 0;

  ImportWizardStep get step => _step;
  String? get selectedFileName => _selectedFileName;
  int get sourceRows => _sourceRows;
  int get validRows => _validRows;
  int get warningRows => _warningRows;
  int get rejectedRows => _rejectedRows;

  bool get canContinue {
    return switch (_step) {
      ImportWizardStep.selectSource => _selectedFileName != null,
      ImportWizardStep.fieldMapping => true,
      ImportWizardStep.preflight => _sourceRows > 0,
      ImportWizardStep.ready => false,
    };
  }

  void selectDemoSnapshot() {
    _selectedFileName = 'meter_snapshot_20260819.csv';
    _sourceRows = 0;
    _validRows = 0;
    _warningRows = 0;
    _rejectedRows = 0;
    notifyListeners();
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
        _runDemoPreflight();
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
    if (_step == ImportWizardStep.selectSource) {
      return;
    }
    _step = ImportWizardStep.values[_step.index - 1];
    notifyListeners();
  }

  void reset() {
    _step = ImportWizardStep.selectSource;
    _selectedFileName = null;
    _sourceRows = 0;
    _validRows = 0;
    _warningRows = 0;
    _rejectedRows = 0;
    notifyListeners();
  }

  void _runDemoPreflight() {
    _sourceRows = 48632;
    _validRows = 48109;
    _warningRows = 511;
    _rejectedRows = 12;
  }
}
