import 'dart:async';

import 'package:flutter/material.dart';
import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/data/field_task_repository.dart';
import 'package:locator_field/src/presentation/field_theme.dart';
import 'package:locator_field/src/presentation/pages/completion_page.dart';
import 'package:locator_field/src/presentation/pages/execution_page.dart';
import 'package:locator_field/src/presentation/pages/preparation_page.dart';
import 'package:locator_field/src/presentation/pages/task_list_page.dart';

final class FieldLocatorApp extends StatelessWidget {
  const FieldLocatorApp({required this.repository, super.key});

  final FieldTaskRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '表位定位',
      theme: FieldTheme.light(),
      home: FieldAppRoot(repository: repository),
    );
  }
}

final class FieldAppRoot extends StatefulWidget {
  const FieldAppRoot({required this.repository, super.key});

  final FieldTaskRepository repository;

  @override
  State<FieldAppRoot> createState() => _FieldAppRootState();
}

final class _FieldAppRootState extends State<FieldAppRoot> {
  late final FieldWorkflowController _controller;

  @override
  void initState() {
    super.initState();
    _controller = FieldWorkflowController(repository: widget.repository);
    unawaited(_controller.initialize());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        return switch (_controller.screen) {
          FieldScreen.taskList => TaskListPage(controller: _controller),
          FieldScreen.preparation => PreparationPage(controller: _controller),
          FieldScreen.execution => ExecutionPage(controller: _controller),
          FieldScreen.completion => CompletionPage(controller: _controller),
        };
      },
    );
  }
}
