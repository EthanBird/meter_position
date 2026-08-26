import 'time_range.dart';

enum IdentifierType {
  customerNumber,
  servicePointNumber,
  assetNumber,
  manufacturerSerial,
  communicationAddress,
  barcodePayload,
  enclosureCode,
  qrOpaqueId,
}

/// A namespaced business identifier. It intentionally remains distinct from
/// internal strong IDs.
final class ExternalIdentifier {
  ExternalIdentifier({
    required this.namespace,
    required this.sourceSystem,
    required this.type,
    required this.rawValue,
    required this.normalizedValue,
    required this.validity,
    this.checksumValid,
  }) {
    if (namespace.trim().isEmpty ||
        sourceSystem.trim().isEmpty ||
        rawValue.isEmpty ||
        normalizedValue.isEmpty) {
      throw const DomainInvariantViolation(
        'DOMAIN_EXTERNAL_IDENTIFIER_INVALID',
        'namespace, source and values must not be empty',
      );
    }
  }

  final String namespace;
  final String sourceSystem;
  final IdentifierType type;
  final String rawValue;
  final String normalizedValue;
  final bool? checksumValid;
  final TimeRange validity;
}
