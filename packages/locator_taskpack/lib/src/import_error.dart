/// Stable machine-readable failure codes for secure package ingestion.
///
/// Callers must branch on these values, never on localized [message] text.
enum PackageImportErrorCode {
  envelopeTooLarge('IMPORT_ENVELOPE_TOO_LARGE'),
  envelopeMalformed('IMPORT_ENVELOPE_MALFORMED'),
  unsupportedContainerVersion('IMPORT_CONTAINER_VERSION_UNSUPPORTED'),
  unsupportedPackageType('IMPORT_PACKAGE_TYPE_UNSUPPORTED'),
  unsupportedCryptoSuite('IMPORT_CRYPTO_SUITE_UNSUPPORTED'),
  wrongRecipient('IMPORT_RECIPIENT_MISMATCH'),
  untrustedSender('IMPORT_SENDER_UNTRUSTED'),
  signatureKeyUnauthorized('IMPORT_SIGNATURE_KEY_UNAUTHORIZED'),
  ciphertextSizeInvalid('IMPORT_CIPHERTEXT_SIZE_INVALID'),
  ciphertextSizeExceeded('IMPORT_CIPHERTEXT_SIZE_EXCEEDED'),
  ciphertextHashMismatch('IMPORT_CIPHERTEXT_HASH_MISMATCH'),
  signatureInvalid('IMPORT_SIGNATURE_INVALID'),
  decryptionFailed('IMPORT_DECRYPTION_FAILED'),
  manifestTooLarge('IMPORT_MANIFEST_TOO_LARGE'),
  manifestMalformed('IMPORT_MANIFEST_MALFORMED'),
  manifestInvalid('IMPORT_MANIFEST_INVALID'),
  unsupportedProtocolVersion('IMPORT_PROTOCOL_VERSION_UNSUPPORTED'),
  packageIdentityMismatch('IMPORT_PACKAGE_IDENTITY_MISMATCH'),
  unsafePath('IMPORT_ENTRY_PATH_UNSAFE'),
  duplicatePath('IMPORT_ENTRY_PATH_DUPLICATE'),
  symbolicLinkForbidden('IMPORT_ENTRY_SYMLINK_FORBIDDEN'),
  mediaTypeForbidden('IMPORT_ENTRY_MEDIA_TYPE_FORBIDDEN'),
  entryCountExceeded('IMPORT_ENTRY_COUNT_EXCEEDED'),
  entrySizeExceeded('IMPORT_ENTRY_SIZE_EXCEEDED'),
  totalSizeExceeded('IMPORT_TOTAL_SIZE_EXCEEDED'),
  compressionRatioExceeded('IMPORT_COMPRESSION_RATIO_EXCEEDED'),
  entryMetadataInvalid('IMPORT_ENTRY_METADATA_INVALID'),
  undeclaredEntry('IMPORT_ENTRY_UNDECLARED'),
  declaredEntryMissing('IMPORT_DECLARED_ENTRY_MISSING'),
  digestUnsupported('IMPORT_DIGEST_UNSUPPORTED'),
  contentHashMismatch('IMPORT_CONTENT_HASH_MISMATCH'),
  streamLengthMismatch('IMPORT_STREAM_LENGTH_MISMATCH'),
  stagingFailure('IMPORT_STAGING_FAILURE'),
  activationFailure('IMPORT_ACTIVATION_FAILURE'),
  activePackageConflict('IMPORT_ACTIVE_PACKAGE_CONFLICT'),
  sourceFailure('IMPORT_SOURCE_FAILURE'),
  cleanupFailure('IMPORT_CLEANUP_FAILURE');

  const PackageImportErrorCode(this.wireCode);

  final String wireCode;
}

enum PackageImportStage {
  envelope,
  ciphertext,
  authentication,
  manifest,
  entryInspection,
  staging,
  activation,
  cleanup,
}

final class PackageImportException implements Exception {
  const PackageImportException({
    required this.code,
    required this.stage,
    required this.message,
    this.path,
    this.cause,
    this.details = const <String>[],
  });

  final PackageImportErrorCode code;
  final PackageImportStage stage;
  final String message;
  final String? path;
  final Object? cause;
  final List<String> details;

  PackageImportException withSecondaryDetail(String detail) {
    return PackageImportException(
      code: code,
      stage: stage,
      message: message,
      path: path,
      cause: cause,
      details: <String>[...details, detail],
    );
  }

  @override
  String toString() {
    final String location = path == null ? '' : ' at $path';
    return '${code.wireCode} (${stage.name})$location: $message';
  }
}
