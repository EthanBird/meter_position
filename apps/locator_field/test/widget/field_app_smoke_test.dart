import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locator_field/src/app/field_locator_app.dart';
import 'package:locator_field/src/data/demo_field_task_repository.dart';

void main() {
  testWidgets('任务列表可打开任务准备页', (WidgetTester tester) async {
    await tester.pumpWidget(
      FieldLocatorApp(repository: DemoFieldTaskRepository.seeded()),
    );
    await tester.pumpAndSettle();

    expect(find.text('表位定位'), findsOneWidget);
    expect(find.text('待执行'), findsWidgets);
    expect(find.text('迎龙村'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('task-task-001')));
    await tester.pumpAndSettle();

    expect(find.text('任务准备'), findsOneWidget);
    expect(find.text('出发前检查'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('start-task')), findsOneWidget);
  });

  testWidgets('完成三项准备检查后可开始入口阶段', (WidgetTester tester) async {
    await tester.pumpWidget(
      FieldLocatorApp(repository: DemoFieldTaskRepository.seeded()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('task-task-001')));
    await tester.pumpAndSettle();

    for (final String check in <String>[
      'packageIntegrity',
      'deviceReady',
      'safetyReady',
    ]) {
      final Finder checkTile = find.byKey(ValueKey<String>('prepare-$check'));
      await tester.ensureVisible(checkTile);
      await tester.tap(checkTile);
      await tester.pump();
    }
    await tester.tap(find.byKey(const ValueKey<String>('start-task')));
    await tester.pumpAndSettle();

    expect(find.text('第一阶段：找到用电地址入口'), findsOneWidget);
    expect(find.text('当前：入口'), findsOneWidget);
  });
}
