import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/import_wizard_controller.dart';
import 'package:locator_pc/src/application/snapshot_import_service.dart';
import 'package:locator_pc/src/data/import/snapshot_json_document_parser.dart';
import 'package:locator_pc/src/domain/repositories/snapshot_import_store.dart';
import 'package:locator_pc/src/domain/repositories/snapshot_source_picker.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';

void main() {
  test('真实快照经过选择、解析、预检、激活和刷新', () async {
    final _RecordingStore store = _RecordingStore();
    var reloadCount = 0;
    final ImportWizardController controller = ImportWizardController(
      sourcePicker: _FixedPicker(_validSource()),
      documentParser: const SnapshotJsonDocumentParser(),
      importService: SnapshotImportService(store: store),
      onSnapshotActivated: () => reloadCount += 1,
    );
    addTearDown(controller.dispose);

    expect(controller.step, ImportWizardStep.selectSource);
    expect(controller.canContinue, isFalse);

    await controller.selectSnapshotSource();

    expect(controller.selectedFileName, 'snapshot.json');
    expect(controller.sourceRecordCount, 1);
    expect(controller.profileCount, 1);
    expect(controller.issueCount, 1);
    expect(controller.canContinue, isTrue);
    expect(controller.errorMessage, isNull);

    controller.continueStep();
    expect(controller.step, ImportWizardStep.fieldMapping);
    controller.continueStep();
    expect(controller.step, ImportWizardStep.preflight);
    controller.continueStep();
    expect(controller.step, ImportWizardStep.ready);
    expect(controller.canImport, isTrue);

    final SnapshotImportResult? result = await controller
        .importSelectedSnapshot();

    expect(result?.disposition, SnapshotImportDisposition.activated);
    expect(controller.lastResult, same(result));
    expect(store.calls, 1);
    expect(reloadCount, 1);
    expect(controller.isBusy, isFalse);
  });

  test('取消系统文件选择时保留空向导且不报告失败', () async {
    final ImportWizardController controller = ImportWizardController(
      sourcePicker: const _FixedPicker(null),
      documentParser: const SnapshotJsonDocumentParser(),
      importService: SnapshotImportService(store: _RecordingStore()),
    );
    addTearDown(controller.dispose);

    await controller.selectSnapshotSource();

    expect(controller.selectedFileName, isNull);
    expect(controller.errorMessage, isNull);
    expect(controller.canContinue, isFalse);
  });

  test('严格解析失败不会保留上一份选择', () async {
    final SelectedSnapshotSource invalid = SelectedSnapshotSource(
      fileName: 'invalid.json',
      bytes: utf8.encode('{"schema_version":"1.0","schema_version":"2.0"}'),
    );
    final ImportWizardController controller = ImportWizardController(
      sourcePicker: _FixedPicker(invalid),
      documentParser: const SnapshotJsonDocumentParser(),
      importService: SnapshotImportService(store: _RecordingStore()),
    );
    addTearDown(controller.dispose);

    await controller.selectSnapshotSource();

    expect(controller.selectedFileName, isNull);
    expect(controller.errorMessage, contains('strict JSON'));
    expect(controller.canContinue, isFalse);
  });
}

final class _FixedPicker implements SnapshotSourcePicker {
  const _FixedPicker(this.source);

  final SelectedSnapshotSource? source;

  @override
  Future<SelectedSnapshotSource?> pickJsonSnapshot() async => source;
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

SelectedSnapshotSource _validSource() {
  return SelectedSnapshotSource(
    fileName: 'snapshot.json',
    bytes: utf8.encode('''
{
  "schema_version": "1.0",
  "snapshot_id": "SNAPSHOT-TEST-001",
  "created_at_utc": "2026-08-24T02:00:00Z",
  "source_records": [
    {
      "record_type": "service_site",
      "record_key": "SS-001",
      "payload": {"address": "测试地址"}
    }
  ],
  "position_profiles": [
    {
      "service_site_code": "SS-001",
      "customer_name_masked": "测**",
      "address": "测试地址",
      "box_code": "BX-001",
      "slot_label": "01",
      "meter_asset_code": "MTR-001",
      "findability_score": 0.8,
      "revision": 1
    }
  ],
  "issues": [
    {
      "id": "ISS-001",
      "site_code": "SS-001",
      "kind": "missingEntrance",
      "severity": "medium",
      "summary": "缺少入口",
      "detected_at_utc": "2026-08-24T02:05:00Z"
    }
  ]
}
'''),
  );
}
