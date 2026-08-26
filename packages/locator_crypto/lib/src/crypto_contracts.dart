import 'dart:typed_data';

enum DigestAlgorithm {
  sha256(wireName: 'SHA-256', digestBytes: 32),
  sm3(wireName: 'SM3', digestBytes: 32);

  const DigestAlgorithm({required this.wireName, required this.digestBytes});

  final String wireName;
  final int digestBytes;

  static DigestAlgorithm fromWireName(String value) {
    return values.firstWhere(
      (algorithm) => algorithm.wireName == value,
      orElse: () =>
          throw FormatException('Unsupported digest algorithm: $value'),
    );
  }
}

final class DigestValue {
  DigestValue({required this.algorithm, required String hexValue})
    : hexValue = _validateHex(algorithm, hexValue);

  factory DigestValue.fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Digest must be an object.');
    }
    final algorithm = json['algorithm'];
    final value = json['value'];
    if (algorithm is! String || value is! String) {
      throw const FormatException('Digest algorithm and value are required.');
    }
    return DigestValue(
      algorithm: DigestAlgorithm.fromWireName(algorithm),
      hexValue: value,
    );
  }

  final DigestAlgorithm algorithm;
  final String hexValue;

  Map<String, Object?> toJson() => <String, Object?>{
    'algorithm': algorithm.wireName,
    'value': hexValue,
  };

  static String _validateHex(DigestAlgorithm algorithm, String value) {
    final expectedLength = algorithm.digestBytes * 2;
    if (value.length != expectedLength ||
        !RegExp(r'^[0-9a-f]+$').hasMatch(value)) {
      throw FormatException(
        '${algorithm.wireName} digest must be $expectedLength lowercase '
        'hex characters.',
      );
    }
    return value;
  }

  @override
  bool operator ==(Object other) {
    return other is DigestValue &&
        other.algorithm == algorithm &&
        other.hexValue == hexValue;
  }

  @override
  int get hashCode => Object.hash(algorithm, hexValue);

  @override
  String toString() => '${algorithm.wireName}:$hexValue';
}

final class RecipientKey {
  RecipientKey({
    required String keyId,
    required String suiteId,
    required Uint8List encodedPublicKey,
  }) : keyId = _validatedToken(keyId, 'keyId'),
       suiteId = _validatedToken(suiteId, 'suiteId', maxLength: 64),
       encodedPublicKey = Uint8List.fromList(
         encodedPublicKey,
       ).asUnmodifiableView() {
    if (this.encodedPublicKey.isEmpty) {
      throw ArgumentError.value(
        encodedPublicKey,
        'encodedPublicKey',
        'Public key encoding must not be empty.',
      );
    }
  }

  final String keyId;
  final String suiteId;
  final Uint8List encodedPublicKey;
}

final class EncryptedPayload {
  EncryptedPayload({
    required String suiteId,
    required String recipientKeyId,
    required Uint8List nonce,
    required Uint8List wrappedContentKey,
    required Uint8List ciphertext,
    required this.ciphertextDigest,
  }) : suiteId = _validatedToken(suiteId, 'suiteId', maxLength: 64),
       recipientKeyId = _validatedToken(recipientKeyId, 'recipientKeyId'),
       nonce = Uint8List.fromList(nonce).asUnmodifiableView(),
       wrappedContentKey = Uint8List.fromList(
         wrappedContentKey,
       ).asUnmodifiableView(),
       ciphertext = Uint8List.fromList(ciphertext).asUnmodifiableView() {
    if (this.nonce.length < 12 || this.nonce.length > 64) {
      throw ArgumentError.value(
        nonce.length,
        'nonce',
        'Nonce must contain between 12 and 64 bytes; providers may be stricter.',
      );
    }
    if (this.wrappedContentKey.isEmpty) {
      throw ArgumentError.value(
        wrappedContentKey,
        'wrappedContentKey',
        'Wrapped content key must not be empty.',
      );
    }
    if (this.ciphertext.isEmpty) {
      throw ArgumentError.value(
        ciphertext,
        'ciphertext',
        'Ciphertext must not be empty.',
      );
    }
  }

  final String suiteId;
  final String recipientKeyId;
  final Uint8List nonce;
  final Uint8List wrappedContentKey;
  final Uint8List ciphertext;
  final DigestValue ciphertextDigest;
}

final class SignatureValue {
  SignatureValue({
    required String suiteId,
    required String keyId,
    required Uint8List bytes,
  }) : suiteId = _validatedToken(suiteId, 'suiteId', maxLength: 64),
       keyId = _validatedToken(keyId, 'keyId'),
       bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    if (this.bytes.isEmpty) {
      throw ArgumentError.value(
        bytes,
        'bytes',
        'Signature bytes must not be empty.',
      );
    }
  }

  final String suiteId;
  final String keyId;
  final Uint8List bytes;
}

/// Platform-neutral contract only.
///
/// Android Keystore, Windows certificate/DPAPI and approved national
/// cryptography implementations live behind this interface. No private key is
/// exposed to Dart.
abstract interface class CryptoProvider {
  Future<EncryptedPayload> encryptForRecipient(
    Uint8List plaintext,
    RecipientKey recipient,
  );

  Future<Uint8List> decryptForLocalDevice(EncryptedPayload payload);

  Future<SignatureValue> sign(Uint8List canonicalMessage);

  Future<bool> verify(
    Uint8List canonicalMessage,
    SignatureValue signature,
    RecipientKey verificationKey,
  );

  Future<DigestValue> digest(
    Stream<List<int>> input,
    DigestAlgorithm algorithm,
  );
}

String _validatedToken(String value, String name, {int maxLength = 128}) {
  if (value.isEmpty || value.trim() != value || value.length > maxLength) {
    throw ArgumentError.value(
      value,
      name,
      'Must be non-blank, trimmed, and at most $maxLength characters.',
    );
  }
  return value;
}
