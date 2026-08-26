# locator_pc

城中村电能表定位辅助系统的 Flutter Desktop PC 客户端。当前 M2 交付可运行、
可导航、可测试的桌面工作台，并加入 PC 独立 SQLite 数据库、受限 JSON V1
文件接入和原子快照导入。

## 已实现

- Material 3 桌面工作台：宽屏展开式 `NavigationRail`、中等窗口折叠式
  `NavigationRail`、窄窗口 `NavigationDrawer`。
- 首页可行动指标卡：问题池、审核中心、任务编排和表位画像可直接跳转。
- 数据接入四步向导已接入系统文件选择器：选择标准快照 JSON V1、确认字段、
  查看预检计数并原子激活。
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
- 文件读取前后校验大小，最大接受 32 MiB；只接受严格 UTF-8 JSON，拒绝任意层级
  重复键、未知字段、非 `Z` UTC 时间和超限嵌套，再以原始文件字节计算 SHA-256。
- 正式 composition root 已连接 `file_selector → SnapshotJsonDocumentParser →
  SnapshotImportService → SQLite`，激活后立即重新读取不可变工作台投影。
- 首次启动的空 SQLite 可以安全构建全部页面；审核中心提供明确空状态，不再假定
  至少存在一条审核候选。
- 持久化仓储测试覆盖 migration、失败回滚、重复导入和进程重启后读取。

内存仓储仍用于 Widget 测试和演示；桌面入口默认打开应用支持目录中的
`meter_position/locator_pc/locator_pc.sqlite3`，不会生成生产任务包。可用于联调的
脱敏文件位于 `example/snapshot_import_v1.json`，其结构定义位于根目录
`schemas/v1/pc-snapshot-import.schema.json`。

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
`path_provider` 获取。文件选择通过独立 Port/Adapter 接入；安全包解密、验签和
平台密钥仍保留端口等待接入。

## 安全边界与试点限制

当前 SQLite 数据库是**明文试点读模型**。WAL 模式还会在数据库旁生成包含近期
变更页的 `-wal`/`-shm` 文件，因此数据库及旁车文件均不得作为生产环境的加密
存储，也不得直接写入未脱敏敏感数据。生产部署前必须完成磁盘加密/SQLCipher
或等效方案、密钥托管、备份销毁和文件权限加固。

持久库使用 WAL + `synchronous=FULL`，优先保证低频快照激活在突然断电时的
提交耐久性；这不改变上述明文存储限制，也不能替代一致性备份与恢复演练。

“数据接入”页面现在可以导入仓库定义的**标准快照 JSON V1**，但它是 PC 内部
标准化入口，不是 `.mltp/.mlrp/.mlack` 安全包，也不是任意上游 CSV/XLSX 的通用
解析器。当前尚无隔离目录复制、恶意压缩包检查、验签、解密或单位批准的密码
实现，不应把此入口用于未受控外部文件或直接视为生产安全交换通道。

当前安全默认值为：源文件最多 32 MiB、三类记录合计最多 50,000 条、canonical
JSON 最多 32 MiB、JSON 最大深度 32、单个键或字符串最多 262,144 个 UTF-16
code units。解析器在标准 JSON 解码前先检查重复键、字符串和嵌套深度；应用服务
执行语义限额校验与摘要计算，SQLite 仓储在开启事务前再次计算摘要，拒绝调用方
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

1. 为 CSV/XLSX 或上游 API 实现独立的标准化 Adapter，并增加字段映射版本、错误
   明细导出和大批量导入性能基准。
2. 将标准 JSON 入口提升为隔离 staging + 流式哈希，并把正式安全包验签、解密后
   的协议结果映射到快照导入 DTO。
3. 将大表替换为可虚拟化、可排序、可保存筛选方案的数据网格。
4. 接入真实地图与表箱槽位编辑器，并补全键盘操作和中文输入法回归。
5. 根据单机试点或中心服务部署决策，实现对应仓库适配器和权限模型。

## 已知限制

- CSV/XLSX/API 上游 Adapter、协议包解密/验签、地图和平台密钥尚未接入。
- 当前 JSON 文件会一次性读入内存，导入工作尚未迁移到可取消的后台 isolate；
  32 MiB/50,000 条硬上限不能替代后续性能基准。
- migration v1/v2 只包含 PC 最小投影和语义摘要；任务、审核候选等仍由后续
  migration 扩展。
- 当前数据表适合试点样本；十万级数据必须使用虚拟化网格。
