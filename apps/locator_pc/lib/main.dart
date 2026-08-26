import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/application/import_wizard_controller.dart';
import 'src/application/pc_workbench_controller.dart';
import 'src/application/production_task_package_importer.dart';
import 'src/application/snapshot_import_service.dart';
import 'src/data/import/file_selector_snapshot_source_picker.dart';
import 'src/data/import/snapshot_json_document_parser.dart';
import 'src/data/sqlite/sqlite_pc_workbench_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SqlitePcWorkbenchRepository repository =
      await SqlitePcWorkbenchRepository.openDefault();
  final PcWorkbenchController workbench = PcWorkbenchController(
    repository: repository,
  );
  final ImportWizardController importWizard = ImportWizardController(
    sourcePicker: const FileSelectorSnapshotSourcePicker(),
    documentParser: const SnapshotJsonDocumentParser(),
    importService: SnapshotImportService(store: repository),
    productionTaskPackageImporter:
        const UnprovisionedProductionTaskPackageImporter(),
    onSnapshotActivated: workbench.reloadSnapshot,
  );
  runApp(
    LocatorPcApp(
      workbenchController: workbench,
      importWizardController: importWizard,
      onDispose: () {
        importWizard.dispose();
        workbench.dispose();
        repository.close();
      },
    ),
  );
}
