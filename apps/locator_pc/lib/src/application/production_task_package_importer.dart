import 'package:locator_taskpack/locator_taskpack.dart';

typedef SecureTaskPackageSourcePicker =
    Future<SecureContainerSource?> Function();

abstract interface class ProductionTaskPackageImporter {
  bool get isProvisioned;

  String get availabilityMessage;

  Future<PackageImportResult?> pickAndImport();
}

/// Production task-package entry backed by the shared authenticated pipeline.
///
/// The picker must return a formal secure-container source. JSON snapshots,
/// loose manifests and decrypted archives are deliberately not accepted here.
final class SecureProductionTaskPackageImporter
    implements ProductionTaskPackageImporter {
  const SecureProductionTaskPackageImporter({
    required SecureTaskPackageSourcePicker sourcePicker,
    required SecurePackageImportPipeline pipeline,
  }) : _sourcePicker = sourcePicker,
       _pipeline = pipeline;

  final SecureTaskPackageSourcePicker _sourcePicker;
  final SecurePackageImportPipeline _pipeline;

  @override
  bool get isProvisioned => true;

  @override
  String get availabilityMessage => '正式安全任务包导入已配置';

  @override
  Future<PackageImportResult?> pickAndImport() async {
    final SecureContainerSource? source = await _sourcePicker();
    if (source == null) {
      return null;
    }
    return _pipeline.importPackage(source);
  }
}

/// Fail-closed production default.
///
/// A build must replace this object only after the organization-approved
/// container reader, trusted issuer policy, signature verifier, AEAD decryptor,
/// quarantine store and atomic activator have all been provisioned.
final class UnprovisionedProductionTaskPackageImporter
    implements ProductionTaskPackageImporter {
  const UnprovisionedProductionTaskPackageImporter({
    this.reason =
        '正式安全任务包入口尚未配置单位批准的验签、解密、可信发行方和隔离激活适配器',
  });

  final String reason;

  @override
  bool get isProvisioned => false;

  @override
  String get availabilityMessage => reason;

  @override
  Future<PackageImportResult?> pickAndImport() {
    throw ProductionTaskPackageUnavailable(reason);
  }
}

final class ProductionTaskPackageUnavailable implements Exception {
  const ProductionTaskPackageUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}
