import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

final class FieldDatabaseException implements Exception {
  const FieldDatabaseException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

/// M3 的本地 SQLite 边界。
///
/// 这里刻意使用 Drift 的 custom SQL API，而不引入生成文件：数据库仍由
/// Drift 管理连接、事务和迁移，同时减少 Android 首次构建前的代码生成步骤。
final class FieldDatabase extends GeneratedDatabase {
  FieldDatabase(super.connection);

  factory FieldDatabase.defaults() {
    return FieldDatabase(
      driftDatabase(
        name: 'locator_field_v1',
        native: DriftNativeOptions(shareAcrossIsolates: true),
      ),
    );
  }

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) => _createV1(),
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 1) {
        await _createV1();
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );

  Future<void> _createV1() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS field_tasks (
        task_id TEXT PRIMARY KEY NOT NULL,
        task_revision INTEGER NOT NULL,
        assignment_epoch INTEGER NOT NULL,
        expires_at TEXT NOT NULL,
        status TEXT NOT NULL,
        task_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS field_workspace (
        task_id TEXT PRIMARY KEY NOT NULL,
        task_revision INTEGER NOT NULL,
        assignment_epoch INTEGER NOT NULL,
        state_json TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(task_id) REFERENCES field_tasks(task_id)
          ON DELETE CASCADE
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS field_events (
        event_id TEXT PRIMARY KEY NOT NULL,
        task_id TEXT NOT NULL,
        task_revision INTEGER NOT NULL,
        assignment_epoch INTEGER NOT NULL,
        sequence_no INTEGER NOT NULL,
        event_type TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        UNIQUE(task_id, task_revision, assignment_epoch, sequence_no),
        FOREIGN KEY(task_id) REFERENCES field_tasks(task_id)
          ON DELETE RESTRICT
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS field_outbox (
        outbox_id TEXT PRIMARY KEY NOT NULL,
        event_id TEXT UNIQUE NOT NULL,
        delivery_state TEXT NOT NULL CHECK(
          delivery_state IN ('pending', 'in_flight', 'delivered', 'failed')
        ),
        attempt_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        last_attempt_at TEXT,
        FOREIGN KEY(event_id) REFERENCES field_events(event_id)
          ON DELETE CASCADE
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS field_receipts (
        event_id TEXT PRIMARY KEY NOT NULL,
        receipt_id TEXT UNIQUE NOT NULL,
        disposition TEXT NOT NULL,
        received_at TEXT NOT NULL,
        receipt_json TEXT NOT NULL,
        FOREIGN KEY(event_id) REFERENCES field_events(event_id)
          ON DELETE RESTRICT
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_field_tasks_status '
      'ON field_tasks(status, updated_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_field_outbox_state '
      'ON field_outbox(delivery_state, created_at)',
    );
  }

  Future<List<QueryRow>> selectRows(
    String sql, [
    List<Variable<Object>> variables = const <Variable<Object>>[],
  ]) {
    return customSelect(sql, variables: variables).get();
  }

  Future<int> insertSql(
    String sql, [
    List<Variable<Object>> variables = const <Variable<Object>>[],
  ]) {
    return customInsert(sql, variables: variables);
  }

  Future<int> updateSql(
    String sql, [
    List<Variable<Object>> variables = const <Variable<Object>>[],
  ]) {
    return customUpdate(sql, variables: variables);
  }

  Future<int> rowCount(String tableName) async {
    const Set<String> allowed = <String>{
      'field_tasks',
      'field_workspace',
      'field_events',
      'field_outbox',
      'field_receipts',
    };
    if (!allowed.contains(tableName)) {
      throw ArgumentError.value(tableName, 'tableName', 'unknown M3 table');
    }
    final List<QueryRow> rows = await customSelect(
      'SELECT COUNT(*) AS row_count FROM $tableName',
    ).get();
    return rows.single.read<int>('row_count');
  }

  Future<void> recordReceipt({
    required String eventId,
    required String receiptId,
    required String disposition,
    required DateTime receivedAt,
    required Map<String, Object?> receipt,
  }) {
    if (!receivedAt.isUtc) {
      throw ArgumentError.value(receivedAt, 'receivedAt', 'must be UTC');
    }
    final String receivedAtText = receivedAt.toIso8601String();
    final String receiptJson = _canonicalJson(receipt);
    return transaction(() async {
      final List<QueryRow> existing = await customSelect(
        'SELECT receipt_id, disposition, received_at, receipt_json '
        'FROM field_receipts WHERE event_id = ?',
        variables: <Variable<Object>>[Variable<String>(eventId)],
      ).get();
      if (existing.isNotEmpty) {
        final QueryRow row = existing.single;
        final bool identical =
            row.read<String>('receipt_id') == receiptId &&
            row.read<String>('disposition') == disposition &&
            row.read<String>('received_at') == receivedAtText &&
            row.read<String>('receipt_json') == receiptJson;
        if (!identical) {
          throw const FieldDatabaseException(
            'ACK_RECEIPT_CONFLICT',
            '同一事件的 ACK 回执已存在且内容不同，禁止改写历史回执',
          );
        }
      } else {
        await customInsert(
          '''
          INSERT INTO field_receipts(
            event_id, receipt_id, disposition, received_at, receipt_json
          ) VALUES (?, ?, ?, ?, ?)
          ''',
          variables: <Variable<Object>>[
            Variable<String>(eventId),
            Variable<String>(receiptId),
            Variable<String>(disposition),
            Variable<String>(receivedAtText),
            Variable<String>(receiptJson),
          ],
        );
      }
      await customUpdate(
        "UPDATE field_outbox SET delivery_state = 'delivered' "
        'WHERE event_id = ?',
        variables: <Variable<Object>>[Variable<String>(eventId)],
      );
    });
  }

  static String _canonicalJson(Map<String, Object?> value) {
    return jsonEncode(_canonicalize(value));
  }

  static Object? _canonicalize(Object? value) {
    if (value is Map<String, Object?>) {
      final List<String> keys = value.keys.toList(growable: false)..sort();
      return <String, Object?>{
        for (final String key in keys) key: _canonicalize(value[key]),
      };
    }
    if (value is List<Object?>) {
      return value.map(_canonicalize).toList(growable: false);
    }
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    throw ArgumentError.value(value, 'value', 'not a JSON-compatible value');
  }
}
