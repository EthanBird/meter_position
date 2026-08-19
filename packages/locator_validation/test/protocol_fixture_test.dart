import 'dart:convert';
import 'dart:io';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

void main() {
  group('versioned protocol fixtures', () {
    test('task package fixture parses, round-trips, and validates', () {
      final Object? json = _readFixture('task-package.valid.json');
      final TaskPackageManifest manifest = TaskPackageManifest.fromJson(json);
      final ValidationReport report = ManifestValidator(
        currentAppVersion: WireVersion.parse('0.1.0'),
        availableCapabilities: const <String>{
          'CAMERA',
          'BARCODE',
          'FOREGROUND_LOCATION',
        },
      ).validateTask(manifest, authorityNow: DateTime.utc(2026, 8, 20));

      expect(report.issues, isEmpty);
      expect(manifest.toJson(), json);
    });

    test('return event fixture parses, round-trips, and validates', () {
      final Object? json = _readFixture('return-event.valid.json');
      final ReturnEvent event = ReturnEvent.fromJson(json);
      final ValidationReport report = EventValidator(
        allowedEventTypes: const <String>{'METER_IDENTITY_OBSERVED'},
      ).validate(event);

      expect(report.issues, isEmpty);
      expect(event.toJson(), json);
    });

    test('return package fixture parses, round-trips, and validates', () {
      final Object? json = _readFixture('return-package.valid.json');
      final ReturnPackageManifest manifest = ReturnPackageManifest.fromJson(
        json,
      );
      final ValidationReport report = ManifestValidator().validateReturn(
        manifest,
      );

      expect(report.issues, isEmpty);
      expect(manifest.toJson(), json);
    });

    test('ACK fixture parses, round-trips, and validates', () {
      final Object? json = _readFixture('ack.valid.json');
      final AckManifest manifest = AckManifest.fromJson(json);
      final ValidationReport report = const AckValidator().validate(manifest);

      expect(report.issues, isEmpty);
      expect(manifest.toJson(), json);
    });
  });
}

Object? _readFixture(String fileName) {
  final File file = File('../../schemas/v1/examples/$fileName');
  if (!file.existsSync()) {
    fail('Protocol fixture is missing: ${file.path}');
  }
  return jsonDecode(file.readAsStringSync());
}
