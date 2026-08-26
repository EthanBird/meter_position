import 'package:locator_ids/locator_ids.dart';

import 'time_range.dart';

enum ResolutionStatus { unresolved, candidate, confirmed, conflict, superseded }

/// Source and bitemporal metadata retained with every mutable relation.
final class Provenance {
  Provenance({
    required this.observedAt,
    required this.ingestedAt,
    required this.sourceSystem,
    required this.sourceRecordId,
    required this.recordVersion,
    required this.resolutionStatus,
    this.sourceUpdatedAt,
    this.snapshotId,
  }) {
    requireUtc(observedAt, 'observedAt');
    requireUtc(ingestedAt, 'ingestedAt');
    if (sourceUpdatedAt != null)
      requireUtc(sourceUpdatedAt!, 'sourceUpdatedAt');
    if (sourceSystem.trim().isEmpty || sourceRecordId.trim().isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_PROVENANCE_SOURCE_EMPTY',
        'sourceSystem and sourceRecordId must not be blank',
      );
    }
    if (recordVersion < 1) {
      throw const DomainInvariantViolation(
        'DOMAIN_RECORD_VERSION_INVALID',
        'recordVersion must be positive',
      );
    }
  }

  final DateTime observedAt;
  final DateTime? sourceUpdatedAt;
  final DateTime ingestedAt;
  final String sourceSystem;
  final String sourceRecordId;
  final SnapshotId? snapshotId;
  final int recordVersion;
  final ResolutionStatus resolutionStatus;
}
