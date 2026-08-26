import 'package:locator_taskpack/locator_taskpack.dart';
import 'package:test/test.dart';

void main() {
  test('decodes a JSON document without duplicate keys', () {
    final Object? decoded = StrictJsonDecoder.decode(
      '{"root":{"first":1,"second":[true,null]}}',
    );

    expect(decoded, isA<Map<Object?, Object?>>());
  });

  test('rejects duplicate keys at any object depth', () {
    expect(
      () =>
          StrictJsonDecoder.decode('{"root":{"escaped":1,"\\u0065scaped":2}}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects an unterminated container before standard decoding', () {
    expect(
      () => StrictJsonDecoder.decode('{"root":[1,2]'),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects input beyond configured nesting and string limits', () {
    expect(
      () => StrictJsonDecoder.decode(
        '{"root":{"nested":true}}',
        maxNestingDepth: 1,
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => StrictJsonDecoder.decode('{"root":"1234"}', maxStringLength: 3),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects invalid decoder limits before scanning input', () {
    expect(
      () => StrictJsonDecoder.decode('{}', maxNestingDepth: 0),
      throwsArgumentError,
    );
    expect(
      () => StrictJsonDecoder.decode('{}', maxStringLength: 0),
      throwsArgumentError,
    );
  });
}
