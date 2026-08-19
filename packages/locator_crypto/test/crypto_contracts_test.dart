import 'dart:typed_data';

import 'package:locator_crypto/locator_crypto.dart';
import 'package:test/test.dart';

void main() {
  group('DigestValue', () {
    test('round-trips its wire representation', () {
      final lowercaseDigest = List<String>.filled(32, 'ab').join();
      final digest = DigestValue(
        algorithm: DigestAlgorithm.sha256,
        hexValue: lowercaseDigest,
      );

      expect(DigestValue.fromJson(digest.toJson()), digest);
      expect(digest.toString(), startsWith('SHA-256:'));
    });

    test('rejects uppercase and incorrect length', () {
      final uppercaseDigest = List<String>.filled(32, 'AB').join();
      expect(
        () => DigestValue(
          algorithm: DigestAlgorithm.sha256,
          hexValue: uppercaseDigest,
        ),
        throwsFormatException,
      );
      expect(
        () => DigestValue(algorithm: DigestAlgorithm.sm3, hexValue: 'ab'),
        throwsFormatException,
      );
    });

    test('rejects unknown algorithms', () {
      final digest = List<String>.filled(32, 'ab').join();
      expect(
        () => DigestValue.fromJson(<String, Object?>{
          'algorithm': 'UNKNOWN',
          'value': digest,
        }),
        throwsFormatException,
      );
    });
  });

  test('key bytes are copied and exposed read-only', () {
    final source = Uint8List.fromList(<int>[1, 2, 3]);
    final key = RecipientKey(
      keyId: 'key-1',
      suiteId: 'suite-1',
      encodedPublicKey: source,
    );

    source[0] = 9;
    expect(key.encodedPublicKey, <int>[1, 2, 3]);
    expect(() => key.encodedPublicKey[0] = 7, throwsUnsupportedError);
  });
}
