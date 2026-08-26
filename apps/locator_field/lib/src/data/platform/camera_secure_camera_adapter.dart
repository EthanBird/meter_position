import 'dart:io';

import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:locator_field/src/data/platform/platform_error_mapper.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

/// 只允许应用内相机拍摄，文件由 camera 插件写入应用私有临时缓存目录。
/// 返回值必须再由后续的加密附件库原子接管；本 adapter 不承诺临时 URI 长期存在。
final class CameraSecureCameraAdapter implements SecureCameraPort {
  const CameraSecureCameraAdapter();

  @override
  Future<CapturedMedia> capture(CaptureRequest request) async {
    if (request.allowImportedMedia) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.secureCamera,
        code: PlatformFailureCode.invalidResult,
        message: '安全采集适配器不接受图库导入',
        diagnosticCode: 'IMPORTED_MEDIA_FORBIDDEN',
      );
    }

    CameraController? controller;
    File? ownedTemporaryFile;
    bool ownershipTransferred = false;
    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const PlatformCapabilityException(
          capability: PlatformCapability.secureCamera,
          code: PlatformFailureCode.unavailable,
          message: '设备没有可用相机',
          diagnosticCode: 'NO_CAMERA',
        );
      }
      final CameraDescription selected = cameras.firstWhere(
        (CameraDescription camera) =>
            camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      final XFile capture = await controller.takePicture();
      final File file = await _requirePrivateTemporaryFile(capture.path);
      ownedTemporaryFile = file;
      final FileStat beforeRead = await file.stat();
      final int sizeBytes = beforeRead.size;
      if (sizeBytes < 1 || sizeBytes > request.maximumBytes) {
        throw PlatformCapabilityException(
          capability: PlatformCapability.secureCamera,
          code: sizeBytes > request.maximumBytes
              ? PlatformFailureCode.storageFull
              : PlatformFailureCode.invalidResult,
          message: sizeBytes > request.maximumBytes
              ? '照片超过任务允许的大小'
              : '相机返回了空照片',
          diagnosticCode: 'CAPTURE_SIZE_$sizeBytes',
        );
      }
      // Read exactly the checked length. A second stat rejects replacement or
      // growth during hashing instead of trusting a mutable temporary path.
      final Digest digest = await sha256
          .bind(file.openRead(0, sizeBytes))
          .first;
      final FileStat afterRead = await file.stat();
      if (afterRead.type != FileSystemEntityType.file ||
          afterRead.size != beforeRead.size ||
          afterRead.modified != beforeRead.modified) {
        throw const PlatformCapabilityException(
          capability: PlatformCapability.secureCamera,
          code: PlatformFailureCode.invalidResult,
          message: '照片在校验过程中发生变化',
          diagnosticCode: 'CAPTURE_CHANGED_DURING_DIGEST',
        );
      }
      final DateTime capturedAt = DateTime.now().toUtc();
      final CapturedMedia media = CapturedMedia(
        businessSubjectId: request.businessSubjectId,
        captureSessionId: request.captureSessionId,
        subject: request.subject,
        privateTemporaryUri: Uri.file(file.path).toString(),
        mediaType: 'image/jpeg',
        sizeBytes: sizeBytes,
        digestAlgorithm: 'SHA-256',
        digestHex: digest.toString(),
        capturedAt: capturedAt,
        origin: MediaOrigin.appCamera,
        storageScope: MediaStorageScope.applicationPrivateTemporary,
        metadataTrust: MediaMetadataTrust.untrustedOriginal,
        lifecycle: MediaLifecycle.consumeThenDelete,
        temporaryUriExpiresAt: capturedAt.add(const Duration(minutes: 15)),
      );
      _requireRequestEcho(request, media);
      ownershipTransferred = true;
      return media;
    } on PlatformCapabilityException {
      rethrow;
    } on Object catch (error) {
      throw platformFailure(
        capability: PlatformCapability.secureCamera,
        error: error,
        operation: '安全拍照',
      );
    } finally {
      await controller?.dispose();
      if (!ownershipTransferred && ownedTemporaryFile != null) {
        await _deleteBestEffort(ownedTemporaryFile);
      }
    }
  }
}

Future<File> _requirePrivateTemporaryFile(String path) async {
  final File source = File(path).absolute;
  if (!await source.exists()) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureCamera,
      code: PlatformFailureCode.invalidResult,
      message: '相机没有返回可读取的临时照片',
      diagnosticCode: 'CAPTURE_FILE_MISSING',
    );
  }
  final String resolvedPath = await source.resolveSymbolicLinks();
  final String temporaryRoot = await Directory.systemTemp
      .resolveSymbolicLinks();
  final String prefix = temporaryRoot.endsWith(Platform.pathSeparator)
      ? temporaryRoot
      : '$temporaryRoot${Platform.pathSeparator}';
  if (!resolvedPath.startsWith(prefix)) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureCamera,
      code: PlatformFailureCode.invalidResult,
      message: '相机返回路径不在应用私有临时目录',
      diagnosticCode: 'CAPTURE_OUTSIDE_PRIVATE_TEMP',
    );
  }
  final File resolved = File(resolvedPath);
  if ((await resolved.stat()).type != FileSystemEntityType.file) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureCamera,
      code: PlatformFailureCode.invalidResult,
      message: '相机返回对象不是普通文件',
      diagnosticCode: 'CAPTURE_NOT_REGULAR_FILE',
    );
  }
  return resolved;
}

void _requireRequestEcho(CaptureRequest request, CapturedMedia media) {
  if (media.businessSubjectId != request.businessSubjectId ||
      media.captureSessionId != request.captureSessionId ||
      media.subject != request.subject ||
      media.sizeBytes > request.maximumBytes ||
      media.origin != MediaOrigin.appCamera ||
      media.storageScope != MediaStorageScope.applicationPrivateTemporary ||
      media.metadataTrust != MediaMetadataTrust.untrustedOriginal ||
      media.lifecycle != MediaLifecycle.consumeThenDelete) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureCamera,
      code: PlatformFailureCode.invalidResult,
      message: '照片结果与采集请求上下文不一致',
      diagnosticCode: 'CAPTURE_CONTEXT_MISMATCH',
    );
  }
}

Future<void> _deleteBestEffort(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } on Object {
    // Cleanup diagnostics are intentionally secondary to the capture failure.
  }
}
