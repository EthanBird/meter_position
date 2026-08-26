import 'package:locator_domain/locator_domain.dart';

import 'validation_issue.dart';

final class TemporalValidator {
  const TemporalValidator();

  ValidationReport validateBounds(
    DateTime from,
    DateTime? to, {
    String path = r'$',
  }) {
    final issues = <ValidationIssue>[];
    if (!from.isUtc || (to != null && !to.isUtc)) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.temporalNotUtc,
          path: path,
          message: 'temporal bounds must be UTC',
        ),
      );
    }
    if (to != null && !to.isAfter(from)) {
      issues.add(
        ValidationIssue(
          code: ValidationCodes.temporalRangeInvalid,
          path: path,
          message: 'half-open range end must be later than start',
        ),
      );
    }
    return ValidationReport(issues);
  }

  ValidationReport validateInstallations(Iterable<MeterInstallation> input) {
    final installations = List<MeterInstallation>.of(input);
    final issues = <ValidationIssue>[];
    final ids = <String>{};
    for (var index = 0; index < installations.length; index++) {
      final installation = installations[index];
      if (!ids.add(installation.id.value)) {
        issues.add(
          ValidationIssue(
            code: ValidationCodes.installationDuplicate,
            path:
                r'$.installations['
                '$index].id',
            message: 'duplicate installation ID ${installation.id}',
          ),
        );
      }
      issues.addAll(
        validateBounds(
          installation.validity.from,
          installation.validity.to,
          path:
              r'$.installations['
              '$index].validity',
        ).issues,
      );
    }

    for (var leftIndex = 0; leftIndex < installations.length; leftIndex++) {
      final left = installations[leftIndex];
      for (
        var rightIndex = leftIndex + 1;
        rightIndex < installations.length;
        rightIndex++
      ) {
        final right = installations[rightIndex];
        if (!left.validity.overlaps(right.validity)) continue;
        final severity =
            left.status == MeterInstallationStatus.disputed ||
                right.status == MeterInstallationStatus.disputed
            ? ValidationSeverity.warning
            : ValidationSeverity.error;
        if (left.meterDeviceId == right.meterDeviceId) {
          issues.add(
            ValidationIssue(
              code: ValidationCodes.installationMeterOverlap,
              path: r'$.installations',
              message:
                  '${left.id} and ${right.id} overlap for meter ${left.meterDeviceId}',
              severity: severity,
            ),
          );
        }
        if (left.meterPositionId != null &&
            left.meterPositionId == right.meterPositionId) {
          issues.add(
            ValidationIssue(
              code: ValidationCodes.installationPositionOverlap,
              path: r'$.installations',
              message:
                  '${left.id} and ${right.id} overlap in position ${left.meterPositionId}',
              severity: severity,
            ),
          );
        }
      }
    }
    return ValidationReport(issues);
  }
}
