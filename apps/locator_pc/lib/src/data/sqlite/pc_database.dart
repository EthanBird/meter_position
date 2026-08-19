import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../domain/snapshot_import_models.dart';
import '../../domain/snapshot_semantic_digest.dart';
import '../../domain/workbench_models.dart';

/// Owns the PC application's single SQLite connection and schema migrations.
///
/// M2 intentionally keeps SQL explicit: the import boundary needs predictable
/// transaction ordering and a small, auditable schema. SQLite is bundled by
/// `package:sqlite3` 3.x for both Windows and Linux builds.
final class PcDatabase {
  PcDatabase._(this.connection, {required this.databasePath});

  static const int latestSchemaVersion = 2;

  final Database connection;
  final String databasePath;
  bool _closed = false;

  int get schemaVersion {
    _ensureOpen();
    return connection.select('PRAGMA user_version').single.columnAt(0) as int;
  }

  static PcDatabase openFile(String path) {
    final Database connection = sqlite3.open(path);
    final PcDatabase database = PcDatabase._(connection, databasePath: path);
    try {
      database._configure(persistent: true);
      database._migrate();
      return database;
    } on Object {
      connection.close();
      rethrow;
    }
  }

  static PcDatabase openInMemory() {
    final Database connection = sqlite3.openInMemory();
    final PcDatabase database = PcDatabase._(
      connection,
      databasePath: ':memory:',
    );
    try {
      database._configure(persistent: false);
      database._migrate();
      return database;
    } on Object {
      connection.close();
      rethrow;
    }
  }

  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    connection.close();
  }

  void _configure({required bool persistent}) {
    connection.execute('PRAGMA foreign_keys = ON');
    connection.execute('PRAGMA busy_timeout = 5000');
    final int foreignKeys =
        connection.select('PRAGMA foreign_keys').single.columnAt(0) as int;
    if (foreignKeys != 1) {
      throw StateError('SQLite foreign-key enforcement could not be enabled.');
    }
    if (persistent) {
      final String journalMode =
          connection.select('PRAGMA journal_mode = WAL').single.columnAt(0)
              as String;
      if (journalMode.toLowerCase() != 'wal') {
        throw StateError('SQLite WAL mode could not be enabled.');
      }
      // Snapshot activation is a low-frequency governance write. Prefer
      // durability across abrupt power loss over NORMAL's higher throughput.
      connection.execute('PRAGMA synchronous = FULL');
      final int synchronous =
          connection.select('PRAGMA synchronous').single.columnAt(0) as int;
      if (synchronous != 2) {
        throw StateError('SQLite FULL synchronous mode could not be enabled.');
      }
    }
  }

  void _migrate() {
    final int currentVersion = schemaVersion;
    if (currentVersion > latestSchemaVersion) {
      throw StateError(
        'Database schema v$currentVersion is newer than supported '
        'v$latestSchemaVersion.',
      );
    }
    if (currentVersion == latestSchemaVersion) {
      return;
    }

    connection.execute('BEGIN EXCLUSIVE');
    try {
      if (currentVersion < 1) {
        _createSchemaV1();
      }
      if (currentVersion < 2) {
        _migrateToSchemaV2();
      }
      connection.execute('PRAGMA user_version = $latestSchemaVersion');
      connection.execute('COMMIT');
    } on Object catch (error, stackTrace) {
      try {
        connection.execute('ROLLBACK');
      } on Object {
        // Keep the migration failure as the primary error.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  void _createSchemaV1() {
    connection.execute('''
      CREATE TABLE schema_migrations (
        version INTEGER PRIMARY KEY,
        applied_at_utc TEXT NOT NULL
      );

      CREATE TABLE snapshot_import_jobs (
        snapshot_id TEXT PRIMARY KEY CHECK (length(snapshot_id) > 0),
        source_digest TEXT NOT NULL CHECK (
          length(source_digest) = 64 AND
          source_digest NOT GLOB '*[^0-9a-f]*'
        ),
        status TEXT NOT NULL CHECK (
          status IN ('staging', 'active', 'superseded')
        ),
        created_at_utc TEXT NOT NULL,
        activated_at_utc TEXT
      );

      CREATE UNIQUE INDEX one_active_snapshot
        ON snapshot_import_jobs(status)
        WHERE status = 'active';

      CREATE TABLE source_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        snapshot_id TEXT NOT NULL REFERENCES snapshot_import_jobs(snapshot_id)
          ON DELETE CASCADE,
        record_type TEXT NOT NULL CHECK (length(record_type) > 0),
        record_key TEXT NOT NULL CHECK (length(record_key) > 0),
        payload_json TEXT NOT NULL,
        UNIQUE(snapshot_id, record_type, record_key)
      );

      CREATE INDEX source_records_by_snapshot
        ON source_records(snapshot_id, record_type);

      CREATE TABLE position_profiles (
        snapshot_id TEXT NOT NULL REFERENCES snapshot_import_jobs(snapshot_id)
          ON DELETE CASCADE,
        service_site_code TEXT NOT NULL,
        customer_name_masked TEXT NOT NULL,
        address TEXT NOT NULL,
        box_code TEXT NOT NULL,
        slot_label TEXT NOT NULL,
        meter_asset_code TEXT NOT NULL,
        findability_score REAL NOT NULL CHECK (
          findability_score >= 0 AND findability_score <= 1
        ),
        revision INTEGER NOT NULL CHECK (revision >= 1),
        PRIMARY KEY(snapshot_id, service_site_code)
      );

      CREATE INDEX position_profiles_by_meter
        ON position_profiles(snapshot_id, meter_asset_code);

      CREATE TABLE issues (
        snapshot_id TEXT NOT NULL REFERENCES snapshot_import_jobs(snapshot_id)
          ON DELETE CASCADE,
        issue_id TEXT NOT NULL,
        site_code TEXT NOT NULL,
        kind TEXT NOT NULL,
        severity TEXT NOT NULL,
        summary TEXT NOT NULL,
        detected_at_utc TEXT NOT NULL,
        assignee TEXT,
        PRIMARY KEY(snapshot_id, issue_id)
      );

      CREATE INDEX issues_by_snapshot_severity
        ON issues(snapshot_id, severity, detected_at_utc);
    ''');
    connection.execute(
      'INSERT INTO schema_migrations(version, applied_at_utc) VALUES (?, ?)',
      <Object?>[1, DateTime.now().toUtc().toIso8601String()],
    );
  }

  void _migrateToSchemaV2() {
    connection.execute(
      'ALTER TABLE snapshot_import_jobs ADD COLUMN content_digest TEXT',
    );
    final ResultSet jobs = connection.select('''
      SELECT snapshot_id, source_digest, created_at_utc
      FROM snapshot_import_jobs
      ORDER BY snapshot_id
    ''');
    for (final Row job in jobs) {
      final String snapshotId = job['snapshot_id'] as String;
      final SnapshotImportBatch batch = _readLegacyBatch(
        snapshotId: snapshotId,
        sourceDigest: job['source_digest'] as String,
        createdAt: DateTime.parse(job['created_at_utc'] as String).toUtc(),
      );
      final String contentDigest = SnapshotSemanticDigest.calculate(batch);
      connection.execute(
        'UPDATE snapshot_import_jobs SET content_digest = ? '
        'WHERE snapshot_id = ?',
        <Object?>[contentDigest, snapshotId],
      );
    }
    connection.execute('''
      CREATE TRIGGER snapshot_content_digest_insert_guard
      BEFORE INSERT ON snapshot_import_jobs
      WHEN NEW.content_digest IS NULL
        OR length(NEW.content_digest) != 64
        OR NEW.content_digest GLOB '*[^0-9a-f]*'
      BEGIN
        SELECT RAISE(ABORT, 'invalid content_digest');
      END;

      CREATE TRIGGER snapshot_content_digest_update_guard
      BEFORE UPDATE OF content_digest ON snapshot_import_jobs
      WHEN NEW.content_digest IS NULL
        OR length(NEW.content_digest) != 64
        OR NEW.content_digest GLOB '*[^0-9a-f]*'
      BEGIN
        SELECT RAISE(ABORT, 'invalid content_digest');
      END;

      CREATE INDEX snapshot_jobs_by_content_digest
        ON snapshot_import_jobs(content_digest);
    ''');
    connection.execute(
      'INSERT INTO schema_migrations(version, applied_at_utc) VALUES (?, ?)',
      <Object?>[2, DateTime.now().toUtc().toIso8601String()],
    );
  }

  SnapshotImportBatch _readLegacyBatch({
    required String snapshotId,
    required String sourceDigest,
    required DateTime createdAt,
  }) {
    final List<SnapshotSourceRecord> sourceRecords = connection
        .select(
          '''
            SELECT record_type, record_key, payload_json
            FROM source_records
            WHERE snapshot_id = ?
            ORDER BY record_type, record_key
          ''',
          <Object?>[snapshotId],
        )
        .map((Row row) {
          final Object? payload = jsonDecode(row['payload_json'] as String);
          if (payload is! Map<String, Object?>) {
            throw FormatException(
              'Legacy source payload must be a JSON object: $snapshotId',
            );
          }
          return SnapshotSourceRecord(
            recordType: row['record_type'] as String,
            recordKey: row['record_key'] as String,
            payload: payload,
          );
        })
        .toList(growable: false);
    final List<PositionProfileSummary> profiles = connection
        .select(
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
        )
        .map(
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
        )
        .toList(growable: false);
    final List<IssueRecord> issues = connection
        .select(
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
            ORDER BY issue_id
          ''',
          <Object?>[snapshotId],
        )
        .map(
          (Row row) => IssueRecord(
            id: row['issue_id'] as String,
            siteCode: row['site_code'] as String,
            kind: IssueKind.values.byName(row['kind'] as String),
            severity: IssueSeverity.values.byName(row['severity'] as String),
            summary: row['summary'] as String,
            detectedAt: DateTime.parse(
              row['detected_at_utc'] as String,
            ).toUtc(),
            assignee: row['assignee'] as String?,
          ),
        )
        .toList(growable: false);
    return SnapshotImportBatch(
      snapshotId: snapshotId,
      sourceDigest: sourceDigest,
      createdAt: createdAt,
      sourceRecords: sourceRecords,
      profiles: profiles,
      issues: issues,
    );
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('PC database is already closed.');
    }
  }
}
