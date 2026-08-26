import 'dart:collection';

enum ValidationSeverity { error, warning, info }

/// Stable machine-readable codes. Never branch on [ValidationIssue.message].
abstract final class ValidationCodes {
  static const protocolUnsupported = 'MANIFEST_PROTOCOL_UNSUPPORTED';
  static const schemaUnsupported = 'MANIFEST_SCHEMA_UNSUPPORTED';
  static const appVersionUnsupported = 'MANIFEST_APP_VERSION_UNSUPPORTED';
  static const revisionInvalid = 'MANIFEST_REVISION_INVALID';
  static const timeWindowInvalid = 'MANIFEST_TIME_WINDOW_INVALID';
  static const notYetValid = 'MANIFEST_NOT_YET_VALID';
  static const expired = 'MANIFEST_EXPIRED';
  static const capabilityMissing = 'MANIFEST_CAPABILITY_MISSING';
  static const duplicateCapability = 'MANIFEST_DUPLICATE_CAPABILITY';
  static const duplicateFilePath = 'MANIFEST_DUPLICATE_FILE_PATH';
  static const unsafeFilePath = 'MANIFEST_UNSAFE_FILE_PATH';
  static const fileMetadataInvalid = 'MANIFEST_FILE_METADATA_INVALID';
  static const digestInvalid = 'CONTENT_DIGEST_INVALID';
  static const limitInvalid = 'RESOURCE_LIMIT_INVALID';
  static const packageSizeExceeded = 'RESOURCE_PACKAGE_SIZE_EXCEEDED';
  static const fileCountExceeded = 'RESOURCE_FILE_COUNT_EXCEEDED';
  static const singleFileSizeExceeded = 'RESOURCE_SINGLE_FILE_SIZE_EXCEEDED';
  static const totalFileSizeExceeded = 'RESOURCE_TOTAL_FILE_SIZE_EXCEEDED';
  static const recordCountExceeded = 'RESOURCE_RECORD_COUNT_EXCEEDED';
  static const jsonLineSizeExceeded = 'RESOURCE_JSON_LINE_SIZE_EXCEEDED';
  static const directoryDepthExceeded = 'RESOURCE_DIRECTORY_DEPTH_EXCEEDED';
  static const imagePixelsExceeded = 'RESOURCE_IMAGE_PIXELS_EXCEEDED';
  static const expandedSizeExceeded = 'RESOURCE_EXPANDED_SIZE_EXCEEDED';
  static const compressionRatioExceeded = 'RESOURCE_COMPRESSION_RATIO_EXCEEDED';
  static const eventTypeInvalid = 'EVENT_TYPE_INVALID';
  static const eventSchemaUnsupported = 'EVENT_SCHEMA_UNSUPPORTED';
  static const eventSequenceInvalid = 'EVENT_SEQUENCE_INVALID';
  static const eventSequenceGap = 'EVENT_SEQUENCE_GAP';
  static const eventDuplicate = 'EVENT_DUPLICATE';
  static const eventRevisionInvalid = 'EVENT_REVISION_INVALID';
  static const eventContextMismatch = 'EVENT_CONTEXT_MISMATCH';
  static const eventTimeInvalid = 'EVENT_TIME_INVALID';
  static const eventTimeOrderSuspicious = 'EVENT_TIME_ORDER_SUSPICIOUS';
  static const eventPayloadTooDeep = 'EVENT_PAYLOAD_TOO_DEEP';
  static const eventPayloadTooLarge = 'EVENT_PAYLOAD_TOO_LARGE';
  static const eventPayloadTooComplex = 'EVENT_PAYLOAD_TOO_COMPLEX';
  static const eventAttachmentLimit = 'EVENT_ATTACHMENT_LIMIT_EXCEEDED';
  static const eventAttachmentDuplicate = 'EVENT_ATTACHMENT_DUPLICATE';
  static const eventHashChainBroken = 'EVENT_HASH_CHAIN_BROKEN';
  static const ackDuplicateEvent = 'ACK_DUPLICATE_EVENT';
  static const ackDuplicateAttachment = 'ACK_DUPLICATE_ATTACHMENT';
  static const ackReasonRequired = 'ACK_REASON_REQUIRED';
  static const ackCleanupTimeInvalid = 'ACK_CLEANUP_TIME_INVALID';
  static const ackAttachmentStatusInvalid = 'ACK_ATTACHMENT_STATUS_INVALID';
  static const temporalNotUtc = 'TEMPORAL_NOT_UTC';
  static const temporalRangeInvalid = 'TEMPORAL_RANGE_INVALID';
  static const installationDuplicate = 'INSTALLATION_DUPLICATE';
  static const installationMeterOverlap = 'INSTALLATION_METER_OVERLAP';
  static const installationPositionOverlap = 'INSTALLATION_POSITION_OVERLAP';
}

final class ValidationIssue {
  const ValidationIssue({
    required this.code,
    required this.path,
    required this.message,
    this.severity = ValidationSeverity.error,
  });

  final String code;
  final String path;
  final String message;
  final ValidationSeverity severity;

  @override
  String toString() => '${severity.name}: $code at $path: $message';
}

final class ValidationReport {
  ValidationReport(Iterable<ValidationIssue> issues)
    : issues = UnmodifiableListView(List<ValidationIssue>.of(issues));

  factory ValidationReport.valid() => ValidationReport(const []);

  final List<ValidationIssue> issues;

  bool get isValid =>
      issues.every((issue) => issue.severity != ValidationSeverity.error);

  bool hasCode(String code) => issues.any((issue) => issue.code == code);

  ValidationReport merge(ValidationReport other) =>
      ValidationReport([...issues, ...other.issues]);
}
