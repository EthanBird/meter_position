import 'dart:convert';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';

import 'resource_validator.dart';
import 'validation_issue.dart';

final class EventValidationContext {
  const EventValidationContext({
    this.expectedTaskId,
    this.expectedTaskRevision,
    this.expectedAssignmentEpoch,
    this.expectedDeviceId,
  });

  final TaskId? expectedTaskId;
  final int? expectedTaskRevision;
  final int? expectedAssignmentEpoch;
  final DeviceId? expectedDeviceId;
}

final class EventValidator {
  EventValidator({
    this.supportedEventSchemaMajor = 1,
    Iterable<String> allowedEventTypes = const [],
    this.ceilings = const ResourceCeilings(),
  }) : allowedEventTypes = Set<String>.unmodifiable(allowedEventTypes);

  final int supportedEventSchemaMajor;
  final Set<String> allowedEventTypes;
  final ResourceCeilings ceilings;

  ValidationReport validate(
    ReturnEvent event, {
    EventValidationContext context = const EventValidationContext(),
  }) {
    final issues = <ValidationIssue>[];
    if (!RegExp(r'^[A-Z][A-Z0-9_]{0,63}$').hasMatch(event.eventType) ||
        (allowedEventTypes.isNotEmpty &&
            !allowedEventTypes.contains(event.eventType))) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventTypeInvalid,
          path: r'$.event_type',
          message: 'event type is malformed or not in the active whitelist',
        ),
      );
    }
    if (event.eventSchemaVersion.major != supportedEventSchemaMajor) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventSchemaUnsupported,
          path: r'$.event_schema_version',
          message: 'unsupported event schema major version',
        ),
      );
    }
    if (event.deviceSequence < 1) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventSequenceInvalid,
          path: r'$.device_seq',
          message: 'device_seq must be positive',
        ),
      );
    }
    if (event.taskRevision < 1 ||
        event.assignmentEpoch < 1 ||
        event.baseProfileRevision < 0 ||
        event.capturedMonotonicMilliseconds < 0) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventRevisionInvalid,
          path: r'$',
          message:
              'task revision/epoch must be positive; profile and monotonic values non-negative',
        ),
      );
    }
    if (!event.capturedAtDevice.isUtc || !event.receivedAtApp.isUtc) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventTimeInvalid,
          path: r'$.captured_at_device',
          message: 'event times must be UTC',
        ),
      );
    } else if (event.receivedAtApp.isBefore(event.capturedAtDevice)) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventTimeOrderSuspicious,
          path: r'$.received_at_app',
          message: 'App receive time precedes device capture time',
          severity: ValidationSeverity.warning,
        ),
      );
    }
    if ((context.expectedTaskId != null &&
            event.taskId != context.expectedTaskId) ||
        (context.expectedTaskRevision != null &&
            event.taskRevision != context.expectedTaskRevision) ||
        (context.expectedAssignmentEpoch != null &&
            event.assignmentEpoch != context.expectedAssignmentEpoch) ||
        (context.expectedDeviceId != null &&
            event.deviceId != context.expectedDeviceId)) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventContextMismatch,
          path: r'$',
          message: 'event does not match the expected task assignment context',
        ),
      );
    }

    final payloadMetrics = _measureJson(event.payload);
    if (payloadMetrics.depth > ceilings.maxPayloadDepth) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventPayloadTooDeep,
          path: r'$.payload',
          message: 'payload nesting exceeds the local ceiling',
        ),
      );
    }
    if (payloadMetrics.nodes > ceilings.maxPayloadNodes) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventPayloadTooComplex,
          path: r'$.payload',
          message: 'payload node count exceeds the local ceiling',
        ),
      );
    }
    if (utf8.encode(jsonEncode(event.payload)).length >
        ceilings.maxPayloadBytes) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventPayloadTooLarge,
          path: r'$.payload',
          message: 'encoded payload bytes exceed the local ceiling',
        ),
      );
    }
    if (event.attachmentDigests.length > ceilings.maxAttachmentsPerEvent) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventAttachmentLimit,
          path: r'$.attachment_digests',
          message: 'event references too many attachments',
        ),
      );
    }
    final attachmentKeys = <String>{};
    final digestValidator = ResourceValidator(ceilings: ceilings);
    for (var i = 0; i < event.attachmentDigests.length; i++) {
      final digest = event.attachmentDigests[i];
      final key =
          '${digest.algorithm.toUpperCase()}:${digest.value.toLowerCase()}';
      if (!attachmentKeys.add(key)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.eventAttachmentDuplicate,
            path:
                r'$.attachment_digests['
                '$i]',
            message: 'duplicate attachment digest',
          ),
        );
      }
      if (!digestValidator.isDigestValid(digest)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.digestInvalid,
            path:
                r'$.attachment_digests['
                '$i]',
            message: 'unsupported or malformed attachment digest',
          ),
        );
      }
    }
    if (!digestValidator.isDigestPartsValid(
          event.contentHashAlgorithm,
          event.contentHash,
        ) ||
        (event.previousEventHash != null &&
            !digestValidator.isDigestPartsValid(
              event.contentHashAlgorithm,
              event.previousEventHash!,
            ))) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.digestInvalid,
          path: r'$.content_hash',
          message: 'event content or previous hash is malformed',
        ),
      );
    }
    return ValidationReport(issues);
  }

  ValidationReport validateSequence(Iterable<ReturnEvent> input) {
    final issues = <ValidationIssue>[];
    final ids = <EventId>{};
    final byDevice = <DeviceId, List<ReturnEvent>>{};
    for (final event in input) {
      if (!ids.add(event.eventId)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.eventDuplicate,
            path: r'$.events',
            message: 'duplicate event_id ${event.eventId}',
          ),
        );
      }
      byDevice.putIfAbsent(event.deviceId, () => []).add(event);
    }
    for (final entry in byDevice.entries) {
      final events = entry.value
        ..sort((a, b) => a.deviceSequence.compareTo(b.deviceSequence));
      for (var i = 1; i < events.length; i++) {
        final previous = events[i - 1];
        final current = events[i];
        if (current.deviceSequence == previous.deviceSequence) {
          issues.add(
            ValidationIssue(
              code: ValidationCodes.eventSequenceInvalid,
              path: r'$.events',
              message: 'duplicate device_seq for ${entry.key}',
            ),
          );
        } else if (current.deviceSequence > previous.deviceSequence + 1) {
          issues.add(
            ValidationIssue(
              code: ValidationCodes.eventSequenceGap,
              path: r'$.events',
              message: 'device sequence gap for ${entry.key}',
              severity: ValidationSeverity.warning,
            ),
          );
        }
        if (current.previousEventHash == null ||
            current.previousEventHash!.toLowerCase() !=
                previous.contentHash.toLowerCase()) {
          issues.add(
            ValidationIssue(
              code: ValidationCodes.eventHashChainBroken,
              path: r'$.events',
              message: 'event hash-chain link does not match for ${entry.key}',
            ),
          );
        }
      }
    }
    return ValidationReport(issues);
  }

  static ({int depth, int nodes}) _measureJson(Object? root) {
    var maxDepth = 0;
    var nodes = 0;
    final stack = <(Object?, int)>[(root, 1)];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      nodes++;
      if (current.$2 > maxDepth) maxDepth = current.$2;
      final value = current.$1;
      if (value is List<Object?>) {
        for (final child in value) {
          stack.add((child, current.$2 + 1));
        }
      } else if (value is Map<Object?, Object?>) {
        for (final child in value.values) {
          stack.add((child, current.$2 + 1));
        }
      }
    }
    return (depth: maxDepth, nodes: nodes);
  }
}
