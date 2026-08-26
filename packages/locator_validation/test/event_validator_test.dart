import 'package:locator_ids/locator_ids.dart';
import 'package:locator_validation/locator_validation.dart';
import 'package:test/test.dart';

import 'test_fixtures.dart';

void main() {
  test('valid event bound to expected assignment passes', () {
    final report =
        EventValidator(
          allowedEventTypes: const {'METER_IDENTITY_OBSERVED'},
        ).validate(
          validEvent(),
          context: EventValidationContext(
            expectedTaskId: TaskId('TASK-1'),
            expectedTaskRevision: 1,
            expectedAssignmentEpoch: 1,
            expectedDeviceId: DeviceId('DEVICE-1'),
          ),
        );
    expect(report.isValid, isTrue, reason: report.issues.join('\n'));
  });

  test('assignment mismatch is explicit rather than silently stale', () {
    final report = EventValidator().validate(
      validEvent(),
      context: EventValidationContext(expectedAssignmentEpoch: 2),
    );
    expect(report.hasCode(ValidationCodes.eventContextMismatch), isTrue);
  });

  test('payload depth and attachment count use local ceilings', () {
    final event = validEvent(
      payload: {
        'a': {
          'b': {'c': true},
        },
      },
    );
    final report = EventValidator(
      ceilings: const ResourceCeilings(maxPayloadDepth: 2),
    ).validate(event);
    expect(report.hasCode(ValidationCodes.eventPayloadTooDeep), isTrue);
  });

  test('sequence detects gaps and broken hash chain', () {
    final first = validEvent(sequence: 1, contentHashCharacter: 'a');
    final third = validEvent(
      eventId: 'EVENT-3',
      sequence: 3,
      previousHash: hash('c'),
      contentHashCharacter: 'd',
    );
    final report = EventValidator().validateSequence([third, first]);
    expect(report.hasCode(ValidationCodes.eventSequenceGap), isTrue);
    expect(report.hasCode(ValidationCodes.eventHashChainBroken), isTrue);
    expect(report.isValid, isFalse);
  });

  test('device sequence starts at one', () {
    final report = EventValidator().validate(validEvent(sequence: 0));
    expect(report.hasCode(ValidationCodes.eventSequenceInvalid), isTrue);
  });
}
