import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'snapshot_import_models.dart';
import 'workbench_models.dart';

/// Computes the PC import's deterministic semantic content identity.
///
/// The external [SnapshotImportBatch.sourceDigest] identifies source bytes.
/// This digest independently identifies the decoded records that will be
/// persisted. Top-level record collections and JSON object keys are sorted, so
/// transport ordering and map insertion order do not affect the result.
final class SnapshotSemanticDigest {
  const SnapshotSemanticDigest._();

  static String calculate(
    SnapshotImportBatch batch, {
    SnapshotImportLimits limits = SnapshotImportLimits.secureDefaults,
  }) {
    if (limits.maxRecords <= 0 ||
        limits.maxSourceBytes <= 0 ||
        limits.maxCanonicalJsonBytes <= 0 ||
        limits.maxJsonDepth <= 0 ||
        limits.maxStringLength <= 0) {
      throw ArgumentError.value(
        limits,
        'limits',
        'all limits must be positive',
      );
    }
    final int recordCount =
        batch.sourceRecords.length +
        batch.profiles.length +
        batch.issues.length;
    if (recordCount > limits.maxRecords) {
      throw InvalidSnapshotImport(
        'semantic record count $recordCount exceeds ${limits.maxRecords}',
      );
    }

    final List<SnapshotSourceRecord> sourceRecords =
        List<SnapshotSourceRecord>.of(batch.sourceRecords)
          ..sort((SnapshotSourceRecord left, SnapshotSourceRecord right) {
            final int typeOrder = left.recordType.compareTo(right.recordType);
            return typeOrder != 0
                ? typeOrder
                : left.recordKey.compareTo(right.recordKey);
          });
    final List<PositionProfileSummary> profiles =
        List<PositionProfileSummary>.of(batch.profiles)..sort(
          (PositionProfileSummary left, PositionProfileSummary right) =>
              left.serviceSiteCode.compareTo(right.serviceSiteCode),
        );
    final List<IssueRecord> issues = List<IssueRecord>.of(batch.issues)
      ..sort(
        (IssueRecord left, IssueRecord right) => left.id.compareTo(right.id),
      );

    final Map<String, Object?> semanticDocument = <String, Object?>{
      'canonical_version': 1,
      'source_records': sourceRecords
          .map(
            (SnapshotSourceRecord record) => <String, Object?>{
              'record_type': record.recordType,
              'record_key': record.recordKey,
              'payload': record.payload,
            },
          )
          .toList(growable: false),
      'position_profiles': profiles
          .map(
            (PositionProfileSummary profile) => <String, Object?>{
              'service_site_code': profile.serviceSiteCode,
              'customer_name_masked': profile.customerNameMasked,
              'address': profile.address,
              'box_code': profile.boxCode,
              'slot_label': profile.slotLabel,
              'meter_asset_code': profile.meterAssetCode,
              'findability_score': profile.findabilityScore,
              'revision': profile.revision,
            },
          )
          .toList(growable: false),
      'issues': issues
          .map(
            (IssueRecord issue) => <String, Object?>{
              'issue_id': issue.id,
              'site_code': issue.siteCode,
              'kind': issue.kind.name,
              'severity': issue.severity.name,
              'summary': issue.summary,
              'detected_at_utc': issue.detectedAt.toUtc().toIso8601String(),
              'assignee': issue.assignee,
            },
          )
          .toList(growable: false),
    };
    final _DigestCapture digestCapture = _DigestCapture();
    final ByteConversionSink digestInput = sha256.startChunkedConversion(
      digestCapture,
    );
    final _CanonicalJsonWriter writer = _CanonicalJsonWriter(
      sink: digestInput,
      limits: limits,
    );
    writer.write(semanticDocument);
    digestInput.close();
    return digestCapture.value.toString();
  }
}

final class _CanonicalJsonWriter {
  _CanonicalJsonWriter({required this.sink, required this.limits});

  final ByteConversionSink sink;
  final SnapshotImportLimits limits;
  int _byteCount = 0;

  void write(Object? value) => _writeValue(value, depth: 0);

  void _writeValue(Object? value, {required int depth}) {
    if (depth > limits.maxJsonDepth) {
      throw InvalidSnapshotImport('JSON depth exceeds ${limits.maxJsonDepth}');
    }
    if (value == null || value is bool || value is int) {
      _writeToken(jsonEncode(value));
      return;
    }
    if (value is double) {
      if (!value.isFinite) {
        throw const InvalidSnapshotImport('JSON numbers must be finite');
      }
      _writeToken(jsonEncode(value));
      return;
    }
    if (value is String) {
      _checkString(value);
      _writeToken(jsonEncode(value));
      return;
    }
    if (value is List<Object?>) {
      _writeToken('[');
      for (var index = 0; index < value.length; index += 1) {
        if (index > 0) {
          _writeToken(',');
        }
        _writeValue(value[index], depth: depth + 1);
      }
      _writeToken(']');
      return;
    }
    if (value is Map<String, Object?>) {
      final List<String> keys = value.keys.toList()..sort();
      _writeToken('{');
      for (var index = 0; index < keys.length; index += 1) {
        if (index > 0) {
          _writeToken(',');
        }
        final String key = keys[index];
        _checkString(key);
        _writeToken(jsonEncode(key));
        _writeToken(':');
        _writeValue(value[key], depth: depth + 1);
      }
      _writeToken('}');
      return;
    }
    throw InvalidSnapshotImport(
      'unsupported JSON value type ${value.runtimeType}',
    );
  }

  void _checkString(String value) {
    if (value.length > limits.maxStringLength) {
      throw InvalidSnapshotImport(
        'JSON string length ${value.length} exceeds '
        '${limits.maxStringLength}',
      );
    }
  }

  void _writeToken(String token) {
    final List<int> bytes = utf8.encode(token);
    _byteCount += bytes.length;
    if (_byteCount > limits.maxCanonicalJsonBytes) {
      throw InvalidSnapshotImport(
        'canonical JSON size exceeds ${limits.maxCanonicalJsonBytes} bytes',
      );
    }
    sink.add(bytes);
  }
}

final class _DigestCapture implements Sink<Digest> {
  Digest? _value;

  Digest get value {
    final Digest? current = _value;
    if (current == null) {
      throw StateError('SHA-256 conversion did not produce a digest.');
    }
    return current;
  }

  @override
  void add(Digest data) {
    if (_value != null) {
      throw StateError('SHA-256 conversion produced multiple digests.');
    }
    _value = data;
  }

  @override
  void close() {}
}
