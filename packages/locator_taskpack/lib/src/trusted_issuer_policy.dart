/// Explicit sender-to-signing-key authorization policy.
///
/// Trust is never inferred from a syntactically valid `sender_id` or from a key
/// that merely exists in a keystore. A sender must be present in this map and
/// the exact `signature_key_id` must be authorized for that sender.
final class TrustedIssuerPolicy {
  TrustedIssuerPolicy(Map<String, Iterable<String>> signatureKeysBySender)
    : _signatureKeysBySender = _copyAndValidate(signatureKeysBySender);

  final Map<String, Set<String>> _signatureKeysBySender;

  bool trustsSender(String senderId) =>
      _signatureKeysBySender.containsKey(senderId);

  bool authorizes(String senderId, String signatureKeyId) =>
      _signatureKeysBySender[senderId]?.contains(signatureKeyId) ?? false;

  Set<String> signatureKeysFor(String senderId) =>
      _signatureKeysBySender[senderId] ?? const <String>{};

  static Map<String, Set<String>> _copyAndValidate(
    Map<String, Iterable<String>> input,
  ) {
    if (input.isEmpty) {
      throw ArgumentError.value(
        input,
        'signatureKeysBySender',
        'At least one trusted sender is required.',
      );
    }
    final Map<String, Set<String>> copy = <String, Set<String>>{};
    for (final MapEntry<String, Iterable<String>> entry in input.entries) {
      _validateIdentifier(entry.key, 'senderId');
      final Set<String> keys = Set<String>.unmodifiable(entry.value);
      if (keys.isEmpty) {
        throw ArgumentError.value(
          entry.value,
          'signatureKeys',
          'Each trusted sender must authorize at least one key.',
        );
      }
      for (final String key in keys) {
        _validateIdentifier(key, 'signatureKeyId');
      }
      copy[entry.key] = keys;
    }
    return Map<String, Set<String>>.unmodifiable(copy);
  }

  static void _validateIdentifier(String value, String name) {
    if (value.isEmpty ||
        value.trim() != value ||
        value.length > 128 ||
        !_identifierPattern.hasMatch(value)) {
      throw ArgumentError.value(value, name, 'Invalid protocol identifier.');
    }
  }
}

final RegExp _identifierPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$',
);
