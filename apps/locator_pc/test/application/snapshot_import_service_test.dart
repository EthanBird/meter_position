import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/snapshot_import_service.dart';
import 'package:locator_pc/src/domain/repositories/snapshot_import_store.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';
import 'package:locator_pc/src/domain/workbench_models.dart';

void main() {
  test('invalid digest is rejected before touching persistence', () {
    final _RecordingStore store = _RecordingStore();
    final SnapshotImportService service = SnapshotImportService(store: store);
    final SnapshotImportBatch batch = SnapshotImportBatch(
      snapshotId: 'snapshot-invalid',
      sourceDigest: 'ABC123',
      createdAt: DateTime.utc(2026, 8, 18),
      sourceRecords: const <SnapshotSourceRecord>[],
      profiles: const <PositionProfileSummary>[],
      issues: const <IssueRecord>[],
    );

    expect(
      () => service.importAndActivate(batch),
      throwsA(isA<InvalidSnapshotImport>()),
    );
    expect(store.calls, 0);
  });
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
      sourceRecordCount: 0,
      profileCount: 0,
      issueCount: 0,
    );
  }
}
