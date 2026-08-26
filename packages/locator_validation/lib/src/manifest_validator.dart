import 'package:locator_contracts/locator_contracts.dart';

import 'resource_validator.dart';
import 'validation_issue.dart';

final class ManifestValidator {
  ManifestValidator({
    this.supportedProtocolMajor = 1,
    this.supportedSchemaMajor = 1,
    this.currentAppVersion,
    Iterable<String> availableCapabilities = const [],
    this.ceilings = const ResourceCeilings(),
  }) : availableCapabilities = Set<String>.unmodifiable(availableCapabilities);

  final int supportedProtocolMajor;
  final int supportedSchemaMajor;
  final WireVersion? currentAppVersion;
  final Set<String> availableCapabilities;
  final ResourceCeilings ceilings;

  ValidationReport validateTask(
    TaskPackageManifest manifest, {
    DateTime? authorityNow,
    ObservedResourceUsage? observedUsage,
  }) {
    final issues = <ValidationIssue>[];
    _validateVersions(manifest.protocolVersion, manifest.schemaVersion, issues);
    if (manifest.packageRevision < 1 ||
        manifest.assignmentEpoch < 1 ||
        manifest.taskRevision < 1) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.revisionInvalid,
          path: r'$.assignment_epoch',
          message:
              'package_revision, assignment_epoch and task_revision must be positive',
        ),
      );
    }
    if (!manifest.expiresAt.isAfter(manifest.notBefore)) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.timeWindowInvalid,
          path: r'$.expires_at',
          message: 'expires_at must be later than not_before',
        ),
      );
    }
    if (!_allUtc([
      manifest.dataWatermark,
      manifest.notBefore,
      manifest.expiresAt,
      if (authorityNow != null) authorityNow,
    ])) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.timeWindowInvalid,
          path: r'$.not_before',
          message: 'manifest and authority times must be UTC',
        ),
      );
    }
    if (authorityNow != null && authorityNow.isUtc) {
      if (authorityNow.isBefore(manifest.notBefore)) {
        issues.add(
          const ValidationIssue(
            code: ValidationCodes.notYetValid,
            path: r'$.not_before',
            message: 'task package is not valid yet',
          ),
        );
      }
      if (!authorityNow.isBefore(manifest.expiresAt)) {
        issues.add(
          const ValidationIssue(
            code: ValidationCodes.expired,
            path: r'$.expires_at',
            message: 'task package has expired',
          ),
        );
      }
    }
    if (currentAppVersion != null &&
        currentAppVersion!.compareTo(manifest.minAppVersion) < 0) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.appVersionUnsupported,
          path: r'$.min_app_version',
          message: 'current App is older than min_app_version',
        ),
      );
    }
    final seenCapabilities = <String>{};
    for (final capability in manifest.capabilitiesRequired) {
      if (!seenCapabilities.add(capability)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.duplicateCapability,
            path: r'$.capabilities_required',
            message: 'capability is listed more than once: $capability',
          ),
        );
      }
      if (!availableCapabilities.contains(capability)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.capabilityMissing,
            path: r'$.capabilities_required',
            message: 'required capability is unavailable: $capability',
          ),
        );
      }
    }
    if (manifest.ruleSetVersion.trim().isEmpty ||
        manifest.evidencePolicyVersion.trim().isEmpty) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.revisionInvalid,
          path: r'$.rule_set_version',
          message: 'rule and evidence-policy versions must not be blank',
        ),
      );
    }
    final taskLimits = manifest.limits;
    if (taskLimits.maxPhotoCountPerTask < 0 ||
        taskLimits.maxPhotoCountPerTask > ceilings.maxPhotoCountPerTask ||
        taskLimits.maxAttachmentBytesPerTask < 0 ||
        taskLimits.maxAttachmentBytesPerTask >
            ceilings.maxAttachmentBytesPerTask ||
        taskLimits.maxPlaintextBytes < 1 ||
        taskLimits.maxPlaintextBytes > ceilings.maxExpandedBytes ||
        taskLimits.maxFileCount < 1 ||
        taskLimits.maxFileCount > ceilings.maxFileCount) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.limitInvalid,
          path: r'$.limits',
          message:
              'task limits must be positive and must not exceed local hard ceilings',
        ),
      );
    }

    final resourceValidator = ResourceValidator(ceilings: ceilings);
    issues.addAll(
      resourceValidator.validateDeclaredFiles(manifest.files).issues,
    );
    if (manifest.files.isEmpty) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.fileMetadataInvalid,
          path: r'$.files',
          message: 'task manifest must declare at least one file',
        ),
      );
    }
    if (manifest.files.length > taskLimits.maxFileCount) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.fileCountExceeded,
          path: r'$.files',
          message: 'declared files exceed the manifest task limit',
        ),
      );
    }
    if (observedUsage != null) {
      issues.addAll(resourceValidator.validateObserved(observedUsage).issues);
    }
    return ValidationReport(issues);
  }

  ValidationReport validateReturn(
    ReturnPackageManifest manifest, {
    ObservedResourceUsage? observedUsage,
  }) {
    final issues = <ValidationIssue>[];
    _validateVersions(manifest.protocolVersion, manifest.schemaVersion, issues);
    if (manifest.packageRevision < 1 ||
        manifest.taskRevision < 1 ||
        manifest.assignmentEpoch < 1 ||
        manifest.eventCount < 0) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.revisionInvalid,
          path: r'$',
          message:
              'package/task revisions and epoch must be positive; event_count non-negative',
        ),
      );
    }
    if (!manifest.createdAt.isUtc) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.timeWindowInvalid,
          path: r'$.created_at',
          message: 'created_at must be UTC',
        ),
      );
    }
    final declaredEventCount = manifest.files
        .where((file) => file.path == 'records/events.jsonl')
        .fold<int>(0, (sum, file) => sum + (file.recordCount ?? 0));
    if (declaredEventCount != manifest.eventCount) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.fileMetadataInvalid,
          path: r'$.event_count',
          message: 'event_count must equal records/events.jsonl record_count',
        ),
      );
    }
    final resourceValidator = ResourceValidator(ceilings: ceilings);
    issues.addAll(
      resourceValidator.validateDeclaredFiles(manifest.files).issues,
    );
    if (observedUsage != null) {
      issues.addAll(resourceValidator.validateObserved(observedUsage).issues);
    }
    return ValidationReport(issues);
  }

  void _validateVersions(
    WireVersion protocol,
    WireVersion schema,
    List<ValidationIssue> issues,
  ) {
    if (protocol.major != supportedProtocolMajor) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.protocolUnsupported,
          path: r'$.protocol_version',
          message: 'unsupported protocol major version',
        ),
      );
    }
    if (schema.major != supportedSchemaMajor) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.schemaUnsupported,
          path: r'$.schema_version',
          message: 'unsupported schema major version',
        ),
      );
    }
  }

  static bool _allUtc(Iterable<DateTime> values) =>
      values.every((value) => value.isUtc);
}
