import 'dart:async';
import 'dart:typed_data';

import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

enum FieldCapabilityFailureCode {
  permissionDenied,
  permissionDeniedForever,
  unavailable,
  cancelled,
  timeout,
  invalidResult,
  operationFailed,
}

final class FieldCapabilityFailure implements Exception {
  const FieldCapabilityFailure({
    required this.action,
    required this.code,
    required this.message,
    this.diagnosticCode,
  });

  final String action;
  final FieldCapabilityFailureCode code;
  final String message;
  final String? diagnosticCode;

  @override
  String toString() => '$action/${code.name}: $message';
}

/// 将可替换的平台 Port 转成外勤业务动作，并统一失败语义。
final class FieldCapabilityCoordinator {
  const FieldCapabilityCoordinator({
    required this.scanner,
    required this.location,
    required this.camera,
    required this.key,
  });

  final ScannerPort scanner;
  final ForegroundLocationPort location;
  final SecureCameraPort camera;
  final SecureKeyPort key;

  static const String returnPackageSigningDomain =
      'com.ethanbird.meter-position.return-package.v1';

  Future<ScanCandidate> scanFirst(
    ScanPurpose purpose, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    ScanSession? session;
    ScanCandidate? candidate;
    Object? primaryError;
    StackTrace? primaryStackTrace;
    try {
      final ScanSession activeSession = await scanner.start(purpose);
      session = activeSession;
      candidate = await scanner.candidates
          .where(
            (ScanCandidate candidate) =>
                identical(candidate.session, activeSession) &&
                candidate.sessionId == activeSession.sessionId &&
                candidate.purpose == purpose,
          )
          .first
          .timeout(timeout);
    } on PlatformCapabilityException catch (error, stackTrace) {
      primaryError = _map('扫码', error);
      primaryStackTrace = stackTrace;
    } on TimeoutException catch (_, stackTrace) {
      primaryError = const FieldCapabilityFailure(
        action: '扫码',
        code: FieldCapabilityFailureCode.timeout,
        message: '在限定时间内未识别到有效编码',
        diagnosticCode: 'SCAN_TIMEOUT',
      );
      primaryStackTrace = stackTrace;
    } on Object catch (error, stackTrace) {
      primaryError = error;
      primaryStackTrace = stackTrace;
    }

    Object? stopError;
    StackTrace? stopStackTrace;
    final ScanSession? sessionToStop = session;
    if (sessionToStop != null) {
      try {
        await scanner.stop(sessionToStop);
      } on PlatformCapabilityException catch (error, stackTrace) {
        stopError = _map('停止扫码', error);
        stopStackTrace = stackTrace;
      } on Object catch (error, stackTrace) {
        stopError = error;
        stopStackTrace = stackTrace;
      }
    }

    if (primaryError != null) {
      Error.throwWithStackTrace(primaryError, primaryStackTrace!);
    }
    if (stopError != null) {
      Error.throwWithStackTrace(stopError, stopStackTrace!);
    }
    return candidate!;
  }

  Future<LocationSessionResult> sampleLocation(LocationRequest request) async {
    try {
      return await location.sample(request);
    } on PlatformCapabilityException catch (error) {
      throw _map('定位', error);
    }
  }

  Future<CapturedMedia> captureEvidence(CaptureRequest request) async {
    try {
      final CapturedMedia media = await camera.capture(request);
      if (media.businessSubjectId != request.businessSubjectId ||
          media.captureSessionId != request.captureSessionId ||
          media.subject != request.subject ||
          media.sizeBytes > request.maximumBytes ||
          (!request.allowImportedMedia &&
              media.origin == MediaOrigin.importedMedia) ||
          media.storageScope != MediaStorageScope.applicationPrivateTemporary ||
          media.metadataTrust != MediaMetadataTrust.untrustedOriginal ||
          media.lifecycle != MediaLifecycle.consumeThenDelete ||
          !media.temporaryUriExpiresAt.isAfter(DateTime.now().toUtc())) {
        throw const PlatformCapabilityException(
          capability: PlatformCapability.secureCamera,
          code: PlatformFailureCode.invalidResult,
          message: '照片结果与当前业务采集会话不一致',
          diagnosticCode: 'CAPTURE_RESULT_CONTEXT_MISMATCH',
        );
      }
      return media;
    } on PlatformCapabilityException catch (error) {
      throw _map('拍照', error);
    }
  }

  Future<PlatformSignature> signReturn({
    required String keyId,
    required Uint8List canonicalMessage,
  }) async {
    try {
      final SecureKeyDescriptor descriptor = await key.describeKey(keyId);
      if (!descriptor.hardwareBacked ||
          descriptor.exportable ||
          descriptor.keyId != keyId ||
          descriptor.algorithm.trim().isEmpty) {
        throw const FieldCapabilityFailure(
          action: '签名',
          code: FieldCapabilityFailureCode.unavailable,
          message: '正式回传要求硬件背书且不可导出的设备密钥',
          diagnosticCode: 'UNTRUSTED_SIGNING_KEY',
        );
      }
      final SigningRequest request = SigningRequest(
        keyId: keyId,
        purpose: SigningPurpose.returnPackage,
        domain: returnPackageSigningDomain,
        canonicalMessage: canonicalMessage,
      );
      final PlatformSignature signature = await key.sign(request);
      if (signature.keyId != descriptor.keyId ||
          signature.algorithm != descriptor.algorithm ||
          signature.purpose != request.purpose ||
          signature.domain != request.domain) {
        throw const FieldCapabilityFailure(
          action: '签名',
          code: FieldCapabilityFailureCode.invalidResult,
          message: '签名结果与设备密钥描述不一致',
          diagnosticCode: 'SIGNATURE_DESCRIPTOR_MISMATCH',
        );
      }
      return signature;
    } on PlatformCapabilityException catch (error) {
      throw _map('签名', error);
    }
  }

  static FieldCapabilityFailure _map(
    String action,
    PlatformCapabilityException error,
  ) {
    final FieldCapabilityFailureCode code = switch (error.code) {
      PlatformFailureCode.permissionDenied =>
        FieldCapabilityFailureCode.permissionDenied,
      PlatformFailureCode.permissionDeniedForever =>
        FieldCapabilityFailureCode.permissionDeniedForever,
      PlatformFailureCode.unavailable || PlatformFailureCode.keyUnavailable =>
        FieldCapabilityFailureCode.unavailable,
      PlatformFailureCode.cancelled => FieldCapabilityFailureCode.cancelled,
      PlatformFailureCode.timeout => FieldCapabilityFailureCode.timeout,
      PlatformFailureCode.invalidResult || PlatformFailureCode.storageFull =>
        FieldCapabilityFailureCode.invalidResult,
      PlatformFailureCode.operationFailed =>
        FieldCapabilityFailureCode.operationFailed,
    };
    return FieldCapabilityFailure(
      action: action,
      code: code,
      message: error.message,
      diagnosticCode: error.diagnosticCode,
    );
  }
}
