import 'dart:collection';

import 'package:locator_ids/locator_ids.dart';

import 'json_support.dart';
import 'manifest.dart';
import 'version.dart';

enum AckDisposition {
  accepted,
  duplicate,
  stale,
  conflicted,
  quarantined,
  rejected,
}

extension AckDispositionWire on AckDisposition {
  String get wireName => switch (this) {
    AckDisposition.accepted => 'ACCEPTED',
    AckDisposition.duplicate => 'DUPLICATE',
    AckDisposition.stale => 'STALE',
    AckDisposition.conflicted => 'CONFLICTED',
    AckDisposition.quarantined => 'QUARANTINED',
    AckDisposition.rejected => 'REJECTED',
  };

  static AckDisposition parse(String value, {String path = r'$.disposition'}) =>
      switch (value) {
        'ACCEPTED' => AckDisposition.accepted,
        'DUPLICATE' => AckDisposition.duplicate,
        'STALE' => AckDisposition.stale,
        'CONFLICTED' => AckDisposition.conflicted,
        'QUARANTINED' => AckDisposition.quarantined,
        'REJECTED' => AckDisposition.rejected,
        _ => contractFormatError(path, 'unknown ACK disposition $value'),
      };
}

final class AckItem {
  const AckItem({
    required this.eventId,
    required this.taskId,
    required this.taskRevision,
    required this.assignmentEpoch,
    required this.disposition,
    required this.serverReceivedAt,
    this.reasonCode,
    this.safeToCleanAfter,
  });

  factory AckItem.fromJson(Object? json, {String path = r'$.items[]'}) {
    final map = jsonObject(json, path);
    return AckItem(
      eventId: EventId.fromJson(map['event_id']),
      taskId: TaskId.fromJson(map['task_id']),
      taskRevision: jsonInt(map, 'task_revision', path),
      assignmentEpoch: jsonInt(map, 'assignment_epoch', path),
      disposition: AckDispositionWire.parse(
        jsonString(map, 'disposition', path),
        path: '$path.disposition',
      ),
      reasonCode: jsonNullableString(map, 'reason_code', path),
      serverReceivedAt: jsonUtcDateTime(map, 'server_received_at', path),
      safeToCleanAfter: jsonNullableUtcDateTime(
        map,
        'safe_to_clean_after',
        path,
      ),
    );
  }

  final EventId eventId;
  final TaskId taskId;
  final int taskRevision;
  final int assignmentEpoch;
  final AckDisposition disposition;
  final String? reasonCode;
  final DateTime serverReceivedAt;
  final DateTime? safeToCleanAfter;

  JsonMap toJson() => {
    'event_id': eventId.toJson(),
    'task_id': taskId.toJson(),
    'task_revision': taskRevision,
    'assignment_epoch': assignmentEpoch,
    'disposition': disposition.wireName,
    if (reasonCode != null) 'reason_code': reasonCode,
    'server_received_at': utcJson(serverReceivedAt),
    if (safeToCleanAfter != null)
      'safe_to_clean_after': utcJson(safeToCleanAfter!),
  };
}

final class AttachmentAckItem {
  const AttachmentAckItem({
    required this.digest,
    required this.disposition,
    required this.serverReceivedAt,
    this.reasonCode,
    this.safeToCleanAfter,
  });

  factory AttachmentAckItem.fromJson(
    Object? json, {
    String path = r'$.attachments[]',
  }) {
    final map = jsonObject(json, path);
    return AttachmentAckItem(
      digest: ContentDigest.fromJson(map['digest'], path: '$path.digest'),
      disposition: AckDispositionWire.parse(
        jsonString(map, 'disposition', path),
        path: '$path.disposition',
      ),
      reasonCode: jsonNullableString(map, 'reason_code', path),
      serverReceivedAt: jsonUtcDateTime(map, 'server_received_at', path),
      safeToCleanAfter: jsonNullableUtcDateTime(
        map,
        'safe_to_clean_after',
        path,
      ),
    );
  }

  final ContentDigest digest;
  final AckDisposition disposition;
  final String? reasonCode;
  final DateTime serverReceivedAt;
  final DateTime? safeToCleanAfter;

  JsonMap toJson() => {
    'digest': digest.toJson(),
    'disposition': disposition.wireName,
    if (reasonCode != null) 'reason_code': reasonCode,
    'server_received_at': utcJson(serverReceivedAt),
    if (safeToCleanAfter != null)
      'safe_to_clean_after': utcJson(safeToCleanAfter!),
  };
}

final class AckManifest {
  AckManifest({
    required this.protocolVersion,
    required this.schemaVersion,
    required this.packageId,
    required this.packageRevision,
    required this.returnPackageId,
    required this.authorityId,
    required this.createdAt,
    required Iterable<AckItem> items,
    required Iterable<AttachmentAckItem> attachments,
  }) : items = List<AckItem>.unmodifiable(items),
       attachments = List<AttachmentAckItem>.unmodifiable(attachments);

  factory AckManifest.fromJson(Object? json) {
    const path = r'$';
    final map = jsonObject(json, path);
    final rawItems = jsonList(map, 'items', path);
    final rawAttachments = jsonList(map, 'attachments', path);
    return AckManifest(
      protocolVersion: WireVersion.parse(
        jsonString(map, 'protocol_version', path),
        path: r'$.protocol_version',
      ),
      schemaVersion: WireVersion.parse(
        jsonString(map, 'schema_version', path),
        path: r'$.schema_version',
      ),
      packageId: PackageId.fromJson(map['package_id']),
      packageRevision: jsonInt(map, 'package_revision', path),
      returnPackageId: PackageId.fromJson(map['return_package_id']),
      authorityId: OfficeId.fromJson(map['authority_id']),
      createdAt: jsonUtcDateTime(map, 'created_at', path),
      items: rawItems.indexed.map(
        (entry) => AckItem.fromJson(
          entry.$2,
          path:
              r'$.items['
              '${entry.$1}]',
        ),
      ),
      attachments: rawAttachments.indexed.map(
        (entry) => AttachmentAckItem.fromJson(
          entry.$2,
          path:
              r'$.attachments['
              '${entry.$1}]',
        ),
      ),
    );
  }

  final WireVersion protocolVersion;
  final WireVersion schemaVersion;
  final PackageId packageId;
  final int packageRevision;
  final PackageId returnPackageId;
  final OfficeId authorityId;
  final DateTime createdAt;
  final List<AckItem> items;
  final List<AttachmentAckItem> attachments;

  JsonMap toJson() => {
    'protocol_version': protocolVersion.toJson(),
    'schema_version': schemaVersion.toJson(),
    'package_id': packageId.toJson(),
    'package_revision': packageRevision,
    'return_package_id': returnPackageId.toJson(),
    'authority_id': authorityId.toJson(),
    'created_at': utcJson(createdAt),
    'items': items.map((item) => item.toJson()).toList(growable: false),
    'attachments': attachments
        .map((item) => item.toJson())
        .toList(growable: false),
  };
}

Map<EventId, AckItem> ackItemsByEventId(AckManifest manifest) =>
    UnmodifiableMapView({
      for (final item in manifest.items) item.eventId: item,
    });
