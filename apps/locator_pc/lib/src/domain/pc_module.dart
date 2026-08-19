/// PC 端工作台的顶层业务模块。
///
/// 这里刻意不复用外勤 App 的页面或状态机；PC 端围绕数据治理、任务编排、
/// 回传审核展开，生命周期与现场执行完全不同。
enum PcModule {
  dashboard(label: '首页', description: '查看待办、数据质量和后台作业'),
  dataImport(label: '数据接入', description: '导入快照并完成字段映射与预检'),
  positionProfiles(label: '表位画像', description: '检索用电点、入口、表箱与当前安装关系'),
  issuePool(label: '问题池', description: '识别低可信、冲突和待补采问题'),
  taskPlanning(label: '任务编排', description: '按片区、表箱和优先级生成任务'),
  returnImport(label: '回传管理', description: '导入回传包并执行检疫和幂等校验'),
  review(label: '审核中心', description: '对比基线、当前值和现场命题');

  const PcModule({required this.label, required this.description});

  final String label;
  final String description;
}
