import 'package:locator_domain/locator_domain.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

import 'test_fixtures.dart';

void main() {
  test('raw temporal bounds report UTC and ordering independently', () {
    final report = const TemporalValidator().validateBounds(
      DateTime(2026, 8, 2),
      DateTime(2026, 8, 1),
    );
    expect(report.hasCode(ValidationCodes.temporalNotUtc), isTrue);
    expect(report.hasCode(ValidationCodes.temporalRangeInvalid), isTrue);
  });

  test(
    'same meter and position cannot have overlapping confirmed installations',
    () {
      final first = installation(
        id: 'I-1',
        meter: 'M-1',
        position: 'SLOT-1',
        from: DateTime.utc(2026, 1, 1),
        to: DateTime.utc(2026, 8, 1),
        status: MeterInstallationStatus.inactive,
      );
      final second = installation(
        id: 'I-2',
        meter: 'M-1',
        position: 'SLOT-1',
        from: DateTime.utc(2026, 7, 1),
      );
      final report = const TemporalValidator().validateInstallations([
        first,
        second,
      ]);
      expect(report.hasCode(ValidationCodes.installationMeterOverlap), isTrue);
      expect(
        report.hasCode(ValidationCodes.installationPositionOverlap),
        isTrue,
      );
      expect(report.isValid, isFalse);
    },
  );

  test('half-open adjacent installations do not overlap', () {
    final first = installation(
      id: 'I-1',
      meter: 'M-1',
      from: DateTime.utc(2026, 1, 1),
      to: DateTime.utc(2026, 8, 1),
      status: MeterInstallationStatus.inactive,
    );
    final second = installation(
      id: 'I-2',
      meter: 'M-1',
      from: DateTime.utc(2026, 8, 1),
    );
    final report = const TemporalValidator().validateInstallations([
      first,
      second,
    ]);
    expect(report.isValid, isTrue, reason: report.issues.join('\n'));
  });
}
