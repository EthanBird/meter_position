import 'dart:collection';

import 'package:locator_ids/locator_ids.dart';

import 'provenance.dart';
import 'time_range.dart';

enum EvidenceType {
  meterBarcodeScan,
  enclosureQrScan,
  ocrResult,
  meterNameplatePhoto,
  enclosureOverviewPhoto,
  layoutPhoto,
  routePhoto,
  locationSample,
  manualIdentifier,
  fieldException,
  accessBlocked,
  installationConflict,
  fieldNote,
}

enum EvidenceIntegrityLevel { high, normal, reduced, unverified }

/// Immutable metadata for an original field observation or attachment.
final class Evidence {
  Evidence({
    required this.id,
    required this.eventId,
    required this.visitId,
    required this.taskId,
    this.targetInstallationId,
    required this.type,
    required this.capturedAtDevice,
    required this.capturedAtMonotonicMilliseconds,
    required this.capturedBy,
    required this.deviceId,
    required this.appVersion,
    required this.contentHashAlgorithm,
    required this.contentHash,
    required this.integrityLevel,
    Iterable<String> qualityFlags = const [],
    Iterable<LocationObservationId> locationObservationIds = const [],
    Iterable<AttachmentId> attachmentIds = const [],
  }) : qualityFlags = UnmodifiableSetView(Set<String>.of(qualityFlags)),
       locationObservationIds = List<LocationObservationId>.unmodifiable(
         locationObservationIds,
       ),
       attachmentIds = List<AttachmentId>.unmodifiable(attachmentIds) {
    requireUtc(capturedAtDevice, 'capturedAtDevice');
    if (capturedAtMonotonicMilliseconds < 0) {
      throw const DomainInvariantViolation(
        'DOMAIN_MONOTONIC_TIME_INVALID',
        'captured monotonic time must be non-negative',
      );
    }
    if (appVersion.trim().isEmpty ||
        contentHashAlgorithm.trim().isEmpty ||
        contentHash.trim().isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_EVIDENCE_CONTENT_INVALID',
        'app version and content digest must not be blank',
      );
    }
  }

  final EvidenceId id;
  final EventId eventId;
  final VisitId visitId;
  final TaskId taskId;
  final MeterInstallationId? targetInstallationId;
  final EvidenceType type;
  final DateTime capturedAtDevice;
  final int capturedAtMonotonicMilliseconds;
  final ActorId capturedBy;
  final DeviceId deviceId;
  final String appVersion;
  final String contentHashAlgorithm;
  final String contentHash;
  final EvidenceIntegrityLevel integrityLevel;
  final Set<String> qualityFlags;
  final List<LocationObservationId> locationObservationIds;
  final List<AttachmentId> attachmentIds;
}

enum ClaimPolarity { supports, refutes }

enum ClaimSubjectType {
  installation,
  meterDevice,
  servicePoint,
  useSite,
  enclosure,
  position,
  route,
}

enum ClaimObjectType { entityReference, text, number, boolean, structuredJson }

/// A reviewable proposition derived from one or more evidence items.
final class Claim {
  Claim({
    required this.id,
    required this.taskId,
    required this.subjectType,
    required this.subjectId,
    required this.predicate,
    required this.objectType,
    required this.objectValue,
    required this.polarity,
    required this.createdAt,
    required Iterable<EvidenceId> evidenceIds,
    this.validity,
    this.confidence,
    this.supersedesClaimId,
    this.resolutionStatus = ResolutionStatus.candidate,
  }) : evidenceIds = List<EvidenceId>.unmodifiable(evidenceIds) {
    requireUtc(createdAt, 'createdAt');
    if (this.evidenceIds.isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_CLAIM_EVIDENCE_REQUIRED',
        'a claim must reference at least one evidence item',
      );
    }
    if (!RegExp(r'^[a-z][a-z0-9_.-]{0,63}$').hasMatch(predicate)) {
      throw const DomainInvariantViolation(
        'DOMAIN_CLAIM_PREDICATE_INVALID',
        'predicate must be a stable lower-case token',
      );
    }
    if (objectValue.trim().isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_CLAIM_OBJECT_EMPTY',
        'claim object value must not be blank',
      );
    }
    if (confidence != null &&
        (!confidence!.isFinite || confidence! < 0 || confidence! > 1)) {
      throw const DomainInvariantViolation(
        'DOMAIN_CLAIM_CONFIDENCE_INVALID',
        'claim confidence must be between 0 and 1',
      );
    }
    if (supersedesClaimId == id) {
      throw const DomainInvariantViolation(
        'DOMAIN_CLAIM_SELF_SUPERSEDE',
        'a claim cannot supersede itself',
      );
    }
  }

  final ClaimId id;
  final TaskId taskId;
  final ClaimSubjectType subjectType;
  final LocatorId subjectId;
  final String predicate;
  final ClaimObjectType objectType;
  final String objectValue;
  final ClaimPolarity polarity;
  final DateTime createdAt;
  final List<EvidenceId> evidenceIds;
  final TimeRange? validity;
  final double? confidence;
  final ClaimId? supersedesClaimId;
  final ResolutionStatus resolutionStatus;
}
