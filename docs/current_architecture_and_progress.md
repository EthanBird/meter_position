# 城中村电能表定位系统：当前架构与开发进度总览

> 文档性质：架构控制台 / 当前实现快照  
> 适用对象：项目负责人、架构师、PC 端开发、外勤端开发、测试与试点负责人  
> 更新日期：2026-08-24  
> 代码基线：Draft PR #1，分支 `codex/m1-flutter-foundation`  
> 详细目标设计：[`chengzhongcun_meter_locator_flutter_design_v0.2.md`](chengzhongcun_meter_locator_flutter_design_v0.2.md)

---

## 1. 当前结论

当前项目已经完成较扎实的共享协议、安全边界、PC 快照数据库和外勤离线事务基础，但尚未形成真实的：

```text
TASK 签发 → App 导入 → 现场证据采集 → RETURN 回传
→ PC 检疫/审核 → ACK 签收 → App 安全清理
```

因此，当前版本应定义为：

- **M1 共享工程与协议骨架：基本完成，但正式退出条件未满足。**
- **M2 PC 数据底座：首条标准 JSON 快照入口已闭环，其余部分完成。**
- **M3 外勤离线底座：部分完成。**
- **M4 跨端闭环：协议核心已有，但运行时尚未接线。**
- **M5 生产安全、试点和运维：尚未开始。**

不能将当前版本描述为“完整 MVP”或“可直接生产投用”。更准确的表述是：

> 协议内核和两端本地基础设施已建立，下一步应集中完成第一条真实纵向闭环。

设计文档中的正式 M1 退出条件还要求 PC/App 读取同一任务 fixture、App 生成 Return、PC 幂等导入并生成 ACK。当前两个 App 尚未映射共享 contracts，因此“共享骨架基本完成”不能等同于“正式通过 M1 验收”。

### 1.1 状态标记

本文统一使用以下状态：

| 状态 | 含义 |
| --- | --- |
| 已实现 | 已有实际代码，并至少具备单元测试或应用内运行路径 |
| 部分实现 | 关键基础已存在，但仍有演示逻辑、缺少数据闭环或未接入运行时 |
| 协议就绪 | DTO、接口、校验或编排内核存在，但没有生产 Adapter |
| 未实现 | 仍停留在设计或待开发阶段 |
| 待决策 | 依赖业务、单位安全规范或部署环境确认 |

---

## 2. 系统全景

```mermaid
flowchart LR
    A[营销/计量/资产/GIS 等上游系统]
    A -.真实适配待实现.-> B[PC 数据接入]

    B --> C[(PC 标准快照库)]
    C --> D[位置画像与问题池]
    D --> E[任务规划]

    E -.持久化与签发待接.-> F[.mltp TASK 包]
    F -.正式导入待接.-> G[(外勤本地库)]

    G --> H[入口→表箱→槽位→身份]
    H --> I[工作区投影 + 不可变事件 + Outbox]

    I -.正式打包待接.-> J[.mlrp RETURN 包]
    J -.真实导入待接.-> K[PC 检疫/幂等/冲突]

    K -.业务存储待实现.-> L[Evidence → Claim → ReviewDecision]
    L -.投影待实现.-> M[当前画像/纠偏建议]
    L -.签发待实现.-> N[.mlack ACK 包]

    N -.正式验证待接.-> O[App 回执登记]
    O --> P[满足保留条件后安全清理]
```

图中实线表示当前已有相对真实的本地实现，虚线表示已有设计、协议、接口或 UI，但尚未形成正式运行链路。

### 2.1 三条权威边界

系统必须长期保持以下边界：

1. **App 只采集现场事实和证据，不直接修改权威画像。**
2. **PC 负责数据治理、冲突分类、人工审核和画像投影。**
3. **上游正式系统只接收审核后的纠偏建议，系统第一阶段不自动回写。**

### 2.2 查找对象

系统的核心治理对象不是“一块带 GPS 的电能表记录”，而是带有效时间的安装实例：

```text
MeterInstallation
= 电能表资产
+ 业务服务点/用户关系
+ 用电场所和入口
+ 表箱/设备柜
+ 槽位
+ 安装有效时间
+ 来源、观察和审核依据
```

现场查找链路为：

```text
入口锚点 → 建筑内微路径 → 表箱/设备柜 → 槽位 → 当前物理表身份 → 当前安装关系
```

“找到物理电表”只完成身份确认，不自动证明该表在任务基准时刻仍属于目标安装关系。

---

## 3. 工程和分层架构

当前仓库是一个 Dart Pub Workspace，包含两个独立 Flutter 应用和八个共享纯 Dart package。

```text
meter_position/
├── apps/
│   ├── locator_pc/                  Flutter Desktop 治理工作台
│   └── locator_field/               Flutter Android 外勤 App
├── packages/
│   ├── locator_ids/                 强类型标识
│   ├── locator_domain/              稳定领域值对象与不变量
│   ├── locator_contracts/           TASK/RETURN/ACK DTO
│   ├── locator_validation/          协议和资源校验
│   ├── locator_crypto/              密码能力接口
│   ├── locator_taskpack/            安全包导入编排
│   ├── locator_platform_interfaces/ 平台能力端口
│   └── locator_sync/                离线同步用例端口
├── schemas/v1/                      JSON Schema 与协议样例
├── docs/                            设计和架构决策
└── tool/                            本地与 CI 校验入口
```

### 3.1 两端统一分层方式

```mermaid
flowchart TD
    V[Widget / View]
    C[Controller / ViewModel]
    U[Application Use Case]
    D[Domain Model / State Machine]
    P[Repository / Capability Port]
    A[SQLite / 文件 / 密码 / 相机 / 定位 / 扫码 Adapter]

    V --> C --> U --> D --> P --> A
```

强制约束：

- Widget 不直接访问 SQLite、插件或文件系统。
- Domain 不依赖 Flutter、Widget、平台插件或另一端应用。
- PC 与 App 各自拥有应用层、状态机和数据库。
- 两端不共享或复制 SQLite 文件。
- 跨端只共享稳定语义、协议、校验、密码接口和平台端口。

### 3.2 共享包依赖关系

```mermaid
flowchart LR
    IDs[locator_ids] --> Domain[locator_domain]
    IDs --> Contracts[locator_contracts]
    IDs --> Validation[locator_validation]
    Domain --> Validation
    Contracts --> Validation
    Contracts --> Sync[locator_sync]
    Contracts --> Taskpack[locator_taskpack]
    Validation --> Taskpack
    Crypto[locator_crypto] --> Taskpack
    Platform[locator_platform_interfaces]
```

`locator_platform_interfaces` 保持独立，外勤 App 通过 Adapter 实现其扫码、定位、相机和密钥能力。

---

## 4. 共享核心模块

| 模块 | 设计职责 | 当前实现 | 主要缺口 |
| --- | --- | --- | --- |
| `locator_ids` | Task、Device、Package、Evidence 等强类型 ID | 已实现并测试 | 暂无关键阻塞 |
| `locator_domain` | 时态、来源、外部标识、位置观察、安装关系、Evidence、Claim | 部分实现 | FieldTask、ReviewDecision、CorrectionProposal、完整路线/箱位实体未形成共享实现 |
| `locator_contracts` | TASK、RETURN、ACK V1 DTO 和 JSON 映射 | 已实现 | 两端应用模型尚未完成映射 |
| `locator_validation` | Manifest、事件、ACK、时间和资源限制校验 | 已实现 | ACK 与目标 ReturnBatch 的全集关联校验仍需加强 |
| `locator_crypto` | 摘要、签名、加密载荷及 CryptoProvider 接口 | 协议就绪 | 无单位批准的生产密码实现 |
| `locator_taskpack` | 安全信封、受限容器、隔离 staging、原子激活和包幂等 | 编排内核已实现并测试 | 无真实 archive reader/writer、密码 opener 和生产存储 Adapter |
| `locator_platform_interfaces` | 扫码、前台定位、受控相机、设备密钥端口 | 已实现 | 业务页面尚未接入完整能力链 |
| `locator_sync` | TASK 导入、RETURN 导出、ACK 导入及传输结果模型 | 协议就绪 | 无受控文件/安全网关真实 Transport |

### 4.1 已建立的稳定领域规则

- 时间范围采用明确的 UTC 语义和半开区间。
- 外部系统标识带来源信息，不直接充当跨系统内部主键。
- 经纬度必须携带坐标参考系、精度、采集时间和位置角色。
- Observation 和 Evidence 是不可变事实。
- Claim 是基于证据提出的业务主张。
- ReviewDecision 决定 Claim 是否进入当前画像投影。
- GPS、照片、扫码结果分别只是证据，任何单项都不能独立证明当前安装关系。

### 4.2 Evidence 治理链路

```mermaid
flowchart LR
    O[Observation] --> E[Evidence]
    E --> C[Claim]
    C --> R[ReviewDecision]
    R --> P[Current Profile Projection]
    R --> W[Correction Proposal]
```

原始来源记录、Observation 和 Evidence 不得被后续画像反向覆盖。当前画像是可重建的投影，不是事实原件。

---

## 5. PC 端设计和当前进度

### 5.1 PC 端职责

PC 端负责：

- 接入营销、计量、资产、GIS 等来源数据。
- 将来源字段转换为标准快照。
- 生成位置画像、质量问题和作业任务。
- 绑定证据策略、设备和任务版本。
- 签发 TASK 包。
- 导入 RETURN 包并进行检疫、幂等和冲突处理。
- 将 Evidence 转换为 Claim，组织人工审核。
- 发布新的画像投影并产生纠偏建议。
- 签发逐事件、逐附件 ACK。

### 5.2 表现层

当前已经实现 Material 3 响应式桌面外壳：

- 小于 760 px：Drawer。
- 760～1179 px：收缩 NavigationRail。
- 1180 px 及以上：展开 NavigationRail。
- 1480 px 及以上：右侧上下文检查面板。

当前页面包括：

| 页面 | 当前状态 | 说明 |
| --- | --- | --- |
| 总览 | 部分实现 | 卡片和导航已完成，部分指标为演示内容 |
| 数据接入 | 部分实现 | 标准 JSON V1 已完成真实文件选择、严格解析、预检、原子激活和投影刷新；上游 CSV/XLSX/API Adapter 与安全包仍未接入 |
| 位置画像 | 部分实现 | 搜索、列表和详情骨架存在，缺地图、证据时间线和来源对照 |
| 问题池 | 部分实现 | 筛选和详情存在，尚无正式规则引擎 |
| 任务规划 | 部分实现 | 策略和对话框存在，任务不持久化，导包仍为模拟 |
| 回传导入 | 部分实现 | 五阶段 UI 和后台作业模型存在，未导入真实包 |
| 审核中心 | 部分实现 | 三方对照和空库状态已完成，决定仍是页面内状态 |

尚未建设的主要 PC 页面包括：地图工作台、表箱/槽位编辑器、包管理中心、纠偏回写中心、统计分析、角色/设备/证书/审计管理。

### 5.3 应用层

当前主要对象：

- `PcWorkbenchController`：导航、搜索、筛选、画像选择及激活后的投影重载。
- `ImportWizardController`：真实文件选择、解析状态、预检计数、导入结果与错误编排。
- `BackgroundJobController`：任务状态模型，目前通过计时器模拟作业。
- `SnapshotImportService`：快照校验、规范化语义摘要、幂等和原子激活。

标准快照入口已经形成以下真实调用链：

```text
file_selector
→ SelectedSnapshotSource（防御性复制）
→ SnapshotJsonDocumentParser（受限严格 JSON V1）
→ SnapshotImportBatch
→ SnapshotImportService
→ SqlitePcWorkbenchRepository（staging → active）
→ PcWorkbenchController.reloadSnapshot()
→ 全部工作台页面读取新不可变投影
```

`BackgroundJobController` 及 TASK/RETURN/ACK 页面仍需要与正式 Repository、共享
协议用例和可恢复后台执行机制接线。

### 5.4 PC SQLite

当前表：

```text
schema_migrations
snapshot_import_jobs
source_records
position_profiles
issues
```

快照生命周期：

```mermaid
stateDiagram-v2
    [*] --> staging
    staging --> active: 全部校验并原子激活
    staging --> [*]: 失败回滚
    active --> superseded: 新快照成功激活
```

当前已实现：

- 启用并验证 SQLite 外键。
- WAL、`synchronous=FULL`、busy timeout。
- 独占 migration 和 `BEGIN IMMEDIATE` 导入事务。
- 同一时刻只允许一个 active 快照。
- 来源摘要和规范化语义摘要双重幂等。
- 同 ID 但内容不同会判定冲突。
- 对记录数、JSON 字节、嵌套深度、键和值长度设置硬上限。
- 任一步失败回滚，旧 active 快照继续可用。
- 激活后从仓储重新读取完整投影，并按稳定服务点编号重新绑定或清除当前选中画像。

尚缺数据库对象：

- task/task_batch/task_assignment。
- task_package/return_package/ack_package。
- return_event/attachment/import_quarantine。
- evidence/claim/review_decision。
- profile_projection/correction_proposal/writeback_job。
- actor/device/certificate/audit_log。

当前 PC 数据库及 WAL/SHM 文件未启用生产级静态加密。

### 5.5 PC 端已关闭的本轮 P0

| 原风险 | 当前处理 |
| --- | --- |
| 空数据库审核页无条件取第一条候选 | 已增加显式空状态；真实空 SQLite Widget 测试覆盖全部页面构建 |
| 导入向导未连接 `SnapshotImportService` | 已在 production composition root 注入真实 picker/parser/service/repository |
| 导入成功后 UI 保留旧投影 | 已增加 `reloadSnapshot()`，并测试选中对象重绑定和删除后清除 |

### 5.6 PC 端当前风险

| 优先级 | 风险 | 架构影响 |
| --- | --- | --- |
| P0 | 没有真实 TASK/RETURN/ACK 运行链路 | 无法进行跨端验收 |
| P1 | PC 源码尚未实际接入共享协议和安全包 package | 页面模型与正式协议可能继续分叉 |
| P1 | 标准 JSON 一次性读入内存，导入在 UI isolate 编排 | 虽有 32 MiB/50,000 条硬上限，大文件仍可能影响桌面交互且不可取消恢复 |
| P1 | 上游 CSV/XLSX/API 标准化 Adapter 未实现 | 当前只接受内部 JSON V1，尚不能代表真实来源系统接入 |
| P1 | 数据库缺少审核和包生命周期表 | 无法形成可追溯治理闭环 |

---

## 6. 外勤 App 设计和当前进度

### 6.1 外勤职责

外勤 App 负责：

- 安全导入分配给本设备或人员的 TASK 包。
- 在离线状态下执行现场任务。
- 按证据策略完成入口、表箱、槽位、身份和安装关系确认。
- 采集扫码、位置、照片、异常和冲突证据。
- 在一次本地事务中更新工作区、追加事件并写入 Outbox。
- 固化 ReturnBatch 并导出 RETURN 包。
- 验证 PC 签发的 ACK。
- 在保留期和引用条件满足后清理已确认数据。

### 6.2 当前任务状态机

```mermaid
stateDiagram-v2
    [*] --> ready
    ready --> inProgress: 开始任务
    inProgress --> paused: 暂停
    paused --> inProgress: 恢复
    inProgress --> exceptionBlocked: 现场异常
    exceptionBlocked --> inProgress: 异常处置完成
    inProgress --> conflictBlocked: 数据冲突
    conflictBlocked --> inProgress: 冲突处置完成
    inProgress --> completedPendingReturn: 四阶段完成
```

阶段顺序：

```text
entrance → enclosure → slot → identity
```

设计中的 L5“当前安装关系确认”目前折叠在 identity 阶段中，后续应拆成显式业务判断或至少形成独立 Claim。

任务过期会在开始前阻断；当前尚未对执行中的任务实施完整的中途过期策略。

### 6.3 外勤本地数据库

当前表：

| 表 | 责任 | 写入规则 |
| --- | --- | --- |
| `field_tasks` | 当前设备任务投影 | 导入或状态投影更新 |
| `field_workspace` | 每个任务的可恢复现场草稿 | 业务动作更新 |
| `field_events` | 当前本地工作流审计事件 | Repository 约束为 append-only |
| `field_outbox` | 待回传事件引用 | 同步状态更新 |
| `field_receipts` | PC/服务端 ACK 回执 | 内容一致时幂等写入 |

每个业务动作的事务边界为：

```text
revision/epoch 校验
→ 已有事件前缀不可变校验
→ 更新 task/workspace 投影
→ 追加新 event
→ 写入 pending outbox
→ commit
```

任一步失败时数据库整体回滚，Controller 也恢复动作前的内存状态。

当前已实现：

- 旧 `task_revision`/`assignment_epoch` 禁止覆盖当前任务。
- 同版本、同纪元但基线内容不同会判定冲突。
- 存在未 ACK 证据时阻止直接切换新指派。
- 已落盘事件必须是传入审计轨迹的完全相同前缀。
- ACK 内容完全一致时允许幂等重放；同事件不同回执会被拒绝。
- Debug 首次启动写入四条演示任务；Release 不写演示任务。

需要特别注意：当前 `field_events` 是本地审计轨迹，并不是共享协议中的标准 `ReturnEvent`，尚缺 `device_id/device_seq/actor_id/base_profile_revision`、单调时间、内容哈希链和附件摘要等字段。“不可变”主要由 Repository 写入路径保证，数据库本身尚未建立通用的 UPDATE/DELETE 防护。

当前数据库和照片缓存尚未启用生产级静态加密。

### 6.4 平台能力

| 能力 | 当前实现 | 当前接线状态 |
| --- | --- | --- |
| 扫码 | `mobile_scanner`，支持 QR/DataMatrix/Code128/EAN13 | Adapter 已有，未接正式身份页面 |
| 定位 | `geolocator` 前台多点采样，保留精度、时间和 mock 信号 | Adapter 已有，未持久化为标准 Observation |
| 相机 | App 内相机、私有临时 URI、SHA-256、subject/session 绑定 | Adapter 已有，无持久加密附件库 |
| 安全密钥 | 接口支持 purpose/domain 和硬件能力描述 | 只有开发 HMAC，正式签名默认失败关闭 |

Android 当前仅声明相机和前台粗/精定位权限；不申请后台定位、麦克风或全盘存储权限，并关闭备份和 Release 明文网络。

### 6.5 外勤端当前风险

| 优先级 | 风险 | 架构影响 |
| --- | --- | --- |
| P0 | 平台 Adapter 没有注入 Controller 和业务页面 | 当前任务可以只填文字完成，无法证明真实采集链路 |
| P0 | 本地 `FieldTask` 未映射共享 TASK/RETURN/ACK DTO | 真实任务包无法进入当前状态机 |
| P0 | 没有持久化 ReturnBatch 和真实导出 | 重试时无法保证复用同一包 ID 和事件集合 |
| P0 | `recordReceipt` 是底层存储入口，尚无正式 ACK 验证前置门 | 不校验签名、ReturnBatch、任务版本、附件处置或清理时间，任意 disposition 都会把 Outbox 标为 delivered |
| P1 | 完整表号匹配主要存在于 Widget 层 | 绕过 UI 时领域层不能保证身份不误认 |
| P1 | 四个文字摘要即可完成任务 | 未执行动态证据策略和结构化观察校验 |
| P1 | Outbox 只有基础发送状态 | 尚未区分已送达、已接受和允许清理 |
| P1 | 相机只返回临时文件 | 缺少原子持久化、加密、引用和清理租约 |
| P1 | 任务过期仅在开始前检查 | 已打开的过期草稿仍可继续执行、暂停、恢复或完成 |

---

## 7. TASK、RETURN、ACK 协议

### 7.1 TASK

`TaskPackageManifest` 当前包含：

- `package_id/package_revision`。
- `task_revision/assignment_epoch`。
- `base_snapshot_id/data_watermark`。
- 规则版本和证据策略版本。
- 最低 App 版本。
- `not_before/expires_at`。
- 所需设备能力。
- 包内文件、摘要、记录数和资源上限。

语义约束：

- `task_revision` 表示任务内容版本。
- `assignment_epoch` 表示指派代次。
- 撤销、重派或更换设备必须提升 epoch。
- 旧 revision/epoch 不能覆盖新任务。

### 7.2 RETURN

`ReturnPackageManifest` 一次绑定一个任务、修订、指派纪元、设备和操作人。

`ReturnEvent` 是追加式事实，包含：

- 事件类型和 Schema 版本。
- 设备、操作人、任务、修订和指派纪元。
- 设备 UTC 时间、单调时钟和 App 接收时间。
- JSON payload 与附件摘要。
- `device_seq`、`previous_event_hash` 和 `content_hash`。

`device_seq` 用于检测设备侧事件缺口，不作为唯一幂等键；哈希链用于发现事件截断、插入和重排，不替代包签名或设备签名。

### 7.3 ACK

ACK 绑定指定 ReturnPackage，并逐项处理事件和附件。

处置值包括：

```text
ACCEPTED / DUPLICATE / STALE / CONFLICTED
QUARANTINED / REJECTED
```

每项可携带稳定原因码、办公端接收时间和 `safe_to_clean_after`。只有经过正式验证并满足清理条件的对象才允许从 App 清理。

### 7.4 版本与幂等控制面

项目负责人应持续跟踪以下版本键：

| 对象 | 关键标识 |
| --- | --- |
| 标准数据 | `snapshot_id` |
| 安全包 | `package_id + package_revision` |
| 任务内容 | `task_id + task_revision` |
| 指派关系 | `task_id + assignment_epoch` |
| 现场事实 | 规范待统一，候选为 `device_id + event_id` |
| 固定回传批次 | `return_package_id` |
| 回执 | `ack_package_id + return_package_id` |

当前必须尽快统一事件幂等键。设计、验证器和 PC 演示页面分别出现过 `device_id + event_id`、全局 `event_id`、`package_id + event_id` 三种表达；正式回传入库前只能保留一种规范。

---

## 8. 安全包和同步设计

### 8.1 当前安全导入顺序

`SecurePackageImportPipeline` 当前编排顺序为：

1. 有界读取并严格解析 `envelope.json`。
2. 拒绝重复 JSON key、未知 V1 字段和非法 ID/版本/UTC 时间。
3. 校验包类型、密码套件、发送方、签名密钥和收件人策略。
4. 对真实密文字节流执行硬上限并核对摘要。
5. 规范化 envelope，构造域分离签名输入、AEAD AAD 和认证身份摘要。
6. 调用注入的 opener 验签、解密。
7. 完成认证后才查询 active registry 做幂等判断。
8. 有界解析并校验 manifest。
9. 核对 envelope 与 manifest 的包 ID 和修订。
10. 只枚举 archive header，先检查路径、别名、符号链接、MIME、数量、大小、深度和压缩比。
11. 核对 manifest 声明与实际 entry 集合。
12. 流式写入隔离 staging，并限制实际流长度。
13. 从 staging 重读文件并复核内容摘要。
14. 单事务原子激活；任一步失败执行回滚。

这套安全流程已经有纯 Dart 测试，但以下生产实现仍不存在：

- 真实 `.mltp/.mlrp/.mlack` archive reader/writer。
- 单位批准的签名、验签、AEAD 和密钥封装实现。
- 设备注册、信任库下发、密钥轮换和吊销。
- 生产 staging store 和两端 AtomicPackageActivator。
- 受控文件摆渡或内网安全网关 Transport。

### 8.2 同步状态必须分层

后续实现不能只保留一个 `delivered` 布尔值，应至少区分：

```text
本地已生成
→ 已加入固定 ReturnBatch
→ 已导出/已发送
→ 对端已收到
→ 对端已验证
→ 事件已接受或分类
→ 已到安全清理时间
→ 已清理
```

重复导出必须复用原 `return_package_id` 和原事件集合，不能在每次重试时生成新的逻辑批次。

---

## 9. 关键事务边界

| 场景 | 必须原子完成的内容 | 当前状态 |
| --- | --- | --- |
| PC 快照激活 | 来源记录、画像、问题、旧快照失效、新快照激活 | 已实现 |
| App 现场动作 | 工作区投影、不可变事件、Outbox | 已实现 |
| App TASK 激活 | 整包任务、基线、策略、资源、旧指派处理 | 未实现 |
| App RETURN 固化 | ReturnBatch、事件集合、附件集合、包 ID | 未实现 |
| PC RETURN 导入 | 检疫、事件幂等、附件引用、冲突分类 | 未实现 |
| PC 审核发布 | Claim、ReviewDecision、画像新修订、审计记录 | 未实现 |
| PC ACK 签发 | 回传批次、逐事件/附件处置、签名包 | 未实现 |
| App ACK 应用 | 验签、批次关联、回执、Outbox 状态、清理租约 | 部分实现，仅有底层 receipt 存储 |

事务边界是当前架构治理的重点。任何 UI 快捷操作都不能绕过这些事务进入数据库或外部系统。

---

## 10. 里程碑进度

| 里程碑 | 目标 | 当前判断 |
| --- | --- | --- |
| M0 | 业务口径、权威源、坐标系、安全和试点决策 | 文档存在，关键运营决策未关闭 |
| M1 | 单仓、双 Flutter、共享包、协议、Schema、跨端 fixture 闭环 | 工程与协议骨架基本完成；正式退出条件未满足 |
| M2 | PC 真实数据接入、快照、画像、问题池、任务规划 | 标准 JSON V1 到活动 SQLite 投影已闭环；真实上游 Adapter、任务和治理流仍为部分完成 |
| M3 | App 离线任务、平台能力、证据、回传 | 状态机和本地事务已完成一部分，真实包和证据未接线 |
| M4 | RETURN 检疫、审核、画像发布、ACK | 协议/UI 骨架存在，运行闭环未开始 |
| M5 | 生产密码、静态加密、设备管理、部署运维 | 未开始 |
| M6 | 试点 KPI、规模推广和中心服务演进 | 未开始 |

当前 CI 基线验证：

- Dart/Flutter 格式和 fatal-infos 静态分析。
- 八个纯 Dart package 测试。
- PC 和 Field Flutter 测试。
- 七份 JSON Schema 与五份样例文档解析。
- Linux Desktop 和 Android debug 原生构建冒烟。
- 本轮本地验证覆盖全仓静态分析，以及 PC 导入/空库/SQLite 和安全 JSON 相关测试；
  全仓精确测试数与原生构建结果以 Draft PR CI 为准。

---

## 11. 下一阶段：第一条真实纵向闭环

下一阶段不应继续优先增加页面，而应选取 5～10 个脱敏任务，按以下顺序跑通真实链路。

### 11.1 已完成：PC 标准 JSON V1 快照入口

本轮已形成首条可运行的 PC 纵向切片：

1. 修复空数据库审核中心风险，并增加真实空库 Widget 回归。
2. 通过桌面系统文件选择器读取 `.json`，在读取前后执行 32 MiB 大小约束。
3. 在标准解码前拒绝非法 UTF-8、任意层重复键、超限字符串和超限嵌套；解码后
   执行根对象及记录级字段白名单、标识、枚举、UTC、计数和数值约束。
4. 发布 `pc-snapshot-import.schema.json` 和脱敏样例，源文件原始字节与规范语义
   分别计算 SHA-256。
5. 调用 `SnapshotImportService` 和 SQLite 单事务原子激活，失败保留旧快照。
6. 导入完成后重新加载工作台投影，并安全重绑当前选中画像。

该切片的边界是“受控内部标准 JSON”，尚未包含上游 CSV/XLSX/API 字段映射、
隔离文件 staging、流式解析、正式签名/解密或安全包交换。

### 11.2 TASK 签发和 App 导入

1. 增加任务、指派和任务包持久表。
2. 将 PC 任务模型映射到共享 `TaskPackageManifest`。
3. 生成、签名、加密真实 `.mltp`。
4. App 通过 `locator_taskpack` 检疫并导入。
5. 整包任务一次事务激活到 Field SQLite。

### 11.3 真实现场证据

1. 将扫码、定位、相机 Adapter 注入 App composition root。
2. 把完整表号匹配移入领域服务。
3. 按 EvidencePolicy 动态要求证据。
4. 将定位转换为带 CRS、精度、时间和角色的 Observation。
5. 建立加密附件库、引用计数和清理租约。

### 11.4 RETURN、审核和 ACK

1. 固化 ReturnBatch 和重试语义。
2. 生成真实签名 `.mlrp`。
3. PC 导入后逐事件、逐附件检疫和幂等入库。
4. 建立 Claim、ReviewDecision 和画像投影事务。
5. 生成真实签名 `.mlack`。
6. App 验证 ACK 后更新回执和清理资格。

### 11.5 纵向闭环验收条件

首条闭环至少应证明：

- TASK 被错误设备导入时失败关闭。
- 旧 revision/epoch 无法覆盖新任务。
- 任一包解析、验签、解密或持久化失败不会产生半激活状态。
- App 杀进程后能恢复现场草稿和未回传事件。
- RETURN 重试保持同一逻辑批次。
- PC 重复导入事件不会重复产生 Claim。
- 冲突事件不会静默覆盖当前画像。
- 未验证或未到期的 ACK 不会触发证据清理。

---

## 12. 项目负责人需要持续掌控的控制面

### 12.1 数据控制面

- 权威来源及字段映射版本。
- `snapshot_id` 和数据水位。
- 当前画像修订及其证据来源。
- 未解决问题、冲突和隔离记录。

### 12.2 任务控制面

- `task_revision` 和 `assignment_epoch`。
- 当前指派设备、人员和有效期。
- EvidencePolicy 和最低 App 版本。
- 已签发、已导入、执行中、待回传和已关闭任务数量。

### 12.3 同步控制面

- TASK、RETURN、ACK 包版本和摘要。
- 固定 ReturnBatch 及其事件集合。
- 每个事件和附件的 ACK disposition。
- 当前允许清理的时间和引用状态。

### 12.4 安全控制面

- 设备注册、证书、密钥状态和吊销列表。
- 允许的密码套件及算法迁移计划。
- 包资源限制和恶意包检疫指标。
- 数据库、附件和日志的静态加密状态。
- 设备遗失和远程停用流程。

### 12.5 质量控制面

- 首次正确找到率。
- 找表耗时中位数和 P90。
- 入口、表箱、槽位、身份各阶段耗时。
- 重复到访率、电话协助率和异常率。
- Claim 自动通过率、人工驳回率和误回写率。
- 包导入失败、幂等命中、冲突和隔离率。

---

## 13. 尚待业务或安全决策

以下事项不能仅由代码自行假设，应在真实闭环或试点前形成 ADR/决策记录：

1. 用户、服务点、表计资产和安装关系各自的权威来源。
2. WGS84、GCJ-02、CGCS2000 等坐标系的保存和展示策略。
3. MVP 唯一批准的同步通道：受控文件摆渡还是内网安全网关。
4. 正式签名、验签、AEAD、密钥封装及国密适配要求。
5. 一人一设备还是允许共享设备；设备丢失如何处置。
6. 现场照片、坐标、日志和历史证据的保留周期。
7. 哪些 Claim 可以自动通过，哪些必须人工复核。
8. 审核人、发布人、回写人的职责分离规则。
9. PC 是严格单机试点还是多人并发系统。

若 PC 需要两人及以上并发操作，不应将 SQLite 文件放到网络共享目录；应保持现有 Repository Port，将持久化实现迁移到中心服务。

---

## 14. 文档维护规则

本文件是“当前状态”，不是目标设计的替代品。后续每个阶段性提交应同步更新：

1. 文首代码基线和更新日期。
2. 模块状态表。
3. 关键事务边界。
4. P0/P1 风险。
5. 里程碑判断。
6. 下一条纵向闭环及验收条件。

详细业务模型和目标能力仍以设计文档与 ADR 为准；本文件负责回答三个问题：

```text
现在有哪些模块？
哪些模块真的已经运行？
下一步怎样形成可验收的完整闭环？
```
