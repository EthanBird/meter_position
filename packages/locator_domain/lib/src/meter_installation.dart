import 'package:locator_ids/locator_ids.dart';

import 'provenance.dart';
import 'time_range.dart';

enum MeterInstallationStatus { planned, active, inactive, removed, disputed }

enum MeterInstallationRole { billing, check, backup, temporary, unknown }

/// A time-bounded relationship, not a mutable field on a meter asset.
final class MeterInstallation {
  MeterInstallation({
    required this.id,
    required this.meterDeviceId,
    required this.servicePointId,
    required this.useSiteId,
    required this.validity,
    required this.provenance,
    required this.status,
    required this.role,
    this.enclosureId,
    this.meterPositionId,
  }) {
    if (meterPositionId != null && enclosureId == null) {
      throw const DomainInvariantViolation(
        'DOMAIN_INSTALLATION_ENCLOSURE_REQUIRED',
        'a physical meter position requires its enclosure',
      );
    }
    if (status == MeterInstallationStatus.removed && validity.to == null) {
      throw const DomainInvariantViolation(
        'DOMAIN_REMOVED_INSTALLATION_OPEN_ENDED',
        'a removed installation must have a validity end',
      );
    }
  }

  final MeterInstallationId id;
  final MeterDeviceId meterDeviceId;
  final ServicePointId servicePointId;
  final UseSiteId useSiteId;
  final EnclosureId? enclosureId;
  final MeterPositionId? meterPositionId;
  final TimeRange validity;
  final Provenance provenance;
  final MeterInstallationStatus status;
  final MeterInstallationRole role;

  bool isEffectiveAt(DateTime instant) => validity.contains(instant);
}
