# locator_field 外勤端 M3 基础适配

城中村电能表定位系统的 Android-first Flutter 外勤应用。当前版本继承 M1
的任务列表、四阶段定位、暂停/恢复与异常/冲突闭环，并进入 M3 Android
平台能力和离线持久化适配。

## 当前可用流程

1. 从任务列表查看待执行、处理中和完成待回传数量。
2. 打开待执行任务，确认任务包、设备和现场安全三项准备条件。
3. 严格按以下顺序执行：
   - 入口：依据地址和入口特征找到正确入口；
   - 表箱：沿微路径找到目标表箱；
   - 槽位：按行列或自由布局提示确认槽位；
   - 身份：手工录入现场表号，完整匹配后确认当前安装关系。
4. 执行中可暂停并保留草稿，也可上报现场异常或记录数据冲突。
5. 异常和冲突会锁定当前阶段；填写处置结果后才可继续。
6. 四阶段完成后进入“完成待回传”；草稿、事件和 outbox 原子落入本地
   Drift/SQLite，不直接改写主数据。

任务同时携带 `taskRevision`、`assignmentEpoch` 和 `expiresAt`。过期任务在准备页明确提示并禁止启动，避免用陈旧任务覆盖更新后的分配关系。

Debug 构建首次启动会将四条演示数据一次性导入 SQLite；后续启动直接恢复
数据库，不会重复覆盖现场草稿。Profile/Release 构建绝不 seed 演示任务，
在真实任务包导入完成前会保持空任务区。

## M3 本地分区和事务边界

Schema v1 包含五个最小分区：

| 表 | 责任 | 可变性 |
| --- | --- | --- |
| `field_tasks` | 当前分配到设备的只读任务快照 | 只允许任务导入或状态投影更新 |
| `field_workspace` | 每个任务唯一的现场草稿 | 业务动作更新 |
| `field_events` | 顺序追加的现场事实 | append-only |
| `field_outbox` | 等待回传的事件引用和尝试状态 | 同步状态更新 |
| `field_receipts` | PC/服务端 ACK 回执 | upsert，禁止反向改写事实 |

`DriftFieldTaskRepository.saveDraft` 是业务写入的唯一入口。一次开始、阶段
完成、暂停、恢复或阻断处置，会在同一个 SQLite 事务内完成：

```text
task 状态投影 + workspace 草稿 + 新增 event + 对应 outbox
```

中途任一步失败会全部回滚，控制器也恢复动作前状态。事件 ID 同时包含任务
修订和分配纪元；再次保存前必须证明数据库事件是传入审计轨迹的完全相同
前缀，不能靠 `INSERT OR IGNORE` 吞掉内容冲突。旧任务不能覆盖新分配；存在
未 ACK 证据时也禁止切换 revision/epoch，同版本异基线会被拒绝。ACK 只允许
完全相同内容的幂等重放，不能改写历史回执。数据库使用 Drift custom SQL，
不依赖 `drift_dev` 或生成文件，CI 和新工作站无需先运行 build_runner。

当前 SQLite 文件**尚未启用静态加密**；M3 只建立正确的分区、事务和备份
隔离，不能将文件系统沙箱等同于数据库加密。接入真实业务数据前必须完成
SQLCipher/等价静态加密、密钥轮换和目标机取证测试。

## Android 能力和权限

`locator_platform_interfaces` 定义 Scanner、前台定位、安全相机和密钥 Port；
App 内生产 adapter 分别使用：

- `mobile_scanner`：CameraX/ML Kit 实时扫码，保留默认内置模型以支持离线首次使用；
- `geolocator`：仅显式操作期间进行前台多点采样；
- 官方 `camera`：仅应用内拍摄，返回私有 URI、MIME、字节数、SHA-256、
  UTC 时间和 `appCamera` 来源。插件返回的是应用私有**临时缓存文件**，M3
  还没有实现持久附件库、原子搬移与清理租约，因此不能把该 URI 当作长期证据；
- `flutter_secure_storage`：仅用于显式
  `SecureStorageKeyAdapter.development` 联调的软件 HMAC，明确报告
  `hardwareBacked=false`、`exportable=true`。默认构造和生产入口均
  fail-closed，HMAC 结果不得作为正式 ReturnPackage 机构签名。

Android 主清单只声明 `CAMERA`、`ACCESS_COARSE_LOCATION` 和
`ACCESS_FINE_LOCATION`。不声明后台定位、麦克风、旧式/全盘存储权限；
`allowBackup=false`，且 Android 12 与旧版备份规则均排除数据库、文件和
SharedPreferences。Release 禁止明文网络。

## 代码边界

```text
lib/src/
├── app/             # Flutter 应用装配与根页面切换
├── application/     # 外勤用例控制器、准备检查和页面状态
├── data/            # Drift 仓储、Schema v1、演示导入和平台 adapter
├── domain/          # 任务模型、四阶段状态机、阻断与审计事件
└── presentation/    # Material 3 页面、户外主题和组件
```

- `domain` 不依赖 Flutter UI，也不依赖 PC 端逻辑。
- `application` 通过 `FieldTaskRepository` 使用数据，不知道具体存储实现。
- 平台插件只存在于 `data/platform`，业务层只依赖共享 Port。
- `locator_ids`、`locator_domain`、`locator_contracts` 已作为工作区 path 依赖声明，但 M1 暂不导入未稳定的共享 API；后续只在适配边界转换。
- PC 端审核、回写、任务包生成和 ACK 处理不属于本应用。

## 状态约束

主状态为：

```text
ready -> inProgress -> paused -> inProgress
                    -> exceptionBlocked -> inProgress
                    -> conflictBlocked  -> inProgress
                    -> completedPendingReturn
```

四阶段只允许 `entrance -> enclosure -> slot -> identity` 顺序推进。暂停、异常或冲突期间提交阶段会抛出状态错误。每次阶段完成、暂停、恢复、阻断和处置都会追加本地审计事件。

## UI 原则

- Material 3，高对比蓝色主色、黄色现场风险提示和红色阻断提示。
- 主要操作按钮高度不低于 52dp，适合户外单手点击。
- 客户姓名在演示数据中脱敏；身份核验明确显示目标表号，避免只比对末位造成误认。
- 异常/冲突按钮在执行页保持显眼，表号不一致时不能强行完成。
- 不依赖持续联网，不在后台持续采集定位。

## 本地运行与检查

工程工作区固定使用 Flutter 3.44.8 / Dart 3.12。

```bash
flutter pub get
flutter analyze
flutter test
```

Android runner 已纳入源码，可直接执行 `flutter run -d android`。

M1 基线曾使用 Flutter 3.44.7 / Dart 3.12.2 完成静态分析和测试；M3 新增
依赖与测试由仓库固定的 Flutter 3.44.8 CI 再次验证。

新增测试覆盖事务回滚、进程重启恢复、ACK/outbox 联动、控制器落盘失败
回滚、Android 权限白名单，以及权限拒绝/能力不可用的稳定领域错误。

## M3 之后的适配点

- 实现 `FilePackageTransport` 与 `SecureApiTransport`，但保持应用用例不感知传输方式。
- 将 App 本地模型与共享 `*Id`、`TaskPackageManifest`、`ReturnEvent`、`AckManifest` 显式映射。
- 用 Android Keystore/国密实现替换开发 HMAC，并通过硬件背书验证后再将
  `hardwareBacked` 设为 true。
- 实现加密持久附件库，把相机临时缓存按摘要校验后原子搬移，并由 ACK 清理租约回收。
- 在目标机型验证相机、离线首次扫码、定位、断电恢复和中文字体回退。
