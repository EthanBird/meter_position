import 'dart:typed_data';

import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';
import 'package:test/test.dart';

void main() {
  test(
    'scanner handles bind candidates and reject stale or foreign stop',
    () async {
      final _TestScanner scanner = _TestScanner();
      final _TestScanner other = _TestScanner();
      final ScanSession first = await scanner.start(ScanPurpose.meterIdentity);

      expect(first.sessionId, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(first.purpose, ScanPurpose.meterIdentity);
      final Future<ScanCandidate> firstCandidate = scanner.candidates.first;
      expect(scanner.emit(first, 'METER-1'), isTrue);
      final ScanCandidate candidate = await firstCandidate;
      expect(candidate.session, same(first));
      expect(candidate.sessionId, first.sessionId);
      expect(candidate.purpose, ScanPurpose.meterIdentity);

      final ScanSession foreign = await other.start(
        ScanPurpose.enclosureIdentity,
      );
      await expectLater(
        scanner.stop(foreign),
        throwsA(
          isA<PlatformCapabilityException>().having(
            (PlatformCapabilityException error) => error.diagnosticCode,
            'diagnosticCode',
            'SCAN_SESSION_FOREIGN',
          ),
        ),
      );

      await scanner.stop(first);
      final ScanSession second = await scanner.start(
        ScanPurpose.enclosureIdentity,
      );
      expect(scanner.emit(first, 'LATE-METER'), isFalse);
      await expectLater(
        scanner.stop(first),
        throwsA(
          isA<PlatformCapabilityException>().having(
            (PlatformCapabilityException error) => error.diagnosticCode,
            'diagnosticCode',
            'SCAN_SESSION_STALE',
          ),
        ),
      );
      final Future<ScanCandidate> secondCandidate = scanner.candidates.first;
      expect(scanner.emit(second, 'BOX-1'), isTrue);
      expect((await secondCandidate).session, same(second));

      await scanner.stop(second);
      await other.stop(foreign);
      await scanner.dispose();
      await other.dispose();
    },
  );

  test(
    'scanner lifecycle rejects overlapping start and use after dispose',
    () async {
      final _TestScanner scanner = _TestScanner();
      final ScanSession session = await scanner.start(
        ScanPurpose.meterIdentity,
      );
      await expectLater(
        scanner.start(ScanPurpose.meterIdentity),
        throwsA(
          isA<PlatformCapabilityException>().having(
            (PlatformCapabilityException error) => error.diagnosticCode,
            'diagnosticCode',
            'SCAN_SESSION_ALREADY_ACTIVE',
          ),
        ),
      );
      await scanner.stop(session);
      await scanner.dispose();
      await expectLater(
        scanner.start(ScanPurpose.meterIdentity),
        throwsA(
          isA<PlatformCapabilityException>().having(
            (PlatformCapabilityException error) => error.diagnosticCode,
            'diagnosticCode',
            'SCANNER_DISPOSED',
          ),
        ),
      );
    },
  );

  test('location session freezes fixes and rejects usable empty result', () {
    final List<LocationFix> fixes = <LocationFix>[
      LocationFix(
        longitude: 113.3,
        latitude: 23.1,
        horizontalAccuracyMetres: 8,
        provider: 'GNSS',
        fixTime: DateTime.utc(2026, 8, 19),
        monotonicMilliseconds: 10,
      ),
    ];
    final LocationSessionResult result = LocationSessionResult(
      quality: LocationQuality.usable,
      fixes: fixes,
      startedAt: DateTime.utc(2026, 8, 19),
      completedAt: DateTime.utc(2026, 8, 19, 0, 0, 10),
    );

    fixes.clear();
    expect(result.fixes, hasLength(1));
    expect(
      () => LocationSessionResult(
        quality: LocationQuality.usable,
        fixes: const <LocationFix>[],
        startedAt: DateTime.utc(2026),
        completedAt: DateTime.utc(2026),
      ),
      throwsArgumentError,
    );
  });

  test('capture context is mandatory and echoed with temporary lifecycle', () {
    final DateTime capturedAt = DateTime.utc(2026, 8, 19);
    final CapturedMedia media = CapturedMedia(
      businessSubjectId: 'task-1/meter-2',
      captureSessionId: 'capture-3',
      subject: CaptureSubject.meterNameplate,
      privateTemporaryUri: 'file:///private/cache/photo.jpg',
      mediaType: 'image/jpeg',
      sizeBytes: 20,
      digestAlgorithm: 'SHA-256',
      digestHex: 'a' * 64,
      capturedAt: capturedAt,
      origin: MediaOrigin.appCamera,
      storageScope: MediaStorageScope.applicationPrivateTemporary,
      metadataTrust: MediaMetadataTrust.untrustedOriginal,
      lifecycle: MediaLifecycle.consumeThenDelete,
      temporaryUriExpiresAt: capturedAt.add(const Duration(minutes: 15)),
    );

    expect(media.businessSubjectId, 'task-1/meter-2');
    expect(media.captureSessionId, 'capture-3');
    expect(media.subject, CaptureSubject.meterNameplate);
    expect(media.metadataTrust, MediaMetadataTrust.untrustedOriginal);
    expect(
      () => CaptureRequest(
        businessSubjectId: 'task 1',
        captureSessionId: 'capture-3',
        subject: CaptureSubject.meterNameplate,
      ),
      throwsArgumentError,
    );
    expect(() => _capturedMedia(digestHex: 'ABC'), throwsArgumentError);
    expect(
      () => _capturedMedia(privateTemporaryUri: 'https://example/photo.jpg'),
      throwsArgumentError,
    );
  });

  test('secure byte values are copied and read-only', () {
    final Uint8List source = Uint8List.fromList(<int>[1, 2, 3]);
    final WrappedKey wrapped = WrappedKey(
      keyId: 'key-1',
      suiteId: 'suite-1',
      bytes: source,
    );
    source[0] = 9;

    expect(wrapped.bytes, <int>[1, 2, 3]);
    expect(() => wrapped.bytes[0] = 7, throwsUnsupportedError);
    expect(
      () => WrappedKey(keyId: 'key-1', suiteId: 'suite-1', bytes: Uint8List(0)),
      throwsArgumentError,
    );
  });

  test('signing preimage binds purpose and domain and freezes message', () {
    final Uint8List source = Uint8List.fromList(<int>[1, 2, 3]);
    final SigningRequest request = SigningRequest(
      keyId: 'device-1',
      purpose: SigningPurpose.returnPackage,
      domain: 'com.ethanbird.meter-position.return-package.v1',
      canonicalMessage: source,
    );
    source[0] = 9;
    final Uint8List returnPreimage = request.domainSeparatedPreimage();
    final Uint8List ackPreimage = SigningRequest(
      keyId: 'device-1',
      purpose: SigningPurpose.taskAcknowledgement,
      domain: 'com.ethanbird.meter-position.return-package.v1',
      canonicalMessage: Uint8List.fromList(<int>[1, 2, 3]),
    ).domainSeparatedPreimage();

    expect(request.canonicalMessage, <int>[1, 2, 3]);
    expect(() => request.canonicalMessage[0] = 7, throwsUnsupportedError);
    expect(returnPreimage, isNot(equals(ackPreimage)));
    expect(() => returnPreimage[0] = 7, throwsUnsupportedError);
    expect(
      () => SigningRequest(
        keyId: 'device-1',
        purpose: SigningPurpose.returnPackage,
        domain: 'RETURN PACKAGE',
        canonicalMessage: Uint8List.fromList(<int>[1]),
      ),
      throwsArgumentError,
    );
  });
}

CapturedMedia _capturedMedia({
  String digestHex =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  String privateTemporaryUri = 'content://app.private/photo/1',
}) {
  final DateTime capturedAt = DateTime.utc(2026, 8, 19);
  return CapturedMedia(
    businessSubjectId: 'task-1',
    captureSessionId: 'capture-1',
    subject: CaptureSubject.meterNameplate,
    privateTemporaryUri: privateTemporaryUri,
    mediaType: 'image/jpeg',
    sizeBytes: 20,
    digestAlgorithm: 'SHA-256',
    digestHex: digestHex,
    capturedAt: capturedAt,
    origin: MediaOrigin.appCamera,
    storageScope: MediaStorageScope.applicationPrivateTemporary,
    metadataTrust: MediaMetadataTrust.untrustedOriginal,
    lifecycle: MediaLifecycle.consumeThenDelete,
    temporaryUriExpiresAt: capturedAt.add(const Duration(minutes: 15)),
  );
}

final class _TestScanner extends ScannerPort {
  bool emit(ScanSession session, String rawValue) => publishCandidate(
    session: session,
    rawValue: rawValue,
    format: ScanFormat.qrCode,
    capturedAt: DateTime.now().toUtc(),
    monotonicMilliseconds: 1,
  );

  @override
  Future<void> onDisposeScanner() async {}

  @override
  Future<void> onStartSession(ScanSession session) async {}

  @override
  Future<void> onStopSession(ScanSession session) async {}
}
