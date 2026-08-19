import 'json_support.dart';

/// Numeric protocol/schema version with either two or three components.
final class WireVersion implements Comparable<WireVersion> {
  WireVersion(this.major, this.minor, [this.patch]) {
    if (major < 0 || minor < 0 || (patch != null && patch! < 0)) {
      contractFormatError(
        r'$.version',
        'version components must be non-negative',
      );
    }
  }

  factory WireVersion.parse(String input, {String path = r'$.version'}) {
    final match = RegExp(
      r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$',
    ).firstMatch(input);
    if (match == null)
      contractFormatError(path, 'expected major.minor or major.minor.patch');
    return WireVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      match.group(3) == null ? null : int.parse(match.group(3)!),
    );
  }

  final int major;
  final int minor;
  final int? patch;

  bool isSameMajor(WireVersion other) => major == other.major;

  bool operator <(WireVersion other) => compareTo(other) < 0;

  bool operator <=(WireVersion other) => compareTo(other) <= 0;

  bool operator >(WireVersion other) => compareTo(other) > 0;

  bool operator >=(WireVersion other) => compareTo(other) >= 0;

  String toJson() => toString();

  @override
  int compareTo(WireVersion other) {
    final majorOrder = major.compareTo(other.major);
    if (majorOrder != 0) return majorOrder;
    final minorOrder = minor.compareTo(other.minor);
    if (minorOrder != 0) return minorOrder;
    return (patch ?? 0).compareTo(other.patch ?? 0);
  }

  @override
  bool operator ==(Object other) =>
      other is WireVersion &&
      other.major == major &&
      other.minor == minor &&
      (other.patch ?? 0) == (patch ?? 0);

  @override
  int get hashCode => Object.hash(major, minor, patch ?? 0);

  @override
  String toString() => patch == null ? '$major.$minor' : '$major.$minor.$patch';
}
