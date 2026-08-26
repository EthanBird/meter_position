import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/application/field_capability_coordinator.dart';
import 'package:locator_field/src/data/platform/secure_storage_key_adapter.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

void main() {
  test('扫码成功后停止失败会显式上报，不能静默遗留相机会话', () async {
    final FieldCapabilityCoordinator coordinator = _coordinator(
      scanner: _StopFailingScanner(),
    );

    await expectLater(
      coordinator.scanFirst(
        ScanPurpose.meterIdentity,
        timeout: const Duration(seconds: 1),
      ),
      throwsA(
        isA<FieldCapabilityFailure>()
            .having(
              (FieldCapabilityFailure value) => value.action,
              'action',
              '停止扫码',
            )
            .having(
              (FieldCapabilityFailure value) => value.diagnosticCode,
              'diagnosticCode',
              'STOP_FAILED',
            ),
      ),
    );
  });

  test('拍照权限拒绝映射为稳定的外勤领域错误', () async {
    final FieldCapabilityCoordinator coordinator = _coordinator(
      camera: _DeniedCamera(),
    );

    await expectLater(
      coordinator.captureEvidence(
        CaptureRequest(
          businessSubjectId: 'task-1/meter-1',
          captureSessionId: 'capture-1',
          subject: CaptureSubject.meterNameplate,
        ),
      ),
      throwsA(
        isA<FieldCapabilityFailure>()
            .having(
              (FieldCapabilityFailure value) => value.code,
              'code',
              FieldCapabilityFailureCode.permissionDenied,
            )
            .having(
              (FieldCapabilityFailure value) => value.action,
              'action',
              '拍照',
            ),
      ),
    );
  });

  test('定位能力不可用不会降级成伪造坐标', () async {
    final FieldCapabilityCoordinator coordinator = _coordinator(
      location: _UnavailableLocation(),
    );

    await expectLater(
      coordinator.sampleLocation(LocationRequest()),
      throwsA(
        isA<FieldCapabilityFailure>().having(
          (FieldCapabilityFailure value) => value.code,
          'code',
          FieldCapabilityFailureCode.unavailable,
        ),
      ),
    );
  });

  test('密钥不可用时签名失败关闭', () async {
    final FieldCapabilityCoordinator coordinator = _coordinator(
      key: _UnavailableKey(),
    );

    await expectLater(
      coordinator.signReturn(
        keyId: 'device-signing',
        canonicalMessage: Uint8List.fromList(<int>[1, 2, 3]),
      ),
      throwsA(
        isA<FieldCapabilityFailure>().having(
          (FieldCapabilityFailure value) => value.code,
          'code',
          FieldCapabilityFailureCode.unavailable,
        ),
      ),
    );
  });

  test('软件 HMAC adapter 默认不允许充当生产 Return 签名', () async {
    final SecureStorageKeyAdapter adapter = SecureStorageKeyAdapter();

    await expectLater(
      adapter.sign(
        SigningRequest(
          keyId: 'device-signing',
          purpose: SigningPurpose.returnPackage,
          domain: FieldCapabilityCoordinator.returnPackageSigningDomain,
          canonicalMessage: Uint8List.fromList(<int>[1, 2, 3]),
        ),
      ),
      throwsA(
        isA<PlatformCapabilityException>().having(
          (PlatformCapabilityException value) => value.diagnosticCode,
          'diagnosticCode',
          'PRODUCTION_SIGNER_FAIL_CLOSED',
        ),
      ),
    );
  });

  test('即使算法改名，软件可导出 key 仍不能签正式 Return', () async {
    final FieldCapabilityCoordinator coordinator = _coordinator(
      key: _SoftwareRenamedKey(),
    );

    await expectLater(
      coordinator.signReturn(
        keyId: 'dev',
        canonicalMessage: Uint8List.fromList(<int>[1]),
      ),
      throwsA(
        isA<FieldCapabilityFailure>().having(
          (FieldCapabilityFailure value) => value.diagnosticCode,
          'diagnosticCode',
          'UNTRUSTED_SIGNING_KEY',
        ),
      ),
    );
  });
}

FieldCapabilityCoordinator _coordinator({
  ScannerPort? scanner,
  ForegroundLocationPort? location,
  SecureCameraPort? camera,
  SecureKeyPort? key,
}) => FieldCapabilityCoordinator(
  scanner: scanner ?? _IdleScanner(),
  location: location ?? _UnavailableLocation(),
  camera: camera ?? _DeniedCamera(),
  key: key ?? _UnavailableKey(),
);

final class _IdleScanner extends ScannerPort {
  @override
  Future<void> onDisposeScanner() async {}

  @override
  Future<void> onStartSession(ScanSession session) async {}

  @override
  Future<void> onStopSession(ScanSession session) async {}
}

final class _StopFailingScanner extends ScannerPort {
  Timer? _candidateTimer;

  @override
  Future<void> onDisposeScanner() async {
    _candidateTimer?.cancel();
  }

  @override
  Future<void> onStartSession(ScanSession session) async {
    _candidateTimer = Timer(Duration.zero, () {
      publishCandidate(
        session: session,
        rawValue: 'METER-001',
        format: ScanFormat.qrCode,
        capturedAt: DateTime.utc(2026, 8, 19),
        monotonicMilliseconds: 1,
      );
    });
  }

  @override
  Future<void> onStopSession(ScanSession session) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.scanner,
      code: PlatformFailureCode.operationFailed,
      message: 'native scanner stop failed',
      diagnosticCode: 'STOP_FAILED',
    );
  }
}

final class _UnavailableLocation implements ForegroundLocationPort {
  @override
  Future<LocationSessionResult> sample(LocationRequest request) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.foregroundLocation,
      code: PlatformFailureCode.unavailable,
      message: '定位服务未开启',
    );
  }
}

final class _DeniedCamera implements SecureCameraPort {
  @override
  Future<CapturedMedia> capture(CaptureRequest request) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureCamera,
      code: PlatformFailureCode.permissionDenied,
      message: '用户拒绝相机权限',
    );
  }
}

final class _UnavailableKey implements SecureKeyPort {
  @override
  Future<SecureKeyDescriptor> describeKey(String keyId) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.keyUnavailable,
      message: '密钥不可用',
    );
  }

  @override
  Future<OpaqueDecryptStreamHandle> openDecryptStream(WrappedKey wrappedKey) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.unavailable,
      message: '解密流不可用',
    );
  }

  @override
  Future<PlatformSignature> sign(SigningRequest request) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.keyUnavailable,
      message: '密钥不可用',
    );
  }

  @override
  Future<Uint8List> unwrapKey(WrappedKey wrappedKey) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.unavailable,
      message: '解封装不可用',
    );
  }
}

final class _SoftwareRenamedKey implements SecureKeyPort {
  @override
  Future<SecureKeyDescriptor> describeKey(String keyId) async {
    return SecureKeyDescriptor(
      keyId: keyId,
      algorithm: 'ED25519',
      hardwareBacked: false,
      exportable: true,
    );
  }

  @override
  Future<OpaqueDecryptStreamHandle> openDecryptStream(WrappedKey wrappedKey) {
    throw UnsupportedError('not used');
  }

  @override
  Future<PlatformSignature> sign(SigningRequest request) async {
    return PlatformSignature(
      keyId: request.keyId,
      algorithm: 'ED25519',
      purpose: request.purpose,
      domain: request.domain,
      bytes: Uint8List.fromList(<int>[1]),
    );
  }

  @override
  Future<Uint8List> unwrapKey(WrappedKey wrappedKey) {
    throw UnsupportedError('not used');
  }
}
