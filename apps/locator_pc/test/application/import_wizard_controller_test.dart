import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/import_wizard_controller.dart';

void main() {
  test('导入向导在选择数据源后完成映射和预检', () {
    final ImportWizardController controller = ImportWizardController();
    addTearDown(controller.dispose);

    expect(controller.step, ImportWizardStep.selectSource);
    expect(controller.canContinue, isFalse);

    controller.selectDemoSnapshot();
    expect(controller.canContinue, isTrue);
    expect(controller.selectedFileName, isNotNull);

    controller.continueStep();
    expect(controller.step, ImportWizardStep.fieldMapping);

    controller.continueStep();
    expect(controller.step, ImportWizardStep.preflight);
    expect(controller.sourceRows, 48632);
    expect(
      controller.validRows + controller.warningRows + controller.rejectedRows,
      controller.sourceRows,
    );

    controller.continueStep();
    expect(controller.step, ImportWizardStep.ready);
    expect(controller.canContinue, isFalse);
  });
}
