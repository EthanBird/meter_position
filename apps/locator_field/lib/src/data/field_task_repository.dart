import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

abstract interface class FieldTaskRepository {
  Future<List<FieldTask>> listTasks();

  Future<FieldWorkflowState?> loadDraft(String taskId);

  Future<void> saveDraft(FieldWorkflowState state);
}
