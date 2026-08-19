import 'dart:convert';

import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

final class FieldStateCodec {
  const FieldStateCodec();

  String encodeTask(FieldTask task) => jsonEncode(taskToJson(task));

  FieldTask decodeTask(String source) {
    return taskFromJson(_object(jsonDecode(source)));
  }

  String encodeWorkflow(FieldWorkflowState state) {
    return jsonEncode(workflowToJson(state));
  }

  FieldWorkflowState decodeWorkflow(String source) {
    return workflowFromJson(_object(jsonDecode(source)));
  }

  Map<String, Object?> taskToJson(FieldTask task) => <String, Object?>{
    'id': task.id,
    'service_point_code': task.servicePointCode,
    'customer_display_name': task.customerDisplayName,
    'address': task.address,
    'village_name': task.villageName,
    'entrance_hint': task.entranceHint,
    'enclosure_hint': task.enclosureHint,
    'slot_hint': task.slotHint,
    'meter_asset_code': task.meterAssetCode,
    'task_revision': task.taskRevision,
    'assignment_epoch': task.assignmentEpoch,
    'expires_at': task.expiresAt.toUtc().toIso8601String(),
    'priority': task.priority.name,
    'status': task.status.name,
    'updated_at': task.updatedAt.toUtc().toIso8601String(),
  };

  FieldTask taskFromJson(Map<String, Object?> json) => FieldTask(
    id: _string(json, 'id'),
    servicePointCode: _string(json, 'service_point_code'),
    customerDisplayName: _string(json, 'customer_display_name'),
    address: _string(json, 'address'),
    villageName: _string(json, 'village_name'),
    entranceHint: _string(json, 'entrance_hint'),
    enclosureHint: _string(json, 'enclosure_hint'),
    slotHint: _string(json, 'slot_hint'),
    meterAssetCode: _string(json, 'meter_asset_code'),
    taskRevision: _integer(json, 'task_revision'),
    assignmentEpoch: _integer(json, 'assignment_epoch'),
    expiresAt: _utc(json, 'expires_at'),
    priority: FieldTaskPriority.values.byName(_string(json, 'priority')),
    status: FieldTaskStatus.values.byName(_string(json, 'status')),
    updatedAt: _utc(json, 'updated_at'),
  );

  Map<String, Object?> workflowToJson(
    FieldWorkflowState state,
  ) => <String, Object?>{
    'task': taskToJson(state.task),
    'status': state.status.name,
    'active_stage': state.activeStage?.name,
    'completed_stages': state.completedStages
        .map((FieldStage value) => value.name)
        .toList(growable: false),
    'audit_trail': state.auditTrail
        .map(_auditEventToJson)
        .toList(growable: false),
    'blocker': state.blocker == null ? null : _blockerToJson(state.blocker!),
    'paused_reason': state.pausedReason,
  };

  FieldWorkflowState workflowFromJson(Map<String, Object?> json) {
    final Object? rawCompleted = json['completed_stages'];
    final Object? rawEvents = json['audit_trail'];
    if (rawCompleted is! List<Object?> || rawEvents is! List<Object?>) {
      throw const FormatException('workflow arrays are invalid');
    }
    final Object? rawActiveStage = json['active_stage'];
    final Object? rawBlocker = json['blocker'];
    return FieldWorkflowState(
      task: taskFromJson(_object(json['task'])),
      status: FieldTaskStatus.values.byName(_string(json, 'status')),
      activeStage: rawActiveStage == null
          ? null
          : FieldStage.values.byName(rawActiveStage as String),
      completedStages: rawCompleted
          .map((Object? value) => FieldStage.values.byName(value! as String))
          .toSet(),
      auditTrail: rawEvents
          .map((Object? value) => _auditEventFromJson(_object(value)))
          .toList(growable: false),
      blocker: rawBlocker == null
          ? null
          : _blockerFromJson(_object(rawBlocker)),
      pausedReason: json['paused_reason'] as String?,
    );
  }

  Map<String, Object?> _auditEventToJson(FieldAuditEvent event) =>
      <String, Object?>{
        'type': event.type,
        'summary': event.summary,
        'occurred_at': event.occurredAt.toUtc().toIso8601String(),
        'stage': event.stage?.name,
      };

  FieldAuditEvent _auditEventFromJson(Map<String, Object?> json) {
    final Object? rawStage = json['stage'];
    return FieldAuditEvent(
      type: _string(json, 'type'),
      summary: _string(json, 'summary'),
      occurredAt: _utc(json, 'occurred_at'),
      stage: rawStage == null
          ? null
          : FieldStage.values.byName(rawStage as String),
    );
  }

  Map<String, Object?> _blockerToJson(FieldBlocker blocker) =>
      <String, Object?>{
        'kind': blocker.kind.name,
        'title': blocker.title,
        'detail': blocker.detail,
        'reported_at': blocker.reportedAt.toUtc().toIso8601String(),
        'exception_type': blocker.exceptionType?.name,
      };

  FieldBlocker _blockerFromJson(Map<String, Object?> json) {
    final Object? rawExceptionType = json['exception_type'];
    return FieldBlocker(
      kind: FieldBlockerKind.values.byName(_string(json, 'kind')),
      title: _string(json, 'title'),
      detail: _string(json, 'detail'),
      reportedAt: _utc(json, 'reported_at'),
      exceptionType: rawExceptionType == null
          ? null
          : FieldExceptionType.values.byName(rawExceptionType as String),
    );
  }

  static Map<String, Object?> _object(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('expected JSON object');
    }
    return value;
  }

  static String _string(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! String || value.isEmpty) {
      throw FormatException('$key must be a non-empty string');
    }
    return value;
  }

  static int _integer(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! int) {
      throw FormatException('$key must be an integer');
    }
    return value;
  }

  static DateTime _utc(Map<String, Object?> json, String key) {
    final DateTime value = DateTime.parse(_string(json, key));
    if (!value.isUtc) {
      throw FormatException('$key must use a UTC timestamp');
    }
    return value;
  }
}
