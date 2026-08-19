import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

enum PlatformCapability { scanner, foregroundLocation, secureCamera, secureKey }

enum PlatformFailureCode {
  unavailable,
  permissionDenied,
  permissionDeniedForever,
  cancelled,
  timeout,
  invalidResult,
  storageFull,
  keyUnavailable,
  operationFailed,
}

final class PlatformCapabilityException implements Exception {
  const PlatformCapabilityException({
    required this.capability,
    required this.code,
    required this.message,
    this.diagnosticCode,
  });

  final PlatformCapability capability;
  final PlatformFailureCode code;
  final String message;
  final String? diagnosticCode;

  @override
  String toString() => '${capability.name}/${code.name}: $message';
}

enum ScanPurpose { enclosureIdentity, meterIdentity }

enum ScanFormat { qrCode, dataMatrix, code128, ean13, unknown }

/// An opaque capability for exactly one scanner run.
///
/// The private constructor deliberately prevents application code from
/// synthesising a handle. A handle is owned by the [ScannerPort] instance that
/// issued it and equality is therefore object identity, not [sessionId].
final class ScanSession {
  ScanSession._({
    required Object owner,
    required this.sessionId,
    required this.purpose,
  }) : _owner = owner;

  final Object _owner;
  final String sessionId;
  final ScanPurpose purpose;
}

final class ScanCandidate {
  ScanCandidate._({
    required this.session,
    required this.rawValue,
    required this.format,
    required this.capturedAt,
    required this.monotonicMilliseconds,
  }) {
    if (rawValue.trim().isEmpty) {
      throw ArgumentError.value(rawValue, 'rawValue', 'must not be blank');
    }
    _requireUtc(capturedAt, 'capturedAt');
    if (monotonicMilliseconds < 0) {
      throw ArgumentError.value(
        monotonicMilliseconds,
        'monotonicMilliseconds',
        'must be non-negative',
      );
    }
  }

  /// The unforgeable scanner session that produced this candidate.
  final ScanSession session;

  /// Stable diagnostics/audit echo. Security checks must compare [session] by
  /// identity instead of trusting this printable identifier alone.
  String get sessionId => session.sessionId;

  ScanPurpose get purpose => session.purpose;
  final String rawValue;
  final ScanFormat format;
  final DateTime capturedAt;
  final int monotonicMilliseconds;
}

/// Session-safe scanner lifecycle.
///
/// Implementations extend this base class and implement the three `on*` hooks.
/// The base class serialises lifecycle transitions, issues opaque handles and
/// rejects foreign/stale handles. Candidates can only be published through
/// [publishCandidate], which discards callbacks from a stopped session. This
/// prevents a late plugin callback from being rebound to a newer business task.
abstract base class ScannerPort {
  ScannerPort();

  final Object _sessionOwner = Object();
  final Random _secureRandom = Random.secure();
  final StreamController<ScanCandidate> _candidateController =
      StreamController<ScanCandidate>.broadcast(sync: true);
  Future<void> _lifecycleTail = Future<void>.value();
  ScanSession? _activeSession;
  bool _disposed = false;

  Stream<ScanCandidate> get candidates => _candidateController.stream;

  Future<ScanSession> start(ScanPurpose purpose) {
    return _serialise<ScanSession>(() async {
      _requireNotDisposed();
      if (_activeSession != null) {
        throw const PlatformCapabilityException(
          capability: PlatformCapability.scanner,
          code: PlatformFailureCode.invalidResult,
          message: '已有扫码会话正在运行',
          diagnosticCode: 'SCAN_SESSION_ALREADY_ACTIVE',
        );
      }
      final ScanSession session = ScanSession._(
        owner: _sessionOwner,
        sessionId: _newSessionId(),
        purpose: purpose,
      );
      // Mark active before the hook so a synchronous plugin callback is bound
      // to this exact handle. A failed start revokes the handle immediately.
      _activeSession = session;
      try {
        await onStartSession(session);
      } on Object {
        _activeSession = null;
        rethrow;
      }
      return session;
    });
  }

  Future<void> stop(ScanSession session) {
    return _serialise<void>(() async {
      _requireOwnedSession(session);
      if (!identical(_activeSession, session)) {
        throw const PlatformCapabilityException(
          capability: PlatformCapability.scanner,
          code: PlatformFailureCode.invalidResult,
          message: '扫码会话已停止或已被替换',
          diagnosticCode: 'SCAN_SESSION_STALE',
        );
      }
      // Revoke before awaiting cancellation so queued/late callbacks are
      // discarded even while the native scanner is still winding down.
      _activeSession = null;
      await onStopSession(session);
    });
  }

  /// Releases the active session, native resources and candidate stream once.
  Future<void> dispose() {
    return _serialise<void>(() async {
      if (_disposed) {
        return;
      }
      _disposed = true;
      final ScanSession? active = _activeSession;
      _activeSession = null;
      Object? firstError;
      StackTrace? firstStackTrace;
      if (active != null) {
        try {
          await onStopSession(active);
        } on Object catch (error, stackTrace) {
          firstError = error;
          firstStackTrace = stackTrace;
        }
      }
      try {
        await onDisposeScanner();
      } on Object catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
      await _candidateController.close();
      if (firstError != null) {
        Error.throwWithStackTrace(firstError, firstStackTrace!);
      }
    });
  }

  /// Implementation hook. Do not call from application code.
  Future<void> onStartSession(ScanSession session);

  /// Implementation hook. Do not call from application code.
  Future<void> onStopSession(ScanSession session);

  /// Implementation hook. Do not call from application code.
  Future<void> onDisposeScanner();

  /// Publishes only when [session] remains the exact active capability.
  /// Returns false when a late/stale callback was intentionally discarded.
  bool publishCandidate({
    required ScanSession session,
    required String rawValue,
    required ScanFormat format,
    required DateTime capturedAt,
    required int monotonicMilliseconds,
  }) {
    if (_disposed || !identical(_activeSession, session)) {
      return false;
    }
    _candidateController.add(
      ScanCandidate._(
        session: session,
        rawValue: rawValue,
        format: format,
        capturedAt: capturedAt,
        monotonicMilliseconds: monotonicMilliseconds,
      ),
    );
    return true;
  }

  /// Publishes plugin errors only while [session] is still active.
  bool publishCandidateError(
    ScanSession session,
    Object error, [
    StackTrace? stackTrace,
  ]) {
    if (_disposed || !identical(_activeSession, session)) {
      return false;
    }
    _candidateController.addError(error, stackTrace);
    return true;
  }

  Future<T> _serialise<T>(Future<T> Function() action) {
    final Completer<T> result = Completer<T>();
    _lifecycleTail = _lifecycleTail.then((_) async {
      try {
        result.complete(await action());
      } on Object catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }

  void _requireOwnedSession(ScanSession session) {
    if (!identical(session._owner, _sessionOwner)) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.scanner,
        code: PlatformFailureCode.invalidResult,
        message: '扫码会话不属于此扫码器',
        diagnosticCode: 'SCAN_SESSION_FOREIGN',
      );
    }
  }

  void _requireNotDisposed() {
    if (_disposed) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.scanner,
        code: PlatformFailureCode.unavailable,
        message: '扫码器已释放',
        diagnosticCode: 'SCANNER_DISPOSED',
      );
    }
  }

  String _newSessionId() {
    final StringBuffer value = StringBuffer();
    for (int index = 0; index < 16; index += 1) {
      value.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return value.toString();
  }
}

final class LocationRequest {
  LocationRequest({
    this.sampleDuration = const Duration(seconds: 10),
    this.timeout = const Duration(seconds: 20),
    this.minimumSampleCount = 3,
    this.maximumSampleCount = 15,
    this.desiredAccuracyMetres = 20,
  }) {
    if (sampleDuration <= Duration.zero || timeout < sampleDuration) {
      throw ArgumentError('timeout must cover a positive sample duration');
    }
    if (minimumSampleCount < 1 || maximumSampleCount < minimumSampleCount) {
      throw ArgumentError('sample count bounds are invalid');
    }
    if (!desiredAccuracyMetres.isFinite || desiredAccuracyMetres <= 0) {
      throw ArgumentError.value(
        desiredAccuracyMetres,
        'desiredAccuracyMetres',
        'must be finite and positive',
      );
    }
  }

  final Duration sampleDuration;
  final Duration timeout;
  final int minimumSampleCount;
  final int maximumSampleCount;
  final double desiredAccuracyMetres;
}

final class LocationFix {
  LocationFix({
    required this.longitude,
    required this.latitude,
    required this.horizontalAccuracyMetres,
    required this.provider,
    required this.fixTime,
    required this.monotonicMilliseconds,
    this.mockLocationSignal = false,
  }) {
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw ArgumentError.value(
        longitude,
        'longitude',
        'must be in [-180, 180]',
      );
    }
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError.value(latitude, 'latitude', 'must be in [-90, 90]');
    }
    if (!horizontalAccuracyMetres.isFinite || horizontalAccuracyMetres < 0) {
      throw ArgumentError.value(
        horizontalAccuracyMetres,
        'horizontalAccuracyMetres',
        'must be finite and non-negative',
      );
    }
    if (provider.trim().isEmpty) {
      throw ArgumentError.value(provider, 'provider', 'must not be blank');
    }
    _requireUtc(fixTime, 'fixTime');
    if (monotonicMilliseconds < 0) {
      throw ArgumentError.value(
        monotonicMilliseconds,
        'monotonicMilliseconds',
        'must be non-negative',
      );
    }
  }

  final double longitude;
  final double latitude;
  final double horizontalAccuracyMetres;
  final String provider;
  final DateTime fixTime;
  final int monotonicMilliseconds;
  final bool mockLocationSignal;
}

enum LocationQuality { usable, lowQuality, unavailable }

final class LocationSessionResult {
  LocationSessionResult({
    required this.quality,
    required Iterable<LocationFix> fixes,
    required this.startedAt,
    required this.completedAt,
    this.reasonCode,
  }) : fixes = UnmodifiableListView<LocationFix>(List<LocationFix>.of(fixes)) {
    _requireUtc(startedAt, 'startedAt');
    _requireUtc(completedAt, 'completedAt');
    if (completedAt.isBefore(startedAt)) {
      throw ArgumentError('completedAt cannot precede startedAt');
    }
    if (quality == LocationQuality.usable && this.fixes.isEmpty) {
      throw ArgumentError(
        'a usable location session requires at least one fix',
      );
    }
  }

  final LocationQuality quality;
  final List<LocationFix> fixes;
  final DateTime startedAt;
  final DateTime completedAt;
  final String? reasonCode;
}

abstract interface class ForegroundLocationPort {
  Future<LocationSessionResult> sample(LocationRequest request);
}

enum CaptureSubject {
  entrance,
  routeLandmark,
  enclosureOverview,
  enclosureInterior,
  meterSlot,
  meterNameplate,
  fieldException,
}

enum MediaOrigin { appCamera, importedMedia }

/// Storage attestation made by a camera adapter.
///
/// This does not mean the file is encrypted. It only states that the URI is in
/// the application's private temporary sandbox and is not a durable attachment.
enum MediaStorageScope { applicationPrivateTemporary }

/// Trust level of metadata embedded by the source camera/image.
enum MediaMetadataTrust { untrustedOriginal, trustedSanitized }

/// The consumer must atomically ingest the bytes, then delete the temporary
/// source no later than [CapturedMedia.temporaryUriExpiresAt].
enum MediaLifecycle { consumeThenDelete }

final class CaptureRequest {
  CaptureRequest({
    required this.businessSubjectId,
    required this.captureSessionId,
    required this.subject,
    this.maximumBytes = 20 * 1024 * 1024,
    this.allowImportedMedia = false,
  }) {
    _requireOpaqueIdentifier(businessSubjectId, 'businessSubjectId');
    _requireOpaqueIdentifier(captureSessionId, 'captureSessionId');
    if (maximumBytes < 1 || maximumBytes > 100 * 1024 * 1024) {
      throw ArgumentError.value(
        maximumBytes,
        'maximumBytes',
        'must be in [1, 104857600]',
      );
    }
  }

  /// Stable business object being evidenced (for example, a task or meter ID).
  final String businessSubjectId;

  /// One explicit UI/workflow capture attempt. It must not be reused when the
  /// operator moves to another task or subject.
  final String captureSessionId;
  final CaptureSubject subject;
  final int maximumBytes;
  final bool allowImportedMedia;
}

@Deprecated('Use CaptureRequest; capture context is mandatory.')
typedef CapturePolicy = CaptureRequest;

final class CapturedMedia {
  CapturedMedia({
    required this.businessSubjectId,
    required this.captureSessionId,
    required this.subject,
    required this.privateTemporaryUri,
    required this.mediaType,
    required this.sizeBytes,
    required this.digestAlgorithm,
    required this.digestHex,
    required this.capturedAt,
    required this.origin,
    required this.storageScope,
    required this.metadataTrust,
    required this.lifecycle,
    required this.temporaryUriExpiresAt,
  }) {
    _requireOpaqueIdentifier(businessSubjectId, 'businessSubjectId');
    _requireOpaqueIdentifier(captureSessionId, 'captureSessionId');
    _requirePrivateTemporaryUri(privateTemporaryUri);
    if (!_mediaTypePattern.hasMatch(mediaType) || mediaType.length > 127) {
      throw ArgumentError.value(
        mediaType,
        'mediaType',
        'must be a canonical lowercase media type',
      );
    }
    if (sizeBytes < 1) {
      throw ArgumentError.value(sizeBytes, 'sizeBytes', 'must be positive');
    }
    final int? expectedDigestLength = switch (digestAlgorithm) {
      'SHA-256' => 64,
      'SHA-512' => 128,
      _ => null,
    };
    if (expectedDigestLength == null ||
        digestHex.length != expectedDigestLength ||
        !_lowerHexPattern.hasMatch(digestHex)) {
      throw ArgumentError.value(
        '$digestAlgorithm:$digestHex',
        'digest',
        'must use a supported algorithm and canonical lowercase hexadecimal',
      );
    }
    _requireUtc(capturedAt, 'capturedAt');
    _requireUtc(temporaryUriExpiresAt, 'temporaryUriExpiresAt');
    if (!temporaryUriExpiresAt.isAfter(capturedAt) ||
        temporaryUriExpiresAt.difference(capturedAt) >
            const Duration(hours: 24)) {
      throw ArgumentError.value(
        temporaryUriExpiresAt,
        'temporaryUriExpiresAt',
        'must be after capturedAt and no more than 24 hours later',
      );
    }
  }

  final String businessSubjectId;
  final String captureSessionId;
  final CaptureSubject subject;

  /// URI to an app-private temporary object. It can disappear before the
  /// advisory expiry under OS storage pressure and must never be persisted as
  /// the durable attachment reference.
  final String privateTemporaryUri;
  final String mediaType;
  final int sizeBytes;
  final String digestAlgorithm;
  final String digestHex;
  final DateTime capturedAt;
  final MediaOrigin origin;
  final MediaStorageScope storageScope;
  final MediaMetadataTrust metadataTrust;
  final MediaLifecycle lifecycle;

  /// Advisory upper bound, not a durability promise. Consume immediately.
  final DateTime temporaryUriExpiresAt;
}

abstract interface class SecureCameraPort {
  Future<CapturedMedia> capture(CaptureRequest request);
}

final class SecureKeyDescriptor {
  SecureKeyDescriptor({
    required this.keyId,
    required this.algorithm,
    required this.hardwareBacked,
    required this.exportable,
  }) {
    _requireOpaqueIdentifier(keyId, 'keyId');
    _requireAlgorithm(algorithm);
  }

  final String keyId;
  final String algorithm;
  final bool hardwareBacked;
  final bool exportable;
}

final class WrappedKey {
  WrappedKey({
    required this.keyId,
    required this.suiteId,
    required Uint8List bytes,
  }) : bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    _requireOpaqueIdentifier(keyId, 'keyId');
    _requireProtocolToken(suiteId, 'suiteId');
    if (this.bytes.isEmpty || this.bytes.length > 64 * 1024) {
      throw ArgumentError.value(
        bytes.length,
        'bytes.length',
        'must be in [1, 65536]',
      );
    }
  }

  final String keyId;
  final String suiteId;
  final Uint8List bytes;
}

enum SigningPurpose { returnPackage, taskAcknowledgement, auditCheckpoint }

/// Immutable signing request with mandatory protocol-domain separation.
final class SigningRequest {
  SigningRequest({
    required this.keyId,
    required this.purpose,
    required this.domain,
    required Uint8List canonicalMessage,
  }) : canonicalMessage = Uint8List.fromList(
         canonicalMessage,
       ).asUnmodifiableView() {
    _requireOpaqueIdentifier(keyId, 'keyId');
    _requireSigningDomain(domain);
    if (this.canonicalMessage.isEmpty ||
        this.canonicalMessage.length > 32 * 1024 * 1024) {
      throw ArgumentError.value(
        canonicalMessage.length,
        'canonicalMessage.length',
        'must be in [1, 33554432]',
      );
    }
  }

  final String keyId;
  final SigningPurpose purpose;
  final String domain;
  final Uint8List canonicalMessage;

  /// Bytes that a [SecureKeyPort] implementation must actually sign.
  ///
  /// Every field is length-prefixed beneath a fixed versioned prefix. Merely
  /// echoing [purpose]/[domain] in metadata without signing this preimage is a
  /// contract violation.
  Uint8List domainSeparatedPreimage() {
    final Uint8List prefix = Uint8List.fromList(
      utf8.encode('meter-position/platform-signature/v1'),
    );
    final Uint8List purposeBytes = Uint8List.fromList(
      utf8.encode(_signingPurposeWireName(purpose)),
    );
    final Uint8List domainBytes = Uint8List.fromList(utf8.encode(domain));
    final BytesBuilder builder = BytesBuilder(copy: false)
      ..add(prefix)
      ..addByte(0)
      ..add(_uint32BigEndian(purposeBytes.length))
      ..add(purposeBytes)
      ..add(_uint32BigEndian(domainBytes.length))
      ..add(domainBytes)
      ..add(_uint32BigEndian(canonicalMessage.length))
      ..add(canonicalMessage);
    return builder.takeBytes().asUnmodifiableView();
  }
}

final class PlatformSignature {
  PlatformSignature({
    required this.keyId,
    required this.algorithm,
    required this.purpose,
    required this.domain,
    required Uint8List bytes,
  }) : bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    _requireOpaqueIdentifier(keyId, 'keyId');
    _requireAlgorithm(algorithm);
    _requireSigningDomain(domain);
    if (this.bytes.isEmpty || this.bytes.length > 64 * 1024) {
      throw ArgumentError.value(
        bytes.length,
        'bytes.length',
        'must be in [1, 65536]',
      );
    }
  }

  final String keyId;
  final String algorithm;
  final SigningPurpose purpose;
  final String domain;
  final Uint8List bytes;
}

/// Opaque, normally native-backed decryptor. The content key never crosses the
/// interface into Dart. Plaintext chunks still require prompt consumption and
/// must not be retained by implementations.
abstract interface class OpaqueDecryptStreamHandle {
  String get keyId;

  String get suiteId;

  Stream<Uint8List> decrypt({
    required Stream<Uint8List> ciphertext,
    required Uint8List associatedData,
  });

  Future<void> close();
}

abstract interface class SecureKeyPort {
  Future<SecureKeyDescriptor> describeKey(String keyId);

  /// Signs [SigningRequest.domainSeparatedPreimage], never the raw message.
  Future<PlatformSignature> sign(SigningRequest request);

  Future<OpaqueDecryptStreamHandle> openDecryptStream(WrappedKey wrappedKey);

  /// Raw content-key export is prohibited in production implementations.
  /// Prefer [openDecryptStream]. Shipped adapters should fail closed here.
  @Deprecated(
    'Raw key export is forbidden in production; use openDecryptStream.',
  )
  Future<Uint8List> unwrapKey(WrappedKey wrappedKey);
}

void _requireUtc(DateTime value, String name) {
  if (!value.isUtc) {
    throw ArgumentError.value(value, name, 'must be UTC');
  }
}

final RegExp _opaqueIdentifierPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._:@/-]{0,127}$',
);
final RegExp _protocolTokenPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._+-]{0,127}$',
);
final RegExp _signingDomainPattern = RegExp(
  r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$',
);
final RegExp _mediaTypePattern = RegExp(
  r'^[a-z0-9][a-z0-9!#$&^_.+-]*/[a-z0-9][a-z0-9!#$&^_.+-]*$',
);
final RegExp _lowerHexPattern = RegExp(r'^[0-9a-f]+$');

void _requireOpaqueIdentifier(String value, String name) {
  if (!_opaqueIdentifierPattern.hasMatch(value)) {
    throw ArgumentError.value(
      value,
      name,
      'must be 1-128 canonical safe ASCII characters',
    );
  }
}

void _requireProtocolToken(String value, String name) {
  if (!_protocolTokenPattern.hasMatch(value)) {
    throw ArgumentError.value(
      value,
      name,
      'must be a canonical protocol token',
    );
  }
}

void _requireAlgorithm(String value) {
  _requireProtocolToken(value, 'algorithm');
}

void _requireSigningDomain(String value) {
  if (value.length > 128 || !_signingDomainPattern.hasMatch(value)) {
    throw ArgumentError.value(
      value,
      'domain',
      'must be a lowercase dotted protocol domain of at most 128 characters',
    );
  }
}

void _requirePrivateTemporaryUri(String value) {
  if (value.isEmpty || value.length > 4096) {
    throw ArgumentError.value(
      value,
      'privateTemporaryUri',
      'must be 1-4096 characters',
    );
  }
  final Uri? uri = Uri.tryParse(value);
  if (uri == null ||
      !uri.hasScheme ||
      (uri.scheme != 'file' && uri.scheme != 'content') ||
      uri.hasFragment ||
      (uri.scheme == 'file' && !uri.path.startsWith('/'))) {
    throw ArgumentError.value(
      value,
      'privateTemporaryUri',
      'must be an absolute file: or content: URI without a fragment',
    );
  }
}

String _signingPurposeWireName(SigningPurpose purpose) => switch (purpose) {
  SigningPurpose.returnPackage => 'return-package',
  SigningPurpose.taskAcknowledgement => 'task-acknowledgement',
  SigningPurpose.auditCheckpoint => 'audit-checkpoint',
};

Uint8List _uint32BigEndian(int value) {
  final ByteData data = ByteData(4)..setUint32(0, value, Endian.big);
  return data.buffer.asUint8List();
}
