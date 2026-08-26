import 'package:flutter_test/flutter_test.dart';
import 'package:locator_pc/src/application/background_job_controller.dart';
import 'package:locator_pc/src/domain/background_job.dart';

void main() {
  group('BackgroundJobController', () {
    test('作业按 queued -> running -> succeeded 推进', () {
      final BackgroundJobController controller = BackgroundJobController(
        autoTick: false,
        clock: () => DateTime(2026, 8, 19, 12),
      );
      addTearDown(controller.dispose);

      final BackgroundJob created = controller.startJob(
        type: BackgroundJobType.issueRebuild,
        title: '重算问题池',
      );

      expect(created.status, BackgroundJobStatus.queued);
      expect(controller.activeCount, 1);

      controller.advanceOneTick();
      expect(controller.jobs.single.status, BackgroundJobStatus.running);

      for (int index = 0; index < 6; index += 1) {
        controller.advanceOneTick();
      }
      expect(controller.jobs.single.status, BackgroundJobStatus.succeeded);
      expect(controller.jobs.single.progress, 1);
      expect(controller.activeCount, 0);
    });

    test('失败作业可重试且不复用失败目标', () {
      final BackgroundJobController controller = BackgroundJobController(
        autoTick: false,
      );
      addTearDown(controller.dispose);

      final BackgroundJob created = controller.startJob(
        type: BackgroundJobType.returnPackageImport,
        title: '导入异常包',
        failForDemo: true,
      );
      for (int index = 0; index < 5; index += 1) {
        controller.advanceOneTick();
      }
      expect(controller.jobs.single.status, BackgroundJobStatus.failed);

      controller.retryJob(created.id);
      expect(controller.jobs.single.status, BackgroundJobStatus.queued);
      for (int index = 0; index < 7; index += 1) {
        controller.advanceOneTick();
      }
      expect(controller.jobs.single.status, BackgroundJobStatus.succeeded);
    });

    test('取消终止活动作业', () {
      final BackgroundJobController controller = BackgroundJobController(
        autoTick: false,
      );
      addTearDown(controller.dispose);

      final BackgroundJob created = controller.startJob(
        type: BackgroundJobType.snapshotImport,
        title: '生成快照',
      );
      controller.cancelJob(created.id);

      expect(controller.jobs.single.status, BackgroundJobStatus.cancelled);
      expect(controller.activeCount, 0);
    });
  });
}
