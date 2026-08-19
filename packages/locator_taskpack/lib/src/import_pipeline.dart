import 'dart:async';
import 'dart:typed_data';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_crypto/locator_crypto.dart';

import 'import_error.dart';
import 'package_safety.dart';
import 'restricted_container.dart';
import 'secure_envelope.dart';
import 'staging.dart';
import 'trusted_issuer_policy.dart';

final class PackageImportPolicy {
  PackageImportPolicy({
    required this.expectedRecipientType,
    required this.expectedRecipientId,
    required Iterable<SecurePackageType> allowedPackageTypes,
    required Iterable<String> allowedCryptoSuites,
    required this.trustedIssuers,
    required this.safetyLimits,
    this.supportedContainerMajor = 1,
    this.supportedProtocolMajor = 1,
    this.supportedSchemaMajor = 1,
    this.maxEnvelopeBytes = 65536,
    this.maxManifestBytes = 2097152,
    this.maxSignatureBytes = 65536,
    this.maxCiphertextBytes = 2147483648,
  }) : allowedPackageTypes = Set<SecurePackageType>.unmodifiable(
         allowedPackageTypes,
       ),
       allowedCryptoSuites = Set<String>.unmodifiable(allowedCryptoSuites) {
    if (expectedRecipientId.isEmpty ||
        expectedRecipientId.trim() != expectedRecipientId ||
        this.allowedPackageTypes.isEmpty ||
        this.allowedCryptoSuites.isEmpty ||
        this.allowedCryptoSuites.any(
          (String suite) =>
              suite.isEmpty || suite.trim() != suite || suite.length > 64,
        ) ||
        supportedContainerMajor < 0 ||
        supportedProtocolMajor < 0 ||
        supportedSchemaMajor < 0 ||
        maxEnvelopeBytes < 1 ||
        maxManifestBytes < 1 ||
        maxSignatureBytes < 1 ||
        maxCiphertextBytes < 1) {
      throw ArgumentError('Package import policy contains invalid limits.');
    }
  }

  final PackageRecipientType expectedRecipientType;
  final String expectedRecipientId;
  final Set<SecurePackageType> allowedPackageTypes;
  final Set<String> allowedCryptoSuites;
  final TrustedIssuerPolicy trustedIssuers;
  final PackageSafetyLimits safetyLimits;
  final int supportedContainerMajor;
  final int supportedProtocolMajor;
  final int supportedSchemaMajor;
  final int maxEnvelopeBytes;
  final int maxManifestBytes;
  final int maxSignatureBytes;
  final int maxCiphertextBytes;
}

enum PackageImportDisposition { activated, alreadyActive }

final class PackageImportResult {
  PackageImportResult({
    required this.packageId,
    required this.packageRevision,
    required this.disposition,
    required this.stagedEntryCount,
  }) {
    if (packageId.isEmpty ||
        packageId.trim() != packageId ||
        packageRevision < 1 ||
        stagedEntryCount < 0) {
      throw ArgumentError('Package import result contains invalid values.');
    }
  }

  final String packageId;
  final int packageRevision;
  final PackageImportDisposition disposition;
  final int stagedEntryCount;
}

/// Pure Dart orchestration for secure package ingestion.
///
/// The pipeline validates public envelope metadata, hashes the ciphertext,
/// delegates signature/decryption to [AuthenticatedPayloadOpener], parses and
/// validates a versioned manifest, inspects all lazy entry metadata, writes only
/// to quarantine staging, verifies staged bytes, then requests atomic promotion.
final class SecurePackageImportPipeline {
  const SecurePackageImportPipeline({
    required this.policy,
    required this.envelopeParser,
    required this.manifestParser,
    required this.digestVerifier,
    required this.payloadOpener,
    required this.stagingStore,
    required this.activator,
    this.envelopeCanonicalizer = const CanonicalJsonSecureEnvelopeEncoder(),
  });

  final PackageImportPolicy policy;
  final SecureEnvelopeParser envelopeParser;
  final PackageManifestParser manifestParser;
  final StreamDigestVerifier digestVerifier;
  final AuthenticatedPayloadOpener payloadOpener;
  final PackageStagingStore stagingStore;
  final AtomicPackageActivator activator;
  final SecureEnvelopeCanonicalizer envelopeCanonicalizer;

  Future<PackageImportResult> importPackage(
    SecureContainerSource source,
  ) async {
    RestrictedPackagePayload? payload;
    PackageImportResult? result;
    Object? primaryError;
    StackTrace? primaryStackTrace;

    try {
      result = await _importCore(
        source,
        (RestrictedPackagePayload opened) => payload = opened,
      );
    } catch (error, stackTrace) {
      primaryError = error;
      primaryStackTrace = stackTrace;
    }

    final List<Object> cleanupErrors = <Object>[];
    final RestrictedPackagePayload? openedPayload = payload;
    if (openedPayload != null) {
      try {
        await openedPayload.close();
      } catch (error) {
        cleanupErrors.add(error);
      }
    }
    try {
      await source.close();
    } catch (error) {
      cleanupErrors.add(error);
    }

    if (cleanupErrors.isNotEmpty) {
      if (primaryError case final PackageImportException importError) {
        PackageImportException enriched = importError;
        for (final Object cleanupError in cleanupErrors) {
          enriched = enriched.withSecondaryDetail(
            'Secondary close failure: $cleanupError',
          );
        }
        Error.throwWithStackTrace(enriched, primaryStackTrace!);
      }
      if (primaryError != null) {
        Error.throwWithStackTrace(primaryError, primaryStackTrace!);
      }
      throw PackageImportException(
        code: PackageImportErrorCode.cleanupFailure,
        stage: PackageImportStage.cleanup,
        message: 'Package resources could not be closed cleanly.',
        cause: cleanupErrors.first,
        details: cleanupErrors
            .map((Object error) => error.toString())
            .toList(growable: false),
      );
    }
    if (primaryError != null) {
      Error.throwWithStackTrace(primaryError, primaryStackTrace!);
    }
    return result!;
  }

  Future<PackageImportResult> _importCore(
    SecureContainerSource source,
    void Function(RestrictedPackagePayload payload) onPayloadOpened,
  ) async {
    final List<int> envelopeBytes;
    try {
      envelopeBytes = await _readBounded(
        source.openEnvelopeBytes(),
        maxBytes: policy.maxEnvelopeBytes,
        tooLargeCode: PackageImportErrorCode.envelopeTooLarge,
        stage: PackageImportStage.envelope,
        label: 'envelope.json',
      );
    } on PackageImportException {
      rethrow;
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.envelope,
        message: 'Could not read envelope.json.',
        path: 'envelope.json',
        cause: error,
      );
    }

    final SecureContainerEnvelope envelope;
    try {
      envelope = envelopeParser.parse(envelopeBytes);
    } on FormatException catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.envelopeMalformed,
        stage: PackageImportStage.envelope,
        message: 'Envelope JSON is malformed or violates protocol bounds.',
        path: 'envelope.json',
        cause: error,
      );
    }
    _validateEnvelope(envelope);

    final DigestVerificationResult ciphertextVerification;
    try {
      ciphertextVerification = await digestVerifier.verify(
        limitCiphertextByteStream(
          source.openCiphertextBytes(),
          maxBytes: policy.maxCiphertextBytes,
        ),
        envelope.ciphertextDigest,
      );
    } on PackageImportException {
      rethrow;
    } on FormatException catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.digestUnsupported,
        stage: PackageImportStage.ciphertext,
        message: 'Ciphertext digest algorithm is unsupported.',
        path: 'payload.enc',
        cause: error,
      );
    } on UnsupportedError catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.digestUnsupported,
        stage: PackageImportStage.ciphertext,
        message: 'Ciphertext digest algorithm is unavailable.',
        path: 'payload.enc',
        cause: error,
      );
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.ciphertext,
        message: 'Could not hash payload.enc.',
        path: 'payload.enc',
        cause: error,
      );
    }
    if (!ciphertextVerification.matches) {
      throw const PackageImportException(
        code: PackageImportErrorCode.ciphertextHashMismatch,
        stage: PackageImportStage.ciphertext,
        message: 'Ciphertext digest does not match envelope.json.',
        path: 'payload.enc',
      );
    }

    final AuthenticatedPackageContext authenticationContext =
        AuthenticatedPackageContext(
          envelope: envelope,
          canonicalEnvelopeBytes: envelopeCanonicalizer.canonicalize(envelope),
          verifiedCiphertextDigest: ciphertextVerification.actual,
          maxCiphertextBytes: policy.maxCiphertextBytes,
          maxSignatureBytes: policy.maxSignatureBytes,
          payloadSafetyLimits: policy.safetyLimits,
        );
    final RestrictedPackagePayload payload;
    try {
      payload = await payloadOpener.verifyAndOpen(
        source: source,
        context: authenticationContext,
      );
    } on PackageImportException {
      rethrow;
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.decryptionFailed,
        stage: PackageImportStage.authentication,
        message: 'Authenticated payload opener rejected the package.',
        cause: error,
      );
    }
    onPayloadOpened(payload);

    final DigestValue authenticatedIdentityDigest =
        await _computeAuthenticatedIdentityDigest(authenticationContext);

    // Idempotence is checked only after the signature/decryption boundary.
    // A public digest matching an active package is not authentication.
    final ActivePackageRecord? existing = await _lookupActive(envelope);
    if (existing != null) {
      if (!constantTimeDigestEquals(
            existing.ciphertextDigest,
            ciphertextVerification.actual,
          ) ||
          !constantTimeDigestEquals(
            existing.authenticatedIdentityDigest,
            authenticatedIdentityDigest,
          )) {
        throw PackageImportException(
          code: PackageImportErrorCode.activePackageConflict,
          stage: PackageImportStage.activation,
          message:
              'The same package revision is active with another authenticated '
              'identity or ciphertext digest.',
          path: envelope.packageId,
        );
      }
      return PackageImportResult(
        packageId: envelope.packageId,
        packageRevision: envelope.packageRevision,
        disposition: PackageImportDisposition.alreadyActive,
        stagedEntryCount: 0,
      );
    }

    final List<int> manifestBytes;
    try {
      manifestBytes = await _readBounded(
        payload.openManifestBytes(),
        maxBytes: policy.maxManifestBytes,
        tooLargeCode: PackageImportErrorCode.manifestTooLarge,
        stage: PackageImportStage.manifest,
        label: 'manifest.json',
      );
    } on PackageImportException {
      rethrow;
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.manifest,
        message: 'Could not read decrypted manifest.json.',
        path: 'manifest.json',
        cause: error,
      );
    }

    final ParsedPackageManifest manifest;
    try {
      manifest = manifestParser.parse(envelope.packageType, manifestBytes);
    } on PackageImportException {
      rethrow;
    } on FormatException catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.manifestMalformed,
        stage: PackageImportStage.manifest,
        message: 'Manifest JSON is malformed or has invalid field types.',
        path: 'manifest.json',
        cause: error,
      );
    }
    _validateManifestIdentity(envelope, manifest);

    final List<RestrictedContainerEntry> entries = await _collectEntries(
      payload,
    );
    _inspectEntryMetadata(manifest, entries);
    return _stageAndActivate(
      envelope: envelope,
      manifest: manifest,
      entries: entries,
      ciphertextDigest: ciphertextVerification.actual,
      authenticatedIdentityDigest: authenticatedIdentityDigest,
    );
  }

  Future<DigestValue> _computeAuthenticatedIdentityDigest(
    AuthenticatedPackageContext context,
  ) async {
    try {
      return await digestVerifier.digest(
        Stream<List<int>>.value(context.authenticatedIdentityPreimage),
        context.verifiedCiphertextDigest.algorithm,
      );
    } on FormatException catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.digestUnsupported,
        stage: PackageImportStage.authentication,
        message: 'Authenticated package identity digest is unsupported.',
        cause: error,
      );
    } on UnsupportedError catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.digestUnsupported,
        stage: PackageImportStage.authentication,
        message: 'Authenticated package identity digest is unavailable.',
        cause: error,
      );
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.authentication,
        message: 'Could not compute authenticated package identity.',
        cause: error,
      );
    }
  }

  void _validateEnvelope(SecureContainerEnvelope envelope) {
    if (envelope.containerVersion.major != policy.supportedContainerMajor) {
      throw PackageImportException(
        code: PackageImportErrorCode.unsupportedContainerVersion,
        stage: PackageImportStage.envelope,
        message: 'Unsupported secure-container major version.',
        path: r'$.container_version',
      );
    }
    if (!policy.allowedPackageTypes.contains(envelope.packageType)) {
      throw PackageImportException(
        code: PackageImportErrorCode.unsupportedPackageType,
        stage: PackageImportStage.envelope,
        message: 'Package type is not accepted by this importer.',
        path: r'$.package_type',
      );
    }
    if (!policy.allowedCryptoSuites.contains(envelope.cryptoSuite)) {
      throw PackageImportException(
        code: PackageImportErrorCode.unsupportedCryptoSuite,
        stage: PackageImportStage.envelope,
        message: 'Crypto suite is not approved by local policy.',
        path: r'$.crypto_suite',
      );
    }
    if (!policy.trustedIssuers.trustsSender(envelope.senderId)) {
      throw PackageImportException(
        code: PackageImportErrorCode.untrustedSender,
        stage: PackageImportStage.envelope,
        message: 'Envelope sender is not trusted by local policy.',
        path: r'$.sender_id',
      );
    }
    if (!policy.trustedIssuers.authorizes(
      envelope.senderId,
      envelope.signatureKeyId,
    )) {
      throw PackageImportException(
        code: PackageImportErrorCode.signatureKeyUnauthorized,
        stage: PackageImportStage.envelope,
        message: 'Signing key is not authorized for the envelope sender.',
        path: r'$.signature_key_id',
      );
    }
    if (envelope.recipientType != policy.expectedRecipientType ||
        envelope.recipientId != policy.expectedRecipientId) {
      throw PackageImportException(
        code: PackageImportErrorCode.wrongRecipient,
        stage: PackageImportStage.envelope,
        message: 'Package is addressed to another recipient.',
        path: r'$.recipient_id',
      );
    }
  }

  void _validateManifestIdentity(
    SecureContainerEnvelope envelope,
    ParsedPackageManifest manifest,
  ) {
    if (manifest.protocolVersion.major != policy.supportedProtocolMajor ||
        manifest.schemaVersion.major != policy.supportedSchemaMajor) {
      throw PackageImportException(
        code: PackageImportErrorCode.unsupportedProtocolVersion,
        stage: PackageImportStage.manifest,
        message: 'Manifest protocol/schema major version is unsupported.',
      );
    }
    if (manifest.packageId != envelope.packageId ||
        manifest.packageRevision != envelope.packageRevision) {
      throw PackageImportException(
        code: PackageImportErrorCode.packageIdentityMismatch,
        stage: PackageImportStage.manifest,
        message: 'Envelope and manifest package identity differ.',
      );
    }
  }

  Future<ActivePackageRecord?> _lookupActive(
    SecureContainerEnvelope envelope,
  ) async {
    try {
      final ActivePackageRecord? record = await activator.lookup(
        packageId: envelope.packageId,
        packageRevision: envelope.packageRevision,
      );
      if (record != null &&
          (record.packageId != envelope.packageId ||
              record.packageRevision != envelope.packageRevision)) {
        throw const PackageImportException(
          code: PackageImportErrorCode.activationFailure,
          stage: PackageImportStage.activation,
          message: 'Active registry returned another package identity.',
        );
      }
      return record;
    } on PackageImportException {
      rethrow;
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.activationFailure,
        stage: PackageImportStage.activation,
        message: 'Could not query the active package registry.',
        cause: error,
      );
    }
  }

  static void _validateActiveRecord(
    ActivePackageRecord record,
    SecureContainerEnvelope envelope,
    DigestValue expectedDigest,
    DigestValue expectedAuthenticatedIdentityDigest,
  ) {
    if (record.packageId != envelope.packageId ||
        record.packageRevision != envelope.packageRevision) {
      throw const PackageImportException(
        code: PackageImportErrorCode.activationFailure,
        stage: PackageImportStage.activation,
        message: 'Activator returned an inconsistent package identity.',
      );
    }
    if (!constantTimeDigestEquals(record.ciphertextDigest, expectedDigest)) {
      throw const PackageImportException(
        code: PackageImportErrorCode.activePackageConflict,
        stage: PackageImportStage.activation,
        message: 'Active package digest differs from verified ciphertext.',
      );
    }
    if (!constantTimeDigestEquals(
      record.authenticatedIdentityDigest,
      expectedAuthenticatedIdentityDigest,
    )) {
      throw const PackageImportException(
        code: PackageImportErrorCode.activePackageConflict,
        stage: PackageImportStage.activation,
        message: 'Active package authenticated identity differs.',
      );
    }
  }

  Future<List<RestrictedContainerEntry>> _collectEntries(
    RestrictedPackagePayload payload,
  ) async {
    final List<RestrictedContainerEntry> entries = <RestrictedContainerEntry>[];
    try {
      await for (final RestrictedContainerEntry entry in payload.entries()) {
        entries.add(entry);
        if (entries.length > policy.safetyLimits.maxFileCount) {
          throw const PackageImportException(
            code: PackageImportErrorCode.entryCountExceeded,
            stage: PackageImportStage.entryInspection,
            message: 'Payload has too many entries.',
          );
        }
      }
    } on PackageImportException {
      rethrow;
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.entryInspection,
        message: 'Could not enumerate decrypted payload entries.',
        cause: error,
      );
    }
    return entries;
  }

  void _inspectEntryMetadata(
    ParsedPackageManifest manifest,
    List<RestrictedContainerEntry> entries,
  ) {
    final List<PackageViolation> violations = PackageSafetyInspector(
      policy.safetyLimits,
    ).inspect(entries.map((RestrictedContainerEntry entry) => entry.metadata));
    if (violations.isNotEmpty) {
      final PackageViolation violation = violations.first;
      throw PackageImportException(
        code: _mapViolation(violation.code),
        stage: PackageImportStage.entryInspection,
        message: violation.message,
        path: violation.path,
        details: violations
            .map((PackageViolation item) => item.message)
            .toList(growable: false),
      );
    }

    final Map<String, ManifestFile> declared = <String, ManifestFile>{};
    final Set<String> caseFoldedPaths = <String>{};
    for (final ManifestFile file in manifest.files) {
      if (!caseFoldedPaths.add(file.path.toLowerCase())) {
        throw PackageImportException(
          code: PackageImportErrorCode.duplicatePath,
          stage: PackageImportStage.entryInspection,
          message: 'Manifest paths collide on a case-insensitive filesystem.',
          path: file.path,
        );
      }
      declared[file.path] = file;
    }

    final Set<String> observedPaths = <String>{};
    for (final RestrictedContainerEntry entry in entries) {
      final ArchiveEntryMetadata metadata = entry.metadata;
      final ManifestFile? expected = declared[metadata.path];
      if (expected == null) {
        throw PackageImportException(
          code: PackageImportErrorCode.undeclaredEntry,
          stage: PackageImportStage.entryInspection,
          message: 'Payload entry is not declared by manifest.json.',
          path: metadata.path,
        );
      }
      observedPaths.add(metadata.path);
      if (metadata.mediaType != expected.mediaType ||
          metadata.uncompressedBytes != expected.size) {
        throw PackageImportException(
          code: PackageImportErrorCode.entryMetadataInvalid,
          stage: PackageImportStage.entryInspection,
          message: 'Payload metadata differs from manifest.json.',
          path: metadata.path,
        );
      }
    }
    final List<String> missing = declared.keys
        .where((String path) => !observedPaths.contains(path))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      throw PackageImportException(
        code: PackageImportErrorCode.declaredEntryMissing,
        stage: PackageImportStage.entryInspection,
        message: 'One or more declared payload entries are missing.',
        path: missing.first,
        details: missing,
      );
    }
  }

  Future<PackageImportResult> _stageAndActivate({
    required SecureContainerEnvelope envelope,
    required ParsedPackageManifest manifest,
    required List<RestrictedContainerEntry> entries,
    required DigestValue ciphertextDigest,
    required DigestValue authenticatedIdentityDigest,
  }) async {
    final PackageStagingTransaction staging;
    try {
      staging = await stagingStore.begin(
        packageId: envelope.packageId,
        packageRevision: envelope.packageRevision,
      );
    } catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.stagingFailure,
        stage: PackageImportStage.staging,
        message: 'Could not create quarantine staging.',
        cause: error,
      );
    }

    try {
      final Map<String, ManifestFile> declared = <String, ManifestFile>{
        for (final ManifestFile file in manifest.files) file.path: file,
      };
      for (final RestrictedContainerEntry entry in entries) {
        final ArchiveEntryMetadata metadata = entry.metadata;
        try {
          await staging.writeEntry(
            path: metadata.path,
            mediaType: metadata.mediaType,
            bytes: _guardEntryLength(
              entry.openContent(),
              path: metadata.path,
              expectedBytes: metadata.uncompressedBytes,
            ),
          );
        } on PackageImportException {
          rethrow;
        } catch (error) {
          throw PackageImportException(
            code: PackageImportErrorCode.stagingFailure,
            stage: PackageImportStage.staging,
            message: 'Could not write payload entry to quarantine.',
            path: metadata.path,
            cause: error,
          );
        }

        final DigestValue expectedDigest = _digestOf(declared[metadata.path]!);
        final DigestVerificationResult verification;
        try {
          verification = await digestVerifier.verify(
            staging.openEntry(metadata.path),
            expectedDigest,
          );
        } on FormatException catch (error) {
          throw PackageImportException(
            code: PackageImportErrorCode.digestUnsupported,
            stage: PackageImportStage.staging,
            message: 'Entry digest algorithm is unsupported.',
            path: metadata.path,
            cause: error,
          );
        } on UnsupportedError catch (error) {
          throw PackageImportException(
            code: PackageImportErrorCode.digestUnsupported,
            stage: PackageImportStage.staging,
            message: 'Entry digest algorithm is unavailable.',
            path: metadata.path,
            cause: error,
          );
        } catch (error) {
          throw PackageImportException(
            code: PackageImportErrorCode.stagingFailure,
            stage: PackageImportStage.staging,
            message: 'Could not read or hash the staged entry.',
            path: metadata.path,
            cause: error,
          );
        }
        if (!verification.matches) {
          throw PackageImportException(
            code: PackageImportErrorCode.contentHashMismatch,
            stage: PackageImportStage.staging,
            message: 'Staged entry digest differs from manifest.json.',
            path: metadata.path,
          );
        }
      }

      final StagedPackageDescriptor descriptor = StagedPackageDescriptor(
        envelope: envelope,
        manifest: manifest,
        ciphertextDigest: ciphertextDigest,
        authenticatedIdentityDigest: authenticatedIdentityDigest,
      );
      final PackageActivationResult activation;
      try {
        activation = await activator.activate(
          staging: staging,
          descriptor: descriptor,
        );
      } catch (error) {
        throw PackageImportException(
          code: PackageImportErrorCode.activationFailure,
          stage: PackageImportStage.activation,
          message: 'Atomic package activation failed.',
          cause: error,
        );
      }

      switch (activation.disposition) {
        case PackageActivationDisposition.activated:
          _validateActiveRecord(
            activation.activeRecord!,
            envelope,
            ciphertextDigest,
            authenticatedIdentityDigest,
          );
          return PackageImportResult(
            packageId: envelope.packageId,
            packageRevision: envelope.packageRevision,
            disposition: PackageImportDisposition.activated,
            stagedEntryCount: entries.length,
          );
        case PackageActivationDisposition.alreadyActive:
          _validateActiveRecord(
            activation.activeRecord!,
            envelope,
            ciphertextDigest,
            authenticatedIdentityDigest,
          );
          await _rollback(staging, original: null);
          return PackageImportResult(
            packageId: envelope.packageId,
            packageRevision: envelope.packageRevision,
            disposition: PackageImportDisposition.alreadyActive,
            stagedEntryCount: 0,
          );
        case PackageActivationDisposition.conflict:
          final ActivePackageRecord? activeRecord = activation.activeRecord;
          if (activeRecord != null) {
            if (activeRecord.packageId != envelope.packageId ||
                activeRecord.packageRevision != envelope.packageRevision) {
              throw const PackageImportException(
                code: PackageImportErrorCode.activationFailure,
                stage: PackageImportStage.activation,
                message: 'Activator returned an inconsistent package identity.',
              );
            }
          }
          throw PackageImportException(
            code: PackageImportErrorCode.activePackageConflict,
            stage: PackageImportStage.activation,
            message: 'Package activation conflicts with an active revision.',
          );
      }
    } on PackageImportException catch (error, stackTrace) {
      await _rollback(staging, original: error);
      Error.throwWithStackTrace(error, stackTrace);
    } catch (error, stackTrace) {
      final PackageImportException wrapped = PackageImportException(
        code: PackageImportErrorCode.stagingFailure,
        stage: PackageImportStage.staging,
        message: 'Unexpected quarantine processing failure.',
        cause: error,
      );
      await _rollback(staging, original: wrapped);
      Error.throwWithStackTrace(wrapped, stackTrace);
    }
  }

  static Future<void> _rollback(
    PackageStagingTransaction staging, {
    required PackageImportException? original,
  }) async {
    try {
      await staging.rollback();
    } catch (cleanupError) {
      if (original != null) {
        throw original.withSecondaryDetail(
          'Secondary staging rollback failure: $cleanupError',
        );
      }
      throw PackageImportException(
        code: PackageImportErrorCode.cleanupFailure,
        stage: PackageImportStage.cleanup,
        message: 'Quarantine rollback failed.',
        cause: cleanupError,
        details: <String>[cleanupError.toString()],
      );
    }
  }

  static DigestValue _digestOf(ManifestFile file) {
    try {
      return DigestValue(
        algorithm: DigestAlgorithm.fromWireName(file.digest.algorithm),
        hexValue: file.digest.value,
      );
    } on FormatException catch (error) {
      throw PackageImportException(
        code: PackageImportErrorCode.manifestInvalid,
        stage: PackageImportStage.manifest,
        message: 'Manifest contains an invalid content digest.',
        path: file.path,
        cause: error,
      );
    }
  }

  static PackageImportErrorCode _mapViolation(PackageViolationCode code) {
    return switch (code) {
      PackageViolationCode.tooManyFiles =>
        PackageImportErrorCode.entryCountExceeded,
      PackageViolationCode.totalSizeExceeded =>
        PackageImportErrorCode.totalSizeExceeded,
      PackageViolationCode.singleFileExceeded =>
        PackageImportErrorCode.entrySizeExceeded,
      PackageViolationCode.compressionRatioExceeded =>
        PackageImportErrorCode.compressionRatioExceeded,
      PackageViolationCode.unsafePath ||
      PackageViolationCode.pathLengthExceeded ||
      PackageViolationCode.directoryDepthExceeded =>
        PackageImportErrorCode.unsafePath,
      PackageViolationCode.duplicatePath =>
        PackageImportErrorCode.duplicatePath,
      PackageViolationCode.symbolicLinkForbidden =>
        PackageImportErrorCode.symbolicLinkForbidden,
      PackageViolationCode.mediaTypeForbidden =>
        PackageImportErrorCode.mediaTypeForbidden,
      PackageViolationCode.compressedSizeInvalid =>
        PackageImportErrorCode.entryMetadataInvalid,
    };
  }
}

Future<List<int>> _readBounded(
  Stream<List<int>> input, {
  required int maxBytes,
  required PackageImportErrorCode tooLargeCode,
  required PackageImportStage stage,
  required String label,
}) async {
  final BytesBuilder builder = BytesBuilder();
  await for (final List<int> chunk in input) {
    if (chunk.any((int byte) => byte < 0 || byte > 255)) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: stage,
        message: '$label emitted values outside the byte range.',
        path: label,
      );
    }
    if (builder.length + chunk.length > maxBytes) {
      throw PackageImportException(
        code: tooLargeCode,
        stage: stage,
        message: '$label exceeds the local byte limit.',
        path: label,
      );
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Stream<List<int>> _guardEntryLength(
  Stream<List<int>> input, {
  required String path,
  required int expectedBytes,
}) async* {
  var observedBytes = 0;
  await for (final List<int> chunk in input) {
    if (chunk.any((int byte) => byte < 0 || byte > 255)) {
      throw PackageImportException(
        code: PackageImportErrorCode.sourceFailure,
        stage: PackageImportStage.staging,
        message: 'Entry stream emitted values outside the byte range.',
        path: path,
      );
    }
    observedBytes += chunk.length;
    if (observedBytes > expectedBytes) {
      throw PackageImportException(
        code: PackageImportErrorCode.streamLengthMismatch,
        stage: PackageImportStage.staging,
        message: 'Entry stream exceeds its declared length.',
        path: path,
      );
    }
    yield Uint8List.fromList(chunk);
  }
  if (observedBytes != expectedBytes) {
    throw PackageImportException(
      code: PackageImportErrorCode.streamLengthMismatch,
      stage: PackageImportStage.staging,
      message: 'Entry stream is shorter than its declared length.',
      path: path,
    );
  }
}
