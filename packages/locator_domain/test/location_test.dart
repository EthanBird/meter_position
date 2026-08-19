import 'package:locator_domain/locator_domain.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

void main() {
  final wgs84 = CoordinateReferenceSystem.epsg(
    4326,
    axisOrder: AxisOrder.longitudeLatitude,
    unit: CoordinateUnit.degree,
  );

  test('retains role, CRS and accuracy on an observation', () {
    final observation = LocationObservation(
      id: LocationObservationId('LOC-1'),
      rawPoint: CoordinatePoint(x: 113.1, y: 23.1, crs: wgs84),
      role: PositionRole.workerStandingPoint,
      horizontalAccuracyMetres: 4.2,
      accuracyConfidenceLevel: 0.95,
      captureProvider: 'GNSS',
      fixTime: DateTime.utc(2026, 8, 19),
      sampleCount: 8,
      deviceModel: 'test-device',
      qualityFlags: const {'MULTI_SAMPLE'},
    );

    expect(observation.role, PositionRole.workerStandingPoint);
    expect(observation.rawPoint.crs.identifier, 'EPSG:4326');
    expect(observation.qualityFlags, contains('MULTI_SAMPLE'));
  });

  test('canonical coordinates require a transform version', () {
    expect(
      () => LocationObservation(
        id: LocationObservationId('LOC-1'),
        rawPoint: CoordinatePoint(x: 113, y: 23, crs: wgs84),
        canonicalPoint: CoordinatePoint(x: 113, y: 23, crs: wgs84),
        role: PositionRole.enclosurePoint,
        horizontalAccuracyMetres: 5,
        captureProvider: 'GNSS',
        fixTime: DateTime.utc(2026, 8, 19),
        sampleCount: 1,
        deviceModel: 'test-device',
      ),
      throwsA(
        isA<DomainInvariantViolation>().having(
          (error) => error.code,
          'code',
          'DOMAIN_TRANSFORM_VERSION_REQUIRED',
        ),
      ),
    );
  });

  test('rejects non-finite coordinates and invalid accuracy', () {
    expect(
      () => CoordinatePoint(x: double.nan, y: 23, crs: wgs84),
      throwsA(isA<DomainInvariantViolation>()),
    );
    expect(
      () => LocationObservation(
        id: LocationObservationId('LOC-1'),
        rawPoint: CoordinatePoint(x: 113, y: 23, crs: wgs84),
        role: PositionRole.enclosurePoint,
        horizontalAccuracyMetres: -1,
        captureProvider: 'GNSS',
        fixTime: DateTime.utc(2026, 8, 19),
        sampleCount: 1,
        deviceModel: 'test-device',
      ),
      throwsA(isA<DomainInvariantViolation>()),
    );
  });
}
