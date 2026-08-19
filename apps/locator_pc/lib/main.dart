import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/application/pc_workbench_controller.dart';
import 'src/data/sqlite/sqlite_pc_workbench_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SqlitePcWorkbenchRepository repository =
      await SqlitePcWorkbenchRepository.openDefault();
  runApp(
    LocatorPcApp(
      workbenchController: PcWorkbenchController(repository: repository),
      onDispose: repository.close,
    ),
  );
}
