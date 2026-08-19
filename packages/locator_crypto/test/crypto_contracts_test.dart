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

  test('key and signature value objects reject blank or empty material', () {
    expect(
      () => RecipientKey(
        keyId: '',
        suiteId: 'suite-1',
        encodedPublicKey: Uint8List.fromList(<int>[1]),
      ),
      throwsArgumentError,
    );
    expect(
      () => RecipientKey(
        keyId: 'key-1',
        suiteId: ' ',
        encodedPublicKey: Uint8List.fromList(<int>[1]),
      ),
      throwsArgumentError,
    );
    expect(
      () => RecipientKey(
        keyId: 'key-1',
        suiteId: 'suite-1',
        encodedPublicKey: Uint8List(0),
      ),
      throwsArgumentError,
    );
    expect(
      () => SignatureValue(
        suiteId: 'suite-1',
        keyId: 'key-1',
        bytes: Uint8List(0),
      ),
      throwsArgumentError,
    );
  });

  test('encrypted payload validates nonce and non-empty components', () {
    EncryptedPayload create({
      int nonceLength = 12,
      List<int> wrappedContentKey = const <int>[1],
      List<int> ciphertext = const <int>[2],
    }) {
      return EncryptedPayload(
        suiteId: 'suite-1',
        recipientKeyId: 'key-1',
        nonce: Uint8List(nonceLength),
        wrappedContentKey: Uint8List.fromList(wrappedContentKey),
        ciphertext: Uint8List.fromList(ciphertext),
        ciphertextDigest: DigestValue(
          algorithm: DigestAlgorithm.sha256,
          hexValue: List<String>.filled(32, 'ab').join(),
        ),
      );
    }

    expect(() => create(nonceLength: 11), throwsArgumentError);
    expect(() => create(nonceLength: 65), throwsArgumentError);
    expect(() => create(wrappedContentKey: const <int>[]), throwsArgumentError);
    expect(() => create(ciphertext: const <int>[]), throwsArgumentError);
    expect(create(), isA<EncryptedPayload>());
  });

  test('constant-time digest comparison includes algorithm and value', () {
    final sha = DigestValue(
      algorithm: DigestAlgorithm.sha256,
      hexValue: List<String>.filled(32, 'ab').join(),
    );
    final same = DigestValue(
      algorithm: DigestAlgorithm.sha256,
      hexValue: List<String>.filled(32, 'ab').join(),
    );
    final differentValue = DigestValue(
      algorithm: DigestAlgorithm.sha256,
      hexValue: List<String>.filled(32, 'cd').join(),
    );
    final differentAlgorithm = DigestValue(
      algorithm: DigestAlgorithm.sm3,
      hexValue: List<String>.filled(32, 'ab').join(),
    );

    expect(constantTimeDigestEquals(sha, same), isTrue);
    expect(constantTimeDigestEquals(sha, differentValue), isFalse);
    expect(constantTimeDigestEquals(sha, differentAlgorithm), isFalse);
  });
}
