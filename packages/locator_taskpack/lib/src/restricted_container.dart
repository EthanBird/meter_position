import 'dart:convert';
import 'dart:typed_data';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_crypto/locator_crypto.dart';

import 'import_error.dart';
import 'package_safety.dart';
import 'secure_envelope.dart';

const String packageSignatureDomainSeparator =
    'METER_POSITION_SECURE_CONTAINER_SIGNATURE_V1\u0000';
const String packageAeadDomainSeparator =
    'METER_POSITION_SECURE_CONTAINER_AEAD_AAD_V1\u0000';
const String packageAuthenticatedIdentityDomainSeparator =
    'METER_POSITION_SECURE_CONTAINER_AUTHENTICATED_IDENTITY_V1\u0000';

/// Repeatable view of the outer secure container.
///
/// Each `open*` method must return a fresh, single-subscription stream. The
/// pipeline hashes ciphertext once and the authenticated opener may read it a
/// second time for signature verification/decryption. Implementations must not
/// extract archive paths directly into their final destination.
abstract interface class SecureContainerSource {
  Stream<List<int>> openEnvelopeBytes();

  Stream<List<int>> openCiphertextBytes();

  Future<Uint8List> readSignatureBytes({required int maxBytes});

  Future<void> close();
}

/// Immutable authenticated-opening inputs constructed by the ingestion core.
///
/// The signature preimage is exactly:
///
/// `UTF8(signature-domain) || canonical-envelope || UTF8(digest-algorithm ':' digest-hex)`
///
/// AEAD associated data is exactly:
///
/// `UTF8(aead-domain) || canonical-envelope`
///
/// The stable identity preimage persisted for idempotence is exactly:
///
/// `UTF8(identity-domain) || canonical-envelope || UTF8(digest-algorithm ':' digest-hex)`
///
/// An opener must verify [signaturePreimage] with the authorized signing key,
/// decrypt with [aeadAssociatedData], and read ciphertext only through
/// [openCiphertextBytes] so the second read is subject to the same hard limit.
final class AuthenticatedPackageContext {
  AuthenticatedPackageContext({
    required this.envelope,
    required Uint8List canonicalEnvelopeBytes,
    required this.verifiedCiphertextDigest,
    required this.maxCiphertextBytes,
    required this.maxSignatureBytes,
    required this.payloadSafetyLimits,
  }) : canonicalEnvelopeBytes = Uint8List.fromList(
         canonicalEnvelopeBytes,
       ).asUnmodifiableView(),
       signaturePreimage = _signaturePreimage(
         canonicalEnvelopeBytes,
         verifiedCiphertextDigest,
       ),
       aeadAssociatedData = _aeadAssociatedData(canonicalEnvelopeBytes),
       authenticatedIdentityPreimage = _authenticatedIdentityPreimage(
         canonicalEnvelopeBytes,
         verifiedCiphertextDigest,
       ) {
    if (this.canonicalEnvelopeBytes.isEmpty) {
      throw ArgumentError.value(
        canonicalEnvelopeBytes,
        'canonicalEnvelopeBytes',
        'Canonical envelope must not be empty.',
      );
    }
    if (!constantTimeDigestEquals(
      envelope.ciphertextDigest,
      verifiedCiphertextDigest,
    )) {
      throw ArgumentError.value(
        verifiedCiphertextDigest,
        'verifiedCiphertextDigest',
        'Verified digest must match the envelope digest.',
      );
    }
    if (maxCiphertextBytes < 1 || maxSignatureBytes < 1) {
      throw ArgumentError('Authenticated package limits must be positive.');
    }
  }

  final SecureContainerEnvelope envelope;
  final Uint8List canonicalEnvelopeBytes;
  final DigestValue verifiedCiphertextDigest;
  final int maxCiphertextBytes;
  final int maxSignatureBytes;
  final PackageSafetyLimits payloadSafetyLimits;
  final Uint8List signaturePreimage;
  final Uint8List aeadAssociatedData;
  final Uint8List authenticatedIdentityPreimage;

  Stream<List<int>> openCiphertextBytes(SecureContainerSource source) {
    return limitCiphertextByteStream(
      source.openCiphertextBytes(),
      maxBytes: maxCiphertextBytes,
    );
  }

  static Uint8List _signaturePreimage(
    Uint8List canonicalEnvelope,
    DigestValue digest,
  ) {
    return _joinBytes(<List<int>>[
      utf8.encode(packageSignatureDomainSeparator),
      canonicalEnvelope,
      utf8.encode('${digest.algorithm.wireName}:${digest.hexValue}'),
    ]);
  }

  static Uint8List _aeadAssociatedData(Uint8List canonicalEnvelope) {
    return _joinBytes(<List<int>>[
      utf8.encode(packageAeadDomainSeparator),
      canonicalEnvelope,
    ]);
  }

  static Uint8List _authenticatedIdentityPreimage(
    Uint8List canonicalEnvelope,
    DigestValue digest,
  ) {
    return _joinBytes(<List<int>>[
      utf8.encode(packageAuthenticatedIdentityDomainSeparator),
      canonicalEnvelope,
      utf8.encode('${digest.algorithm.wireName}:${digest.hexValue}'),
    ]);
  }

  static Uint8List _joinBytes(Iterable<List<int>> parts) {
    final BytesBuilder builder = BytesBuilder();
    for (final List<int> part in parts) {
      builder.add(part);
    }
    return builder.takeBytes().asUnmodifiableView();
  }
}

/// Applies the local ciphertext hard limit without buffering the stream.
Stream<List<int>> limitCiphertextByteStream(
  Stream<List<int>> input, {
  required int maxBytes,
}) async* {
  if (maxBytes < 1) {
    throw ArgumentError.value(maxBytes, 'maxBytes', 'Must be positive.');
  }
  var observedBytes = 0;
  await for (final List<int> chunk in input) {
    if (chunk.any((int byte) => byte < 0 || byte > 255)) {
      throw const PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.ciphertext,
        message: 'Ciphertext stream emitted values outside the byte range.',
        path: 'payload.enc',
      );
    }
    observedBytes += chunk.length;
    if (observedBytes > maxBytes) {
      throw const PackageImportException(
        code: PackageImportErrorCode.ciphertextSizeExceeded,
        stage: PackageImportStage.ciphertext,
        message: 'Ciphertext exceeds the local byte limit.',
        path: 'payload.enc',
      );
    }
    yield Uint8List.fromList(chunk);
  }
  if (observedBytes == 0) {
    throw const PackageImportException(
      code: PackageImportErrorCode.ciphertextSizeInvalid,
      stage: PackageImportStage.ciphertext,
      message: 'Ciphertext must not be empty.',
      path: 'payload.enc',
    );
  }
}

/// One decrypted payload entry whose content can be opened exactly once.
final class RestrictedContainerEntry {
  RestrictedContainerEntry({
    required this.metadata,
    required Stream<List<int>> Function() openContent,
  }) : _openContent = openContent;

  final ArchiveEntryMetadata metadata;
  final Stream<List<int>> Function() _openContent;
  bool _opened = false;

  Stream<List<int>> openContent() {
    if (_opened) {
      throw StateError('Container entry content may only be opened once.');
    }
    _opened = true;
    return _openContent();
  }
}

/// Restricted, authenticated and decrypted payload view.
///
/// The manifest is kept outside [entries] so it can be bounded and parsed
/// before any content is written to staging. Entry objects contain metadata and
/// lazy streams only; enumerating [entries] must not inflate file contents.
/// Implementations must reject links while reading archive headers and enforce
/// [AuthenticatedPackageContext.payloadSafetyLimits] during streaming
/// decompression, before allocation or extraction. Header-declared sizes are
/// not permission to allocate that amount eagerly.
abstract interface class RestrictedPackagePayload {
  Stream<List<int>> openManifestBytes();

  Stream<RestrictedContainerEntry> entries();

  Future<void> close();
}

/// Security boundary implemented by approved platform/infrastructure code.
///
/// A successful result means the signature was verified against trusted key
/// material and the ciphertext was decrypted through an approved provider.
/// This package supplies no default implementation and therefore makes no
/// claim that arbitrary ZIP/archive input is authenticated or confidential.
abstract interface class AuthenticatedPayloadOpener {
  Future<RestrictedPackagePayload> verifyAndOpen({
    required SecureContainerSource source,
    required AuthenticatedPackageContext context,
  });
}

/// Normalized manifest fields needed by the staging pipeline.
final class ParsedPackageManifest {
  ParsedPackageManifest({
    required this.packageId,
    required this.packageRevision,
    required this.protocolVersion,
    required this.schemaVersion,
    required Iterable<ManifestFile> files,
    required this.contract,
  }) : files = List<ManifestFile>.unmodifiable(files);

  final String packageId;
  final int packageRevision;
  final WireVersion protocolVersion;
  final WireVersion schemaVersion;
  final List<ManifestFile> files;

  /// Parsed `TaskPackageManifest` or `ReturnPackageManifest` for downstream
  /// adapters. The ingestion core never uses runtime reflection on this value.
  final Object contract;
}

abstract interface class PackageManifestParser {
  ParsedPackageManifest parse(
    SecurePackageType packageType,
    List<int> utf8Bytes,
  );
}
