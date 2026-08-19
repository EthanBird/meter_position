# locator_pc

城中村电能表定位辅助系统的 Flutter Desktop PC 客户端。M1 先交付可运行、
可导航、可测试的桌面工作台骨架，覆盖数据治理到现场回传审核的主路径。

## M1 已实现

- Material 3 桌面工作台：宽屏展开式 `NavigationRail`、中等窗口折叠式
  `NavigationRail`、窄窗口 `NavigationDrawer`。
- 首页可行动指标卡：问题池、审核中心、任务编排和表位画像可直接跳转。
- 数据接入四步向导：数据源、字段映射、质量预检、后台快照生成。
- 表位画像：统一搜索、列表、四阶段可查找性摘要。
- 问题池：严重程度过滤、问题详情和任务草稿入口。
- 任务编排：同表箱聚合策略、计划列表和任务包导出演示。
- 回传管理：回传包检疫流水线及成功/失败后台作业演示。
- 审核中心：任务基线、当前主数据、现场命题三方比较。
- 可测试的后台作业控制器：排队、运行、成功、失败、取消和重试。

页面使用脱敏演示数据，不会写入真实主数据，也不会生成生产任务包。

## 架构边界

```text
lib/src/
├── application/   PC 用例控制器和后台作业生命周期
├── data/          M1 内存投影仓库；M2 替换为 SQLite/服务仓库
├── domain/        PC 工作台模型与仓库端口
└── presentation/  Material 3 壳层、页面、主题和通用控件
```

PC 端不复用外勤 App 的任务执行状态机。双端只通过根工作区的
`locator_ids`、`locator_domain`、`locator_contracts` 共享稳定标识、领域值对象
和版本化协议。当前 PC M1 尚未直接耦合这些包的具体类型，便于下一阶段在
数据仓库适配器边界完成映射。

没有引入第三方 Flutter 包。状态由 `ChangeNotifier` 驱动，M1 不以全局状态
框架锁死后续架构；文件选择、数据库、加密和平台密钥均保留端口，待 M2
按部署模式接入。

## 本地运行

项目属于根目录 Pub Workspace，要求 Flutter 3.44.8 / Dart 3.12：

```bash
cd apps/locator_pc
flutter analyze
flutter test
flutter run -d windows
```

如果从不含桌面 runner 的源码包开始，可在本目录执行一次：

```bash
flutter create --platforms=windows,linux,macos .
```

该命令只生成平台 runner，不应覆盖 `lib/`、`test/` 和本文件。

## 下一阶段

1. 实现 SQLite 读模型、FTS5/R*Tree 索引和导入 staging 区。
2. 接入系统文件选择器、流式哈希和安全任务包/回传包处理器。
3. 将大表替换为可虚拟化、可排序、可保存筛选方案的数据网格。
4. 接入真实地图与表箱槽位编辑器，并补全键盘操作和中文输入法回归。
5. 根据单机试点或中心服务部署决策，实现对应仓库适配器和权限模型。

## 已知限制

- M1 仓库数据与导入、回传均为演示实现。
- 尚未生成 Windows/UOS runner，需有 Flutter SDK 的环境执行上述命令。
- 未接入文件、数据库、地图、相机、加密或系统密钥第三方插件。
- 当前数据表适合 M1 小样本；十万级数据必须使用虚拟化网格。
