import '../domain/repositories/pc_workbench_repository.dart';
import '../domain/workbench_models.dart';

/// PC 工作台的只读演示数据源。
///
/// 后续由 SQLite 投影仓库替换。Presentation 与 application 层只依赖
/// [PcWorkbenchRepository]，因此替换时无需改动页面。
final class InMemoryPcWorkbenchRepository implements PcWorkbenchRepository {
  const InMemoryPcWorkbenchRepository();

  @override
  PcWorkbenchSnapshot readSnapshot() {
    return PcWorkbenchSnapshot(
      summary: WorkbenchSummary(
        snapshotRevision: 'snapshot-gz-20260819-r12',
        pendingIssues: 128,
        pendingReviews: 23,
        openTasks: 7,
        profileCount: 48632,
        findabilityCoverage: 0.714,
        lastUpdatedAt: DateTime(2026, 8, 19, 16, 30),
      ),
      profiles: const <PositionProfileSummary>[
        PositionProfileSummary(
          serviceSiteCode: 'SS-440106-000138',
          customerNameMasked: '陈**',
          address: '石牌村东街 18 号',
          boxCode: 'BX-SP-021',
          slotLabel: '第 2 排 / 06',
          meterAssetCode: 'MTR-03801927',
          findabilityScore: 0.92,
          revision: 8,
        ),
        PositionProfileSummary(
          serviceSiteCode: 'SS-440106-000274',
          customerNameMasked: '李**',
          address: '石牌村南巷 7 号',
          boxCode: 'BX-SP-044',
          slotLabel: '待补采',
          meterAssetCode: 'MTR-03804411',
          findabilityScore: 0.46,
          revision: 3,
        ),
        PositionProfileSummary(
          serviceSiteCode: 'SS-440106-000322',
          customerNameMasked: '广***店',
          address: '石牌村西路 36 号',
          boxCode: 'BX-SP-058',
          slotLabel: '第 1 排 / 02',
          meterAssetCode: 'MTR-03805166',
          findabilityScore: 0.78,
          revision: 5,
        ),
      ],
      issues: <IssueRecord>[
        IssueRecord(
          id: 'ISS-240819-001',
          siteCode: 'SS-440106-000274',
          kind: IssueKind.missingEntrance,
          severity: IssueSeverity.high,
          summary: '缺少从巷口到楼栋入口的微路径',
          detectedAt: DateTime(2026, 8, 19, 9, 12),
          assignee: null,
        ),
        IssueRecord(
          id: 'ISS-240819-002',
          siteCode: 'SS-440106-000417',
          kind: IssueKind.identityConflict,
          severity: IssueSeverity.critical,
          summary: '资产编号与最近一次扫码结果冲突',
          detectedAt: DateTime(2026, 8, 19, 10, 6),
          assignee: '王工',
        ),
        IssueRecord(
          id: 'ISS-240819-003',
          siteCode: 'SS-440106-000322',
          kind: IssueKind.lowFindability,
          severity: IssueSeverity.medium,
          summary: '入口坐标精度大于 35 米，需现场复核',
          detectedAt: DateTime(2026, 8, 19, 11, 42),
          assignee: null,
        ),
      ],
      taskPlans: <TaskPlanSummary>[
        TaskPlanSummary(
          id: 'PLAN-20260819-A',
          name: '石牌东片低可信补采',
          areaName: '石牌村东片',
          targetCount: 36,
          boxCount: 11,
          statusLabel: '草稿',
          updatedAt: DateTime(2026, 8, 19, 15, 18),
        ),
        TaskPlanSummary(
          id: 'PLAN-20260818-B',
          name: '南巷换表关系复核',
          areaName: '石牌村南片',
          targetCount: 18,
          boxCount: 7,
          statusLabel: '待导出',
          updatedAt: DateTime(2026, 8, 19, 14, 3),
        ),
      ],
      reviewCandidates: const <ReviewCandidate>[
        ReviewCandidate(
          id: 'REV-00091',
          siteCode: 'SS-440106-000417',
          claimType: '当前安装电能表',
          baselineValue: 'MTR-03807712',
          currentValue: 'MTR-03807712',
          fieldValue: 'MTR-03809288',
          evidenceCount: 3,
          riskLabel: '高风险冲突',
        ),
        ReviewCandidate(
          id: 'REV-00092',
          siteCode: 'SS-440106-000274',
          claimType: '表箱入口微路径',
          baselineValue: '无',
          currentValue: '无',
          fieldValue: '由东门进入，第二楼梯间左侧',
          evidenceCount: 2,
          riskLabel: '一般补充',
        ),
      ],
    );
  }
}
