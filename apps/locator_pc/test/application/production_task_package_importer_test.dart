import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/production_task_package_importer.dart';
import 'package:locator_taskpack/locator_taskpack.dart';

void main() {
  test('production default is fail-closed and never asks for a source', () async {
    const ProductionTaskPackageImporter importer =
        UnprovisionedProductionTaskPackageImporter();
    expect(importer.isProvisioned, isFalse);
    await expectLater(
      importer.pickAndImport(),
      throwsA(isA<ProductionTaskPackageUnavailable>()),
    );
  });

  test('secure production importer delegates only formal container sources', () async {
    final _RecordingPipeline pipeline = _RecordingPipeline();
    final _Source source = _Source();
    final ProductionTaskPackageImporter importer =
        _TestSecureImporter(source: source, pipeline: pipeline);

    final PackageImportResult? result = await importer.pickAndImport();

    expect(importer.isProvisioned, isTrue);
    expect(pipeline.seen, same(source));
    expect(result!.packageId, 'PKG-1');
  });

  test('cancelled formal package selection does not invoke pipeline', () async {
    final _RecordingPipeline pipeline = _RecordingPipeline();
    final ProductionTaskPackageImporter importer =
        _TestSecureImporter(source: null, pipeline: pipeline);

    expect(await importer.pickAndImport(), isNull);
    expect(pipeline.seen, isNull);
  });
}

final class _TestSecureImporter implements ProductionTaskPackageImporter {
  _TestSecureImporter({required this.source, required this.pipeline});

  final SecureContainerSource? source;
  final _RecordingPipeline pipeline;

  @override
  bool get isProvisioned => true;

  @override
  String get availabilityMessage => 'configured';

  @override
  Future<PackageImportResult?> pickAndImport() async {
    final SecureContainerSource? selected = source;
    if (selected == null) {
      return null;
    }
    return pipeline.importPackage(selected);
  }
}

final class _RecordingPipeline {
  SecureContainerSource? seen;

  Future<PackageImportResult> importPackage(SecureContainerSource source) async {
    seen = source;
    return PackageImportResult(
      packageId: 'PKG-1',
      packageRevision: 1,
      disposition: PackageImportDisposition.activated,
      stagedEntryCount: 1,
    );
  }
}

final class _Source implements SecureContainerSource {
  @override
  Future<void> close() async {}

  @override
  Stream<List<int>> openCiphertextBytes() => const Stream<List<int>>.empty();

  @override
  Stream<List<int>> openEnvelopeBytes() => const Stream<List<int>>.empty();

  @override
  Future<dynamic> readSignatureBytes({required int maxBytes}) async =>
      throw UnimplementedError();
}
