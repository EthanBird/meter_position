import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/app.dart';
import 'package:locator_pc/src/application/background_job_controller.dart';
import 'package:locator_pc/src/application/import_wizard_controller.dart';
import 'package:locator_pc/src/application/pc_workbench_controller.dart';
import 'package:locator_pc/src/data/in_memory_pc_workbench_repository.dart';
import 'package:locator_pc/src/data/sqlite/sqlite_pc_workbench_repository.dart';

void main() {
  testWidgets('桌面工作台可在核心模块间导航', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final PcWorkbenchController workbench = PcWorkbenchController(
      repository: const InMemoryPcWorkbenchRepository(),
    );
    final BackgroundJobController jobs = BackgroundJobController(
      autoTick: false,
    );
    final ImportWizardController wizard = ImportWizardController();
    addTearDown(workbench.dispose);
    addTearDown(jobs.dispose);
    addTearDown(wizard.dispose);

    await tester.pumpWidget(
      LocatorPcApp(
        workbenchController: workbench,
        backgroundJobController: jobs,
        importWizardController: wizard,
      ),
    );

    expect(find.text('工作概览'), findsOneWidget);
    expect(find.text('待处理问题'), findsOneWidget);

    await tester.tap(find.text('问题池').first);
    await tester.pump();
    expect(find.byKey(const Key('issues-to-task-plan')), findsOneWidget);

    await tester.tap(find.text('数据接入').first);
    await tester.pump();
    expect(find.byKey(const Key('select-snapshot-json')), findsOneWidget);
  });

  testWidgets('首次空库可启动并显示空审核状态', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final SqlitePcWorkbenchRepository repository =
        SqlitePcWorkbenchRepository.openInMemory();
    final PcWorkbenchController workbench = PcWorkbenchController(
      repository: repository,
    );
    final BackgroundJobController jobs = BackgroundJobController(
      autoTick: false,
    );
    final ImportWizardController wizard = ImportWizardController();
    addTearDown(repository.close);
    addTearDown(workbench.dispose);
    addTearDown(jobs.dispose);
    addTearDown(wizard.dispose);

    await tester.pumpWidget(
      LocatorPcApp(
        workbenchController: workbench,
        backgroundJobController: jobs,
        importWizardController: wizard,
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('审核中心').first);
    await tester.pump();
    expect(find.text('暂无待审核命题'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄窗口切换为抽屉导航', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const LocatorPcApp());

    expect(find.byTooltip('打开导航'), findsOneWidget);
    await tester.tap(find.byTooltip('打开导航'));
    await tester.pumpAndSettle();
    expect(find.text('审核中心'), findsOneWidget);
  });

  testWidgets('卸载应用时释放持久仓储 owner', (WidgetTester tester) async {
    var closeCount = 0;
    await tester.pumpWidget(LocatorPcApp(onDispose: () => closeCount += 1));

    await tester.pumpWidget(const SizedBox.shrink());

    expect(closeCount, 1);
  });
}
