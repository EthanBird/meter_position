import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/import_wizard_controller.dart';
import 'package:locator_pc/src/application/pc_workbench_controller.dart';
import 'package:locator_pc/src/application/snapshot_import_service.dart';
import 'package:locator_pc/src/data/import/snapshot_json_document_parser.dart';
import 'package:locator_pc/src/data/sqlite/sqlite_pc_workbench_repository.dart';
import 'package:locator_pc/src/domain/repositories/snapshot_source_picker.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';

void main() {
  test('JSON 文件到活动 SQLite 投影形成真实应用闭环', () async {
    final SqlitePcWorkbenchRepository repository =
        SqlitePcWorkbenchRepository.openInMemory();
    final PcWorkbenchController workbench = PcWorkbenchController(
      repository: repository,
    );
    final ImportWizardController wizard = ImportWizardController(
      sourcePicker: const _FlowPicker(),
      documentParser: const SnapshotJsonDocumentParser(),
      importService: SnapshotImportService(store: repository),
      onSnapshotActivated: workbench.reloadSnapshot,
    );
    addTearDown(repository.close);
    addTearDown(workbench.dispose);
    addTearDown(wizard.dispose);

    expect(workbench.snapshot.summary.snapshotRevision, '未激活快照');

    await wizard.selectSnapshotSource();
    wizard.continueStep();
    wizard.continueStep();
    wizard.continueStep();
    final SnapshotImportResult? result = await wizard.importSelectedSnapshot();

    expect(result?.disposition, SnapshotImportDisposition.activated);
    expect(workbench.snapshot.summary.snapshotRevision, 'SNAPSHOT-FLOW-001');
    expect(workbench.snapshot.profiles.single.serviceSiteCode, 'SS-FLOW-001');
    expect(workbench.snapshot.issues.single.id, 'ISS-FLOW-001');
  });
}

final class _FlowPicker implements SnapshotSourcePicker {
  const _FlowPicker();

  @override
  Future<SelectedSnapshotSource?> pickJsonSnapshot() async {
    return SelectedSnapshotSource(
      fileName: 'flow.json',
      bytes: utf8.encode('''
{
  "schema_version": "1.0",
  "snapshot_id": "SNAPSHOT-FLOW-001",
  "created_at_utc": "2026-08-24T02:00:00Z",
  "source_records": [
    {
      "record_type": "service_site",
      "record_key": "SS-FLOW-001",
      "payload": {"address": "测试地址"}
    }
  ],
  "position_profiles": [
    {
      "service_site_code": "SS-FLOW-001",
      "customer_name_masked": "测**",
      "address": "测试地址",
      "box_code": "BX-FLOW-001",
      "slot_label": "01",
      "meter_asset_code": "MTR-FLOW-001",
      "findability_score": 0.8,
      "revision": 1
    }
  ],
  "issues": [
    {
      "id": "ISS-FLOW-001",
      "site_code": "SS-FLOW-001",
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
}
