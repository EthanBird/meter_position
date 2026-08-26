import 'dart:collection';

import 'package:locator_ids/locator_ids.dart';

import 'time_range.dart';

enum PositionRole {
  legacyProxyPoint,
  useSiteCentroid,
  navigationAnchor,
  accessPoint,
  enclosurePoint,
  workerStandingPoint,
  landmarkPoint,
  unknown,
}

enum AxisOrder {
  longitudeLatitude,
  latitudeLongitude,
  eastingNorthing,
  northingEasting,
}

enum CoordinateUnit { degree, metre }

/// Coordinate reference system including the metadata required to interpret an
/// `(x, y)` pair. No transform is performed in this package.
final class CoordinateReferenceSystem {
  CoordinateReferenceSystem({
    required this.authority,
    required this.code,
    required this.axisOrder,
    required this.unit,
  }) {
    if (authority.trim().isEmpty || code.trim().isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_CRS_INVALID',
        'CRS authority and code must not be blank',
      );
    }
  }

  factory CoordinateReferenceSystem.epsg(
    int code, {
    required AxisOrder axisOrder,
    required CoordinateUnit unit,
  }) {
    if (code <= 0) {
      throw const DomainInvariantViolation(
        'DOMAIN_CRS_INVALID',
        'EPSG code must be positive',
      );
    }
    return CoordinateReferenceSystem(
      authority: 'EPSG',
      code: code.toString(),
      axisOrder: axisOrder,
      unit: unit,
    );
  }

  final String authority;
  final String code;
  final AxisOrder axisOrder;
  final CoordinateUnit unit;

  String get identifier => '${authority.toUpperCase()}:$code';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CoordinateReferenceSystem &&
          other.authority.toUpperCase() == authority.toUpperCase() &&
          other.code == code &&
          other.axisOrder == axisOrder &&
          other.unit == unit);

  @override
  int get hashCode =>
      Object.hash(authority.toUpperCase(), code, axisOrder, unit);
}

final class CoordinatePoint {
  CoordinatePoint({required this.x, required this.y, required this.crs}) {
    if (!x.isFinite || !y.isFinite) {
      throw const DomainInvariantViolation(
        'DOMAIN_COORDINATE_NOT_FINITE',
        'coordinate components must be finite',
      );
    }
  }

  final double x;
  final double y;
  final CoordinateReferenceSystem crs;
}

/// One append-only positioning observation. It is not an authoritative position.
final class LocationObservation {
  LocationObservation({
    required this.id,
    required this.rawPoint,
    required this.role,
    required this.horizontalAccuracyMetres,
    required this.captureProvider,
    required this.fixTime,
    required this.sampleCount,
    required this.deviceModel,
    this.canonicalPoint,
    this.transformPipelineVersion,
    this.accuracyConfidenceLevel,
    Set<String> qualityFlags = const {},
  }) : qualityFlags = UnmodifiableSetView(Set<String>.of(qualityFlags)) {
    requireUtc(fixTime, 'fixTime');
    if (!horizontalAccuracyMetres.isFinite || horizontalAccuracyMetres < 0) {
      throw const DomainInvariantViolation(
        'DOMAIN_LOCATION_ACCURACY_INVALID',
        'horizontal accuracy must be finite and non-negative',
      );
    }
    if (accuracyConfidenceLevel != null &&
        (!accuracyConfidenceLevel!.isFinite ||
            accuracyConfidenceLevel! < 0 ||
            accuracyConfidenceLevel! > 1)) {
      throw const DomainInvariantViolation(
        'DOMAIN_LOCATION_CONFIDENCE_INVALID',
        'accuracy confidence must be between 0 and 1',
      );
    }
    if (sampleCount < 1) {
      throw const DomainInvariantViolation(
        'DOMAIN_LOCATION_SAMPLE_COUNT_INVALID',
        'sampleCount must be positive',
      );
    }
    if (captureProvider.trim().isEmpty || deviceModel.trim().isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_LOCATION_SOURCE_EMPTY',
        'captureProvider and deviceModel must not be blank',
      );
    }
    if (canonicalPoint != null &&
        (transformPipelineVersion == null ||
            transformPipelineVersion!.trim().isEmpty)) {
      throw const DomainInvariantViolation(
        'DOMAIN_TRANSFORM_VERSION_REQUIRED',
        'a canonical point requires transformPipelineVersion',
      );
    }
  }

  final LocationObservationId id;
  final CoordinatePoint rawPoint;
  final CoordinatePoint? canonicalPoint;
  final String? transformPipelineVersion;
  final PositionRole role;
  final double horizontalAccuracyMetres;
  final double? accuracyConfidenceLevel;
  final String captureProvider;
  final DateTime fixTime;
  final int sampleCount;
  final String deviceModel;
  final Set<String> qualityFlags;
}
