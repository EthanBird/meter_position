# locator_pc

城中村电能表定位辅助系统的 Flutter Desktop PC 客户端。当前 M2 交付可运行、
可导航、可测试的桌面工作台，并加入 PC 独立 SQLite 数据库和原子快照导入。

## 已实现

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
- Windows 与 Linux Flutter Desktop runner。
- SQLite migration v1：`snapshot_import_jobs`、`source_records`、
  `position_profiles`、`issues` 四类持久化数据及必要索引。
- migration v2：为既有快照回填本地计算的 `content_digest`，并对后续写入强制
  使用规范小写 SHA-256。
- `staging → active` 单事务快照切换；新快照失败时完整回滚，并保留旧活动快照。
- 幂等判断同时比较外部源文件摘要和本地 canonical semantic content SHA-256；
  即使源摘要相同，解码后 payload 不同也会被拒绝。
- payload 构造时深复制并冻结；导入入口限制总记录数、规范 JSON UTF-8 字节数、
  JSON 深度和单字符串长度。
- 持久化仓储测试覆盖 migration、失败回滚、重复导入和进程重启后读取。

内存仓储仍用于 Widget 测试和演示；桌面入口默认打开应用支持目录中的
`meter_position/locator_pc/locator_pc.sqlite3`，不会生成生产任务包。

## 架构边界

```text
lib/src/
├── application/   PC 用例控制器和后台作业生命周期
├── data/          内存演示仓库、SQLite migration 与持久化投影仓库
├── domain/        PC 工作台模型与仓库端口
└── presentation/  Material 3 壳层、页面、主题和通用控件
```

PC 端不复用外勤 App 的任务执行状态机。双端只通过根工作区的
`locator_ids`、`locator_domain`、`locator_contracts` 共享稳定标识、领域值对象
和版本化协议。当前 PC 投影层尚未直接耦合这些包的具体类型，便于下一阶段在
数据仓库适配器边界完成映射。

状态由 `ChangeNotifier` 驱动，不以全局状态框架锁死后续架构。SQLite 使用
`package:sqlite3` 3.x 随 Windows/Linux 应用打包，数据库位置由
`path_provider` 获取。文件选择、加密和平台密钥仍保留端口等待接入。

## 安全边界与试点限制

当前 SQLite 数据库是**明文试点读模型**。WAL 模式还会在数据库旁生成包含近期
变更页的 `-wal`/`-shm` 文件，因此数据库及旁车文件均不得作为生产环境的加密
存储，也不得直接写入未脱敏敏感数据。生产部署前必须完成磁盘加密/SQLCipher
或等效方案、密钥托管、备份销毁和文件权限加固。

持久库使用 WAL + `synchronous=FULL`，优先保证低频快照激活在突然断电时的
提交耐久性；这不改变上述明文存储限制，也不能替代一致性备份与恢复演练。

“数据接入”页面目前仍是演示向导，并未接入真实 `file_selector`、流式文件读取、
协议 Schema 校验、压缩包防炸弹/路径穿越检查、验签解密或安全解析流水线。当前
代码只保护已构造 `SnapshotImportBatch` 之后的内存对象、资源限额、语义摘要和
数据库事务，不应把 UI 演示操作视为可导入真实业务文件。

当前安全默认值为：三类记录合计最多 50,000 条、canonical JSON 最多 32 MiB、
JSON 最大深度 32、单个键或字符串最多 262,144 个 UTF-16 code units。应用服务
执行一次限额校验与摘要计算，SQLite 仓储在开启事务前再次计算摘要，拒绝调用方
伪造 `content_digest`。

## 本地运行

项目属于根目录 Pub Workspace，要求 Flutter 3.44.8 / Dart 3.12：

```bash
cd apps/locator_pc
flutter analyze
flutter test
flutter run -d windows
```

## 下一阶段

1. 在现有 SQLite migration 上增加 FTS5/R*Tree 索引和大批量导入性能基准。
2. 接入系统 `file_selector`、流式哈希、安全包检查和 Schema 校验，再将验签后的
   协议包解析结果映射到快照导入 DTO。
3. 将大表替换为可虚拟化、可排序、可保存筛选方案的数据网格。
4. 接入真实地图与表箱槽位编辑器，并补全键盘操作和中文输入法回归。
5. 根据单机试点或中心服务部署决策，实现对应仓库适配器和权限模型。

## 已知限制

- 文件选择、安全解析、协议包解密/验签、地图和平台密钥尚未接入。
- 当前导入 API 已保证本地事务原子性，但尚未连接数据接入向导的文件解析步骤。
- migration v1/v2 只包含 PC 最小投影和语义摘要；任务、审核候选等仍由后续
  migration 扩展。
- 当前数据表适合试点样本；十万级数据必须使用虚拟化网格。
