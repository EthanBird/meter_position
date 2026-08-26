import 'dart:convert';
import 'dart:typed_data';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_crypto/locator_crypto.dart';

import 'strict_json.dart';

enum SecurePackageType {
  task('TASK'),
  returnPackage('RETURN'),
  acknowledgement('ACK'),
  snapshot('SNAPSHOT');

  const SecurePackageType(this.wireName);

  final String wireName;

  static SecurePackageType fromWireName(String value) {
    return values.firstWhere(
      (SecurePackageType type) => type.wireName == value,
      orElse: () => throw FormatException('Unsupported package_type: $value'),
    );
  }
}

enum PackageRecipientType {
  device('DEVICE'),
  user('USER'),
  office('OFFICE'),
  service('SERVICE');

  const PackageRecipientType(this.wireName);

  final String wireName;

  static PackageRecipientType fromWireName(String value) {
    return values.firstWhere(
      (PackageRecipientType type) => type.wireName == value,
      orElse: () => throw FormatException('Unsupported recipient_type: $value'),
    );
  }
}

final class SecureContainerEnvelope {
  const SecureContainerEnvelope({
    required this.containerVersion,
    required this.packageId,
    required this.packageType,
    required this.packageRevision,
    required this.senderId,
    required this.recipientType,
    required this.recipientId,
    required this.createdAt,
    required this.keyId,
    required this.cryptoSuite,
    required this.nonce,
    required this.ciphertextDigest,
    required this.signatureKeyId,
  });

  final WireVersion containerVersion;
  final String packageId;
  final SecurePackageType packageType;
  final int packageRevision;
  final String senderId;
  final PackageRecipientType recipientType;
  final String recipientId;
  final DateTime createdAt;
  final String keyId;
  final String cryptoSuite;
  final String nonce;
  final DigestValue ciphertextDigest;
  final String signatureKeyId;
}

abstract interface class SecureEnvelopeParser {
  SecureContainerEnvelope parse(List<int> utf8Bytes);
}

abstract interface class SecureEnvelopeCanonicalizer {
  Uint8List canonicalize(SecureContainerEnvelope envelope);
}

/// V1 canonical JSON encoder used as a cryptographic input.
///
/// Keys are emitted in lexical order, no insignificant whitespace is included,
/// UTC is normalized to ISO-8601 `Z`, and the nested digest object uses a fixed
/// key order. V1 parsing rejects unknown envelope fields so no unsigned
/// extension can be dropped during canonicalization.
final class CanonicalJsonSecureEnvelopeEncoder
    implements SecureEnvelopeCanonicalizer {
  const CanonicalJsonSecureEnvelopeEncoder();

  @override
  Uint8List canonicalize(SecureContainerEnvelope envelope) {
    final Map<String, Object?> canonical = <String, Object?>{
      'ciphertext_digest': <String, Object?>{
        'algorithm': envelope.ciphertextDigest.algorithm.wireName,
        'value': envelope.ciphertextDigest.hexValue,
      },
      'container_version': envelope.containerVersion.toString(),
      'created_at': envelope.createdAt.toUtc().toIso8601String(),
      'crypto_suite': envelope.cryptoSuite,
      'key_id': envelope.keyId,
      'nonce': envelope.nonce,
      'package_id': envelope.packageId,
      'package_revision': envelope.packageRevision,
      'package_type': envelope.packageType.wireName,
      'recipient_id': envelope.recipientId,
      'recipient_type': envelope.recipientType.wireName,
      'sender_id': envelope.senderId,
      'signature_key_id': envelope.signatureKeyId,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(canonical)));
  }
}

/// Strict parser for the public `envelope.json` document.
///
/// Signature verification and decryption are intentionally outside this
/// parser. Parsing an envelope never makes it trusted.
final class JsonSecureEnvelopeParser implements SecureEnvelopeParser {
  const JsonSecureEnvelopeParser();

  @override
  SecureContainerEnvelope parse(List<int> utf8Bytes) {
    final String source = utf8.decode(utf8Bytes);
    final Object? decoded = StrictJsonDecoder.decode(source);
    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException('Envelope must be a JSON object.');
    }
    final Map<String, Object?> json = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in decoded.entries) {
      if (entry.key is! String) {
        throw const FormatException('Envelope keys must be strings.');
      }
      json[entry.key as String] = entry.value;
    }
    final List<String> unknownKeys = json.keys
        .where((String key) => !_v1EnvelopeKeys.contains(key))
        .toList(growable: false);
    if (unknownKeys.isNotEmpty) {
      throw FormatException(
        'Unknown V1 envelope fields: ${unknownKeys.join(', ')}.',
      );
    }

    final WireVersion containerVersion = WireVersion.parse(
      _requiredString(json, 'container_version'),
      path: r'$.container_version',
    );
    final String packageId = _identifier(json, 'package_id');
    final SecurePackageType packageType = SecurePackageType.fromWireName(
      _requiredString(json, 'package_type'),
    );
    final int packageRevision = _requiredInt(json, 'package_revision');
    if (packageRevision < 1) {
      throw const FormatException('package_revision must be positive.');
    }
    final String senderId = _identifier(json, 'sender_id');
    final PackageRecipientType recipientType =
        PackageRecipientType.fromWireName(
          _requiredString(json, 'recipient_type'),
        );
    final String recipientId = _identifier(json, 'recipient_id');
    final String createdAtText = _requiredString(json, 'created_at');
    if (!createdAtText.endsWith('Z')) {
      throw const FormatException('created_at must use canonical UTC with Z.');
    }
    final DateTime createdAt = DateTime.parse(createdAtText);
    if (!createdAt.isUtc) {
      throw const FormatException('created_at must be UTC.');
    }
    final String keyId = _identifier(json, 'key_id');
    final String cryptoSuite = _requiredString(json, 'crypto_suite');
    if (cryptoSuite.length > 64) {
      throw const FormatException('crypto_suite exceeds 64 characters.');
    }
    final String nonce = _requiredString(json, 'nonce');
    if (nonce.length < 16 || nonce.length > 256) {
      throw const FormatException('nonce length is outside protocol bounds.');
    }
    final DigestValue ciphertextDigest = DigestValue.fromJson(
      json['ciphertext_digest'],
    );
    final String signatureKeyId = _identifier(json, 'signature_key_id');

    return SecureContainerEnvelope(
      containerVersion: containerVersion,
      packageId: packageId,
      packageType: packageType,
      packageRevision: packageRevision,
      senderId: senderId,
      recipientType: recipientType,
      recipientId: recipientId,
      createdAt: createdAt,
      keyId: keyId,
      cryptoSuite: cryptoSuite,
      nonce: nonce,
      ciphertextDigest: ciphertextDigest,
      signatureKeyId: signatureKeyId,
    );
  }

  static String _identifier(Map<String, Object?> json, String key) {
    final String value = _requiredString(json, key);
    if (value.length > 128 ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$').hasMatch(value)) {
      throw FormatException('$key is not a valid protocol identifier.');
    }
    return value;
  }

  static int _requiredInt(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! int) {
      throw FormatException('$key must be an integer.');
    }
    return value;
  }

  static String _requiredString(Map<String, Object?> json, String key) {
    final Object? value = json[key];
    if (value is! String || value.isEmpty || value.trim() != value) {
      throw FormatException('$key must be a non-blank string.');
    }
    return value;
  }
}

const Set<String> _v1EnvelopeKeys = <String>{
  'container_version',
  'package_id',
  'package_type',
  'package_revision',
  'sender_id',
  'recipient_type',
  'recipient_id',
  'created_at',
  'key_id',
  'crypto_suite',
  'nonce',
  'ciphertext_digest',
  'signature_key_id',
};
