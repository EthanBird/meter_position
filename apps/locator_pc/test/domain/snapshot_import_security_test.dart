import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/snapshot_import_service.dart';
import 'package:locator_pc/src/domain/repositories/snapshot_import_store.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';
import 'package:locator_pc/src/domain/snapshot_semantic_digest.dart';
import 'package:locator_pc/src/domain/workbench_models.dart';

void main() {
  test('source payload is deeply frozen at construction', () {
    final Map<String, Object?> child = <String, Object?>{'value': 'original'};
    final List<Object?> items = <Object?>[child];
    final Map<String, Object?> payload = <String, Object?>{'items': items};

    final SnapshotSourceRecord record = SnapshotSourceRecord(
      recordType: 'site',
      recordKey: 'SS-001',
      payload: payload,
    );
    child['value'] = 'mutated';
    items.add('late');
    payload['extra'] = true;

    final List<Object?> frozenItems = record.payload['items'] as List<Object?>;
    final Map<String, Object?> frozenChild =
        frozenItems.single as Map<String, Object?>;
    expect(frozenChild['value'], 'original');
    expect(frozenItems, hasLength(1));
    expect(record.payload.containsKey('extra'), isFalse);
    expect(() => record.payload['new'] = 1, throwsUnsupportedError);
    expect(() => frozenItems.add(2), throwsUnsupportedError);
    expect(() => frozenChild['value'] = 'again', throwsUnsupportedError);
  });

  test('canonical digest ignores map and top-level record ordering', () {
    final SnapshotImportBatch first = _batch(<SnapshotSourceRecord>[
      SnapshotSourceRecord(
        recordType: 'z',
        recordKey: '2',
        payload: <String, Object?>{'b': 2, 'a': 1},
      ),
      SnapshotSourceRecord(
        recordType: 'a',
        recordKey: '1',
        payload: <String, Object?>{
          'nested': <String, Object?>{'y': 2, 'x': 1},
        },
      ),
    ]);
    final SnapshotImportBatch reordered = _batch(<SnapshotSourceRecord>[
      SnapshotSourceRecord(
        recordType: 'a',
        recordKey: '1',
        payload: <String, Object?>{
          'nested': <String, Object?>{'x': 1, 'y': 2},
        },
      ),
      SnapshotSourceRecord(
        recordType: 'z',
        recordKey: '2',
        payload: <String, Object?>{'a': 1, 'b': 2},
      ),
    ]);

    expect(
      SnapshotSemanticDigest.calculate(first),
      SnapshotSemanticDigest.calculate(reordered),
    );
  });

  group('runtime import limits', () {
    test('reject excessive combined record count', () {
      final _RecordingStore store = _RecordingStore();
      final SnapshotImportService service = SnapshotImportService(
        store: store,
        limits: const SnapshotImportLimits(maxRecords: 1),
      );

      expect(
        () => service.importAndActivate(
          _batch(<SnapshotSourceRecord>[
            _record('1', const <String, Object?>{}),
            _record('2', const <String, Object?>{}),
          ]),
        ),
        throwsA(isA<InvalidSnapshotImport>()),
      );
      expect(store.calls, 0);
    });

    test('reject excessive canonical JSON bytes', () {
      final _RecordingStore store = _RecordingStore();
      final SnapshotImportService service = SnapshotImportService(
        store: store,
        limits: const SnapshotImportLimits(maxCanonicalJsonBytes: 32),
      );

      expect(
        () => service.importAndActivate(
          _batch(<SnapshotSourceRecord>[
            _record('1', const <String, Object?>{'value': 'payload'}),
          ]),
        ),
        throwsA(isA<InvalidSnapshotImport>()),
      );
      expect(store.calls, 0);
    });

    test('reject excessive JSON depth', () {
      final _RecordingStore store = _RecordingStore();
      final SnapshotImportService service = SnapshotImportService(
        store: store,
        limits: const SnapshotImportLimits(maxJsonDepth: 3),
      );

      expect(
        () => service.importAndActivate(
          _batch(<SnapshotSourceRecord>[
            _record('1', <String, Object?>{
              'nested': <String, Object?>{'value': true},
            }),
          ]),
        ),
        throwsA(isA<InvalidSnapshotImport>()),
      );
      expect(store.calls, 0);
    });

    test('reject excessive JSON string length', () {
      final _RecordingStore store = _RecordingStore();
      final SnapshotImportService service = SnapshotImportService(
        store: store,
        limits: const SnapshotImportLimits(maxStringLength: 64),
      );

      expect(
        () => service.importAndActivate(
          _batch(<SnapshotSourceRecord>[
            _record('1', <String, Object?>{
              'value': List<String>.filled(65, 'x').join(),
            }),
          ]),
        ),
        throwsA(isA<InvalidSnapshotImport>()),
      );
      expect(store.calls, 0);
    });
  });
}

SnapshotSourceRecord _record(String key, Map<String, Object?> payload) {
  return SnapshotSourceRecord(
    recordType: 'site',
    recordKey: key,
    payload: payload,
  );
}

SnapshotImportBatch _batch(List<SnapshotSourceRecord> records) {
  return SnapshotImportBatch(
    snapshotId: 'snapshot-security',
    sourceDigest: List<String>.filled(64, 'a').join(),
    createdAt: DateTime.utc(2026, 8, 18),
    sourceRecords: records,
    profiles: const <PositionProfileSummary>[],
    issues: const <IssueRecord>[],
  );
}

final class _RecordingStore implements SnapshotImportStore {
  int calls = 0;

  @override
  SnapshotImportResult stageAndActivate(
    SnapshotImportBatch batch, {
    required String contentDigest,
  }) {
    calls += 1;
    return SnapshotImportResult(
      snapshotId: batch.snapshotId,
      activeSnapshotId: batch.snapshotId,
      disposition: SnapshotImportDisposition.activated,
      sourceRecordCount: batch.sourceRecords.length,
      profileCount: batch.profiles.length,
      issueCount: batch.issues.length,
    );
  }
}
