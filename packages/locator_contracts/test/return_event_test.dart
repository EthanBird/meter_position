import 'dart:convert';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_ids/locator_ids.dart';
import 'package:test/test.dart';

String hash(String character) => List<String>.filled(64, character).join();

ReturnEvent fixture() => ReturnEvent(
  eventId: EventId('EVENT-1'),
  eventType: 'METER_IDENTITY_OBSERVED',
  eventSchemaVersion: WireVersion.parse('1.0'),
  deviceId: DeviceId('FIELD-003'),
  deviceSequence: 1872,
  actorId: ActorId('EMP-0123'),
  taskId: TaskId('TASK-001'),
  taskRevision: 7,
  assignmentEpoch: 3,
  baseProfileRevision: 12,
  capturedAtDevice: DateTime.utc(2026, 8, 19, 4, 13, 20),
  capturedMonotonicMilliseconds: 8452192,
  receivedAtApp: DateTime.utc(2026, 8, 19, 4, 13, 21),
  payload: const {
    'scan_result': 'EXACT_CURRENT',
    'candidates': [
      {'id': 'METER-1', 'score': 0.99},
    ],
  },
  attachmentDigests: [ContentDigest(algorithm: 'SHA-256', value: hash('b'))],
  contentHashAlgorithm: 'SHA-256',
  previousEventHash: hash('a'),
  contentHash: hash('c'),
);

void main() {
  test('return event round-trips all revision and epoch fields', () {
    final original = fixture();
    final restored = ReturnEvent.fromJson(
      jsonDecode(jsonEncode(original.toJson())),
    );
    expect(restored.eventId, original.eventId);
    expect(restored.taskRevision, 7);
    expect(restored.assignmentEpoch, 3);
    expect(restored.deviceSequence, 1872);
    expect(restored.attachmentDigests.single.value, hash('b'));
  });

  test('payload is recursively immutable and rejects non-JSON values', () {
    final event = fixture();
    expect(() => event.payload['new'] = true, throwsUnsupportedError);
    final candidates = event.payload['candidates']! as List<Object?>;
    expect(() => candidates.add('bad'), throwsUnsupportedError);

    expect(
      () => ReturnEvent(
        eventId: EventId('EVENT-2'),
        eventType: 'TEST',
        eventSchemaVersion: WireVersion.parse('1.0'),
        deviceId: DeviceId('FIELD-003'),
        deviceSequence: 2,
        actorId: ActorId('EMP-0123'),
        taskId: TaskId('TASK-001'),
        taskRevision: 1,
        assignmentEpoch: 1,
        baseProfileRevision: 1,
        capturedAtDevice: DateTime.utc(2026),
        capturedMonotonicMilliseconds: 1,
        receivedAtApp: DateTime.utc(2026),
        payload: {'bad': DateTime.utc(2026)},
        attachmentDigests: const [],
        contentHashAlgorithm: 'SHA-256',
        contentHash: hash('d'),
      ),
      throwsFormatException,
    );
  });

  test(
    'device sequence sort is deterministic but keeps duplicate sequences',
    () {
      final first = fixture();
      final second = ReturnEvent.fromJson({
        ...first.toJson(),
        'event_id': 'EVENT-2',
        'device_seq': 1,
      });
      final sorted = sortedDeviceEventSequence([first, second]);
      expect(sorted.map((event) => event.deviceSequence), [1, 1872]);
    },
  );
}
