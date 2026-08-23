import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/data/import/snapshot_json_document_parser.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';

void main() {
  const SnapshotJsonDocumentParser parser = SnapshotJsonDocumentParser();

  test('解析标准 V1 文档并以原始文件字节计算源摘要', () {
    final SelectedSnapshotSource source = _source(_validJson());

    final SnapshotImportBatch batch = parser.parse(source);

    expect(batch.snapshotId, 'SNAPSHOT-TEST-001');
    expect(batch.sourceDigest, sha256.convert(source.bytes).toString());
    expect(batch.createdAt, DateTime.utc(2026, 8, 24, 2));
    expect(batch.sourceRecords.single.recordKey, 'SS-001');
    expect(batch.profiles.single.meterAssetCode, 'MTR-001');
    expect(batch.issues.single.id, 'ISS-001');
  });

  test('拒绝嵌套对象的重复键', () {
    final String invalid = _validJson().replaceFirst(
      '"address": "测试地址"',
      '"address": "测试地址", "address": "另一地址"',
    );

    expect(
      () => parser.parse(_source(invalid)),
      throwsA(
        isA<InvalidSnapshotImport>().having(
          (InvalidSnapshotImport error) => error.message,
          'message',
          contains('strict JSON'),
        ),
      ),
    );
  });

  test('拒绝未声明字段和非 UTC 时间', () {
    final String unknown = _validJson().replaceFirst(
      '"issues": [',
      '"unexpected": true, "issues": [',
    );
    final String localTime = _validJson().replaceFirst(
      '2026-08-24T02:00:00Z',
      '2026-08-24T10:00:00+08:00',
    );

    expect(
      () => parser.parse(_source(unknown)),
      throwsA(
        isA<InvalidSnapshotImport>().having(
          (InvalidSnapshotImport error) => error.message,
          'message',
          contains('unknown fields'),
        ),
      ),
    );
    expect(
      () => parser.parse(_source(localTime)),
      throwsA(
        isA<InvalidSnapshotImport>().having(
          (InvalidSnapshotImport error) => error.message,
          'message',
          contains('UTC Z'),
        ),
      ),
    );
  });

  test('在解码前执行源文件字节硬上限', () {
    const SnapshotJsonDocumentParser bounded = SnapshotJsonDocumentParser(
      limits: SnapshotImportLimits(maxSourceBytes: 16),
    );

    expect(
      () => bounded.parse(_source(_validJson())),
      throwsA(
        isA<InvalidSnapshotImport>().having(
          (InvalidSnapshotImport error) => error.message,
          'message',
          contains('source file size'),
        ),
      ),
    );
  });

  test('在标准解码前拒绝超过限制的 JSON 嵌套深度', () {
    const SnapshotJsonDocumentParser parser = SnapshotJsonDocumentParser(
      limits: SnapshotImportLimits(maxJsonDepth: 3),
    );
    final SelectedSnapshotSource source = _source(
      _validJson().replaceFirst(
        '"address": "测试地址"',
        '"address": {"nested": true}',
      ),
    );

    expect(
      () => parser.parse(source),
      throwsA(
        isA<InvalidSnapshotImport>().having(
          (InvalidSnapshotImport error) => error.message,
          'message',
          contains('nesting depth'),
        ),
      ),
    );
  });
}

SelectedSnapshotSource _source(String json) =>
    SelectedSnapshotSource(fileName: 'snapshot.json', bytes: utf8.encode(json));

String _validJson() => '''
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
''';
