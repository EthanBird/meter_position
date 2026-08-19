import 'package:locator_domain/locator_domain.dart';
import 'package:test/test.dart';

DateTime utc(int day, [int hour = 0]) => DateTime.utc(2026, 8, day, hour);

void main() {
  group('TimeRange', () {
    test('uses half-open containment', () {
      final range = TimeRange(from: utc(1), to: utc(2));
      expect(range.contains(utc(1)), isTrue);
      expect(range.contains(utc(2)), isFalse);
    });

    test('adjacent ranges do not overlap', () {
      final left = TimeRange(from: utc(1), to: utc(2));
      final right = TimeRange(from: utc(2), to: utc(3));
      expect(left.overlaps(right), isFalse);
      expect(left.intersection(right), isNull);
    });

    test('open ranges overlap and produce an intersection', () {
      final open = TimeRange(from: utc(1));
      final bounded = TimeRange(from: utc(2), to: utc(3));
      expect(open.intersection(bounded), bounded);
    });

    test('rejects local and reversed times', () {
      expect(
        () => TimeRange(from: DateTime(2026, 8, 1)),
        throwsA(isA<DomainInvariantViolation>()),
      );
      expect(
        () => TimeRange(from: utc(2), to: utc(1)),
        throwsA(isA<DomainInvariantViolation>()),
      );
    });
  });
}
