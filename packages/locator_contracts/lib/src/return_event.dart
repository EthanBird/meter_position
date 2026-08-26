import 'dart:collection';

import 'package:locator_ids/locator_ids.dart';

import 'json_support.dart';
import 'manifest.dart';
import 'version.dart';

/// Append-only field event transferred from App to the authority.
final class ReturnEvent {
  ReturnEvent({
    required this.eventId,
    required this.eventType,
    required this.eventSchemaVersion,
    required this.deviceId,
    required this.deviceSequence,
    required this.actorId,
    required this.taskId,
    required this.taskRevision,
    required this.assignmentEpoch,
    required this.baseProfileRevision,
    required this.capturedAtDevice,
    required this.capturedMonotonicMilliseconds,
    required this.receivedAtApp,
    required JsonMap payload,
    required Iterable<ContentDigest> attachmentDigests,
    required this.contentHashAlgorithm,
    required this.contentHash,
    this.previousEventHash,
  }) : payload = freezeJsonObject(payload, r'$.payload'),
       attachmentDigests = List<ContentDigest>.unmodifiable(attachmentDigests);

  factory ReturnEvent.fromJson(Object? json) {
    const path = r'$';
    final map = jsonObject(json, path);
    final rawAttachments = jsonList(map, 'attachment_digests', path);
    return ReturnEvent(
      eventId: EventId.fromJson(map['event_id']),
      eventType: jsonString(map, 'event_type', path),
      eventSchemaVersion: WireVersion.parse(
        jsonString(map, 'event_schema_version', path),
        path: r'$.event_schema_version',
      ),
      deviceId: DeviceId.fromJson(map['device_id']),
      deviceSequence: jsonInt(map, 'device_seq', path),
      actorId: ActorId.fromJson(map['actor_id']),
      taskId: TaskId.fromJson(map['task_id']),
      taskRevision: jsonInt(map, 'task_revision', path),
      assignmentEpoch: jsonInt(map, 'assignment_epoch', path),
      baseProfileRevision: jsonInt(map, 'base_profile_revision', path),
      capturedAtDevice: jsonUtcDateTime(map, 'captured_at_device', path),
      capturedMonotonicMilliseconds: jsonInt(
        map,
        'captured_monotonic_ms',
        path,
      ),
      receivedAtApp: jsonUtcDateTime(map, 'received_at_app', path),
      payload: freezeJsonObject(map['payload'], r'$.payload'),
      attachmentDigests: rawAttachments.indexed.map(
        (entry) => ContentDigest.fromJson(
          entry.$2,
          path:
              r'$.attachment_digests['
              '${entry.$1}]',
        ),
      ),
      contentHashAlgorithm: jsonString(map, 'content_hash_algorithm', path),
      previousEventHash: jsonNullableString(map, 'previous_event_hash', path),
      contentHash: jsonString(map, 'content_hash', path),
    );
  }

  final EventId eventId;
  final String eventType;
  final WireVersion eventSchemaVersion;
  final DeviceId deviceId;
  final int deviceSequence;
  final ActorId actorId;
  final TaskId taskId;
  final int taskRevision;
  final int assignmentEpoch;
  final int baseProfileRevision;
  final DateTime capturedAtDevice;
  final int capturedMonotonicMilliseconds;
  final DateTime receivedAtApp;
  final JsonMap payload;
  final List<ContentDigest> attachmentDigests;
  final String contentHashAlgorithm;
  final String? previousEventHash;
  final String contentHash;

  JsonMap toJson() => {
    'event_id': eventId.toJson(),
    'event_type': eventType,
    'event_schema_version': eventSchemaVersion.toJson(),
    'device_id': deviceId.toJson(),
    'device_seq': deviceSequence,
    'actor_id': actorId.toJson(),
    'task_id': taskId.toJson(),
    'task_revision': taskRevision,
    'assignment_epoch': assignmentEpoch,
    'base_profile_revision': baseProfileRevision,
    'captured_at_device': utcJson(capturedAtDevice),
    'captured_monotonic_ms': capturedMonotonicMilliseconds,
    'received_at_app': utcJson(receivedAtApp),
    'payload': payload,
    'attachment_digests': attachmentDigests
        .map((digest) => digest.toJson())
        .toList(growable: false),
    'content_hash_algorithm': contentHashAlgorithm,
    'previous_event_hash': previousEventHash,
    'content_hash': contentHash,
  };
}

/// A sequence sorted by device sequence, useful for deterministic hash-chain
/// validation without giving sequence numbers uniqueness semantics.
List<ReturnEvent> sortedDeviceEventSequence(Iterable<ReturnEvent> events) {
  final copy = List<ReturnEvent>.of(events);
  copy.sort((a, b) {
    final deviceOrder = a.deviceId.value.compareTo(b.deviceId.value);
    return deviceOrder == 0
        ? a.deviceSequence.compareTo(b.deviceSequence)
        : deviceOrder;
  });
  return UnmodifiableListView(copy);
}
