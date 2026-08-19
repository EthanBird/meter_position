import 'package:locator_field/src/application/field_workflow_controller.dart';
import 'package:locator_field/src/domain/field_task.dart';
import 'package:locator_field/src/domain/field_workflow.dart';

extension FieldStageLabel on FieldStage {
  String get label => switch (this) {
    FieldStage.entrance => '入口',
    FieldStage.enclosure => '表箱',
    FieldStage.slot => '槽位',
    FieldStage.identity => '身份',
  };

  String get title => switch (this) {
    FieldStage.entrance => '第一阶段：找到用电地址入口',
    FieldStage.enclosure => '第二阶段：找到目标表箱',
    FieldStage.slot => '第三阶段：找到目标槽位',
    FieldStage.identity => '第四阶段：核验当前安装电能表',
  };

  String get instruction => switch (this) {
    FieldStage.entrance => '根据入口特征与地址核对当前位置，避免只依赖地图落点。',
    FieldStage.enclosure => '沿微路径寻找表箱，核对编号、外观及所在楼层。',
    FieldStage.slot => '按行列或自由布局定位槽位，注意空位与封印状态。',
    FieldStage.identity => '录入现场表号并与目标表号逐位核对，确认当前安装关系。',
  };

  String get confirmationLabel => switch (this) {
    FieldStage.entrance => '入口特征与地址一致',
    FieldStage.enclosure => '表箱编号或外观一致',
    FieldStage.slot => '槽位位置已经确认',
    FieldStage.identity => '现场表号与目标完全一致',
  };

  String get evidenceHint => switch (this) {
    FieldStage.entrance => '例如：便利店右侧第二个蓝色雨棚入口',
    FieldStage.enclosure => '例如：一层楼梯间，灰色 12 表位表箱',
    FieldStage.slot => '例如：第 2 行第 3 列，左侧有空位',
    FieldStage.identity => '请输入或扫描完整现场表号',
  };
}

extension FieldTaskStatusLabel on FieldTaskStatus {
  String get label => switch (this) {
    FieldTaskStatus.ready => '待执行',
    FieldTaskStatus.inProgress => '执行中',
    FieldTaskStatus.paused => '已暂停',
    FieldTaskStatus.exceptionBlocked => '异常待处置',
    FieldTaskStatus.conflictBlocked => '冲突待处置',
    FieldTaskStatus.completedPendingReturn => '完成待回传',
  };
}

extension PreparationCheckLabel on PreparationCheck {
  String get title => switch (this) {
    PreparationCheck.packageIntegrity => '任务数据可用',
    PreparationCheck.deviceReady => '设备状态正常',
    PreparationCheck.safetyReady => '已完成安全确认',
  };

  String get subtitle => switch (this) {
    PreparationCheck.packageIntegrity => '地址、表号和离线定位信息已加载',
    PreparationCheck.deviceReady => '电量充足，摄像头与定位功能可用',
    PreparationCheck.safetyReady => '了解现场风险，不进入危险或未授权区域',
  };
}
