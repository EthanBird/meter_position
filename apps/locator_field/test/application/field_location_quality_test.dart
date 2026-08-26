import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/application/field_location_quality.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

void main() {
  final LocationRequest request = LocationRequest(
    minimumSampleCount: 3,
    desiredAccuracyMetres: 20,
  );

  test('只有一条准确样本不能把定位判为 usable', () {
    expect(
      FieldLocationQualityPolicy.assess(
        fixes: <LocationFix>[
          _fix(accuracy: 5),
          _fix(accuracy: 80),
          _fix(accuracy: 100),
        ],
        request: request,
      ),
      LocationQuality.lowQuality,
    );
  });

  test('达到最小样本数且精度中位数达标才判为 usable', () {
    expect(
      FieldLocationQualityPolicy.assess(
        fixes: <LocationFix>[
          _fix(accuracy: 8),
          _fix(accuracy: 12),
          _fix(accuracy: 90),
        ],
        request: request,
      ),
      LocationQuality.usable,
    );
  });

  test('含模拟位置告警的样本组失败降级', () {
    expect(
      FieldLocationQualityPolicy.assess(
        fixes: <LocationFix>[
          _fix(accuracy: 5),
          _fix(accuracy: 6, mocked: true),
          _fix(accuracy: 7),
        ],
        request: request,
      ),
      LocationQuality.lowQuality,
    );
  });
}

LocationFix _fix({required double accuracy, bool mocked = false}) =>
    LocationFix(
      longitude: 113.3,
      latitude: 23.1,
      horizontalAccuracyMetres: accuracy,
      provider: 'test',
      fixTime: DateTime.utc(2026, 8, 19),
      monotonicMilliseconds: 1,
      mockLocationSignal: mocked,
    );
