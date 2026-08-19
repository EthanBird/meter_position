enum IssueSeverity { critical, high, medium, low }

enum IssueKind {
  identityConflict,
  installationExpired,
  missingEntrance,
  missingBoxPosition,
  lowFindability,
  evidenceInsufficient,
}

class WorkbenchSummary {
  const WorkbenchSummary({
    required this.snapshotRevision,
    required this.pendingIssues,
    required this.pendingReviews,
    required this.openTasks,
    required this.profileCount,
    required this.findabilityCoverage,
    required this.lastUpdatedAt,
  });

  final String snapshotRevision;
  final int pendingIssues;
  final int pendingReviews;
  final int openTasks;
  final int profileCount;
  final double findabilityCoverage;
  final DateTime lastUpdatedAt;
}

class PositionProfileSummary {
  const PositionProfileSummary({
    required this.serviceSiteCode,
    required this.customerNameMasked,
    required this.address,
    required this.boxCode,
    required this.slotLabel,
    required this.meterAssetCode,
    required this.findabilityScore,
    required this.revision,
  });

  final String serviceSiteCode;
  final String customerNameMasked;
  final String address;
  final String boxCode;
  final String slotLabel;
  final String meterAssetCode;
  final double findabilityScore;
  final int revision;
}

class IssueRecord {
  const IssueRecord({
    required this.id,
    required this.siteCode,
    required this.kind,
    required this.severity,
    required this.summary,
    required this.detectedAt,
    required this.assignee,
  });

  final String id;
  final String siteCode;
  final IssueKind kind;
  final IssueSeverity severity;
  final String summary;
  final DateTime detectedAt;
  final String? assignee;
}

class TaskPlanSummary {
  const TaskPlanSummary({
    required this.id,
    required this.name,
    required this.areaName,
    required this.targetCount,
    required this.boxCount,
    required this.statusLabel,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String areaName;
  final int targetCount;
  final int boxCount;
  final String statusLabel;
  final DateTime updatedAt;
}

class ReviewCandidate {
  const ReviewCandidate({
    required this.id,
    required this.siteCode,
    required this.claimType,
    required this.baselineValue,
    required this.currentValue,
    required this.fieldValue,
    required this.evidenceCount,
    required this.riskLabel,
  });

  final String id;
  final String siteCode;
  final String claimType;
  final String baselineValue;
  final String currentValue;
  final String fieldValue;
  final int evidenceCount;
  final String riskLabel;
}

class PcWorkbenchSnapshot {
  const PcWorkbenchSnapshot({
    required this.summary,
    required this.profiles,
    required this.issues,
    required this.taskPlans,
    required this.reviewCandidates,
  });

  final WorkbenchSummary summary;
  final List<PositionProfileSummary> profiles;
  final List<IssueRecord> issues;
  final List<TaskPlanSummary> taskPlans;
  final List<ReviewCandidate> reviewCandidates;
}
