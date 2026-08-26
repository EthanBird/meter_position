import 'dart:async';

import 'package:locator_field/src/data/platform/platform_error_mapper.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// 基于 CameraX/ML Kit 的生产扫码适配器。
///
/// UI 可复用 [controller] 构建 `MobileScanner` 预览；业务层只依赖
/// [ScannerPort] 的候选流，不感知插件类型。
final class MobileScannerAdapter extends ScannerPort {
  MobileScannerAdapter({MobileScannerController? controller})
    : controller = controller ?? MobileScannerController(autoStart: false);

  final MobileScannerController controller;
  final Stopwatch _monotonicClock = Stopwatch()..start();
  StreamSubscription<BarcodeCapture>? _subscription;
  ScanSession? _adapterSession;

  @override
  Future<void> onStartSession(ScanSession session) async {
    _adapterSession = session;
    try {
      _subscription = controller.barcodes.listen(
        (BarcodeCapture capture) => _onCapture(session, capture),
        onError: (Object error, StackTrace stackTrace) {
          publishCandidateError(
            session,
            platformFailure(
              capability: PlatformCapability.scanner,
              error: error,
              operation: '扫码',
            ),
            stackTrace,
          );
        },
      );
      await controller.start();
    } on Object catch (error) {
      await _subscription?.cancel();
      _subscription = null;
      if (identical(_adapterSession, session)) {
        _adapterSession = null;
      }
      throw platformFailure(
        capability: PlatformCapability.scanner,
        error: error,
        operation: '启动扫码',
      );
    }
  }

  void _onCapture(ScanSession session, BarcodeCapture capture) {
    if (!identical(_adapterSession, session)) {
      return;
    }
    final DateTime capturedAt = DateTime.now().toUtc();
    for (final Barcode barcode in capture.barcodes) {
      final String? rawValue = barcode.rawValue;
      if (rawValue == null || rawValue.trim().isEmpty) {
        continue;
      }
      publishCandidate(
        session: session,
        rawValue: rawValue,
        format: _mapFormat(barcode.format),
        capturedAt: capturedAt,
        monotonicMilliseconds: _monotonicClock.elapsedMilliseconds,
      );
    }
  }

  @override
  Future<void> onStopSession(ScanSession session) async {
    if (!identical(_adapterSession, session)) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.scanner,
        code: PlatformFailureCode.invalidResult,
        message: '适配器扫码会话不匹配',
        diagnosticCode: 'SCANNER_ADAPTER_SESSION_MISMATCH',
      );
    }
    // Revoke the callback binding before awaiting native cancellation. A
    // queued capture from this subscription can no longer reach the port.
    _adapterSession = null;
    final StreamSubscription<BarcodeCapture>? subscription = _subscription;
    _subscription = null;
    Object? firstError;
    StackTrace? firstStackTrace;
    try {
      await subscription?.cancel();
    } on Object catch (error, stackTrace) {
      firstError = error;
      firstStackTrace = stackTrace;
    }
    try {
      await controller.stop();
    } on Object catch (error, stackTrace) {
      firstError ??= platformFailure(
        capability: PlatformCapability.scanner,
        error: error,
        operation: '停止扫码',
      );
      firstStackTrace ??= stackTrace;
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
  }

  @override
  Future<void> onDisposeScanner() async {
    _adapterSession = null;
    await _subscription?.cancel();
    _subscription = null;
    await controller.dispose();
  }

  static ScanFormat _mapFormat(BarcodeFormat format) => switch (format) {
    BarcodeFormat.qrCode => ScanFormat.qrCode,
    BarcodeFormat.dataMatrix => ScanFormat.dataMatrix,
    BarcodeFormat.code128 => ScanFormat.code128,
    BarcodeFormat.ean13 => ScanFormat.ean13,
    _ => ScanFormat.unknown,
  };
}
