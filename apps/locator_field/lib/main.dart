import 'package:flutter/material.dart';
import 'package:locator_field/src/app/field_locator_app.dart';
import 'package:locator_field/src/data/demo_field_task_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FieldLocatorApp(repository: DemoFieldTaskRepository.seeded()));
}
