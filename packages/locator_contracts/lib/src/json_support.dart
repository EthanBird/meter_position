import 'dart:collection';

typedef JsonMap = Map<String, Object?>;

const String contractFormatInvalidCode = 'CONTRACT_FORMAT_INVALID';

Never contractFormatError(String path, String message) {
  throw FormatException('$contractFormatInvalidCode at $path: $message');
}

JsonMap jsonObject(Object? input, String path) {
  if (input is! Map<Object?, Object?>) {
    contractFormatError(path, 'expected JSON object');
  }
  final result = <String, Object?>{};
  for (final entry in input.entries) {
    if (entry.key is! String)
      contractFormatError(path, 'object key must be a string');
    result[entry.key as String] = entry.value;
  }
  return result;
}

String jsonString(JsonMap map, String key, String path) {
  final value = map[key];
  if (value is! String) contractFormatError('$path.$key', 'expected string');
  return value;
}

String? jsonNullableString(JsonMap map, String key, String path) {
  final value = map[key];
  if (value == null) return null;
  if (value is! String)
    contractFormatError('$path.$key', 'expected string or null');
  return value;
}

int jsonInt(JsonMap map, String key, String path) {
  final value = map[key];
  if (value is! int) contractFormatError('$path.$key', 'expected integer');
  return value;
}

int? jsonNullableInt(JsonMap map, String key, String path) {
  final value = map[key];
  if (value == null) return null;
  if (value is! int)
    contractFormatError('$path.$key', 'expected integer or null');
  return value;
}

double jsonDouble(JsonMap map, String key, String path) {
  final value = map[key];
  if (value is! num || !value.isFinite) {
    contractFormatError('$path.$key', 'expected finite number');
  }
  return value.toDouble();
}

DateTime jsonUtcDateTime(JsonMap map, String key, String path) {
  final raw = jsonString(map, key, path);
  final value = DateTime.tryParse(raw);
  if (value == null || !value.isUtc || !raw.endsWith('Z')) {
    contractFormatError(
      '$path.$key',
      'expected an RFC 3339 timestamp ending in Z',
    );
  }
  return value;
}

DateTime? jsonNullableUtcDateTime(JsonMap map, String key, String path) {
  final raw = jsonNullableString(map, key, path);
  if (raw == null) return null;
  final value = DateTime.tryParse(raw);
  if (value == null || !value.isUtc || !raw.endsWith('Z')) {
    contractFormatError(
      '$path.$key',
      'expected an RFC 3339 timestamp ending in Z or null',
    );
  }
  return value;
}

List<Object?> jsonList(JsonMap map, String key, String path) {
  final value = map[key];
  if (value is! List<Object?>)
    contractFormatError('$path.$key', 'expected array');
  return List<Object?>.of(value);
}

List<String> jsonStringList(JsonMap map, String key, String path) {
  final values = jsonList(map, key, path);
  return List<String>.unmodifiable(
    values.indexed.map((entry) {
      if (entry.$2 is! String) {
        contractFormatError('$path.$key[${entry.$1}]', 'expected string');
      }
      return entry.$2 as String;
    }),
  );
}

/// Recursively validates and freezes an arbitrary JSON value.
Object? freezeJson(Object? value, [String path = r'$']) {
  if (value == null || value is String || value is bool || value is int)
    return value;
  if (value is double) {
    if (!value.isFinite)
      contractFormatError(path, 'JSON number must be finite');
    return value;
  }
  if (value is num) {
    if (!value.isFinite)
      contractFormatError(path, 'JSON number must be finite');
    return value;
  }
  if (value is List<Object?>) {
    return List<Object?>.unmodifiable(
      value.indexed.map((entry) => freezeJson(entry.$2, '$path[${entry.$1}]')),
    );
  }
  if (value is Map<Object?, Object?>) {
    final frozen = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String)
        contractFormatError(path, 'JSON object key must be a string');
      final key = entry.key as String;
      frozen[key] = freezeJson(entry.value, '$path.$key');
    }
    return UnmodifiableMapView<String, Object?>(frozen);
  }
  contractFormatError(path, 'unsupported JSON value ${value.runtimeType}');
}

JsonMap freezeJsonObject(Object? value, [String path = r'$']) {
  final frozen = freezeJson(value, path);
  if (frozen is! Map<String, Object?>)
    contractFormatError(path, 'expected JSON object');
  return frozen;
}

String utcJson(DateTime value) {
  if (!value.isUtc)
    contractFormatError(r'$', 'cannot encode a non-UTC timestamp');
  final encoded = value.toIso8601String();
  return encoded.endsWith('.000Z')
      ? '${encoded.substring(0, encoded.length - 5)}Z'
      : encoded;
}
