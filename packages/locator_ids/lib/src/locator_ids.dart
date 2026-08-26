/// Stable code prefixed to all invalid internal-ID parse errors.
const String locatorIdInvalidCode = 'LOCATOR_ID_INVALID';

/// Base value semantics for every internal identifier.
///
/// Equality deliberately includes [runtimeType], so a `TaskId('1')` never equals
/// a `MeterDeviceId('1')`.
abstract class LocatorId implements Comparable<LocatorId> {
  const LocatorId._(this.value);

  final String value;

  String toJson() => value;

  @override
  int compareTo(LocatorId other) {
    final typeOrder = runtimeType.toString().compareTo(
      other.runtimeType.toString(),
    );
    return typeOrder == 0 ? value.compareTo(other.value) : typeOrder;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocatorId &&
          other.runtimeType == runtimeType &&
          other.value == value);

  @override
  int get hashCode => Object.hash(runtimeType, value);

  @override
  String toString() => value;
}

String _validatedId(Object? input, String typeName) {
  if (input is! String) {
    throw FormatException(
      '$locatorIdInvalidCode: $typeName must be a JSON string',
    );
  }
  if (input.isEmpty) {
    throw FormatException('$locatorIdInvalidCode: $typeName must not be empty');
  }
  if (input.length > 128) {
    throw FormatException(
      '$locatorIdInvalidCode: $typeName exceeds 128 characters',
    );
  }
  if (input.trim() != input) {
    throw FormatException(
      '$locatorIdInvalidCode: $typeName contains surrounding whitespace',
    );
  }
  if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$').hasMatch(input)) {
    throw FormatException(
      '$locatorIdInvalidCode: $typeName contains unsupported characters',
    );
  }
  return input;
}

/// Strong identifier for a account.
final class AccountId extends LocatorId {
  AccountId(String value) : super._(_validatedId(value, 'AccountId'));

  factory AccountId.fromJson(Object? json) =>
      AccountId(_validatedId(json, 'AccountId'));
}

/// Strong identifier for a service point.
final class ServicePointId extends LocatorId {
  ServicePointId(String value) : super._(_validatedId(value, 'ServicePointId'));

  factory ServicePointId.fromJson(Object? json) =>
      ServicePointId(_validatedId(json, 'ServicePointId'));
}

/// Strong identifier for a use site.
final class UseSiteId extends LocatorId {
  UseSiteId(String value) : super._(_validatedId(value, 'UseSiteId'));

  factory UseSiteId.fromJson(Object? json) =>
      UseSiteId(_validatedId(json, 'UseSiteId'));
}

/// Strong identifier for a access anchor.
final class AccessAnchorId extends LocatorId {
  AccessAnchorId(String value) : super._(_validatedId(value, 'AccessAnchorId'));

  factory AccessAnchorId.fromJson(Object? json) =>
      AccessAnchorId(_validatedId(json, 'AccessAnchorId'));
}

/// Strong identifier for a locator route.
final class LocatorRouteId extends LocatorId {
  LocatorRouteId(String value) : super._(_validatedId(value, 'LocatorRouteId'));

  factory LocatorRouteId.fromJson(Object? json) =>
      LocatorRouteId(_validatedId(json, 'LocatorRouteId'));
}

/// Strong identifier for a enclosure.
final class EnclosureId extends LocatorId {
  EnclosureId(String value) : super._(_validatedId(value, 'EnclosureId'));

  factory EnclosureId.fromJson(Object? json) =>
      EnclosureId(_validatedId(json, 'EnclosureId'));
}

/// Strong identifier for a meter position.
final class MeterPositionId extends LocatorId {
  MeterPositionId(String value)
    : super._(_validatedId(value, 'MeterPositionId'));

  factory MeterPositionId.fromJson(Object? json) =>
      MeterPositionId(_validatedId(json, 'MeterPositionId'));
}

/// Strong identifier for a meter device.
final class MeterDeviceId extends LocatorId {
  MeterDeviceId(String value) : super._(_validatedId(value, 'MeterDeviceId'));

  factory MeterDeviceId.fromJson(Object? json) =>
      MeterDeviceId(_validatedId(json, 'MeterDeviceId'));
}

/// Strong identifier for a meter installation.
final class MeterInstallationId extends LocatorId {
  MeterInstallationId(String value)
    : super._(_validatedId(value, 'MeterInstallationId'));

  factory MeterInstallationId.fromJson(Object? json) =>
      MeterInstallationId(_validatedId(json, 'MeterInstallationId'));
}

/// Strong identifier for a evidence.
final class EvidenceId extends LocatorId {
  EvidenceId(String value) : super._(_validatedId(value, 'EvidenceId'));

  factory EvidenceId.fromJson(Object? json) =>
      EvidenceId(_validatedId(json, 'EvidenceId'));
}

/// Strong identifier for a claim.
final class ClaimId extends LocatorId {
  ClaimId(String value) : super._(_validatedId(value, 'ClaimId'));

  factory ClaimId.fromJson(Object? json) =>
      ClaimId(_validatedId(json, 'ClaimId'));
}

/// Strong identifier for a review decision.
final class ReviewDecisionId extends LocatorId {
  ReviewDecisionId(String value)
    : super._(_validatedId(value, 'ReviewDecisionId'));

  factory ReviewDecisionId.fromJson(Object? json) =>
      ReviewDecisionId(_validatedId(json, 'ReviewDecisionId'));
}

/// Strong identifier for a task.
final class TaskId extends LocatorId {
  TaskId(String value) : super._(_validatedId(value, 'TaskId'));

  factory TaskId.fromJson(Object? json) => TaskId(_validatedId(json, 'TaskId'));
}

/// Strong identifier for a visit.
final class VisitId extends LocatorId {
  VisitId(String value) : super._(_validatedId(value, 'VisitId'));

  factory VisitId.fromJson(Object? json) =>
      VisitId(_validatedId(json, 'VisitId'));
}

/// Strong identifier for a event.
final class EventId extends LocatorId {
  EventId(String value) : super._(_validatedId(value, 'EventId'));

  factory EventId.fromJson(Object? json) =>
      EventId(_validatedId(json, 'EventId'));
}

/// Strong identifier for a package.
final class PackageId extends LocatorId {
  PackageId(String value) : super._(_validatedId(value, 'PackageId'));

  factory PackageId.fromJson(Object? json) =>
      PackageId(_validatedId(json, 'PackageId'));
}

/// Strong identifier for a device.
final class DeviceId extends LocatorId {
  DeviceId(String value) : super._(_validatedId(value, 'DeviceId'));

  factory DeviceId.fromJson(Object? json) =>
      DeviceId(_validatedId(json, 'DeviceId'));
}

/// Strong identifier for a actor.
final class ActorId extends LocatorId {
  ActorId(String value) : super._(_validatedId(value, 'ActorId'));

  factory ActorId.fromJson(Object? json) =>
      ActorId(_validatedId(json, 'ActorId'));
}

/// Strong identifier for a attachment.
final class AttachmentId extends LocatorId {
  AttachmentId(String value) : super._(_validatedId(value, 'AttachmentId'));

  factory AttachmentId.fromJson(Object? json) =>
      AttachmentId(_validatedId(json, 'AttachmentId'));
}

/// Strong identifier for a snapshot.
final class SnapshotId extends LocatorId {
  SnapshotId(String value) : super._(_validatedId(value, 'SnapshotId'));

  factory SnapshotId.fromJson(Object? json) =>
      SnapshotId(_validatedId(json, 'SnapshotId'));
}

/// Strong identifier for a policy.
final class PolicyId extends LocatorId {
  PolicyId(String value) : super._(_validatedId(value, 'PolicyId'));

  factory PolicyId.fromJson(Object? json) =>
      PolicyId(_validatedId(json, 'PolicyId'));
}

/// Strong identifier for a customer.
final class CustomerId extends LocatorId {
  CustomerId(String value) : super._(_validatedId(value, 'CustomerId'));

  factory CustomerId.fromJson(Object? json) =>
      CustomerId(_validatedId(json, 'CustomerId'));
}

/// Strong identifier for an immutable location observation.
final class LocationObservationId extends LocatorId {
  LocationObservationId(String value)
    : super._(_validatedId(value, 'LocationObservationId'));

  factory LocationObservationId.fromJson(Object? json) =>
      LocationObservationId(_validatedId(json, 'LocationObservationId'));
}

/// Strong identifier for a correction proposal.
final class CorrectionProposalId extends LocatorId {
  CorrectionProposalId(String value)
    : super._(_validatedId(value, 'CorrectionProposalId'));

  factory CorrectionProposalId.fromJson(Object? json) =>
      CorrectionProposalId(_validatedId(json, 'CorrectionProposalId'));
}

/// Strong identifier for an office/authority endpoint.
final class OfficeId extends LocatorId {
  OfficeId(String value) : super._(_validatedId(value, 'OfficeId'));

  factory OfficeId.fromJson(Object? json) =>
      OfficeId(_validatedId(json, 'OfficeId'));
}
