import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../domain/repositories/pc_workbench_repository.dart';
import '../../domain/repositories/snapshot_import_store.dart';
import '../../domain/snapshot_import_models.dart';
import '../../domain/snapshot_semantic_digest.dart';
import '../../domain/workbench_models.dart';
import 'pc_database.dart';

/// Persistent PC projection and atomic snapshot import store.
final class SqlitePcWorkbenchRepository
    implements PcWorkbenchRepository, SnapshotImportStore {
  SqlitePcWorkbenchRepository._(this._database);

  final PcDatabase _database;

  int get schemaVersion => _database.schemaVersion;

  static Future<SqlitePcWorkbenchRepository> openDefault() async {
    final Directory supportDirectory = await getApplicationSupportDirectory();
    final Directory databaseDirectory = Directory(
      p.join(supportDirectory.path, 'meter_position', 'locator_pc'),
    );
    await databaseDirectory.create(recursive: true);
    return openFile(p.join(databaseDirectory.path, 'locator_pc.sqlite3'));
  }

  static SqlitePcWorkbenchRepository openFile(String path) {
    final Directory parent = File(path).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    return SqlitePcWorkbenchRepository._(PcDatabase.openFile(path));
  }

  static SqlitePcWorkbenchRepository openInMemory() {
    return SqlitePcWorkbenchRepository._(PcDatabase.openInMemory());
  }

  void close() => _database.close();

  @override
  PcWorkbenchSnapshot readSnapshot() {
    final ResultSet activeRows = _database.connection.select('''
      SELECT snapshot_id, activated_at_utc
      FROM snapshot_import_jobs
      WHERE status = 'active'
      LIMIT 1
    ''');
    if (activeRows.isEmpty) {
      return _emptySnapshot();
    }

    final Row active = activeRows.single;
    final String snapshotId = active['snapshot_id'] as String;
    final String activatedAt = active['activated_at_utc'] as String;
    final List<PositionProfileSummary> profiles = _readProfiles(snapshotId);
    final List<IssueRecord> issues = _readIssues(snapshotId);
    final double coverage = profiles.isEmpty
        ? 0
        : profiles
                  .map((PositionProfileSummary item) => item.findabilityScore)
                  .reduce((double left, double right) => left + right) /
              profiles.length;

    return PcWorkbenchSnapshot(
      summary: WorkbenchSummary(
        snapshotRevision: snapshotId,
        pendingIssues: issues.length,
        pendingReviews: 0,
        openTasks: 0,
        profileCount: profiles.length,
        findabilityCoverage: coverage,
        lastUpdatedAt: DateTime.parse(activatedAt).toUtc(),
      ),
      profiles: profiles,
      issues: issues,
      taskPlans: const <TaskPlanSummary>[],
      reviewCandidates: const <ReviewCandidate>[],
    );
  }

  @override
  SnapshotImportResult stageAndActivate(
    SnapshotImportBatch batch, {
    required String contentDigest,
  }) {
    final String calculatedContentDigest = SnapshotSemanticDigest.calculate(
      batch,
    );
    if (calculatedContentDigest != contentDigest) {
      throw const InvalidSnapshotImport(
        'contentDigest was not produced from the supplied semantic content',
      );
    }
    _database.connection.execute('BEGIN IMMEDIATE');
    try {
      final ResultSet existingRows = _database.connection.select(
        '''
          SELECT source_digest, content_digest, status
          FROM snapshot_import_jobs
          WHERE snapshot_id = ?
        ''',
        <Object?>[batch.snapshotId],
      );
      if (existingRows.isNotEmpty) {
        final SnapshotImportResult result = _handleExisting(
          batch,
          existingRows.single,
          contentDigest: contentDigest,
        );
        _database.connection.execute('COMMIT');
        return result;
      }

      _insertJob(batch, contentDigest: contentDigest);
      _insertSourceRecords(batch);
      _insertProfiles(batch);
      _insertIssues(batch);

      final String activatedAt = DateTime.now().toUtc().toIso8601String();
      _database.connection.execute('''
        UPDATE snapshot_import_jobs
        SET status = 'superseded'
        WHERE status = 'active'
      ''');
      _database.connection.execute(
        '''
          UPDATE snapshot_import_jobs
          SET status = 'active', activated_at_utc = ?
          WHERE snapshot_id = ? AND status = 'staging'
        ''',
        <Object?>[activatedAt, batch.snapshotId],
      );
      _database.connection.execute('COMMIT');

      return SnapshotImportResult(
        snapshotId: batch.snapshotId,
        activeSnapshotId: batch.snapshotId,
        disposition: SnapshotImportDisposition.activated,
        sourceRecordCount: batch.sourceRecords.length,
        profileCount: batch.profiles.length,
        issueCount: batch.issues.length,
      );
    } on Object catch (error, stackTrace) {
      try {
        _database.connection.execute('ROLLBACK');
      } on Object {
        // Preserve the original import failure and its stack trace.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  SnapshotImportJobStatus? readImportStatus(String snapshotId) {
    final ResultSet rows = _database.connection.select(
      'SELECT status FROM snapshot_import_jobs WHERE snapshot_id = ?',
      <Object?>[snapshotId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return SnapshotImportJobStatus.values.byName(
      rows.single['status'] as String,
    );
  }

  int readSourceRecordCount(String snapshotId) {
    final Row row = _database.connection.select(
      'SELECT COUNT(*) AS record_count FROM source_records '
      'WHERE snapshot_id = ?',
      <Object?>[snapshotId],
    ).single;
    return row['record_count'] as int;
  }

  String? readContentDigest(String snapshotId) {
    final ResultSet rows = _database.connection.select(
      'SELECT content_digest FROM snapshot_import_jobs WHERE snapshot_id = ?',
      <Object?>[snapshotId],
    );
    return rows.isEmpty ? null : rows.single['content_digest'] as String;
  }

  SnapshotImportResult _handleExisting(
    SnapshotImportBatch batch,
    Row existing, {
    required String contentDigest,
  }) {
    final String storedSourceDigest = existing['source_digest'] as String;
    final String storedContentDigest = existing['content_digest'] as String;
    if (storedSourceDigest != batch.sourceDigest ||
        storedContentDigest != contentDigest) {
      throw SnapshotIdentityConflict(
        snapshotId: batch.snapshotId,
        expectedSourceDigest: storedSourceDigest,
        actualSourceDigest: batch.sourceDigest,
        expectedContentDigest: storedContentDigest,
        actualContentDigest: contentDigest,
      );
    }
    final SnapshotImportJobStatus status = SnapshotImportJobStatus.values
        .byName(existing['status'] as String);
    if (status == SnapshotImportJobStatus.staging) {
      throw StateError(
        'Snapshot ${batch.snapshotId} remained in an invalid staging state.',
      );
    }
    final String? activeSnapshotId = _readActiveSnapshotId();
    if (activeSnapshotId == null) {
      throw StateError('Imported snapshots exist but none is active.');
    }
    return SnapshotImportResult(
      snapshotId: batch.snapshotId,
      activeSnapshotId: activeSnapshotId,
      disposition: status == SnapshotImportJobStatus.active
          ? SnapshotImportDisposition.alreadyActive
          : SnapshotImportDisposition.alreadyImported,
      sourceRecordCount: readSourceRecordCount(batch.snapshotId),
      profileCount: _countRows('position_profiles', batch.snapshotId),
      issueCount: _countRows('issues', batch.snapshotId),
    );
  }

  String? _readActiveSnapshotId() {
    final ResultSet rows = _database.connection.select('''
      SELECT snapshot_id
      FROM snapshot_import_jobs
      WHERE status = 'active'
      LIMIT 1
    ''');
    return rows.isEmpty ? null : rows.single['snapshot_id'] as String;
  }

  int _countRows(String table, String snapshotId) {
    assert(
      table == 'position_profiles' || table == 'issues',
      'Only known tables may be counted.',
    );
    final Row row = _database.connection.select(
      'SELECT COUNT(*) AS row_count FROM $table WHERE snapshot_id = ?',
      <Object?>[snapshotId],
    ).single;
    return row['row_count'] as int;
  }

  void _insertJob(SnapshotImportBatch batch, {required String contentDigest}) {
    _database.connection.execute(
      '''
        INSERT INTO snapshot_import_jobs(
          snapshot_id,
          source_digest,
          content_digest,
          status,
          created_at_utc
        ) VALUES (?, ?, ?, 'staging', ?)
      ''',
      <Object?>[
        batch.snapshotId,
        batch.sourceDigest,
        contentDigest,
        batch.createdAt.toUtc().toIso8601String(),
      ],
    );
  }

  void _insertSourceRecords(SnapshotImportBatch batch) {
    for (final SnapshotSourceRecord record in batch.sourceRecords) {
      _database.connection.execute(
        '''
          INSERT INTO source_records(
            snapshot_id,
            record_type,
            record_key,
            payload_json
          ) VALUES (?, ?, ?, ?)
        ''',
        <Object?>[
          batch.snapshotId,
          record.recordType,
          record.recordKey,
          jsonEncode(record.payload),
        ],
      );
    }
  }

  void _insertProfiles(SnapshotImportBatch batch) {
    for (final PositionProfileSummary profile in batch.profiles) {
      _database.connection.execute(
        '''
          INSERT INTO position_profiles(
            snapshot_id,
            service_site_code,
            customer_name_masked,
            address,
            box_code,
            slot_label,
            meter_asset_code,
            findability_score,
            revision
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        <Object?>[
          batch.snapshotId,
          profile.serviceSiteCode,
          profile.customerNameMasked,
          profile.address,
          profile.boxCode,
          profile.slotLabel,
          profile.meterAssetCode,
          profile.findabilityScore,
          profile.revision,
        ],
      );
    }
  }

  void _insertIssues(SnapshotImportBatch batch) {
    for (final IssueRecord issue in batch.issues) {
      _database.connection.execute(
        '''
          INSERT INTO issues(
            snapshot_id,
            issue_id,
            site_code,
            kind,
            severity,
            summary,
            detected_at_utc,
            assignee
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        <Object?>[
          batch.snapshotId,
          issue.id,
          issue.siteCode,
          issue.kind.name,
          issue.severity.name,
          issue.summary,
          issue.detectedAt.toUtc().toIso8601String(),
          issue.assignee,
        ],
      );
    }
  }

  List<PositionProfileSummary> _readProfiles(String snapshotId) {
    final ResultSet rows = _database.connection.select(
      '''
        SELECT
          service_site_code,
          customer_name_masked,
          address,
          box_code,
          slot_label,
          meter_asset_code,
          findability_score,
          revision
        FROM position_profiles
        WHERE snapshot_id = ?
        ORDER BY service_site_code
      ''',
      <Object?>[snapshotId],
    );
    return List<PositionProfileSummary>.unmodifiable(
      rows.map(
        (Row row) => PositionProfileSummary(
          serviceSiteCode: row['service_site_code'] as String,
          customerNameMasked: row['customer_name_masked'] as String,
          address: row['address'] as String,
          boxCode: row['box_code'] as String,
          slotLabel: row['slot_label'] as String,
          meterAssetCode: row['meter_asset_code'] as String,
          findabilityScore: (row['findability_score'] as num).toDouble(),
          revision: row['revision'] as int,
        ),
      ),
    );
  }

  List<IssueRecord> _readIssues(String snapshotId) {
    final ResultSet rows = _database.connection.select(
      '''
        SELECT
          issue_id,
          site_code,
          kind,
          severity,
          summary,
          detected_at_utc,
          assignee
        FROM issues
        WHERE snapshot_id = ?
        ORDER BY detected_at_utc DESC, issue_id
      ''',
      <Object?>[snapshotId],
    );
    return List<IssueRecord>.unmodifiable(
      rows.map(
        (Row row) => IssueRecord(
          id: row['issue_id'] as String,
          siteCode: row['site_code'] as String,
          kind: IssueKind.values.byName(row['kind'] as String),
          severity: IssueSeverity.values.byName(row['severity'] as String),
          summary: row['summary'] as String,
          detectedAt: DateTime.parse(row['detected_at_utc'] as String).toUtc(),
          assignee: row['assignee'] as String?,
        ),
      ),
    );
  }

  PcWorkbenchSnapshot _emptySnapshot() {
    return PcWorkbenchSnapshot(
      summary: WorkbenchSummary(
        snapshotRevision: '未激活快照',
        pendingIssues: 0,
        pendingReviews: 0,
        openTasks: 0,
        profileCount: 0,
        findabilityCoverage: 0,
        lastUpdatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      ),
      profiles: const <PositionProfileSummary>[],
      issues: const <IssueRecord>[],
      taskPlans: const <TaskPlanSummary>[],
      reviewCandidates: const <ReviewCandidate>[],
    );
  }
}
