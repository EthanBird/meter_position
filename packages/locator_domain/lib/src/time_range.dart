/// Raised when code attempts to construct a domain value that violates a
/// business invariant.
final class DomainInvariantViolation implements Exception {
  const DomainInvariantViolation(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

void requireUtc(DateTime value, String fieldName) {
  if (!value.isUtc) {
    throw DomainInvariantViolation(
      'DOMAIN_TIME_NOT_UTC',
      '$fieldName must be UTC',
    );
  }
}

/// A half-open business validity interval `[from, to)`.
///
/// A null [to] denotes an open-ended interval. Zero-length ranges are invalid.
final class TimeRange {
  TimeRange({required this.from, this.to}) {
    requireUtc(from, 'from');
    if (to != null) {
      requireUtc(to!, 'to');
      if (!to!.isAfter(from)) {
        throw const DomainInvariantViolation(
          'DOMAIN_TIME_RANGE_INVALID',
          'to must be later than from',
        );
      }
    }
  }

  final DateTime from;
  final DateTime? to;

  bool contains(DateTime instant) {
    requireUtc(instant, 'instant');
    return !instant.isBefore(from) && (to == null || instant.isBefore(to!));
  }

  bool overlaps(TimeRange other) {
    final thisEndsAfterOtherStarts = to == null || to!.isAfter(other.from);
    final otherEndsAfterThisStarts =
        other.to == null || other.to!.isAfter(from);
    return thisEndsAfterOtherStarts && otherEndsAfterThisStarts;
  }

  TimeRange? intersection(TimeRange other) {
    if (!overlaps(other)) return null;
    final start = from.isAfter(other.from) ? from : other.from;
    final DateTime? end;
    if (to == null) {
      end = other.to;
    } else if (other.to == null) {
      end = to;
    } else {
      end = to!.isBefore(other.to!) ? to : other.to;
    }
    return TimeRange(from: start, to: end);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimeRange && other.from == from && other.to == to);

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() =>
      '[${from.toIso8601String()}, ${to?.toIso8601String() ?? '∞'})';
}
