import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:locator_field/src/application/field_location_quality.dart';
import 'package:locator_field/src/data/platform/platform_error_mapper.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

/// 仅在前台、仅在显式业务动作期间采样，不注册后台定位服务。
final class GeolocatorForegroundLocationAdapter
    implements ForegroundLocationPort {
  const GeolocatorForegroundLocationAdapter();

  @override
  Future<LocationSessionResult> sample(LocationRequest request) async {
    final DateTime startedAt = DateTime.now().toUtc();
    final Stopwatch elapsed = Stopwatch()..start();
    final List<LocationFix> fixes = <LocationFix>[];

    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.foregroundLocation,
        code: PlatformFailureCode.unavailable,
        message: '系统定位服务未开启',
        diagnosticCode: 'LOCATION_SERVICE_DISABLED',
      );
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.foregroundLocation,
        code: PlatformFailureCode.permissionDeniedForever,
        message: '前台定位权限被永久拒绝',
        diagnosticCode: 'LOCATION_DENIED_FOREVER',
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.foregroundLocation,
        code: PlatformFailureCode.permissionDenied,
        message: '未授予前台定位权限',
        diagnosticCode: 'LOCATION_DENIED',
      );
    }

    try {
      final Stream<Position> stream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).timeout(request.timeout);
      await for (final Position position in stream) {
        fixes.add(
          LocationFix(
            longitude: position.longitude,
            latitude: position.latitude,
            horizontalAccuracyMetres: position.accuracy,
            provider: 'geolocator',
            fixTime: position.timestamp.toUtc(),
            monotonicMilliseconds: elapsed.elapsedMilliseconds,
            mockLocationSignal: position.isMocked,
          ),
        );
        final bool enoughTime = elapsed.elapsed >= request.sampleDuration;
        final bool enoughSamples = fixes.length >= request.minimumSampleCount;
        if (fixes.length >= request.maximumSampleCount ||
            (enoughTime && enoughSamples) ||
            elapsed.elapsed >= request.timeout) {
          break;
        }
      }
    } on TimeoutException {
      // 超时前已取得的样本仍可作为低质量结果返回，不能伪装为可用定位。
    } on Object catch (error) {
      throw platformFailure(
        capability: PlatformCapability.foregroundLocation,
        error: error,
        operation: '前台定位采样',
      );
    } finally {
      elapsed.stop();
    }

    final LocationQuality quality = FieldLocationQualityPolicy.assess(
      fixes: fixes,
      request: request,
    );
    return LocationSessionResult(
      quality: quality,
      fixes: fixes,
      startedAt: startedAt,
      completedAt: DateTime.now().toUtc(),
      reasonCode: quality == LocationQuality.usable
          ? null
          : fixes.any((LocationFix fix) => fix.mockLocationSignal)
          ? 'MOCK_LOCATION_SIGNAL'
          : fixes.isEmpty
          ? 'NO_FIX'
          : 'INSUFFICIENT_SAMPLES_OR_MEDIAN_ACCURACY',
    );
  }
}
