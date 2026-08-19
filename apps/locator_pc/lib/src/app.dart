import 'package:flutter/material.dart';

import 'application/background_job_controller.dart';
import 'application/import_wizard_controller.dart';
import 'application/pc_workbench_controller.dart';
import 'data/in_memory_pc_workbench_repository.dart';
import 'presentation/shell/pc_workbench_shell.dart';
import 'presentation/theme/pc_theme.dart';

class LocatorPcApp extends StatefulWidget {
  const LocatorPcApp({
    super.key,
    this.workbenchController,
    this.backgroundJobController,
    this.importWizardController,
  });

  final PcWorkbenchController? workbenchController;
  final BackgroundJobController? backgroundJobController;
  final ImportWizardController? importWizardController;

  @override
  State<LocatorPcApp> createState() => _LocatorPcAppState();
}

class _LocatorPcAppState extends State<LocatorPcApp> {
  late final PcWorkbenchController _workbenchController;
  late final BackgroundJobController _backgroundJobController;
  late final ImportWizardController _importWizardController;

  late final bool _ownsWorkbenchController;
  late final bool _ownsBackgroundJobController;
  late final bool _ownsImportWizardController;

  @override
  void initState() {
    super.initState();
    _ownsWorkbenchController = widget.workbenchController == null;
    _ownsBackgroundJobController = widget.backgroundJobController == null;
    _ownsImportWizardController = widget.importWizardController == null;
    _workbenchController =
        widget.workbenchController ??
        PcWorkbenchController(
          repository: const InMemoryPcWorkbenchRepository(),
        );
    _backgroundJobController =
        widget.backgroundJobController ?? BackgroundJobController();
    _importWizardController =
        widget.importWizardController ?? ImportWizardController();
  }

  @override
  void dispose() {
    if (_ownsWorkbenchController) {
      _workbenchController.dispose();
    }
    if (_ownsBackgroundJobController) {
      _backgroundJobController.dispose();
    }
    if (_ownsImportWizardController) {
      _importWizardController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '电能表定位工作台',
      debugShowCheckedModeBanner: false,
      theme: PcTheme.light(),
      home: PcWorkbenchShell(
        workbenchController: _workbenchController,
        backgroundJobController: _backgroundJobController,
        importWizardController: _importWizardController,
      ),
    );
  }
}
