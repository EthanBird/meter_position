import 'dart:convert';
import 'dart:typed_data';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_crypto/locator_crypto.dart';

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
    _rejectDuplicateObjectKeys(source);
    final Object? decoded = jsonDecode(source);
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

/// Rejects duplicate object keys before `jsonDecode` can overwrite them.
///
/// The scanner is deliberately independent of the envelope schema and checks
/// every JSON object, including the nested `ciphertext_digest` object. JSON
/// syntax and escape validity remain the responsibility of `jsonDecode`.
void _rejectDuplicateObjectKeys(String source) {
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
      if (current is _JsonObjectScanFrame && current.expectingKey) {
        var next = end;
        while (next < source.length &&
            _isJsonWhitespace(source.codeUnitAt(next))) {
          next += 1;
        }
        if (next < source.length && source.codeUnitAt(next) == 0x3a) {
          final Object? decodedKey = jsonDecode(source.substring(index, end));
          if (decodedKey is! String) {
            throw const FormatException('JSON object key must be a string.');
          }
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
    } else if (codeUnit == 0x5b) {
      stack.add(const _JsonArrayScanFrame());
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
