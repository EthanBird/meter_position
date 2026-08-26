import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:locator_field/src/app/field_locator_app.dart';
import 'package:locator_field/src/data/demo_field_task_repository.dart';
import 'package:locator_field/src/data/local/drift_field_task_repository.dart';
import 'package:locator_field/src/data/local/field_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final FieldDatabase database = FieldDatabase.defaults();
  final DriftFieldTaskRepository repository = DriftFieldTaskRepository(
    database,
  );
  if (kDebugMode) {
    await repository.seedIfEmpty(DemoFieldTaskRepository.seeded());
  }
  runApp(FieldLocatorApp(repository: repository));
}
