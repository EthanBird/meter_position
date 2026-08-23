import 'dart:convert';

/// Strict JSON decoding helpers for security-sensitive protocol inputs.
///
/// Dart's standard [jsonDecode] accepts duplicate object keys and keeps the
/// last value. That behavior is unsafe at trust boundaries because different
/// implementations can validate and persist different values. This decoder
/// rejects duplicate keys in every nested object before delegating syntax and
/// value decoding to the SDK JSON implementation.
final class StrictJsonDecoder {
  const StrictJsonDecoder._();

  static Object? decode(
    String source, {
    int? maxNestingDepth,
    int? maxStringLength,
  }) {
    if (maxNestingDepth != null && maxNestingDepth < 1) {
      throw ArgumentError.value(
        maxNestingDepth,
        'maxNestingDepth',
        'must be positive',
      );
    }
    if (maxStringLength != null && maxStringLength < 1) {
      throw ArgumentError.value(
        maxStringLength,
        'maxStringLength',
        'must be positive',
      );
    }
    _rejectDuplicateObjectKeys(
      source,
      maxNestingDepth: maxNestingDepth,
      maxStringLength: maxStringLength,
    );
    return jsonDecode(source);
  }
}

void _rejectDuplicateObjectKeys(
  String source, {
  required int? maxNestingDepth,
  required int? maxStringLength,
}) {
  final List<_JsonContainerScanFrame> stack = <_JsonContainerScanFrame>[];
  var index = 0;
  while (index < source.length) {
    final int codeUnit = source.codeUnitAt(index);
    if (_isJsonWhitespace(codeUnit)) {
      index += 1;
      continue;
    }
    if (codeUnit == 0x22) {
      final int end = _jsonStringEnd(source, index);
      final _JsonContainerScanFrame? current = stack.isEmpty
          ? null
          : stack.last;
      String? decodedString;
      if (maxStringLength != null ||
          (current is _JsonObjectScanFrame && current.expectingKey)) {
        final Object? decoded = jsonDecode(source.substring(index, end));
        if (decoded is! String) {
          throw const FormatException('JSON string could not be decoded.');
        }
        decodedString = decoded;
        if (maxStringLength != null && decodedString.length > maxStringLength) {
          throw FormatException(
            'JSON string length ${decodedString.length} exceeds '
            '$maxStringLength.',
          );
        }
      }
      if (current is _JsonObjectScanFrame && current.expectingKey) {
        var next = end;
        while (next < source.length &&
            _isJsonWhitespace(source.codeUnitAt(next))) {
          next += 1;
        }
        if (next < source.length && source.codeUnitAt(next) == 0x3a) {
          final String decodedKey = decodedString!;
          if (!current.keys.add(decodedKey)) {
            throw FormatException('Duplicate JSON object key: $decodedKey.');
          }
          current.expectingKey = false;
        }
      }
      index = end;
      continue;
    }
    if (codeUnit == 0x7b) {
      stack.add(_JsonObjectScanFrame());
      _enforceDepth(stack.length, maxNestingDepth);
    } else if (codeUnit == 0x5b) {
      stack.add(const _JsonArrayScanFrame());
      _enforceDepth(stack.length, maxNestingDepth);
    } else if (codeUnit == 0x7d) {
      if (stack.isEmpty || stack.last is! _JsonObjectScanFrame) {
        throw const FormatException('Mismatched JSON object delimiter.');
      }
      stack.removeLast();
    } else if (codeUnit == 0x5d) {
      if (stack.isEmpty || stack.last is! _JsonArrayScanFrame) {
        throw const FormatException('Mismatched JSON array delimiter.');
      }
      stack.removeLast();
    } else if (codeUnit == 0x2c &&
        stack.isNotEmpty &&
        stack.last is _JsonObjectScanFrame) {
      (stack.last as _JsonObjectScanFrame).expectingKey = true;
    }
    index += 1;
  }
  if (stack.isNotEmpty) {
    throw const FormatException('Unterminated JSON container.');
  }
}

void _enforceDepth(int depth, int? maximum) {
  if (maximum != null && depth > maximum) {
    throw FormatException('JSON nesting depth $depth exceeds $maximum.');
  }
}

int _jsonStringEnd(String source, int start) {
  var index = start + 1;
  while (index < source.length) {
    final int codeUnit = source.codeUnitAt(index);
    if (codeUnit == 0x22) {
      return index + 1;
    }
    if (codeUnit == 0x5c) {
      index += 1;
      if (index >= source.length) {
        break;
      }
      if (source.codeUnitAt(index) == 0x75) {
        if (index + 4 >= source.length) {
          break;
        }
        index += 5;
        continue;
      }
    }
    index += 1;
  }
  throw const FormatException('Unterminated JSON string.');
}

bool _isJsonWhitespace(int codeUnit) =>
    codeUnit == 0x20 ||
    codeUnit == 0x09 ||
    codeUnit == 0x0a ||
    codeUnit == 0x0d;

sealed class _JsonContainerScanFrame {
  const _JsonContainerScanFrame();
}

final class _JsonObjectScanFrame extends _JsonContainerScanFrame {
  _JsonObjectScanFrame();

  final Set<String> keys = <String>{};
  bool expectingKey = true;
}

final class _JsonArrayScanFrame extends _JsonContainerScanFrame {
  const _JsonArrayScanFrame();
}
