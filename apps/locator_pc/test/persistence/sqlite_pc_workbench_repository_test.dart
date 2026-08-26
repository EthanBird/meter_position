import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/snapshot_import_service.dart';
import 'package:locator_pc/src/data/sqlite/pc_database.dart';
import 'package:locator_pc/src/data/sqlite/sqlite_pc_workbench_repository.dart';
import 'package:locator_pc/src/domain/snapshot_import_models.dart';
import 'package:locator_pc/src/domain/workbench_models.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('SqlitePcWorkbenchRepository', () {
    test('fresh migration creates the latest usable empty projection', () {
      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openInMemory();
      addTearDown(repository.close);

      expect(repository.schemaVersion, PcDatabase.latestSchemaVersion);
      expect(repository.readSnapshot().summary.snapshotRevision, '未激活快照');
      expect(repository.readSnapshot().profiles, isEmpty);
    });

    test(
      'failed staging rolls back all rows and keeps prior active snapshot',
      () {
        final SqlitePcWorkbenchRepository repository =
            SqlitePcWorkbenchRepository.openInMemory();
        addTearDown(repository.close);
        final SnapshotImportService service = SnapshotImportService(
          store: repository,
        );
        service.importAndActivate(_batch('snapshot-a', digestCharacter: 'a'));

        final SnapshotImportBatch invalid = _batch(
          'snapshot-b',
          digestCharacter: 'b',
          profiles: const <PositionProfileSummary>[
            PositionProfileSummary(
              serviceSiteCode: 'SS-invalid',
              customerNameMasked: '测**',
              address: '测试地址',
              boxCode: 'BX-invalid',
              slotLabel: '01',
              meterAssetCode: 'MTR-invalid',
              findabilityScore: 2,
              revision: 1,
            ),
          ],
        );

        expect(
          () => service.importAndActivate(invalid),
          throwsA(isA<SqliteException>()),
        );
        expect(repository.readImportStatus('snapshot-b'), isNull);
        expect(repository.readSourceRecordCount('snapshot-b'), 0);
        expect(
          repository.readSnapshot().summary.snapshotRevision,
          'snapshot-a',
        );
        expect(
          repository.readImportStatus('snapshot-a'),
          SnapshotImportJobStatus.active,
        );
      },
    );

    test('same snapshot and digest is idempotent', () {
      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openInMemory();
      addTearDown(repository.close);
      final SnapshotImportService service = SnapshotImportService(
        store: repository,
      );
      final SnapshotImportBatch batch = _batch(
        'snapshot-repeat',
        digestCharacter: 'c',
      );

      final SnapshotImportResult first = service.importAndActivate(batch);
      final SnapshotImportResult second = service.importAndActivate(batch);

      expect(first.disposition, SnapshotImportDisposition.activated);
      expect(second.disposition, SnapshotImportDisposition.alreadyActive);
      expect(second.activeSnapshotId, 'snapshot-repeat');
      expect(repository.readSourceRecordCount('snapshot-repeat'), 1);
      expect(
        repository.readContentDigest('snapshot-repeat'),
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
      expect(repository.readSnapshot().profiles, hasLength(1));
    });

    test('same snapshot id with another digest is rejected', () {
      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openInMemory();
      addTearDown(repository.close);
      final SnapshotImportService service = SnapshotImportService(
        store: repository,
      );
      service.importAndActivate(_batch('snapshot-a', digestCharacter: 'd'));

      expect(
        () => service.importAndActivate(
          _batch('snapshot-a', digestCharacter: 'e'),
        ),
        throwsA(isA<SnapshotIdentityConflict>()),
      );
      expect(repository.readSnapshot().summary.snapshotRevision, 'snapshot-a');
    });

    test('same source digest with changed decoded payload is rejected', () {
      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openInMemory();
      addTearDown(repository.close);
      final SnapshotImportService service = SnapshotImportService(
        store: repository,
      );
      service.importAndActivate(
        _batch('snapshot-semantic-conflict', digestCharacter: '8'),
      );
      final SnapshotImportBatch changed = _batch(
        'snapshot-semantic-conflict',
        digestCharacter: '8',
        sourceRecords: <SnapshotSourceRecord>[
          SnapshotSourceRecord(
            recordType: 'service_site',
            recordKey: 'SS-001',
            payload: const <String, Object?>{'address': '已篡改地址'},
          ),
        ],
      );

      expect(
        () => service.importAndActivate(changed),
        throwsA(isA<SnapshotIdentityConflict>()),
      );
      expect(
        repository.readSnapshot().summary.snapshotRevision,
        'snapshot-semantic-conflict',
      );
    });

    test('repository rejects a caller-forged semantic digest', () {
      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openInMemory();
      addTearDown(repository.close);
      final SnapshotImportBatch batch = _batch(
        'snapshot-forged-content',
        digestCharacter: '7',
      );

      expect(
        () => repository.stageAndActivate(
          batch,
          contentDigest: List<String>.filled(64, '0').join(),
        ),
        throwsA(isA<InvalidSnapshotImport>()),
      );
      expect(repository.readImportStatus('snapshot-forged-content'), isNull);
    });

    test('activated data remains readable after database restart', () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'locator_pc_sqlite_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final String path =
          '${directory.path}${Platform.pathSeparator}pc.sqlite3';

      final SqlitePcWorkbenchRepository first =
          SqlitePcWorkbenchRepository.openFile(path);
      final SnapshotImportService service = SnapshotImportService(store: first);
      service.importAndActivate(
        _batch('snapshot-durable', digestCharacter: 'f'),
      );
      first.close();

      final SqlitePcWorkbenchRepository reopened =
          SqlitePcWorkbenchRepository.openFile(path);
      addTearDown(reopened.close);
      final PcWorkbenchSnapshot projection = reopened.readSnapshot();

      expect(reopened.schemaVersion, 2);
      expect(projection.summary.snapshotRevision, 'snapshot-durable');
      expect(projection.summary.profileCount, 1);
      expect(projection.summary.pendingIssues, 1);
      expect(projection.profiles.single.serviceSiteCode, 'SS-001');
      expect(projection.issues.single.id, 'ISS-001');
    });

    test(
      're-importing a superseded snapshot does not make it active again',
      () {
        final SqlitePcWorkbenchRepository repository =
            SqlitePcWorkbenchRepository.openInMemory();
        addTearDown(repository.close);
        final SnapshotImportService service = SnapshotImportService(
          store: repository,
        );
        final SnapshotImportBatch first = _batch(
          'snapshot-old',
          digestCharacter: '1',
        );
        service.importAndActivate(first);
        service.importAndActivate(_batch('snapshot-new', digestCharacter: '2'));

        final SnapshotImportResult repeated = service.importAndActivate(first);

        expect(repeated.disposition, SnapshotImportDisposition.alreadyImported);
        expect(repeated.activeSnapshotId, 'snapshot-new');
        expect(
          repository.readSnapshot().summary.snapshotRevision,
          'snapshot-new',
        );
      },
    );

    test('migration v2 backfills semantic digest for a v1 database', () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'locator_pc_v1_migration_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final String path =
          '${directory.path}${Platform.pathSeparator}pc.sqlite3';
      _createLegacyV1Database(path);

      final SqlitePcWorkbenchRepository repository =
          SqlitePcWorkbenchRepository.openFile(path);
      addTearDown(repository.close);

      expect(repository.schemaVersion, 2);
      expect(
        repository.readContentDigest('snapshot-legacy'),
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
      final SnapshotImportResult repeated = SnapshotImportService(
        store: repository,
      ).importAndActivate(_batch('snapshot-legacy', digestCharacter: '9'));
      expect(repeated.disposition, SnapshotImportDisposition.alreadyActive);
    });
  });
}

SnapshotImportBatch _batch(
  String snapshotId, {
  required String digestCharacter,
  List<SnapshotSourceRecord>? sourceRecords,
  List<PositionProfileSummary>? profiles,
}) {
  return SnapshotImportBatch(
    snapshotId: snapshotId,
    sourceDigest: List<String>.filled(64, digestCharacter).join(),
    createdAt: DateTime.utc(2026, 8, 18, 8),
    sourceRecords:
        sourceRecords ??
        <SnapshotSourceRecord>[
          SnapshotSourceRecord(
            recordType: 'service_site',
            recordKey: 'SS-001',
            payload: <String, Object?>{'address': '石牌村东街 18 号'},
          ),
        ],
    profiles:
        profiles ??
        const <PositionProfileSummary>[
          PositionProfileSummary(
            serviceSiteCode: 'SS-001',
            customerNameMasked: '陈**',
            address: '石牌村东街 18 号',
            boxCode: 'BX-001',
            slotLabel: '第 2 排 / 06',
            meterAssetCode: 'MTR-001',
            findabilityScore: 0.92,
            revision: 1,
          ),
        ],
    issues: <IssueRecord>[
      IssueRecord(
        id: 'ISS-001',
        siteCode: 'SS-001',
        kind: IssueKind.missingEntrance,
        severity: IssueSeverity.high,
        summary: '缺少入口微路径',
        detectedAt: DateTime.utc(2026, 8, 18, 9),
        assignee: null,
      ),
    ],
  );
}

void _createLegacyV1Database(String path) {
  final Database database = sqlite3.open(path);
  try {
    database.execute('''
      CREATE TABLE schema_migrations (
        version INTEGER PRIMARY KEY,
        applied_at_utc TEXT NOT NULL
      );
      CREATE TABLE snapshot_import_jobs (
        snapshot_id TEXT PRIMARY KEY,
        source_digest TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at_utc TEXT NOT NULL,
        activated_at_utc TEXT
      );
      CREATE TABLE source_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        snapshot_id TEXT NOT NULL,
        record_type TEXT NOT NULL,
        record_key TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        UNIQUE(snapshot_id, record_type, record_key)
      );
      CREATE TABLE position_profiles (
        snapshot_id TEXT NOT NULL,
        service_site_code TEXT NOT NULL,
        customer_name_masked TEXT NOT NULL,
        address TEXT NOT NULL,
        box_code TEXT NOT NULL,
        slot_label TEXT NOT NULL,
        meter_asset_code TEXT NOT NULL,
        findability_score REAL NOT NULL,
        revision INTEGER NOT NULL,
        PRIMARY KEY(snapshot_id, service_site_code)
      );
      CREATE TABLE issues (
        snapshot_id TEXT NOT NULL,
        issue_id TEXT NOT NULL,
        site_code TEXT NOT NULL,
        kind TEXT NOT NULL,
        severity TEXT NOT NULL,
        summary TEXT NOT NULL,
        detected_at_utc TEXT NOT NULL,
        assignee TEXT,
        PRIMARY KEY(snapshot_id, issue_id)
      );
      PRAGMA user_version = 1;
    ''');
    database.execute(
      'INSERT INTO schema_migrations(version, applied_at_utc) VALUES (1, ?)',
      <Object?>[DateTime.utc(2026, 8, 18).toIso8601String()],
    );
    database.execute(
      '''
        INSERT INTO snapshot_import_jobs(
          snapshot_id, source_digest, status, created_at_utc, activated_at_utc
        ) VALUES (?, ?, 'active', ?, ?)
      ''',
      <Object?>[
        'snapshot-legacy',
        List<String>.filled(64, '9').join(),
        DateTime.utc(2026, 8, 18, 8).toIso8601String(),
        DateTime.utc(2026, 8, 18, 10).toIso8601String(),
      ],
    );
    database.execute(
      '''
        INSERT INTO source_records(
          snapshot_id, record_type, record_key, payload_json
        ) VALUES (?, ?, ?, ?)
      ''',
      <Object?>[
        'snapshot-legacy',
        'service_site',
        'SS-001',
        '{"address":"石牌村东街 18 号"}',
      ],
    );
    database.execute(
      '''
        INSERT INTO position_profiles(
          snapshot_id, service_site_code, customer_name_masked, address,
          box_code, slot_label, meter_asset_code, findability_score, revision
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      <Object?>[
        'snapshot-legacy',
        'SS-001',
        '陈**',
        '石牌村东街 18 号',
        'BX-001',
        '第 2 排 / 06',
        'MTR-001',
        0.92,
        1,
      ],
    );
    database.execute(
      '''
        INSERT INTO issues(
          snapshot_id, issue_id, site_code, kind, severity, summary,
          detected_at_utc, assignee
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      <Object?>[
        'snapshot-legacy',
        'ISS-001',
        'SS-001',
        IssueKind.missingEntrance.name,
        IssueSeverity.high.name,
        '缺少入口微路径',
        DateTime.utc(2026, 8, 18, 9).toIso8601String(),
        null,
      ],
    );
  } finally {
    database.close();
  }
}
