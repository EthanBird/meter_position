import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/import_wizard_controller.dart';
import 'package:locator_pc/src/application/production_task_package_importer.dart';
import 'package:locator_taskpack/locator_taskpack.dart';

void main() {
  test('production default is fail-closed', () async {
    const ProductionTaskPackageImporter importer =
        UnprovisionedProductionTaskPackageImporter();
    expect(importer.isProvisioned, isFalse);
    await expectLater(
      importer.pickAndImport(),
      throwsA(isA<ProductionTaskPackageUnavailable>()),
    );
  });

  test('controller exposes successful secure pipeline result', () async {
    final _FakeProductionImporter importer = _FakeProductionImporter.success();
    final ImportWizardController controller = ImportWizardController(
      productionTaskPackageImporter: importer,
    );

    final PackageImportResult? result =
        await controller.importProductionTaskPackage();

    expect(importer.callCount, 1);
    expect(result?.packageId, 'PKG-SECURE-1');
    expect(controller.lastProductionPackageResult, same(result));
    expect(controller.productionPackageError, isNull);
  });

  test('controller keeps authentication failure closed', () async {
    final _FakeProductionImporter importer = _FakeProductionImporter.failure(
      const PackageImportException(
        code: PackageImportErrorCode.signatureInvalid,
        stage: PackageImportStage.authentication,
        message: 'Signature verification failed.',
      ),
    );
    final ImportWizardController controller = ImportWizardController(
      productionTaskPackageImporter: importer,
    );

    expect(await controller.importProductionTaskPackage(), isNull);
    expect(controller.lastProductionPackageResult, isNull);
    expect(
      controller.productionPackageError,
      contains('IMPORT_SIGNATURE_INVALID'),
    );
  });
}

final class _FakeProductionImporter
    implements ProductionTaskPackageImporter {
  _FakeProductionImporter.success()
    : result = PackageImportResult(
        packageId: 'PKG-SECURE-1',
        packageRevision: 1,
        disposition: PackageImportDisposition.activated,
        stagedEntryCount: 2,
      ),
      failure = null;

  _FakeProductionImporter.failure(this.failure) : result = null;

  final PackageImportResult? result;
  final Object? failure;
  int callCount = 0;

  @override
  bool get isProvisioned => true;

  @override
  String get availabilityMessage => 'configured';

  @override
  Future<PackageImportResult?> pickAndImport() async {
    callCount += 1;
    if (failure case final Object error) {
      throw error;
    }
    return result;
  }
}
