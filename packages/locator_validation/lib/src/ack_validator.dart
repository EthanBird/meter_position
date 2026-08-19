import 'package:locator_contracts/locator_contracts.dart';

import 'resource_validator.dart';
import 'validation_issue.dart';

final class AckValidator {
  const AckValidator({
    this.supportedProtocolMajor = 1,
    this.supportedSchemaMajor = 1,
    this.ceilings = const ResourceCeilings(),
  });

  final int supportedProtocolMajor;
  final int supportedSchemaMajor;
  final ResourceCeilings ceilings;

  ValidationReport validate(AckManifest manifest) {
    final issues = <ValidationIssue>[];
    if (manifest.protocolVersion.major != supportedProtocolMajor) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.protocolUnsupported,
          path: r'$.protocol_version',
          message: 'unsupported ACK protocol major version',
        ),
      );
    }
    if (manifest.schemaVersion.major != supportedSchemaMajor) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.schemaUnsupported,
          path: r'$.schema_version',
          message: 'unsupported ACK schema major version',
        ),
      );
    }
    if (manifest.packageRevision < 1) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.revisionInvalid,
          path: r'$',
          message: 'package revision must be positive',
        ),
      );
    }
    if (!manifest.createdAt.isUtc) {
      issues.add(
        const ValidationIssue(
          code: ValidationCodes.eventTimeInvalid,
          path: r'$.created_at',
          message: 'ACK creation time must be UTC',
        ),
      );
    }
    final eventIds = <String>{};
    for (var index = 0; index < manifest.items.length; index++) {
      final item = manifest.items[index];
      final path =
          r'$.items['
          '$index]';
      if (!eventIds.add(item.eventId.value)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.ackDuplicateEvent,
            path: '$path.event_id',
            message: 'event appears more than once in ACK',
          ),
        );
      }
      if (item.taskRevision < 1 || item.assignmentEpoch < 1) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.eventRevisionInvalid,
            path: path,
            message: 'ACK task revision and assignment epoch must be positive',
          ),
        );
      }
      _validateDisposition(
        disposition: item.disposition,
        reasonCode: item.reasonCode,
        receivedAt: item.serverReceivedAt,
        safeToCleanAfter: item.safeToCleanAfter,
        path: path,
        issues: issues,
      );
    }

    final attachmentKeys = <String>{};
    final digestValidator = ResourceValidator(ceilings: ceilings);
    for (var index = 0; index < manifest.attachments.length; index++) {
      final item = manifest.attachments[index];
      final path =
          r'$.attachments['
          '$index]';
      final key = '${item.digest.algorithm}:${item.digest.value}';
      if (!attachmentKeys.add(key)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.ackDuplicateAttachment,
            path: '$path.digest',
            message: 'attachment appears more than once in ACK',
          ),
        );
      }
      if (!digestValidator.isDigestValid(item.digest)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.digestInvalid,
            path: '$path.digest',
            message: 'ACK attachment digest is malformed',
          ),
        );
      }
      if (item.disposition == AckDisposition.stale ||
          item.disposition == AckDisposition.conflicted) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.ackAttachmentStatusInvalid,
            path: '$path.disposition',
            message:
                'STALE and CONFLICTED apply to events, not content-addressed attachments',
          ),
        );
      }
      _validateDisposition(
        disposition: item.disposition,
        reasonCode: item.reasonCode,
        receivedAt: item.serverReceivedAt,
        safeToCleanAfter: item.safeToCleanAfter,
        path: path,
        issues: issues,
      );
    }
    return ValidationReport(issues);
  }

  static void _validateDisposition({
    required AckDisposition disposition,
    required String? reasonCode,
    required DateTime receivedAt,
    required DateTime? safeToCleanAfter,
    required String path,
    required List<ValidationIssue> issues,
  }) {
    if (disposition != AckDisposition.accepted &&
        disposition != AckDisposition.duplicate &&
        (reasonCode == null || reasonCode.trim().isEmpty)) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.ackReasonRequired,
          path: '$path.reason_code',
          message: 'non-success disposition requires a stable reason code',
        ),
      );
    }
    if (!receivedAt.isUtc ||
        (safeToCleanAfter != null && !safeToCleanAfter.isUtc)) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.eventTimeInvalid,
          path: path,
          message: 'ACK item times must be UTC',
        ),
      );
    }
    if (safeToCleanAfter != null && safeToCleanAfter.isBefore(receivedAt)) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.ackCleanupTimeInvalid,
          path: '$path.safe_to_clean_after',
          message: 'cleanup time cannot precede authority receive time',
        ),
      );
    }
    if (safeToCleanAfter != null &&
        disposition != AckDisposition.accepted &&
        disposition != AckDisposition.duplicate) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.ackCleanupTimeInvalid,
          path: '$path.safe_to_clean_after',
          message:
              'only accepted or duplicate content may be marked safe to clean',
        ),
      );
    }
  }
}
