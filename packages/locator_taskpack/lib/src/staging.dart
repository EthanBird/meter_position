import 'package:locator_crypto/locator_crypto.dart';

import 'restricted_container.dart';
import 'secure_envelope.dart';

abstract interface class PackageStagingStore {
  Future<PackageStagingTransaction> begin({
    required String packageId,
    required int packageRevision,
  });
}

/// Quarantine transaction. Nothing written here is visible to application
/// repositories until [AtomicPackageActivator.activate] succeeds.
abstract interface class PackageStagingTransaction {
  String get stagingId;

  Future<void> writeEntry({
    required String path,
    required String mediaType,
    required Stream<List<int>> bytes,
  });

  Stream<List<int>> openEntry(String path);

  /// Removes every temporary file and index record belonging to this stage.
  /// Implementations must make repeated calls safe.
  Future<void> rollback();
}

final class StagedPackageDescriptor {
  const StagedPackageDescriptor({
    required this.envelope,
    required this.manifest,
    required this.ciphertextDigest,
    required this.authenticatedIdentityDigest,
  });

  final SecureContainerEnvelope envelope;
  final ParsedPackageManifest manifest;
  final DigestValue ciphertextDigest;

  /// Domain-separated digest of canonical authenticated envelope identity.
  final DigestValue authenticatedIdentityDigest;
}

final class ActivePackageRecord {
  ActivePackageRecord({
    required String packageId,
    required this.packageRevision,
    required this.ciphertextDigest,
    required this.authenticatedIdentityDigest,
  }) : packageId = _validatedPackageId(packageId) {
    if (packageRevision < 1) {
      throw ArgumentError.value(
        packageRevision,
        'packageRevision',
        'Must be positive.',
      );
    }
  }

  final String packageId;
  final int packageRevision;
  final DigestValue ciphertextDigest;
  final DigestValue authenticatedIdentityDigest;
}

enum PackageActivationDisposition { activated, alreadyActive, conflict }

final class PackageActivationResult {
  PackageActivationResult(this.disposition, {this.activeRecord}) {
    if (disposition != PackageActivationDisposition.conflict &&
        activeRecord == null) {
      throw ArgumentError(
        'Activated/alreadyActive results require an active record.',
      );
    }
  }

  final PackageActivationDisposition disposition;
  final ActivePackageRecord? activeRecord;
}

/// Atomic promotion boundary implemented by SQLite/filesystem/service adapters.
///
/// `activated` means staged content and its active registry row became visible
/// in one commit and the staging transaction was consumed. `alreadyActive` and
/// `conflict` must leave staging rollback-capable. Throwing must also leave the
/// transaction rollback-capable; partial visibility is an implementation bug.
/// Implementations must bind idempotence to both ciphertext and authenticated
/// identity digests from [StagedPackageDescriptor], never package ID/revision
/// alone.
abstract interface class AtomicPackageActivator {
  Future<ActivePackageRecord?> lookup({
    required String packageId,
    required int packageRevision,
  });

  Future<PackageActivationResult> activate({
    required PackageStagingTransaction staging,
    required StagedPackageDescriptor descriptor,
  });
}

String _validatedPackageId(String value) {
  if (value.isEmpty ||
      value.trim() != value ||
      value.length > 128 ||
      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$').hasMatch(value)) {
    throw ArgumentError.value(
      value,
      'packageId',
      'Invalid package identifier.',
    );
  }
  return value;
}
