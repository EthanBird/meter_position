import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:locator_taskpack/locator_taskpack.dart';

import '../../domain/repositories/snapshot_document_parser.dart';
import '../../domain/snapshot_import_models.dart';
import '../../domain/workbench_models.dart';

/// Parses the PC's bounded, explicit snapshot-import JSON format.
///
/// This is intentionally not a generic source-system mapper. Upstream CSV,
/// XLSX and API adapters must first produce this versioned document so the
/// persistence boundary receives one deterministic representation.
final class SnapshotJsonDocumentParser implements SnapshotDocumentParser {
  const SnapshotJsonDocumentParser({
    SnapshotImportLimits limits = SnapshotImportLimits.secureDefaults,
  }) : _limits = limits;

  final SnapshotImportLimits _limits;

  @override
  SnapshotImportBatch parse(SelectedSnapshotSource source) {
    if (source.bytes.isEmpty) {
      throw const InvalidSnapshotImport('selected source file is empty');
    }
    if (source.bytes.length > _limits.maxSourceBytes) {
      throw InvalidSnapshotImport(
        'source file size ${source.bytes.length} exceeds '
        '${_limits.maxSourceBytes} bytes',
      );
    }

    final String text;
    try {
      text = utf8.decode(source.bytes, allowMalformed: false);
    } on FormatException catch (error) {
      throw InvalidSnapshotImport('source file is not valid UTF-8: $error');
    }

    final Object? decoded;
    try {
      decoded = StrictJsonDecoder.decode(
        text,
        maxNestingDepth: _limits.maxJsonDepth + 1,
        maxStringLength: _limits.maxStringLength,
      );
    } on FormatException catch (error) {
      throw InvalidSnapshotImport('source file is not strict JSON: $error');
    }
    final Map<String, Object?> root = _object(decoded, r'$');
    _expectKeys(
      root,
      path: r'$',
      required: const <String>{
        'schema_version',
        'snapshot_id',
        'created_at_utc',
        'source_records',
        'position_profiles',
        'issues',
      },
    );
    if (_string(root, 'schema_version', path: r'$') != '1.0') {
      throw const InvalidSnapshotImport(
        r'$.schema_version must be exactly 1.0',
      );
    }

    final List<Object?> sourceJson = _array(root, 'source_records', path: r'$');
    final List<Object?> profileJson = _array(
      root,
      'position_profiles',
      path: r'$',
    );
    final List<Object?> issueJson = _array(root, 'issues', path: r'$');
    final int totalRecords =
        sourceJson.length + profileJson.length + issueJson.length;
    if (totalRecords > _limits.maxRecords) {
      throw InvalidSnapshotImport(
        'record count $totalRecords exceeds ${_limits.maxRecords}',
      );
    }

    return SnapshotImportBatch(
      snapshotId: _identifier(root, 'snapshot_id', path: r'$'),
      sourceDigest: sha256.convert(source.bytes).toString(),
      createdAt: _utc(root, 'created_at_utc', path: r'$'),
      sourceRecords: List<SnapshotSourceRecord>.generate(
        sourceJson.length,
        (int index) =>
            _sourceRecord(sourceJson[index], r'$.source_records[' + '$index]'),
        growable: false,
      ),
      profiles: List<PositionProfileSummary>.generate(
        profileJson.length,
        (int index) =>
            _profile(profileJson[index], r'$.position_profiles[' + '$index]'),
        growable: false,
      ),
      issues: List<IssueRecord>.generate(
        issueJson.length,
        (int index) => _issue(issueJson[index], r'$.issues[' + '$index]'),
        growable: false,
      ),
    );
  }

  SnapshotSourceRecord _sourceRecord(Object? value, String path) {
    final Map<String, Object?> json = _object(value, path);
    _expectKeys(
      json,
      path: path,
      required: const <String>{'record_type', 'record_key', 'payload'},
    );
    return SnapshotSourceRecord(
      recordType: _identifier(json, 'record_type', path: path),
      recordKey: _identifier(json, 'record_key', path: path),
      payload: _object(json['payload'], '$path.payload'),
    );
  }

  PositionProfileSummary _profile(Object? value, String path) {
    final Map<String, Object?> json = _object(value, path);
    _expectKeys(
      json,
      path: path,
      required: const <String>{
        'service_site_code',
        'customer_name_masked',
        'address',
        'box_code',
        'slot_label',
        'meter_asset_code',
        'findability_score',
        'revision',
      },
    );
    final num scoreValue = _number(json, 'findability_score', path: path);
    final double score = scoreValue.toDouble();
    if (!score.isFinite || score < 0 || score > 1) {
      throw InvalidSnapshotImport(
        '$path.findability_score must be between 0 and 1',
      );
    }
    final int revision = _integer(json, 'revision', path: path);
    if (revision < 1) {
      throw InvalidSnapshotImport('$path.revision must be positive');
    }
    return PositionProfileSummary(
      serviceSiteCode: _identifier(json, 'service_site_code', path: path),
      customerNameMasked: _string(json, 'customer_name_masked', path: path),
      address: _string(json, 'address', path: path),
      boxCode: _identifier(json, 'box_code', path: path),
      slotLabel: _string(json, 'slot_label', path: path),
      meterAssetCode: _identifier(json, 'meter_asset_code', path: path),
      findabilityScore: score,
      revision: revision,
    );
  }

  IssueRecord _issue(Object? value, String path) {
    final Map<String, Object?> json = _object(value, path);
    _expectKeys(
      json,
      path: path,
      required: const <String>{
        'id',
        'site_code',
        'kind',
        'severity',
        'summary',
        'detected_at_utc',
      },
      optional: const <String>{'assignee'},
    );
    final String kindName = _string(json, 'kind', path: path);
    final String severityName = _string(json, 'severity', path: path);
    final IssueKind kind;
    final IssueSeverity severity;
    try {
      kind = IssueKind.values.byName(kindName);
    } on ArgumentError {
      throw InvalidSnapshotImport('$path.kind is unsupported: $kindName');
    }
    try {
      severity = IssueSeverity.values.byName(severityName);
    } on ArgumentError {
      throw InvalidSnapshotImport(
        '$path.severity is unsupported: $severityName',
      );
    }
    final Object? assigneeValue = json['assignee'];
    final String? assignee = assigneeValue == null
        ? null
        : _nonBlankString(assigneeValue, '$path.assignee');
    return IssueRecord(
      id: _identifier(json, 'id', path: path),
      siteCode: _identifier(json, 'site_code', path: path),
      kind: kind,
      severity: severity,
      summary: _string(json, 'summary', path: path),
      detectedAt: _utc(json, 'detected_at_utc', path: path),
      assignee: assignee,
    );
  }

  Map<String, Object?> _object(Object? value, String path) {
    if (value is! Map<Object?, Object?>) {
      throw InvalidSnapshotImport('$path must be a JSON object');
    }
    final Map<String, Object?> result = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in value.entries) {
      final Object? key = entry.key;
      if (key is! String) {
        throw InvalidSnapshotImport('$path contains a non-string key');
      }
      result[key] = entry.value;
    }
    return result;
  }

  void _expectKeys(
    Map<String, Object?> json, {
    required String path,
    required Set<String> required,
    Set<String> optional = const <String>{},
  }) {
    final List<String> missing = required
        .where((String key) => !json.containsKey(key))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      throw InvalidSnapshotImport('$path is missing ${missing.join(', ')}');
    }
    final Set<String> allowed = <String>{...required, ...optional};
    final List<String> unknown = json.keys
        .where((String key) => !allowed.contains(key))
        .toList(growable: false);
    if (unknown.isNotEmpty) {
      throw InvalidSnapshotImport(
        '$path contains unknown fields: ${unknown.join(', ')}',
      );
    }
  }

  List<Object?> _array(
    Map<String, Object?> json,
    String key, {
    required String path,
  }) {
    final Object? value = json[key];
    if (value is! List<Object?>) {
      throw InvalidSnapshotImport('$path.$key must be an array');
    }
    return value;
  }

  String _identifier(
    Map<String, Object?> json,
    String key, {
    required String path,
  }) {
    final String value = _string(json, key, path: path);
    if (value.length > 128 ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$').hasMatch(value)) {
      throw InvalidSnapshotImport('$path.$key is not a valid identifier');
    }
    return value;
  }

  String _string(
    Map<String, Object?> json,
    String key, {
    required String path,
  }) => _nonBlankString(json[key], '$path.$key');

  String _nonBlankString(Object? value, String path) {
    if (value is! String ||
        value.isEmpty ||
        value.trim() != value ||
        value.length > _limits.maxStringLength) {
      throw InvalidSnapshotImport(
        '$path must be a bounded non-blank string without outer whitespace',
      );
    }
    return value;
  }

  int _integer(Map<String, Object?> json, String key, {required String path}) {
    final Object? value = json[key];
    if (value is! int) {
      throw InvalidSnapshotImport('$path.$key must be an integer');
    }
    return value;
  }

  num _number(Map<String, Object?> json, String key, {required String path}) {
    final Object? value = json[key];
    if (value is! num) {
      throw InvalidSnapshotImport('$path.$key must be a number');
    }
    return value;
  }

  DateTime _utc(Map<String, Object?> json, String key, {required String path}) {
    final String value = _string(json, key, path: path);
    if (!value.endsWith('Z')) {
      throw InvalidSnapshotImport('$path.$key must use UTC Z notation');
    }
    final DateTime parsed;
    try {
      parsed = DateTime.parse(value);
    } on FormatException {
      throw InvalidSnapshotImport('$path.$key is not a valid UTC timestamp');
    }
    if (!parsed.isUtc) {
      throw InvalidSnapshotImport('$path.$key must be UTC');
    }
    return parsed;
  }
}
