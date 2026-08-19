import 'dart:convert';
import 'dart:typed_data';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_crypto/locator_crypto.dart';
import 'package:locator_taskpack/locator_taskpack.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

void main() {
  group('SecurePackageImportPipeline', () {
    test('activates a validated package through quarantine', () async {
      final _Harness harness = _Harness.valid();

      final PackageImportResult result = await harness.pipeline.importPackage(
        harness.source(),
      );

      expect(result.disposition, PackageImportDisposition.activated);
      expect(result.stagedEntryCount, 1);
      expect(harness.stagingStore.beginCount, 1);
      expect(harness.activator.activeRecords, hasLength(1));
      expect(harness.stagingStore.transactions.single.rolledBack, isFalse);
    });

    test('rejects path traversal before staging', () async {
      final _Harness harness = _Harness.valid(
        entries: <RestrictedContainerEntry>[
          _entry('../secret.jsonl', _defaultContent),
        ],
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.unsafePath);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects symbolic links before opening their content', () async {
      var contentOpened = false;
      final RestrictedContainerEntry link = RestrictedContainerEntry(
        metadata: ArchiveEntryMetadata(
          path: _defaultPath,
          mediaType: _defaultMediaType,
          uncompressedBytes: _defaultContent.length,
          compressedBytes: _defaultContent.length,
          isSymbolicLink: true,
        ),
        openContent: () {
          contentOpened = true;
          return Stream<List<int>>.value(_defaultContent);
        },
      );
      final _Harness harness = _Harness.valid(
        entries: <RestrictedContainerEntry>[link],
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.symbolicLinkForbidden);
      expect(contentOpened, isFalse);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects duplicate archive paths', () async {
      final _Harness harness = _Harness.valid(
        entries: <RestrictedContainerEntry>[
          _entry(_defaultPath, _defaultContent),
          _entry(_defaultPath, _defaultContent),
        ],
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.duplicatePath);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects zip-bomb metadata by compression ratio', () async {
      final List<int> expanded = List<int>.filled(1000, 7);
      final _Harness harness = _Harness.valid(
        manifestContent: expanded,
        entries: <RestrictedContainerEntry>[
          _entry(_defaultPath, expanded, compressedBytes: 1),
        ],
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.compressionRatioExceeded);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('hash mismatch rolls back staged bytes', () async {
      final _Harness harness = _Harness.valid(
        manifestDigestOverride: List<String>.filled(32, '00').join(),
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.contentHashMismatch);
      final _MemoryStagingTransaction transaction =
          harness.stagingStore.transactions.single;
      expect(transaction.rolledBack, isTrue);
      expect(transaction.entries, isEmpty);
      expect(harness.activator.activeRecords, isEmpty);
    });

    test('rejects a package addressed to another device', () async {
      final _Harness harness = _Harness.valid(recipientId: 'DEVICE-OTHER');

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.wrongRecipient);
      expect(harness.opener.openCount, 0);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects an untrusted sender before opening ciphertext', () async {
      final _Harness harness = _Harness.valid(senderId: 'OFFICE-OTHER');

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.untrustedSender);
      expect(harness.opener.openCount, 0);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects a signing key not authorized for its sender', () async {
      final _Harness harness = _Harness.valid(signatureKeyId: 'SIGN-OTHER');

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.signatureKeyUnauthorized);
      expect(harness.opener.openCount, 0);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('enforces ciphertext size on the actual streamed bytes', () async {
      final _Harness harness = _Harness.valid(maxCiphertextBytes: 3);

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.ciphertextSizeExceeded);
      expect(harness.opener.openCount, 0);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('enforces ciphertext size again inside the opener', () async {
      final _Harness harness = _Harness.valid(maxCiphertextBytes: 4);
      final _TestSource source = _TestSource(
        envelopeBytes: harness.envelopeBytes,
        ciphertextBytes: _ciphertext,
        subsequentCiphertextBytes: <int>[..._ciphertext, 5],
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(source),
      );

      expect(error.code, PackageImportErrorCode.ciphertextSizeExceeded);
      expect(harness.opener.openCount, 1);
      expect(harness.stagingStore.beginCount, 0);
    });

    test('rejects an empty ciphertext stream', () async {
      final _Harness harness = _Harness.valid(ciphertext: const <int>[]);

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.ciphertextSizeInvalid);
      expect(harness.opener.openCount, 0);
    });

    test('partial staging failure clears quarantine', () async {
      final _MemoryStagingStore stagingStore = _MemoryStagingStore(
        failWritesAfterFirstChunk: true,
      );
      final _Harness harness = _Harness.valid(stagingStore: stagingStore);

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.stagingFailure);
      final _MemoryStagingTransaction transaction =
          stagingStore.transactions.single;
      expect(transaction.hadPartialWrite, isTrue);
      expect(transaction.rolledBack, isTrue);
      expect(transaction.entries, isEmpty);
    });

    test('activation failure leaves staging rollback-capable', () async {
      final _MemoryActivator activator = _MemoryActivator(failActivation: true);
      final _Harness harness = _Harness.valid(activator: activator);

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.activationFailure);
      expect(harness.stagingStore.transactions.single.rolledBack, isTrue);
      expect(activator.activeRecords, isEmpty);
    });

    test(
      'close failure remains secondary to the primary import error',
      () async {
        final _Harness harness = _Harness.valid(recipientId: 'DEVICE-OTHER');
        final _TestSource source = harness.source(failClose: true);

        final PackageImportException error = await _capture(
          harness.pipeline.importPackage(source),
        );

        expect(error.code, PackageImportErrorCode.wrongRecipient);
        expect(error.details, contains(contains('Secondary close failure')));
        expect(source.closed, isTrue);
      },
    );

    test('rollback failure remains secondary to the staging error', () async {
      final _MemoryStagingStore stagingStore = _MemoryStagingStore(
        failRollback: true,
      );
      final _Harness harness = _Harness.valid(
        stagingStore: stagingStore,
        manifestDigestOverride: List<String>.filled(32, '00').join(),
      );

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.contentHashMismatch);
      expect(
        error.details,
        contains(contains('Secondary staging rollback failure')),
      );
    });

    test('rejects an active lookup record with another identity', () async {
      final _MemoryActivator activator = _MemoryActivator(
        forcedLookupRecord: ActivePackageRecord(
          packageId: 'PKG-OTHER',
          packageRevision: 1,
          ciphertextDigest: _digestFor(_ciphertext, DigestAlgorithm.sha256),
          authenticatedIdentityDigest: _digestFor(const <int>[
            1,
          ], DigestAlgorithm.sha256),
        ),
      );
      final _Harness harness = _Harness.valid(activator: activator);

      final PackageImportException error = await _capture(
        harness.pipeline.importPackage(harness.source()),
      );

      expect(error.code, PackageImportErrorCode.activationFailure);
      expect(harness.opener.openCount, 1);
      expect(harness.stagingStore.beginCount, 0);
    });

    test(
      'retry of an already active identical package is idempotent',
      () async {
        final _Harness harness = _Harness.valid();

        final PackageImportResult first = await harness.pipeline.importPackage(
          harness.source(),
        );
        final PackageImportResult second = await harness.pipeline.importPackage(
          harness.source(),
        );

        expect(first.disposition, PackageImportDisposition.activated);
        expect(second.disposition, PackageImportDisposition.alreadyActive);
        expect(second.stagedEntryCount, 0);
        expect(harness.stagingStore.beginCount, 1);
        expect(harness.opener.openCount, 2);
        expect(harness.activator.activeRecords, hasLength(1));
      },
    );

    test(
      'same package revision with another ciphertext is a conflict',
      () async {
        final _Harness harness = _Harness.valid();
        await harness.pipeline.importPackage(harness.source());
        const List<int> conflictingCiphertext = <int>[4, 4, 4, 4];
        final List<int> conflictingEnvelope = utf8.encode(
          jsonEncode(
            _envelopeJson(
              recipientId: 'DEVICE-003',
              ciphertext: conflictingCiphertext,
            ),
          ),
        );

        final PackageImportException error = await _capture(
          harness.pipeline.importPackage(
            _TestSource(
              envelopeBytes: conflictingEnvelope,
              ciphertextBytes: conflictingCiphertext,
            ),
          ),
        );

        expect(error.code, PackageImportErrorCode.activePackageConflict);
        expect(harness.stagingStore.beginCount, 1);
        expect(harness.opener.openCount, 2);
      },
    );

    test(
      'same ciphertext with different authenticated envelope is a conflict',
      () async {
        final _Harness harness = _Harness.valid();
        await harness.pipeline.importPackage(harness.source());
        final Map<String, Object?> changedEnvelope = _envelopeJson(
          recipientId: 'DEVICE-003',
        );
        changedEnvelope['key_id'] = 'KEY-002';

        final PackageImportException error = await _capture(
          harness.pipeline.importPackage(
            _TestSource(
              envelopeBytes: utf8.encode(jsonEncode(changedEnvelope)),
              ciphertextBytes: _ciphertext,
            ),
          ),
        );

        expect(error.code, PackageImportErrorCode.activePackageConflict);
        expect(harness.opener.openCount, 2);
        expect(harness.stagingStore.beginCount, 1);
      },
    );
  });

  group('strict envelope and policy bounds', () {
    test('created_at rejects non-canonical +00:00 UTC spelling', () {
      final Map<String, Object?> envelope = _envelopeJson(
        recipientId: 'DEVICE-003',
      );
      envelope['created_at'] = '2026-08-19T00:00:00+00:00';

      expect(
        () => const JsonSecureEnvelopeParser().parse(
          utf8.encode(jsonEncode(envelope)),
        ),
        throwsFormatException,
      );
    });

    test('envelope parser rejects duplicate root object keys', () {
      final String envelope =
          jsonEncode(_envelopeJson(recipientId: 'DEVICE-003')).replaceFirst(
            '"package_id":',
            '"package_id":"PKG-SHADOW","package_id":',
          );

      expect(
        () => const JsonSecureEnvelopeParser().parse(utf8.encode(envelope)),
        throwsFormatException,
      );
    });

    test('envelope parser rejects duplicate nested digest keys', () {
      final String envelope =
          jsonEncode(_envelopeJson(recipientId: 'DEVICE-003')).replaceFirst(
            '"algorithm":"SHA-256"',
            '"algorithm":"SM3","algorithm":"SHA-256"',
          );

      expect(
        () => const JsonSecureEnvelopeParser().parse(utf8.encode(envelope)),
        throwsFormatException,
      );
    });

    test('policy rejects blank identifiers, suites, and ciphertext limits', () {
      PackageImportPolicy createPolicy(
        String recipient,
        Set<String> suites, {
        int maxCiphertextBytes = 10,
      }) {
        return PackageImportPolicy(
          expectedRecipientType: PackageRecipientType.device,
          expectedRecipientId: recipient,
          allowedPackageTypes: const <SecurePackageType>{
            SecurePackageType.task,
          },
          allowedCryptoSuites: suites,
          trustedIssuers: TrustedIssuerPolicy(const <String, Set<String>>{
            'OFFICE-001': <String>{'SIGN-001'},
          }),
          safetyLimits: PackageSafetyLimits(
            maxFileCount: 1,
            maxTotalUncompressedBytes: 10,
            maxSingleFileBytes: 10,
            maxCompressionRatio: 10,
            allowedMediaTypes: <String>{_defaultMediaType},
          ),
          maxCiphertextBytes: maxCiphertextBytes,
        );
      }

      expect(
        () => createPolicy(' ', <String>{'TEST-ONLY'}),
        throwsArgumentError,
      );
      expect(
        () => createPolicy('DEVICE-003', <String>{' TEST-ONLY'}),
        throwsArgumentError,
      );
      expect(
        () => createPolicy('DEVICE-003', <String>{
          'TEST-ONLY',
        }, maxCiphertextBytes: 0),
        throwsArgumentError,
      );
    });

    test('import result rejects invalid revisions and staged counts', () {
      expect(
        () => PackageImportResult(
          packageId: 'PKG-1',
          packageRevision: 0,
          disposition: PackageImportDisposition.activated,
          stagedEntryCount: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => PackageImportResult(
          packageId: 'PKG-1',
          packageRevision: 1,
          disposition: PackageImportDisposition.activated,
          stagedEntryCount: -1,
        ),
        throwsArgumentError,
      );
    });

    test('active records and activation results validate invariants', () {
      final DigestValue digest = _digestFor(
        _ciphertext,
        DigestAlgorithm.sha256,
      );
      expect(
        () => ActivePackageRecord(
          packageId: ' ',
          packageRevision: 1,
          ciphertextDigest: digest,
          authenticatedIdentityDigest: digest,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivePackageRecord(
          packageId: 'PKG-1',
          packageRevision: 0,
          ciphertextDigest: digest,
          authenticatedIdentityDigest: digest,
        ),
        throwsArgumentError,
      );
      expect(
        () => PackageActivationResult(PackageActivationDisposition.activated),
        throwsArgumentError,
      );
    });

    test('authenticated context binds canonical envelope and digest', () async {
      final _Harness harness = _Harness.valid();

      await harness.pipeline.importPackage(harness.source());

      final AuthenticatedPackageContext context = harness.opener.lastContext!;
      final String signatureText = utf8.decode(context.signaturePreimage);
      final String aadText = utf8.decode(context.aeadAssociatedData);
      final String identityText = utf8.decode(
        context.authenticatedIdentityPreimage,
      );
      final String canonicalText = utf8.decode(context.canonicalEnvelopeBytes);
      expect(signatureText, startsWith(packageSignatureDomainSeparator));
      expect(signatureText, contains(canonicalText));
      expect(
        signatureText,
        endsWith(
          '${context.verifiedCiphertextDigest.algorithm.wireName}:'
          '${context.verifiedCiphertextDigest.hexValue}',
        ),
      );
      expect(aadText, '$packageAeadDomainSeparator$canonicalText');
      expect(
        identityText,
        startsWith(packageAuthenticatedIdentityDomainSeparator),
      );
      expect(identityText, contains(canonicalText));
      expect(
        () => context.canonicalEnvelopeBytes[0] = 0,
        throwsUnsupportedError,
      );
    });

    test('trusted issuer policy defensively copies sender key sets', () {
      final Set<String> keys = <String>{'SIGN-001'};
      final TrustedIssuerPolicy policy = TrustedIssuerPolicy(
        <String, Iterable<String>>{'OFFICE-001': keys},
      );

      keys.add('SIGN-OTHER');

      expect(policy.authorizes('OFFICE-001', 'SIGN-001'), isTrue);
      expect(policy.authorizes('OFFICE-001', 'SIGN-OTHER'), isFalse);
      expect(
        () => policy.signatureKeysFor('OFFICE-001').add('SIGN-X'),
        throwsUnsupportedError,
      );
    });
  });
}

const String _defaultPath = 'records/tasks.jsonl';
const String _defaultMediaType = 'application/x-ndjson';
const List<int> _defaultContent = <int>[1, 2, 3, 4];
const List<int> _ciphertext = <int>[9, 8, 7, 6];

final class _Harness {
  _Harness._({
    required this.pipeline,
    required this.opener,
    required this.stagingStore,
    required this.activator,
    required this.envelopeBytes,
    required this.ciphertextBytes,
  });

  factory _Harness.valid({
    String recipientId = 'DEVICE-003',
    String senderId = 'OFFICE-001',
    String signatureKeyId = 'SIGN-001',
    List<int> ciphertext = _ciphertext,
    int maxCiphertextBytes = 1024,
    List<int> manifestContent = _defaultContent,
    String? manifestDigestOverride,
    List<RestrictedContainerEntry>? entries,
    _MemoryStagingStore? stagingStore,
    _MemoryActivator? activator,
  }) {
    final _TestCryptoProvider cryptoProvider = _TestCryptoProvider();
    final String contentDigest =
        manifestDigestOverride ??
        _digestFor(manifestContent, DigestAlgorithm.sha256).hexValue;
    final List<int> manifestBytes = utf8.encode(
      jsonEncode(
        _taskManifestJson(
          contentBytes: manifestContent.length,
          contentDigest: contentDigest,
        ),
      ),
    );
    final List<RestrictedContainerEntry> effectiveEntries =
        entries ??
        <RestrictedContainerEntry>[_entry(_defaultPath, manifestContent)];
    final _TestPayloadOpener opener = _TestPayloadOpener(
      () => _TestPayload(
        manifestBytes: manifestBytes,
        packageEntries: effectiveEntries,
      ),
    );
    final _MemoryStagingStore effectiveStore =
        stagingStore ?? _MemoryStagingStore();
    final _MemoryActivator effectiveActivator = activator ?? _MemoryActivator();
    final PackageImportPolicy policy = PackageImportPolicy(
      expectedRecipientType: PackageRecipientType.device,
      expectedRecipientId: 'DEVICE-003',
      allowedPackageTypes: const <SecurePackageType>{SecurePackageType.task},
      allowedCryptoSuites: const <String>{'TEST-ONLY'},
      trustedIssuers: TrustedIssuerPolicy(const <String, Set<String>>{
        'OFFICE-001': <String>{'SIGN-001'},
      }),
      safetyLimits: PackageSafetyLimits(
        maxFileCount: 4,
        maxTotalUncompressedBytes: 10000,
        maxSingleFileBytes: 5000,
        maxCompressionRatio: 20,
        allowedMediaTypes: <String>{_defaultMediaType},
      ),
      maxCiphertextBytes: maxCiphertextBytes,
    );
    final List<int> envelopeBytes = utf8.encode(
      jsonEncode(
        _envelopeJson(
          recipientId: recipientId,
          senderId: senderId,
          signatureKeyId: signatureKeyId,
          ciphertext: ciphertext,
        ),
      ),
    );
    return _Harness._(
      pipeline: SecurePackageImportPipeline(
        policy: policy,
        envelopeParser: const JsonSecureEnvelopeParser(),
        manifestParser: ContractPackageManifestParser(
          validator: ManifestValidator(
            currentAppVersion: WireVersion.parse('0.1.0'),
          ),
          authorityClock: () => DateTime.utc(2026, 8, 20),
        ),
        digestVerifier: CryptoProviderDigestVerifier(cryptoProvider),
        payloadOpener: opener,
        stagingStore: effectiveStore,
        activator: effectiveActivator,
      ),
      opener: opener,
      stagingStore: effectiveStore,
      activator: effectiveActivator,
      envelopeBytes: envelopeBytes,
      ciphertextBytes: ciphertext,
    );
  }

  final SecurePackageImportPipeline pipeline;
  final _TestPayloadOpener opener;
  final _MemoryStagingStore stagingStore;
  final _MemoryActivator activator;
  final List<int> envelopeBytes;
  final List<int> ciphertextBytes;

  _TestSource source({bool failClose = false}) => _TestSource(
    envelopeBytes: envelopeBytes,
    ciphertextBytes: ciphertextBytes,
    failClose: failClose,
  );
}

Map<String, Object?> _envelopeJson({
  required String recipientId,
  String senderId = 'OFFICE-001',
  String signatureKeyId = 'SIGN-001',
  List<int> ciphertext = _ciphertext,
}) {
  return <String, Object?>{
    'container_version': '1.0',
    'package_id': 'PKG-20260819-001',
    'package_type': 'TASK',
    'package_revision': 1,
    'sender_id': senderId,
    'recipient_type': 'DEVICE',
    'recipient_id': recipientId,
    'created_at': '2026-08-19T00:00:00Z',
    'key_id': 'KEY-001',
    'crypto_suite': 'TEST-ONLY',
    'nonce': 'AAAAAAAAAAAAAAAA',
    'ciphertext_digest': _digestFor(
      ciphertext,
      DigestAlgorithm.sha256,
    ).toJson(),
    'signature_key_id': signatureKeyId,
  };
}

Map<String, Object?> _taskManifestJson({
  required int contentBytes,
  required String contentDigest,
}) {
  return <String, Object?>{
    'protocol_version': '1.0',
    'schema_version': '1.0',
    'package_id': 'PKG-20260819-001',
    'package_revision': 1,
    'assignment_epoch': 1,
    'task_revision': 1,
    'base_snapshot_id': 'SNAP-20260819-001',
    'data_watermark': '2026-08-19T00:00:00Z',
    'rule_set_version': 'risk-1.0.0',
    'evidence_policy_version': 'evidence-1.0.0',
    'min_app_version': '0.1.0',
    'not_before': '2026-08-19T00:00:00Z',
    'expires_at': '2026-08-22T00:00:00Z',
    'capabilities_required': <String>[],
    'files': <Object?>[
      <String, Object?>{
        'path': _defaultPath,
        'media_type': _defaultMediaType,
        'size': contentBytes,
        'digest': <String, Object?>{
          'algorithm': 'SHA-256',
          'value': contentDigest,
        },
        'record_count': 1,
      },
    ],
    'limits': <String, Object?>{
      'max_photo_count_per_task': 12,
      'max_attachment_bytes_per_task': 10000,
      'max_plaintext_bytes': 10000,
      'max_file_count': 4,
    },
  };
}

RestrictedContainerEntry _entry(
  String path,
  List<int> bytes, {
  int? compressedBytes,
}) {
  return RestrictedContainerEntry(
    metadata: ArchiveEntryMetadata(
      path: path,
      mediaType: _defaultMediaType,
      uncompressedBytes: bytes.length,
      compressedBytes: compressedBytes ?? bytes.length,
    ),
    openContent: () => Stream<List<int>>.value(List<int>.of(bytes)),
  );
}

Future<PackageImportException> _capture(
  Future<PackageImportResult> operation,
) async {
  try {
    await operation;
    fail('Expected PackageImportException.');
  } on PackageImportException catch (error) {
    return error;
  }
}

DigestValue _digestFor(List<int> bytes, DigestAlgorithm algorithm) {
  var accumulator = 0;
  for (final int byte in bytes) {
    accumulator = (accumulator + byte) & 0xff;
  }
  final String pair = accumulator.toRadixString(16).padLeft(2, '0');
  return DigestValue(
    algorithm: algorithm,
    hexValue: List<String>.filled(algorithm.digestBytes, pair).join(),
  );
}

final class _TestCryptoProvider implements CryptoProvider {
  @override
  Future<DigestValue> digest(
    Stream<List<int>> input,
    DigestAlgorithm algorithm,
  ) async {
    final List<int> bytes = <int>[];
    await for (final List<int> chunk in input) {
      bytes.addAll(chunk);
    }
    return _digestFor(bytes, algorithm);
  }

  @override
  Future<Uint8List> decryptForLocalDevice(EncryptedPayload payload) {
    throw UnsupportedError('Test provider does not decrypt.');
  }

  @override
  Future<EncryptedPayload> encryptForRecipient(
    Uint8List plaintext,
    RecipientKey recipient,
  ) {
    throw UnsupportedError('Test provider does not encrypt.');
  }

  @override
  Future<SignatureValue> sign(Uint8List canonicalMessage) {
    throw UnsupportedError('Test provider does not sign.');
  }

  @override
  Future<bool> verify(
    Uint8List canonicalMessage,
    SignatureValue signature,
    RecipientKey verificationKey,
  ) {
    throw UnsupportedError('Test provider does not verify signatures.');
  }
}

final class _TestSource implements SecureContainerSource {
  _TestSource({
    required this.envelopeBytes,
    required this.ciphertextBytes,
    this.subsequentCiphertextBytes,
    this.failClose = false,
  });

  final List<int> envelopeBytes;
  final List<int> ciphertextBytes;
  final List<int>? subsequentCiphertextBytes;
  final bool failClose;
  bool closed = false;
  int ciphertextOpenCount = 0;

  @override
  Future<void> close() async {
    closed = true;
    if (failClose) {
      throw StateError('Injected source close failure.');
    }
  }

  @override
  Stream<List<int>> openCiphertextBytes() {
    ciphertextOpenCount += 1;
    final List<int> bytes = ciphertextOpenCount == 1
        ? ciphertextBytes
        : subsequentCiphertextBytes ?? ciphertextBytes;
    return Stream<List<int>>.value(List<int>.of(bytes));
  }

  @override
  Stream<List<int>> openEnvelopeBytes() =>
      Stream<List<int>>.value(List<int>.of(envelopeBytes));

  @override
  Future<Uint8List> readSignatureBytes({required int maxBytes}) async {
    if (maxBytes < 3) {
      throw StateError('Signature limit is too small.');
    }
    return Uint8List.fromList(<int>[1, 2, 3]);
  }
}

final class _TestPayload implements RestrictedPackagePayload {
  _TestPayload({required this.manifestBytes, required this.packageEntries});

  final List<int> manifestBytes;
  final List<RestrictedContainerEntry> packageEntries;
  bool closed = false;

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Stream<RestrictedContainerEntry> entries() =>
      Stream<RestrictedContainerEntry>.fromIterable(packageEntries);

  @override
  Stream<List<int>> openManifestBytes() =>
      Stream<List<int>>.value(List<int>.of(manifestBytes));
}

final class _TestPayloadOpener implements AuthenticatedPayloadOpener {
  _TestPayloadOpener(this.payloadFactory);

  final RestrictedPackagePayload Function() payloadFactory;
  int openCount = 0;
  AuthenticatedPackageContext? lastContext;

  @override
  Future<RestrictedPackagePayload> verifyAndOpen({
    required SecureContainerSource source,
    required AuthenticatedPackageContext context,
  }) async {
    openCount += 1;
    lastContext = context;
    await source.readSignatureBytes(maxBytes: context.maxSignatureBytes);
    await context.openCiphertextBytes(source).drain<void>();
    return payloadFactory();
  }
}

final class _MemoryStagingStore implements PackageStagingStore {
  _MemoryStagingStore({
    this.failWritesAfterFirstChunk = false,
    this.failRollback = false,
  });

  final bool failWritesAfterFirstChunk;
  final bool failRollback;
  final List<_MemoryStagingTransaction> transactions =
      <_MemoryStagingTransaction>[];
  int beginCount = 0;

  @override
  Future<PackageStagingTransaction> begin({
    required String packageId,
    required int packageRevision,
  }) async {
    beginCount += 1;
    final _MemoryStagingTransaction transaction = _MemoryStagingTransaction(
      stagingId: '$packageId-r$packageRevision-$beginCount',
      failWritesAfterFirstChunk: failWritesAfterFirstChunk,
      failRollback: failRollback,
    );
    transactions.add(transaction);
    return transaction;
  }
}

final class _MemoryStagingTransaction implements PackageStagingTransaction {
  _MemoryStagingTransaction({
    required this.stagingId,
    required this.failWritesAfterFirstChunk,
    required this.failRollback,
  });

  @override
  final String stagingId;
  final bool failWritesAfterFirstChunk;
  final bool failRollback;
  final Map<String, List<int>> entries = <String, List<int>>{};
  bool rolledBack = false;
  bool consumed = false;
  bool hadPartialWrite = false;

  @override
  Stream<List<int>> openEntry(String path) {
    final List<int>? bytes = entries[path];
    if (bytes == null) {
      return Stream<List<int>>.error(StateError('Missing staged entry.'));
    }
    return Stream<List<int>>.value(List<int>.of(bytes));
  }

  @override
  Future<void> rollback() async {
    if (consumed) {
      throw StateError('Activated staging cannot be rolled back.');
    }
    if (failRollback) {
      throw StateError('Injected staging rollback failure.');
    }
    entries.clear();
    rolledBack = true;
  }

  @override
  Future<void> writeEntry({
    required String path,
    required String mediaType,
    required Stream<List<int>> bytes,
  }) async {
    final List<int> buffer = <int>[];
    entries[path] = buffer;
    await for (final List<int> chunk in bytes) {
      buffer.addAll(chunk);
      if (failWritesAfterFirstChunk) {
        hadPartialWrite = true;
        throw StateError('Injected partial staging write failure.');
      }
    }
  }
}

final class _MemoryActivator implements AtomicPackageActivator {
  _MemoryActivator({this.failActivation = false, this.forcedLookupRecord});

  final bool failActivation;
  final ActivePackageRecord? forcedLookupRecord;
  final Map<String, ActivePackageRecord> activeRecords =
      <String, ActivePackageRecord>{};

  @override
  Future<PackageActivationResult> activate({
    required PackageStagingTransaction staging,
    required StagedPackageDescriptor descriptor,
  }) async {
    if (failActivation) {
      throw StateError('Injected atomic activation failure.');
    }
    final String key = _key(
      descriptor.envelope.packageId,
      descriptor.envelope.packageRevision,
    );
    final ActivePackageRecord? existing = activeRecords[key];
    if (existing != null) {
      final bool same =
          constantTimeDigestEquals(
            existing.ciphertextDigest,
            descriptor.ciphertextDigest,
          ) &&
          constantTimeDigestEquals(
            existing.authenticatedIdentityDigest,
            descriptor.authenticatedIdentityDigest,
          );
      return PackageActivationResult(
        same
            ? PackageActivationDisposition.alreadyActive
            : PackageActivationDisposition.conflict,
        activeRecord: existing,
      );
    }
    final ActivePackageRecord record = ActivePackageRecord(
      packageId: descriptor.envelope.packageId,
      packageRevision: descriptor.envelope.packageRevision,
      ciphertextDigest: descriptor.ciphertextDigest,
      authenticatedIdentityDigest: descriptor.authenticatedIdentityDigest,
    );
    activeRecords[key] = record;
    if (staging is _MemoryStagingTransaction) {
      staging.consumed = true;
    }
    return PackageActivationResult(
      PackageActivationDisposition.activated,
      activeRecord: record,
    );
  }

  @override
  Future<ActivePackageRecord?> lookup({
    required String packageId,
    required int packageRevision,
  }) async {
    if (forcedLookupRecord != null) {
      return forcedLookupRecord;
    }
    return activeRecords[_key(packageId, packageRevision)];
  }

  static String _key(String packageId, int revision) => '$packageId::$revision';
}
