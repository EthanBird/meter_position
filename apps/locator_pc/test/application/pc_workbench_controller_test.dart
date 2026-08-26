import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/pc_workbench_controller.dart';
import 'package:locator_pc/src/domain/repositories/pc_workbench_repository.dart';
import 'package:locator_pc/src/domain/workbench_models.dart';

void main() {
  test('重新加载后选中画像绑定到新投影对象', () {
    final PositionProfileSummary firstProfile = _profile(revision: 1);
    final PositionProfileSummary refreshedProfile = _profile(revision: 2);
    final _MutableRepository repository = _MutableRepository(
      _snapshot(<PositionProfileSummary>[firstProfile]),
    );
    final PcWorkbenchController controller = PcWorkbenchController(
      repository: repository,
    );
    addTearDown(controller.dispose);
    controller.inspectProfile(firstProfile);

    repository.snapshot = _snapshot(<PositionProfileSummary>[refreshedProfile]);
    controller.reloadSnapshot();

    expect(controller.snapshot.profiles.single.revision, 2);
    expect(controller.selectedProfile, same(refreshedProfile));
  });

  test('重新加载后清除已从活动快照移除的选中画像', () {
    final PositionProfileSummary firstProfile = _profile(revision: 1);
    final _MutableRepository repository = _MutableRepository(
      _snapshot(<PositionProfileSummary>[firstProfile]),
    );
    final PcWorkbenchController controller = PcWorkbenchController(
      repository: repository,
    );
    addTearDown(controller.dispose);
    controller.inspectProfile(firstProfile);

    repository.snapshot = _snapshot(const <PositionProfileSummary>[]);
    controller.reloadSnapshot();

    expect(controller.selectedProfile, isNull);
    expect(controller.snapshot.profiles, isEmpty);
  });
}

final class _MutableRepository implements PcWorkbenchRepository {
  _MutableRepository(this.snapshot);

  PcWorkbenchSnapshot snapshot;

  @override
  PcWorkbenchSnapshot readSnapshot() => snapshot;
}

PcWorkbenchSnapshot _snapshot(List<PositionProfileSummary> profiles) {
  return PcWorkbenchSnapshot(
    summary: WorkbenchSummary(
      snapshotRevision: 'snapshot-test',
      pendingIssues: 0,
      pendingReviews: 0,
      openTasks: 0,
      profileCount: profiles.length,
      findabilityCoverage: 0,
      lastUpdatedAt: DateTime.utc(2026, 8, 24),
    ),
    profiles: profiles,
    issues: const <IssueRecord>[],
    taskPlans: const <TaskPlanSummary>[],
    reviewCandidates: const <ReviewCandidate>[],
  );
}

PositionProfileSummary _profile({required int revision}) {
  return PositionProfileSummary(
    serviceSiteCode: 'SS-001',
    customerNameMasked: '测**',
    address: '测试地址',
    boxCode: 'BX-001',
    slotLabel: '01',
    meterAssetCode: 'MTR-001',
    findabilityScore: 0.8,
    revision: revision,
  );
}
