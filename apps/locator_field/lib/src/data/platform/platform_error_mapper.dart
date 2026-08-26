import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

PlatformCapabilityException platformFailure({
  required PlatformCapability capability,
  required Object error,
  required String operation,
}) {
  final String diagnostic = error.toString();
  final String normalized = diagnostic.toLowerCase();
  final PlatformFailureCode code;
  if (normalized.contains('deniedforever') ||
      normalized.contains('denied_forever') ||
      normalized.contains('permanently')) {
    code = PlatformFailureCode.permissionDeniedForever;
  } else if (normalized.contains('permission') ||
      normalized.contains('accessdenied')) {
    code = PlatformFailureCode.permissionDenied;
  } else if (normalized.contains('cancel')) {
    code = PlatformFailureCode.cancelled;
  } else if (normalized.contains('timeout')) {
    code = PlatformFailureCode.timeout;
  } else if (normalized.contains('not available') ||
      normalized.contains('unavailable') ||
      normalized.contains('no camera')) {
    code = PlatformFailureCode.unavailable;
  } else {
    code = PlatformFailureCode.operationFailed;
  }
  return PlatformCapabilityException(
    capability: capability,
    code: code,
    message: '$operation失败',
    diagnosticCode: diagnostic,
  );
}
