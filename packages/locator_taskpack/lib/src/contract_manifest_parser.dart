import 'dart:convert';

import 'package:locator_contracts/locator_contracts.dart';
import 'package:locator_validation/locator_validation.dart';

import 'import_error.dart';
import 'restricted_container.dart';
import 'secure_envelope.dart';

typedef AuthorityClock = DateTime Function();

/// Parses and semantically validates the versioned shared contract manifests.
final class ContractPackageManifestParser implements PackageManifestParser {
  ContractPackageManifestParser({
    required this.validator,
    required this.authorityClock,
  });

  final ManifestValidator validator;
  final AuthorityClock authorityClock;

  @override
  ParsedPackageManifest parse(
    SecurePackageType packageType,
    List<int> utf8Bytes,
  ) {
    final Object? json = jsonDecode(utf8.decode(utf8Bytes));
    return switch (packageType) {
      SecurePackageType.task => _parseTask(json),
      SecurePackageType.returnPackage => _parseReturn(json),
      SecurePackageType.acknowledgement ||
      SecurePackageType.snapshot => throw PackageImportException(
        code: PackageImportErrorCode.unsupportedPackageType,
        stage: PackageImportStage.manifest,
        message: '${packageType.wireName} import is not implemented in M2.',
      ),
    };
  }

  ParsedPackageManifest _parseTask(Object? json) {
    final TaskPackageManifest manifest = TaskPackageManifest.fromJson(json);
    final DateTime now = authorityClock();
    if (!now.isUtc) {
      throw const PackageImportException(
        code: PackageImportErrorCode.manifestInvalid,
        stage: PackageImportStage.manifest,
        message: 'The authority clock must return UTC.',
      );
    }
    final ValidationReport report = validator.validateTask(
      manifest,
      authorityNow: now,
    );
    _throwIfInvalid(report);
    return ParsedPackageManifest(
      packageId: manifest.packageId.value,
      packageRevision: manifest.packageRevision,
      protocolVersion: manifest.protocolVersion,
      schemaVersion: manifest.schemaVersion,
      files: manifest.files,
      contract: manifest,
    );
  }

  ParsedPackageManifest _parseReturn(Object? json) {
    final ReturnPackageManifest manifest = ReturnPackageManifest.fromJson(json);
    final ValidationReport report = validator.validateReturn(manifest);
    _throwIfInvalid(report);
    return ParsedPackageManifest(
      packageId: manifest.packageId.value,
      packageRevision: manifest.packageRevision,
      protocolVersion: manifest.protocolVersion,
      schemaVersion: manifest.schemaVersion,
      files: manifest.files,
      contract: manifest,
    );
  }

  static void _throwIfInvalid(ValidationReport report) {
    if (report.isValid) {
      return;
    }
    final bool versionUnsupported =
        report.hasCode(ValidationCodes.protocolUnsupported) ||
        report.hasCode(ValidationCodes.schemaUnsupported) ||
        report.hasCode(ValidationCodes.appVersionUnsupported);
    throw PackageImportException(
      code: versionUnsupported
          ? PackageImportErrorCode.unsupportedProtocolVersion
          : PackageImportErrorCode.manifestInvalid,
      stage: PackageImportStage.manifest,
      message: 'Manifest semantic validation failed.',
      details: report.issues
          .map((ValidationIssue issue) => issue.toString())
          .toList(growable: false),
    );
  }
}
