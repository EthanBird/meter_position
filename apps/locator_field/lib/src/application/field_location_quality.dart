import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

/// 可独立测试的前台定位质量判定，不依赖 geolocator 插件。
final class FieldLocationQualityPolicy {
  const FieldLocationQualityPolicy._();

  static LocationQuality assess({
    required List<LocationFix> fixes,
    required LocationRequest request,
  }) {
    if (fixes.isEmpty) {
      return LocationQuality.unavailable;
    }
    if (fixes.length < request.minimumSampleCount ||
        fixes.any((LocationFix fix) => fix.mockLocationSignal)) {
      return LocationQuality.lowQuality;
    }
    final List<double> accuracies =
        fixes
            .map((LocationFix fix) => fix.horizontalAccuracyMetres)
            .toList(growable: false)
          ..sort();
    final int middle = accuracies.length ~/ 2;
    final double median = accuracies.length.isOdd
        ? accuracies[middle]
        : (accuracies[middle - 1] + accuracies[middle]) / 2;
    return median <= request.desiredAccuracyMetres
        ? LocationQuality.usable
        : LocationQuality.lowQuality;
  }
}
