import 'package:locator_ids/locator_ids.dart';

import 'json_support.dart';
import 'version.dart';

final class ContentDigest {
  ContentDigest({required this.algorithm, required this.value}) {
    if (algorithm.trim().isEmpty || value.trim().isEmpty) {
      contractFormatError(r'$.digest', 'algorithm and value must not be blank');
    }
  }

  factory ContentDigest.fromJson(Object? json, {String path = r'$.digest'}) {
    final map = jsonObject(json, path);
    return ContentDigest(
      algorithm: jsonString(map, 'algorithm', path),
      value: jsonString(map, 'value', path),
    );
  }

  final String algorithm;
  final String value;

  JsonMap toJson() => {'algorithm': algorithm, 'value': value};

  @override
  bool operator ==(Object other) =>
      other is ContentDigest &&
      other.algorithm == algorithm &&
      other.value == value;

  @override
  int get hashCode => Object.hash(algorithm, value);
}

final class ManifestFile {
  ManifestFile({
    required this.path,
    required this.mediaType,
    required this.size,
    required this.digest,
    this.recordCount,
  });

  factory ManifestFile.fromJson(Object? json, {String path = r'$.files[]'}) {
    final map = jsonObject(json, path);
    return ManifestFile(
      path: jsonString(map, 'path', path),
      mediaType: jsonString(map, 'media_type', path),
      size: jsonInt(map, 'size', path),
      digest: ContentDigest.fromJson(map['digest'], path: '$path.digest'),
      recordCount: jsonNullableInt(map, 'record_count', path),
    );
  }

  final String path;
  final String mediaType;
  final int size;
  final ContentDigest digest;
  final int? recordCount;

  JsonMap toJson() => {
    'path': path,
    'media_type': mediaType,
    'size': size,
    'digest': digest.toJson(),
    if (recordCount != null) 'record_count': recordCount,
  };
}

final class TaskResourceLimits {
  const TaskResourceLimits({
    required this.maxPhotoCountPerTask,
    required this.maxAttachmentBytesPerTask,
    required this.maxPlaintextBytes,
    required this.maxFileCount,
  });

  factory TaskResourceLimits.fromJson(
    Object? json, {
    String path = r'$.limits',
  }) {
    final map = jsonObject(json, path);
    return TaskResourceLimits(
      maxPhotoCountPerTask: jsonInt(map, 'max_photo_count_per_task', path),
      maxAttachmentBytesPerTask: jsonInt(
        map,
        'max_attachment_bytes_per_task',
        path,
      ),
      maxPlaintextBytes: jsonInt(map, 'max_plaintext_bytes', path),
      maxFileCount: jsonInt(map, 'max_file_count', path),
    );
  }

  final int maxPhotoCountPerTask;
  final int maxAttachmentBytesPerTask;
  final int maxPlaintextBytes;
  final int maxFileCount;

  JsonMap toJson() => {
    'max_photo_count_per_task': maxPhotoCountPerTask,
    'max_attachment_bytes_per_task': maxAttachmentBytesPerTask,
    'max_plaintext_bytes': maxPlaintextBytes,
    'max_file_count': maxFileCount,
  };
}

final class TaskPackageManifest {
  TaskPackageManifest({
    required this.protocolVersion,
    required this.schemaVersion,
    required this.packageId,
    required this.packageRevision,
    required this.assignmentEpoch,
    required this.taskRevision,
    required this.baseSnapshotId,
    required this.dataWatermark,
    required this.ruleSetVersion,
    required this.evidencePolicyVersion,
    required this.minAppVersion,
    required this.notBefore,
    required this.expiresAt,
    required Iterable<String> capabilitiesRequired,
    required Iterable<ManifestFile> files,
    required this.limits,
  }) : capabilitiesRequired = List<String>.unmodifiable(capabilitiesRequired),
       files = List<ManifestFile>.unmodifiable(files);

  factory TaskPackageManifest.fromJson(Object? json) {
    const path = r'$';
    final map = jsonObject(json, path);
    final rawFiles = jsonList(map, 'files', path);
    return TaskPackageManifest(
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
      assignmentEpoch: jsonInt(map, 'assignment_epoch', path),
      taskRevision: jsonInt(map, 'task_revision', path),
      baseSnapshotId: SnapshotId.fromJson(map['base_snapshot_id']),
      dataWatermark: jsonUtcDateTime(map, 'data_watermark', path),
      ruleSetVersion: jsonString(map, 'rule_set_version', path),
      evidencePolicyVersion: jsonString(map, 'evidence_policy_version', path),
      minAppVersion: WireVersion.parse(
        jsonString(map, 'min_app_version', path),
        path: r'$.min_app_version',
      ),
      notBefore: jsonUtcDateTime(map, 'not_before', path),
      expiresAt: jsonUtcDateTime(map, 'expires_at', path),
      capabilitiesRequired: jsonStringList(map, 'capabilities_required', path),
      files: rawFiles.indexed.map(
        (entry) => ManifestFile.fromJson(
          entry.$2,
          path:
              r'$.files['
              '${entry.$1}]',
        ),
      ),
      limits: TaskResourceLimits.fromJson(map['limits']),
    );
  }

  final WireVersion protocolVersion;
  final WireVersion schemaVersion;
  final PackageId packageId;
  final int packageRevision;
  final int assignmentEpoch;
  final int taskRevision;
  final SnapshotId baseSnapshotId;
  final DateTime dataWatermark;
  final String ruleSetVersion;
  final String evidencePolicyVersion;
  final WireVersion minAppVersion;
  final DateTime notBefore;
  final DateTime expiresAt;
  final List<String> capabilitiesRequired;
  final List<ManifestFile> files;
  final TaskResourceLimits limits;

  JsonMap toJson() => {
    'protocol_version': protocolVersion.toJson(),
    'schema_version': schemaVersion.toJson(),
    'package_id': packageId.toJson(),
    'package_revision': packageRevision,
    'assignment_epoch': assignmentEpoch,
    'task_revision': taskRevision,
    'base_snapshot_id': baseSnapshotId.toJson(),
    'data_watermark': utcJson(dataWatermark),
    'rule_set_version': ruleSetVersion,
    'evidence_policy_version': evidencePolicyVersion,
    'min_app_version': minAppVersion.toJson(),
    'not_before': utcJson(notBefore),
    'expires_at': utcJson(expiresAt),
    'capabilities_required': List<String>.of(capabilitiesRequired),
    'files': files.map((file) => file.toJson()).toList(growable: false),
    'limits': limits.toJson(),
  };
}

/// Manifest for a return package. A package is bound to one assignment epoch so
/// stale returns remain unambiguous during offline import.
final class ReturnPackageManifest {
  ReturnPackageManifest({
    required this.protocolVersion,
    required this.schemaVersion,
    required this.packageId,
    required this.packageRevision,
    required this.sourceTaskPackageId,
    required this.taskId,
    required this.taskRevision,
    required this.assignmentEpoch,
    required this.deviceId,
    required this.actorId,
    required this.createdAt,
    required this.eventCount,
    required Iterable<ManifestFile> files,
  }) : files = List<ManifestFile>.unmodifiable(files);

  factory ReturnPackageManifest.fromJson(Object? json) {
    const path = r'$';
    final map = jsonObject(json, path);
    final rawFiles = jsonList(map, 'files', path);
    return ReturnPackageManifest(
      protocolVersion: WireVersion.parse(
        jsonString(map, 'protocol_version', path),
      ),
      schemaVersion: WireVersion.parse(jsonString(map, 'schema_version', path)),
      packageId: PackageId.fromJson(map['package_id']),
      packageRevision: jsonInt(map, 'package_revision', path),
      sourceTaskPackageId: PackageId.fromJson(map['source_task_package_id']),
      taskId: TaskId.fromJson(map['task_id']),
      taskRevision: jsonInt(map, 'task_revision', path),
      assignmentEpoch: jsonInt(map, 'assignment_epoch', path),
      deviceId: DeviceId.fromJson(map['device_id']),
      actorId: ActorId.fromJson(map['actor_id']),
      createdAt: jsonUtcDateTime(map, 'created_at', path),
      eventCount: jsonInt(map, 'event_count', path),
      files: rawFiles.indexed.map(
        (entry) => ManifestFile.fromJson(
          entry.$2,
          path:
              r'$.files['
              '${entry.$1}]',
        ),
      ),
    );
  }

  final WireVersion protocolVersion;
  final WireVersion schemaVersion;
  final PackageId packageId;
  final int packageRevision;
  final PackageId sourceTaskPackageId;
  final TaskId taskId;
  final int taskRevision;
  final int assignmentEpoch;
  final DeviceId deviceId;
  final ActorId actorId;
  final DateTime createdAt;
  final int eventCount;
  final List<ManifestFile> files;

  JsonMap toJson() => {
    'protocol_version': protocolVersion.toJson(),
    'schema_version': schemaVersion.toJson(),
    'package_id': packageId.toJson(),
    'package_revision': packageRevision,
    'source_task_package_id': sourceTaskPackageId.toJson(),
    'task_id': taskId.toJson(),
    'task_revision': taskRevision,
    'assignment_epoch': assignmentEpoch,
    'device_id': deviceId.toJson(),
    'actor_id': actorId.toJson(),
    'created_at': utcJson(createdAt),
    'event_count': eventCount,
    'files': files.map((file) => file.toJson()).toList(growable: false),
  };
}
