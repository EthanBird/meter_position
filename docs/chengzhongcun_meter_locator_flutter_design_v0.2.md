# 城中村电能表定位辅助与表位可信度治理系统

## Flutter 双端详细开发设计（V0.2）

> 文档状态：开发基线候选稿  
> 适用范围：创新工作室试点、MVP 开发、现场验证、后续内网规模化演进  
> 客户端技术：PC 端 Flutter Desktop；外勤 App 端 Flutter，Android 优先  
> 文档日期：2026-08-19  
> 前置结论：PC 与 App 使用同一 Flutter/Dart 工具链，但具有独立的业务逻辑、应用层、状态机、数据投影和界面；仅共享稳定领域定义、协议、安全包、校验器与设计令牌。

---

## 1. 文档目的

本文将“城中村电能表表位可信度治理”和“外勤查找辅助”落实为可实施的软件开发设计，重点解决以下问题：

1. 如何准确表达“用电场所、入口、表箱、槽位、当前在运电表”之间的物理与时态关系。
2. 如何把找表过程拆成可计量、可恢复、可分析的多个阶段。
3. 如何让外勤在断网环境下完成查找、反向扫码、证据采集和结果回传。
4. 如何防止旧任务包、旧安装关系、错误坐标或旧照片覆盖当前事实。
5. 如何让 PC 端完成数据导入、画像生成、风险识别、任务编排、审核与回写建议。
6. 如何在两套 Flutter 客户端之间复用协议与核心模型，同时保持两端业务逻辑解耦。
7. 如何通过试点证明系统确实缩短找表时长，而不是把外勤时间转移成拍照、填表和后台审核时间。

本文取代“以 `ServicePoint` 直接承载表位”和“扫码 + GPS + 照片即强确认”的旧设计假设。

---

## 2. 建设目标与非目标

### 2.1 核心业务目标

1. 提高规定时间内首次正确找到目标电表的比例。
2. 降低找表耗时的中位数和 P90，而非只优化平均值。
3. 降低内勤电话协助、重复到访和重复找同一表箱的次数。
4. 将外勤经验转化为可复用的入口锚点、微路径、表箱外观、箱内布局和身份线索。
5. 建立追加式现场证据、冲突检测、人工审核和回写建议闭环。
6. 将误认电表、错误回写和敏感数据泄露作为必须受控的安全护栏。

### 2.2 技术目标

1. PC 与 App 均使用 Flutter，但业务应用层完全分离。
2. 外勤 App 离线优先，本地数据为现场执行期间的唯一读写入口。
3. PC 端支持单机试点，并通过 Repository Port 为未来内网中心服务预留替换能力。
4. 标准快照、任务包、回传包和事件协议均独立版本化。
5. 所有关系、坐标、证据与审核决定均可追溯来源、有效时间和版本。
6. 相机、扫码、定位、密钥、文件交换等平台能力均通过接口隔离，不侵入业务用例。

### 2.3 明确非目标

第一阶段不包括：

1. 自动修改营销、计量、资产或 GIS 正式系统。
2. 以可信度评分替代现有作业许可、验电或安全操作流程。
3. 通过大模型直接生成并覆盖正式地址或表位。
4. 依靠 BLE、无人机或连续人员轨迹作为主定位手段。
5. 建设完整通用 GIS 编辑平台。
6. 在未验证真实表型与金属箱环境前承诺蓝牙寻表能力。

---

## 3. 强制业务定义

### 3.1 “查找目标”的定义

系统中的标准查找目标是：

> 在任务基准时刻有效的电表安装实例 `MeterInstallation`，而不是裸户号、裸计量点或裸电表资产。

安装实例同时关联：

- 当前任务业务对象；
- 物理电表资产；
- 用电场所；
- 表箱或其他安装容器；
- 箱内槽位；
- 安装与拆除有效时间；
- 来源系统及版本。

### 3.2 “找到”的分层定义

| 层级 | 结果 | 完成条件 |
|---|---|---|
| L1 | 用电场所/入口已定位 | 建筑、院落、入口或可导航锚点已确认 |
| L2 | 表箱/安装容器已定位 | 表箱编码、外观、二维码或现场布局至少一项匹配 |
| L3 | 具体表位已定位 | 柜体、门、面、隔室、行列和槽位关系可确定 |
| L4 | 物理电表身份已确认 | 可见标识与目标电表资产标识匹配 |
| L5 | 当前安装关系已确认 | 物理表身份、任务基准时刻安装关系和现场位置不存在硬冲突 |

“物理电表身份已确认”不自动等于“当前户表关系已确认”。扫描到已拆除但仍留在现场的旧表时，只能完成 L4，并产生安装关系冲突。

### 3.3 “找不到”与“不可作业”分离

以下结果不能统一归入 `NOT_FOUND`：

- 地址或入口无法定位；
- 候选表箱均已排除；
- 找到表箱但无法找到槽位；
- 找到物理表但身份不可读；
- 物理表与当前安装关系冲突；
- 门禁、锁柜、钥匙或人员配合问题；
- 安全条件不允许接近或开箱；
- 表已拆除、迁移或更换；
- 任务数据已过期；
- App、相机、定位或存储故障；
- 超过任务查找时间预算。

### 3.4 安装形态分类

`InstallationArchetype` 至少包含：

1. 集中表箱。
2. 多柜表箱组。
3. 楼层表柜。
4. 独立壁挂表。
5. 室内电表。
6. 商业三相计量装置。
7. 杆上或高位安装。
8. 未知或待分类。

“表箱优先”仅适用于存在稳定表箱或安装容器的形态，不能作为所有任务的无条件规则。

---

## 4. 总体架构

```mermaid
flowchart TB
    A[营销 / 计量 / 资产 / GIS / 工单] --> B[数据接入适配器]
    B --> C[标准快照]
    C --> D[Flutter PC 端]
    D --> E[加密任务包或同步网关]
    E --> F[Flutter 外勤 App]
    F --> G[加密回传包或离线事件同步]
    G --> D
    D --> H[审核结果与回写建议]
```

### 4.1 两端职责边界

| 能力 | PC 端 | 外勤 App |
|---|---|---|
| 数据快照导入 | 负责 | 不支持 |
| 来源字段映射与质量检查 | 负责 | 不支持 |
| 身份解析与画像构建 | 负责 | 仅消费冻结结果 |
| 可信度和风险规则 | 计算、版本化、重算 | 只读展示必要结论 |
| 问题池与任务编排 | 负责 | 查看本人任务 |
| 任务包生成 | 负责 | 导入和校验 |
| 现场查找 | 不负责 | 核心职责 |
| 反向扫码 | 模拟/查看结果 | 核心职责 |
| 证据采集 | 可补充后台材料 | 核心职责 |
| 审核与冲突裁决 | 负责 | 不负责 |
| 回写建议 | 负责 | 不负责 |
| 正式档案修改 | 不直接执行 | 不允许 |

### 4.2 共享与禁止共享

允许共享：

- ID、枚举和值对象；
- 时态关系和坐标模型；
- 任务、事件、证据、包协议 DTO；
- Schema 校验器；
- 规范化、哈希和安全包逻辑；
- 通用错误码；
- 颜色、字体、间距等设计令牌；
- 测试夹具和协议兼容样本。

禁止直接共享：

- 页面和导航结构；
- PC 与 App 的 ViewModel/Provider；
- 两端业务 Use Case；
- 两端数据库表和查询投影；
- 权限请求、窗口管理、相机和定位实现；
- PC 审核状态机与 App 现场执行状态机；
- 任何名为 `common_utils` 的无边界公共杂物包。

---

## 5. Flutter 工程架构

### 5.1 架构原则

两端均采用：

```text
View / Widget
    ↓
ViewModel / Controller / Command
    ↓
Application Use Case
    ↓
Domain Model + Domain Service
    ↓
Repository Port
    ↓
Local DB / File / Gateway / Platform Adapter
```

基本约束：

1. Widget 不直接访问数据库、文件、定位或相机插件。
2. ViewModel 只组合 UI 状态和调用 Use Case，不实现包解析或身份匹配。
3. Repository 是本端数据的唯一写入口。
4. Domain 包不得依赖 Flutter。
5. 平台能力通过 Pigeon、Platform Channel 或 FFI 封装成独立插件包。
6. 所有耗时解析、图片处理、批量导入和空间计算在 Isolate 或原生后台线程执行。

该分层与 Flutter 官方推荐的 View/ViewModel、Repository、Service 职责分离一致；复杂业务在 UI 与数据层之间增加领域和用例层。

### 5.2 单仓双应用目录

```text
meter-locator/
  pubspec.yaml
  pubspec.lock
  analysis_options.yaml
  apps/
    locator_pc/
      lib/
        app/
        features/
        application/
        data/
        platform/
      windows/
      linux/
      macos/
    locator_field/
      lib/
        app/
        features/
        application/
        data/
        platform/
      android/
      ios/
  packages/
    locator_ids/
    locator_domain/
    locator_contracts/
    locator_geo/
    locator_taskpack/
    locator_crypto/
    locator_validation/
    locator_design_tokens/
    locator_test_support/
    locator_platform_interfaces/
  schemas/
    snapshot/
    taskpack/
    returnpack/
    events/
  tools/
    schema_codegen/
    fixture_builder/
    package_inspector/
  docs/
    adr/
    api/
    operations/
```

根目录采用 Dart Pub Workspace，使所有内部包使用单一依赖解析和统一锁文件。每个内部包设置 `publish_to: none`。

### 5.3 推荐技术组件

下表中的第三方包不锁定具体版本，项目初始化时必须根据当前 Flutter stable、许可证、桌面支持和无 Google Play 环境完成 PoC 后再冻结。

| 能力 | 推荐实现 | 约束 |
|---|---|---|
| 状态管理与依赖注入 | Riverpod/Notifier 或等价可测试方案 | Provider 不跨应用共享 |
| 路由 | `go_router` 或等价声明式路由 | PC 与 App 使用不同路由表 |
| 不可变模型 | `freezed` + `json_serializable` | 签名内容使用自定义规范化编码器 |
| 本地关系库 | PC：`sqlite3` + SQLite；App：Drift + SQLite | 两端独立 Schema；必须支持迁移和事务；见 ADR-0003 |
| 文件选择 | Flutter 官方 `file_selector` 或平台封装 | Android 使用 SAF；PC 需要拖放和目录选择 |
| 平台桥接 | Pigeon 优先，必要时 FFI | 接口必须可在测试中替换 |
| 密钥存储 | Android Keystore、Windows DPAPI/证书库等 | Dart 层不得持久化明文私钥 |
| 条码扫描 | 嵌入式离线解码器或通过 Pigeon 封装的原生能力 | 必须在无 GMS 设备验证 |
| 定位 | `LocationPort` + 原生实现 | 不硬依赖 Google Play 服务 |
| 地图 | 可离线、可自定义 CRS 的渲染实现 | 需通过底图授权和桌面性能验收 |
| 日志 | 本地结构化、字段脱敏日志 | 默认不接外部 SaaS |

### 5.4 工具链基线

1. 使用项目启动时的 Flutter stable，并在仓库中固定精确 patch 版本。
2. 使用统一的 Dart SDK 约束、`pubspec.lock` 和 CI 镜像。
3. 升级 Flutter 前执行完整协议测试、数据库迁移测试、Windows/Android 真机测试。
4. 每次大版本升级建立 ADR，记录插件兼容、构建产物、性能和回退方案。

---

## 6. 部署模式与信任边界

### 6.1 模式 A：单机试点

适用条件：

- 仅一个权威 PC 操作者；
- 20～50 个可用性试点任务；
- 2～5 台受管 Android 终端；
- 采用唯一获批的文件摆渡或受控局域网方式；
- 不允许共享 SQLite 数据库文件。

组件：

```text
Flutter PC + 本地加密数据库 + 加密附件库
    ↕
加密签名任务包 / 回传包
    ↕
Flutter 外勤 App + 本地加密数据库
```

### 6.2 模式 B：内网规模化

触发条件包括：

- 两名及以上人员并发派工或审核；
- 多区局、多班组或跨 PC 使用；
- 需要在线撤销、实时回传或统一设备管理；
- 单机备份与可用性无法满足要求。

组件：

```text
Flutter PC 客户端
    ↕ 内网 API
中心业务服务 + 服务端数据库 + 加密对象存储
    ↕ 移动安全网关 / 专网
Flutter 外勤 App
```

PC Flutter 客户端保持不变，Repository 实现由本地数据库切换为远端服务。中心服务不属于 Flutter 客户端本身，可由单位认可的后端技术实现。

### 6.3 同步通道决策门

试点开始前必须只启用以下一种通道：

| 通道 | 适用场景 | 关键要求 |
|---|---|---|
| 安全网关 API | 受管设备可访问专网/移动网关 | 双向认证、断点上传、在线撤销、服务端 ACK |
| 受控文件摆渡 | 内外网严格隔离 | SAF/受控介质、导入检疫、签名加密、回执包、导出登记 |
| MDM/企业平台 | 已有设备管理基础设施 | 设备身份、应用配置、远程擦除和分发审计 |

不得使用个人微信、网盘、普通邮件或未经批准的蓝牙传输任务包。

---

## 7. 核心领域模型

### 7.1 领域实体

| 实体 | 含义 |
|---|---|
| `Customer` | 客户主体，不作为物理位置主对象 |
| `Account` | 户号或供用电业务关系 |
| `ServicePoint` | 计量点或用电服务点 |
| `UseSite` | 实际用电场所、建筑或院落 |
| `AccessAnchor` | 巷口、建筑入口、可导航点或稳定地标 |
| `LocatorRoute` | 从某锚点到下一节点的微路径 |
| `Enclosure` | 表箱、表柜、表箱组或其他安装容器 |
| `MeterPosition` | 柜体、门、面、隔室、行列和槽位 |
| `MeterDevice` | 物理电表资产 |
| `MeterInstallation` | 某时段内电表与计量点、容器和槽位的安装关系 |
| `ExternalIdentifier` | 资产号、厂家序列号、通信地址、条码等带命名空间标识 |
| `LocationObservation` | 一次原始位置观测，不等于最终位置 |
| `Evidence` | 扫码、照片、定位、现场描述等原始证据 |
| `Claim` | 证据所支持或反驳的业务命题 |
| `ReviewDecision` | 审核人对命题的裁决 |
| `FieldTask` | 一次外勤查找或核验任务 |
| `CorrectionProposal` | 基于证据形成的纠偏建议 |

### 7.2 关键关系

```mermaid
erDiagram
    CUSTOMER ||--o{ ACCOUNT : owns
    ACCOUNT ||--o{ SERVICE_POINT : includes
    USE_SITE ||--o{ SERVICE_POINT : serves
    USE_SITE ||--o{ ACCESS_ANCHOR : has
    ACCESS_ANCHOR ||--o{ LOCATOR_ROUTE : starts
    USE_SITE ||--o{ ENCLOSURE : contains
    ENCLOSURE ||--o{ METER_POSITION : defines
    METER_DEVICE ||--o{ METER_INSTALLATION : participates
    SERVICE_POINT ||--o{ METER_INSTALLATION : measured_by
    METER_POSITION ||--o{ METER_INSTALLATION : hosts
    METER_INSTALLATION ||--o{ FIELD_TASK : targets
    FIELD_TASK ||--o{ EVIDENCE : produces
    EVIDENCE ||--o{ CLAIM : supports_or_refutes
    CLAIM ||--o{ REVIEW_DECISION : reviewed_by
```

### 7.3 双时态与来源字段

所有可变化的关系、位置主张和审核决定至少保存：

```text
valid_from              现实业务生效时间
valid_to                现实业务失效时间，半开区间 [from, to)
observed_at             来源或现场实际观测时间
source_updated_at       来源系统更新时间
ingested_at             本系统接收时间
source_system
source_record_id
snapshot_id
record_version
resolution_status       unresolved / candidate / confirmed / conflict / superseded
```

系统当前画像是上述历史事件和主张的投影，不是可随意覆盖的唯一事实行。

### 7.4 外部标识模型

不同标识不得统称为“表号”。

```dart
enum IdentifierType {
  customerNumber,
  servicePointNumber,
  assetNumber,
  manufacturerSerial,
  communicationAddress,
  barcodePayload,
  enclosureCode,
  qrOpaqueId,
}

class ExternalIdentifier {
  final String namespace;
  final String sourceSystem;
  final IdentifierType type;
  final String rawValue;
  final String normalizedValue;
  final bool? checksumValid;
  final DateTime validFrom;
  final DateTime? validTo;
}
```

唯一匹配键必须包含命名空间或来源，不能假设跨系统、跨厂家、跨年份全局唯一。

---

## 8. 物理位置与微路径模型

### 8.1 位置角色

`LocationRole` 至少包括：

- `legacyProxyPoint`：旧 GIS 代理点；
- `useSiteCentroid`：用电场所或建筑中心；
- `navigationAnchor`：巷口或可导航锚点；
- `accessPoint`：入口或门禁位置；
- `enclosurePoint`：表箱或安装容器位置；
- `workerStandingPoint`：采集时人员站立点；
- `landmarkPoint`：地标；
- `unknown`。

人员站立点不得自动写成表箱精确点。

### 8.2 坐标字段

```text
x_raw / y_raw
crs_raw / srid
axis_order
unit
canonical_geometry
canonical_crs
transform_pipeline_version
location_role
horizontal_accuracy_m
accuracy_confidence_level
capture_provider
fix_time
sample_count
device_model
quality_flags
```

规则：

1. 禁止导入无 CRS 标识的坐标后直接参与距离计算。
2. 手机定位、业务 GIS 和底图分别记录坐标体系。
3. 转换统一在 `locator_geo` 包或中心服务完成，PC 与 App 不得各写一套偏移算法。
4. 距离计算使用适用的投影或测地算法，不直接对经纬度做欧氏距离。
5. 现场定位保存多次 fix 和代表点，代表点不能替代原始观测。
6. 室内、楼层和箱内位置使用相对路线与槽位表达，GPS 仅作辅助。

### 8.3 微路径

`LocatorRoute` 是若干有序 `RouteStep`：

```text
route_id
from_anchor_id
to_anchor_or_enclosure_id
route_version
valid_from / valid_to
step_index
instruction_text
turn_direction
estimated_distance_m
floor_or_level
reference_photo_id
photo_annotation_json
access_constraint_id
landmark_valid_until
```

App 展示时以“下一步动作”为主：

```text
从二巷入口进入 → 前行约 35 米 → 理发店后侧右转
→ 经过白色铁门 → 左侧第二组灰色表柜 → 正面右门第二隔室
```

### 8.4 表箱与槽位

```text
EnclosureGroup
  └─ Enclosure / Cabinet
      ├─ face: front / back / left / right
      ├─ door: A / B / C
      └─ compartment
          └─ MeterPosition(row, column, slot, orientation)
```

槽位记录应支持：

- 目标表号尾号；
- 上下左右邻表尾号；
- 柜门和隔室；
- 布局照片及标注区域；
- 布局版本和有效时间；
- 无固定槽位或布局未知状态。

---

## 9. 现场执行状态机

```mermaid
stateDiagram-v2
    [*] --> Imported
    Imported --> Ready
    Ready --> LocatingSite
    LocatingSite --> LocatingEnclosure
    LocatingEnclosure --> LocatingPosition
    LocatingPosition --> VerifyingIdentity
    VerifyingIdentity --> EvidenceComplete
    EvidenceComplete --> QueuedForReturn
    QueuedForReturn --> Acknowledged
    LocatingSite --> Paused
    LocatingEnclosure --> Paused
    LocatingPosition --> Paused
    VerifyingIdentity --> Paused
    LocatingEnclosure --> Blocked
    LocatingPosition --> Blocked
    VerifyingIdentity --> Conflict
    Paused --> LocatingSite : resume site
    Paused --> LocatingEnclosure : resume enclosure
    Paused --> LocatingPosition : resume position
    Paused --> VerifyingIdentity : resume identity
    Blocked --> QueuedForReturn
    Conflict --> QueuedForReturn
    Acknowledged --> [*]
```

`PAUSED` 必须保存 `resume_state`；恢复时回到原阶段，不能默认回到第一阶段。

### 9.1 App 本地状态

| 状态 | 含义 |
|---|---|
| `IMPORTED` | 任务包通过校验并完成原子导入 |
| `READY` | 任务可执行且未过期 |
| `LOCATING_SITE` | 查找用电场所、入口或锚点 |
| `LOCATING_ENCLOSURE` | 查找表箱或安装容器 |
| `LOCATING_POSITION` | 查找具体柜门、隔室和槽位 |
| `VERIFYING_IDENTITY` | 扫码、OCR 或手工核对身份 |
| `EVIDENCE_COMPLETE` | 本次现场采集满足动态证据要求 |
| `BLOCKED` | 因门禁、安全、设备等原因中止 |
| `CONFLICT` | 身份、安装关系或位置发生硬冲突 |
| `QUEUED_FOR_RETURN` | 已生成本地不可变事件，等待回传 |
| `ACKNOWLEDGED` | PC/服务端已签收所有事件与附件 |

### 9.2 PC 权威任务状态

```text
DRAFT → READY → ASSIGNED → EXPORTED/DOWNLOADED
→ IN_PROGRESS → RETURNED → UNDER_REVIEW
→ APPROVED / PARTIALLY_APPROVED / REJECTED / NEEDS_REVISIT
→ CLOSED
```

旁路状态：`CANCELLED`、`EXPIRED`、`REASSIGNED`、`CONFLICTED`。

App 的 `EVIDENCE_COMPLETE` 只是外勤声明，不自动把 PC 任务变成 `CLOSED`。

### 9.3 阶段计时事件

必须自动记录：

```text
TaskStarted
SiteSearchStarted / SiteLocated
EnclosureSearchStarted / EnclosureLocated
PositionSearchStarted / PositionLocated
IdentityVerificationStarted / IdentityVerified
AccessWaitStarted / AccessWaitEnded
HelpRequested
TaskPaused / TaskResumed
TaskBlocked
EvidenceCompleted
```

连续人员轨迹默认关闭，业务指标优先使用离散事件和必要采点。

---

## 10. 证据、命题与审核

### 10.1 三层结构

1. **Observation/Evidence**：不可变原始观测，如扫码 payload、GPS fixes、照片、现场选择。
2. **Claim**：证据支持或反驳的命题，如“电表 M 当前位于表箱 B 的槽位 S”。
3. **ReviewDecision**：审核人员对命题作出的通过、驳回、部分通过或待复核决定。

### 10.2 Evidence 核心字段

```text
evidence_id
event_id
visit_id
task_id
target_installation_id
evidence_type
captured_at_device
captured_at_monotonic
received_at_authority
captured_by
device_id
app_version
content_hash
integrity_level
quality_flags
location_observation_ids
attachment_ids
```

### 10.3 证据类型

- 电表条码扫描；
- 表箱二维码扫描；
- 条码/OCR 原始结果；
- 电表铭牌近景；
- 表箱全景；
- 柜门和布局照片；
- 入口/微路径照片；
- GPS 多点采样；
- 人工输入标识；
- 现场异常选择；
- 访问受阻说明；
- 安装关系冲突说明；
- 语音转写后的现场描述，原音是否保留由政策决定。

### 10.4 扫码结果分级

| 结果 | 含义 | 后续动作 |
|---|---|---|
| `EXACT_CURRENT` | 标识精确匹配当前目标安装实例 | 继续完成位置/槽位证据 |
| `EXACT_ASSET_STALE_RELATION` | 资产匹配但安装关系已过期或冲突 | 强制进入冲突审核 |
| `POSSIBLE` | OCR 或模糊标识产生候选 | 展示候选，不允许自动确认 |
| `OTHER_SAME_ENCLOSURE` | 扫到同箱邻表 | 进入反向导航 |
| `UNKNOWN` | 标识无法解析 | 允许重扫、OCR 或手工录入 |
| `REJECTED` | 校验位、厂家或任务上下文不匹配 | 保存排除证据 |

### 10.5 照片完整性

1. 默认只允许 App 相机现场拍摄；相册导入若获准，必须降低完整性等级。
2. 保存原始文件哈希、采集会话、App 生成时间和设备信息，不把 EXIF 当作可信证明。
3. 派生缩略图、打码图和标注图不得替代原件。
4. 端侧检查模糊、反光、遮挡、重复照片和表号可读性。
5. 不要求外勤为拍照而违反门禁或带电设备作业规定。

### 10.6 审核规则

以下情况必须二审或专门复核：

- 跨台区或大距离位置变化；
- 新增表箱或改变表箱归属；
- 扫描到当前系统标记为已拆除的电表；
- 同一安装实例出现两个远距离高质量位置主张；
- 相册导入、重复照片或低完整性证据；
- 任务基准版本已经过期；
- 当前资产身份与户表关系冲突；
- 外勤人员试图审核自己的证据。

---

## 11. 可信度与可查找性

### 11.1 禁止单一分数替代业务判断

首版输出以下维度：

| 维度 | 回答的问题 |
|---|---|
| `identity_assurance` | 当前看到的是不是目标物理电表 |
| `installation_relation_assurance` | 该表在任务基准时刻是否属于目标计量关系 |
| `enclosure_relation_assurance` | 目标表是否属于该表箱和槽位 |
| `spatial_assurance` | 入口、表箱或位置主张是否空间可靠 |
| `findability` | 外勤能否按线索在规定时间内找到 |
| `freshness` | 证据和关系是否仍然新鲜有效 |

另设：

```text
hard_conflicts[]
risk_tags[]
recommended_next_actions[]
rule_version
feature_snapshot_id
evaluated_at
```

存在硬冲突时，总体展示不得为“高可信”。

### 11.2 首版规则引擎

1. 使用风险标签和分维度规则，不宣称为概率。
2. 地址缺失、无门牌、模糊词等相关规则按组封顶，避免重复扣分。
3. 同址多户、批量同点在集中表箱场景不自动判错。
4. 联系失败只影响联系/可达性，不降低物理位置真实性。
5. 同一次访问产生的扫码、照片、GPS 属于相关证据组，不能当三次独立确认。
6. 换表、迁箱、拆迁等事件可立即使某些证据失效，而非只按固定年份衰减。
7. 缺数据表示 `UNKNOWN`，不自动等于 `FALSE`。

### 11.3 后续概率模型

积累真实标签后，将可查找性定义为：

> 在不请求内勤协助的前提下，外勤能否在 T 分钟内正确确认目标安装实例。

可使用可解释的 Logistic/GAM 或带约束树模型预测，并完成概率校准。模型输出仅用于任务准备和排序，不直接授权数据回写或现场电气操作。

---

## 12. 数据快照与导入

### 12.1 快照目录 V0.2

```text
snapshot_<id>/
  manifest.json
  entities/
    customers.jsonl
    accounts.jsonl
    service_points.jsonl
    use_sites.jsonl
    meters.jsonl
    enclosures.jsonl
  relationships/
    meter_installations.jsonl
    enclosure_memberships.jsonl
    transformer_memberships.jsonl
  identifiers/
    external_identifiers.jsonl
  spatial/
    location_observations.geojson
    anchors.geojson
    routes.jsonl
  work_orders/
    work_orders.jsonl
    work_order_targets.jsonl
  attachments_index.jsonl
  dictionaries/
    address_aliases.jsonl
    issue_codes.json
```

原始抓取返回不得默认进入核心快照和任务包，应进入隔离、短期留存的接入适配器区域。

### 12.2 manifest 必备字段

```json
{
  "snapshot_id": "snapshot_20260819_001",
  "schema_version": "2.0",
  "mode": "FULL",
  "base_snapshot_id": null,
  "extract_time": "2026-08-19T09:00:00+08:00",
  "source_systems": ["marketing", "metering", "asset", "gis"],
  "coordinate_reference_systems": ["source-defined"],
  "files": [],
  "generator": {"name": "source-adapter", "version": "0.2.0"}
}
```

快照模式：

- `FULL`：完整快照；
- `DELTA`：基于 `base_snapshot_id` 的增量；
- `CORRECTION`：更正已发布快照中的来源错误。

删除必须通过 tombstone 表达，不能把“本次未出现”直接当成删除。

### 12.3 PC 导入流水线

```text
选择文件 → 外层安全检查 → manifest/hash/schema 校验
→ staging 原子导入 → 来源键与标识解析 → 时态关系校验
→ CRS/空间质量检查 → 差异预览 → 人工确认
→ 事务提交 → 重建画像投影 → 生成数据质量报告
```

任一步失败均不得留下半导入画像。批量解析在 Isolate 中执行，UI 只接收进度事件和汇总结果。

### 12.4 来源权威矩阵

试点前必须为每个字段定义来源优先级。例如：

| 字段/关系 | 建议权威来源 | 冲突处理 |
|---|---|---|
| 当前安装关系 | 计量/资产正式系统 | 现场只生成冲突主张，不直接覆盖 |
| 用户联系信息 | 营销系统 | 外勤只标记失效建议 |
| 表箱现场外观 | 已审核现场证据 | 与资产档案并列展示 |
| GIS 正式点位 | GIS 系统 | 现场点生成更正建议 |
| 微路径与入口 | 本系统审核画像 | 按版本和有效期维护 |

每个标准化字段保留字段级 provenance，不只保留整行来源。

---

## 13. 离线任务包、回传包与签收协议

### 13.1 设计原则

PC 与 App 之间交换的是**版本化业务协议**，不是把某一端的 SQLite 数据库直接复制给另一端。这样可以让两端独立演进，并避免数据库结构、索引、迁移脚本和本地私有字段形成隐式耦合。

首版定义三类不可变安全容器：

| 容器 | 扩展名 | 生产者 | 消费者 | 作用 |
|---|---|---|---|---|
| 任务包 | `.mltp` | PC/中心服务 | 外勤 App | 下发任务、最小画像、路线、底图和策略 |
| 回传包 | `.mlrp` | 外勤 App | PC/中心服务 | 回传事件、主张、证据及附件 |
| 签收包 | `.mlack` | PC/中心服务 | 外勤 App | 确认哪些事件和附件已安全接收 |

包的逻辑内容由 `protocol_version` 管理；包的加密封装由 `container_version` 管理。两者必须独立，升级加密方式不应迫使业务 Schema 同时升级。

### 13.2 安全容器结构

```text
<secure-container>/
├── envelope.json       # 可见的最小路由与密码套件信息
├── payload.enc         # 经认证加密后的规范化载荷
└── signature.bin       # 对 envelope 与密文摘要的签名
```

`payload.enc` 解密后得到：

```text
payload/
├── manifest.json
├── records/
│   ├── tasks.jsonl
│   ├── sites.jsonl
│   ├── installations.jsonl
│   ├── routes.jsonl
│   ├── boxes.jsonl
│   ├── policies.jsonl
│   └── events.jsonl          # 回传包使用
└── attachments/
    └── <hash_alg>-<digest>.<ext>
```

协议禁止携带可执行文件、动态脚本、宏和符号链接。附件以内容哈希寻址；业务记录只引用附件哈希，不引用设备本地绝对路径。

### 13.3 外层信封

```json
{
  "container_version": "1.0",
  "package_id": "01J...",
  "package_type": "TASK",
  "package_revision": 1,
  "sender_id": "PC-001",
  "recipient_type": "DEVICE",
  "recipient_id": "FIELD-ANDROID-003",
  "created_at": "2026-08-19T02:10:00Z",
  "key_id": "device-key-2026-01",
  "crypto_suite": "ORG_APPROVED_AEAD_V1",
  "nonce": "base64...",
  "ciphertext_digest": {"algorithm": "SHA-256", "value": "hex..."},
  "signature_key_id": "office-sign-2026-01"
}
```

约束：

- `package_id` 全局唯一，`package_revision` 只用于同一逻辑包的重新封装；
- `recipient_id` 必须与已登记设备或用户绑定，禁止“所有设备通用包”；
- 密文哈希、信封关键字段和包类型共同进入签名输入；
- 时间统一为 UTC 的 RFC 3339，展示层再转换本地时区；
- JSON 文本统一 UTF-8、Unicode NFC；需要签名的 JSON 使用项目冻结的规范化规则；
- 解析器对未知枚举必须采用“拒绝执行或降级只读”的显式策略，不能默默映射为默认值。

### 13.4 任务包 manifest

```json
{
  "protocol_version": "1.0",
  "schema_version": "1.0",
  "package_id": "01J...",
  "assignment_epoch": 3,
  "task_revision": 7,
  "base_snapshot_id": "SNAP-20260818-01",
  "data_watermark": "2026-08-18T16:00:00Z",
  "rule_set_version": "risk-1.2.0",
  "evidence_policy_version": "evidence-1.0.0",
  "min_app_version": "1.0.0",
  "not_before": "2026-08-19T00:00:00Z",
  "expires_at": "2026-08-22T16:00:00Z",
  "capabilities_required": ["CAMERA", "BARCODE", "FOREGROUND_LOCATION"],
  "files": [
    {
      "path": "records/tasks.jsonl",
      "media_type": "application/x-ndjson",
      "size": 19231,
      "digest": {"algorithm": "SHA-256", "value": "hex..."},
      "record_count": 25
    }
  ],
  "limits": {
    "max_photo_count_per_task": 12,
    "max_attachment_bytes_per_task": 52428800
  }
}
```

同一任务在任一时刻只允许一个有效 `assignment_epoch`。取消、重派或换设备必须提升 epoch。旧 epoch 的证据仍可导入保存，但自动标为 `STALE_ASSIGNMENT`，不得直接更新当前画像。

### 13.5 自适应证据策略

PC 根据任务风险、现场已有资料和治理目标下发策略，App 只执行策略，不自行创造审核规则。

```json
{
  "policy_id": "EP-LOCATE-METER-01",
  "version": "1.0.0",
  "stage_requirements": {
    "SITE": {
      "required": ["ENTRY_RESULT"],
      "conditional": [{"if": "ENTRY_CHANGED", "require": ["ENTRY_PHOTO", "ACCESS_POINT"]}]
    },
    "ENCLOSURE": {
      "required": ["BOX_IDENTITY_OR_EXCEPTION"],
      "conditional": [{"if": "NEW_BOX", "require": ["BOX_PHOTO", "BOX_POSITION"]}]
    },
    "POSITION": {
      "required": ["SLOT_RESULT"]
    },
    "IDENTITY": {
      "required": ["METER_SCAN_OR_MANUAL_REASON", "RESULT_DECLARATION"]
    }
  }
}
```

策略表达式只能使用白名单字段、比较操作和布尔组合；不得在包内下发可执行 Dart、JavaScript 或 SQL。

### 13.6 回传事件模型

回传以事件为事实源，每个事件至少包含：

```json
{
  "event_id": "01J...",
  "event_type": "METER_IDENTITY_OBSERVED",
  "event_schema_version": "1.0",
  "device_id": "FIELD-ANDROID-003",
  "device_seq": 1872,
  "actor_id": "EMP-0123",
  "task_id": "TASK-20260819-001",
  "task_revision": 7,
  "assignment_epoch": 3,
  "base_profile_revision": 12,
  "captured_at_device": "2026-08-19T04:13:20Z",
  "captured_monotonic_ms": 8452192,
  "received_at_app": "2026-08-19T04:13:21Z",
  "payload": {},
  "attachment_digests": [],
  "content_hash_algorithm": "SHA-256",
  "previous_event_hash": "hex...",
  "content_hash": "hex..."
}
```

幂等键为 `(device_id, event_id)`；`device_seq` 用于检测缺口，不作为唯一去重键。`previous_event_hash` 用于发现本地事件序列被截断或重排，但不替代设备签名。

服务端导入结果分为：

- `ACCEPTED`：格式、权限和上下文有效；
- `DUPLICATE`：已接收的同一事件；
- `STALE`：旧任务版本、旧指派或过期后采集；
- `CONFLICTED`：基线画像已变化，需要人工合并；
- `QUARANTINED`：内容可保存但存在安全或数据质量异常；
- `REJECTED`：签名、Schema、权限或内容完整性失败。

### 13.7 ACK 与本地清理

App 只有导入经办公端签名的 ACK 后，才允许将事件由 `SENT` 转为 `ACKNOWLEDGED`。ACK 必须逐项列出：

- 已接收 `event_id`；
- 已接收附件摘要（算法与摘要值）；
- 每项处置结果及原因码；
- 服务端接收时间；
- 对应 `return_package_id`；
- 可安全清理的最早时间。

已签收数据也不立即删除。App 按“ACK 已验证 + 最短保留期已到 + 用户不在采集页 + 无待重传引用”四个条件执行清理，并保留不含个人信息的签收摘要。

### 13.8 导入安全与资源上限

导入顺序固定为：

1. 检查文件大小、扩展名和容器魔数；
2. 解析受限大小的 `envelope.json`；
3. 校验收件设备、密文摘要和签名；
4. 在隔离目录流式解密并限制总明文大小；
5. 校验 manifest 与逐文件哈希；
6. 拒绝绝对路径、`..`、链接、重复路径、未知 MIME、超大压缩比；
7. 图片重新解码验证，不直接信任扩展名或 EXIF；
8. Schema 校验通过后写 staging；
9. 单事务切换为可见数据；
10. 清理隔离目录并写审计事件。

具体上限在实施时配置，但必须至少包含：包总大小、文件数、单文件大小、JSON 行长度、记录数、目录深度、图片像素数、解压后总量和压缩比。

### 13.9 过期与离线时钟

纯离线设备不能被承诺“即时撤销”，也不能绝对信任手机墙钟。App 应保存上次可信办公端时间、设备启动标识和单调时钟基准，检测明显回拨。

建议规则：

| 状态 | 可查看任务 | 可继续采集 | 可生成回传 |
|---|---:|---:|---:|
| 未到 `not_before` | 否 | 否 | 否 |
| 有效期内 | 是 | 是 | 是 |
| 刚过期、已有草稿 | 是 | 仅完成当前草稿并标 `LATE` | 是 |
| 明显时钟回拨 | 只读 | 否 | 仅导出诊断/已有证据 |
| 被新包撤销 | 只读 | 否 | 是，标 `STALE` |

服务端仍以接收时的权威状态判定，客户端时间检查只是降低误用风险。

---

## 14. 密码学、设备与密钥管理

### 14.1 安全目标

系统安全目标包括：

- 非授权人员无法读取任务包、照片和本地数据库中的敏感字段；
- 接收方能够验证包来源、完整性、收件对象和版本；
- 重复包、旧包和篡改包不会静默改变权威画像；
- 设备遗失后能降低残留数据暴露，并在重新连接后撤销后续授权；
- 日志、崩溃报告和导出文件不泄露户名、联系方式、完整户号和精确住址。

系统不声称仅靠普通离线手机即可完全防止 root、硬件提取、代拍或模拟定位。若试点包含反舞弊目标，必须升级为受管设备、硬件密钥、设备完整性证明和抽查机制。

### 14.2 `CryptoProvider` 抽象

业务层只依赖以下能力：

```dart
abstract interface class CryptoProvider {
  Future<EncryptedPayload> encryptForRecipient(
    Uint8List plaintext,
    RecipientKey recipient,
  );

  Future<Uint8List> decryptForLocalDevice(EncryptedPayload payload);

  Future<Signature> sign(Uint8List canonicalMessage);

  Future<bool> verify(
    Uint8List canonicalMessage,
    Signature signature,
    VerificationKey key,
  );

  Future<Digest> digest(
    Stream<List<int>> input,
    DigestAlgorithm algorithm,
  );
}
```

正式算法套件由单位密码管理规范和等保要求确定，协议通过 `crypto_suite`、摘要算法与 `key_id` 标识。V1 必须冻结一种内容摘要算法；示例使用 SHA-256，如合规要求改用 SM3，则以新的受支持套件和互操作夹具发布，不能静默改变同一协议版本的摘要含义。不得在业务代码中散落具体算法调用。若要求国密，提供独立的 SM2/SM3/SM4 实现与互操作测试；不得把两套密码实现混在同一 Provider 内用条件分支拼接。

### 14.3 平台密钥保存

- Android：设备私钥和本地数据密钥的封装密钥放入 Android Keystore；优先使用不可导出密钥；
- Windows：优先使用系统证书存储或 DPAPI 保护本机密钥；
- 国产桌面系统：采用经批准的系统密钥库或密码模块，平台实现封装在 `platform_interfaces` 之后；
- 数据库与附件采用每设备数据密钥加密，数据密钥再由平台密钥封装；
- 密钥、口令、令牌不进入 Dart 日志、Crash dump、剪贴板或普通配置文件。

Flutter 侧通过 Pigeon 生成的类型安全通道或受审计 FFI 访问平台能力。调用超时、取消、异常码和密钥不可用场景必须转换为统一领域错误。

### 14.4 设备注册与密钥生命周期

```text
设备登记 → 生成设备密钥 → 办公端核验公钥指纹
→ 绑定人员/组织/用途 → 激活 → 定期轮换
→ 暂停/遗失/离职 → 撤销 → 到期销毁
```

登记记录至少包含设备 ID、资产编号、平台与版本、公钥指纹、持有人/班组、激活时间、密钥版本、最后签收时间和状态。

离线包只能通过缩短有效期、限定收件设备、App 锁、本地加密与设备管理降低遗失风险；“已离线下发的明文绝对可撤回”不属于可实现承诺。

### 14.5 认证、授权与职责分离

- PC 单机试点仍需本地实名账号或组织统一身份，不能用共享“管理员”；
- 外勤包绑定操作人和设备，换班必须显式交接并清场；
- 外勤不得审核自己采集的证据；
- 跨台区、坐标大跳变、新增/拆除表箱、表号不符等变更需二审；
- 密钥管理员、业务审核人和系统运维员职责分离；
- 权限校验同时发生在页面入口、应用用例和数据访问层，不能只隐藏按钮。

### 14.6 审计

审计事件包括登录、任务包生成/导入、敏感字段查看、证据导出、审核、画像发布、回写、权限和密钥变更。日志包含 actor、action、target、result、reason、time、device、correlation_id 与前序摘要，但不记录敏感正文。

审计保留期、归档位置和防篡改方式必须由安全与合规负责人在试点前签字确认。

---

## 15. PC 端详细设计（Flutter Desktop）

### 15.1 PC 端职责

PC 端是治理和审核工作台，负责：

1. 接入多源快照并形成可追溯标准画像；
2. 识别“身份不确定、位置不确定、难找、陈旧”等问题；
3. 编排任务、控制最小下发字段并生成安全任务包；
4. 导入回传，执行幂等、冲突与安全检疫；
5. 将外勤观察转成 Claim，完成人工审核和画像发布；
6. 生成回写建议而非直接改写上游正式系统；
7. 统计查找时长、失败、复访、协助和数据改善效果。

PC 不承担现场逐步导航，也不复用 App 的页面流程和执行状态机。

### 15.2 信息架构

| 一级模块 | 核心能力 | 主要角色 |
|---|---|---|
| 首页 | 待办、数据新鲜度、异常作业、试点指标 | 调度、管理员 |
| 数据接入 | 文件预检、字段映射、导入、质量报告、回滚 | 数据管理员 |
| 表位画像 | 检索、关系时间线、地图/照片/来源对照 | 调度、审核 |
| 问题池 | 风险标签、筛选、分群、批量入任务 | 调度 |
| 地图作业台 | 点位检查、空间异常、框选任务、锚点管理 | 调度、GIS 人员 |
| 表箱与槽位 | 表箱档案、布局版本、安装关系时间线 | 审核、资产人员 |
| 任务编排 | 聚合、分派、证据策略、有效期、任务预览 | 调度 |
| 任务包 | 生成、设备绑定、导出登记、撤销、重发 | 调度、运维 |
| 回传中心 | 包导入、检疫、重复/冲突、ACK 生成 | 数据管理员 |
| 审核中心 | Claim 对比、部分通过、驳回补采、二审 | 审核人 |
| 回写建议 | 面向来源系统的差异清单、导出与签收 | 数据管理员 |
| 统计评估 | 基线、分位数、失败率、复访、改善分层 | 管理人员 |
| 系统管理 | 用户、角色、设备、字典、版本、备份 | 管理员 |

### 15.3 桌面框架

推荐布局：

- 顶栏：全局搜索、当前快照/规则版本、后台作业、消息、用户；
- 左侧导航：一级模块，可折叠；
- 中间工作区：列表、地图、向导或审核画布；
- 右侧检查器：当前选中对象的来源、关系、证据、审计摘要；
- 底部状态栏：数据库状态、作业进度、包传输状态、版本与存储空间。

基准分辨率为 1920×1080，最低支持 1366×768；适配 100%–200% DPI。高频动作提供键盘快捷键，所有输入框验证中文输入法组合状态，不能在拼音尚未上屏时触发搜索或保存。

大数据表不直接使用一次性构建全部单元格的普通 `DataTable`。采用虚拟滚动、服务端/数据库分页、稳定排序和列配置；批量勾选使用“查询条件 + 排除 ID”表达，避免把几十万 ID 放在内存。

### 15.4 首页

首页只展示可行动信息：

- 待导入回传包数与失败数；
- 待审核、即将超 SLA、需二审数量；
- 即将过期任务和长期未签收包；
- 当前快照时间、各来源延迟、坐标系未知记录数；
- 设备失联、证书即将到期、磁盘空间和备份状态；
- 试点中位/P75/P90 查找时长、失败率和复访率。

每张卡片必须能下钻到对应已过滤列表，禁止做只能观看、不能处置的装饰性大屏。

### 15.5 数据导入与字段映射向导

向导步骤：

1. 选择来源类型与文件；
2. 文件编码、工作表、分隔符和日期格式识别；
3. 源字段到标准字段映射；
4. 白名单转换：trim、大小写、正则提取、字典映射、日期/坐标转换；
5. 主键、来源键、空值和重复检查；
6. 坐标系与单位确认；
7. 采样预览及错误分布；
8. 全量 staging 校验；
9. 差异摘要与人工确认；
10. 原子提交并生成质量报告。

映射模板按 `source_system + object_type + schema_fingerprint` 版本化。模板只能引用受控转换函数，禁止宏和任意脚本。

质量报告至少包含：

- 读取、接受、隔离、拒绝记录数；
- 来源键空缺与重复；
- 外键孤儿；
- 一表多条重叠在运安装关系；
- 表箱/槽位占用重叠；
- 坐标越界、CRS 未知、异常跳变；
- 非法枚举、时间倒置、字段截断；
- 与上个快照的新增、变化、tombstone 数；
- 各错误的脱敏样例和可下载诊断编号。

### 15.6 表位画像页

画像页顶部展示标准标识、当前安装状态、六维可信度、风险标签、最近确认时间和当前任务状态。内容分为：

| 页签 | 内容 |
|---|---|
| 查找画像 | 入口、微路径、表箱、槽位、当前表、预计难点 |
| 关系时间线 | 计量点—电表—表箱—槽位的有效期变化 |
| 地图与锚点 | 导航点、现场观察点、GIS 点、不确定半径 |
| 证据 | 照片、扫码、位置样本、备注及采集完整性 |
| 来源对照 | 各来源字段值、权威性、导入时间和冲突 |
| 任务记录 | 历次派发、执行、异常、补采和签收 |
| 审核与发布 | Claim、审核意见、当前投影版本 |

敏感字段默认掩码；查看完整联系方式需单独权限、填写目的并写审计。页面不得把一个“综合分”替代冲突事实。

### 15.7 问题池与任务候选

问题池是从标准画像生成的可解释读模型。每条问题包含：问题类型、目标、规则版本、触发特征快照、影响范围、推荐任务模板和优先级。

可用的优先级排序示意：

$$
P = w_1 I_{business} + w_2 I_{findability} + w_3 I_{staleness}
  + w_4 I_{cluster} - w_5 C_{visit}
$$

其中所有分量都应可解释，且只用于排序，不自动作出业务确认。首版规则固定版本发布，不提供面向普通用户的任意调权编辑器。

支持按台区、村、问题类型、数据新鲜度、任务状态、空间框选和同箱聚合筛选。批量建任务前展示预计任务数、目标数、照片上限、包体和隐私字段范围。

### 15.8 地图作业台

地图必须显式显示坐标系、底图来源、数据时间和精度图例。不同 `PositionRole` 使用不同符号：

- 导航入口点；
- 表箱观察点；
- GIS 资产点；
- 可疑/低精度点；
- 多个重叠对象的聚合标记。

大于阈值的数据按视口、空间索引和聚类加载，不能一次绘制全部 Marker。地图支持框选生成任务候选，但最终仍经过任务预览与最小字段校验。

地图不作为室内表位的唯一表达。选中表箱后同步展示微路径和槽位布局；无合法离线底图时仍能用锚点列表和相对路线工作。

### 15.9 表箱与槽位编辑器

编辑器只实现业务布局，不做通用 CAD。层级为：

```text
表箱 → 门/分区 → 行/列或顺序位 → 槽位 → 安装关系
```

支持 `GRID`、`LINEAR`、`FREEFORM` 三类布局：

- `GRID`：行列、阅读方向、空位、合并位；
- `LINEAR`：从左到右/从上到下的编号序列；
- `FREEFORM`：归一化坐标上的槽位热点，附底图照片版本。

任何布局修改生成新 `layout_revision`。已采集证据仍绑定旧布局；系统提供槽位迁移映射，不能直接重写历史坐标。

### 15.10 任务编排

任务编排步骤：

1. 选择目标与任务模板；
2. 按用电点、地理相邻或同箱聚合；
3. 指定唯一执行人/设备、有效期和优先级；
4. 选择数据最小化模板；
5. 生成自适应证据策略；
6. 估算离线地图/照片参考与包体；
7. 检查目标是否已在其他有效任务中；
8. 预览 App 端实际可见内容；
9. 签发不可变任务版本；
10. 生成安全包并登记交付。

同箱聚合减少重复到场，但非目标用户只下发完成槽位辨认所需的匿名锚点或掩码表号，不下发姓名和联系方式。

### 15.11 任务包中心

状态包括 `DRAFT`、`ISSUED`、`EXPORTED`、`RECEIPT_PENDING`、`ACTIVE`、`REVOKED`、`EXPIRED`、`CLOSED`。PC 展示包 ID、任务版本、收件设备、导出时间、到期时间、大小、交付介质、最后 ACK 和风险提示。

文件摆渡模式额外记录：导出操作人、受控介质编号、交付/签收人、导入结果、失败重试和遗失处置。USB、即时通讯、个人网盘、蓝牙是否允许必须形成制度决定，系统不提供隐式共享入口。

### 15.12 回传中心

回传导入在后台作业中完成，前台分四区：

- 待导入：发现但未处理的包；
- 检疫：签名、Schema、资源上限、恶意内容或设备状态异常；
- 已接收：事件和附件处置摘要；
- 冲突：旧基线、旧指派、重复目标或权威画像变化。

重复导入同一回传包必须得到相同业务结果。附件采用流式哈希和内容去重；同一附件哈希多次引用只保存一份加密内容，但保留每个事件的引用。

### 15.13 审核中心

审核采用三栏对照：

1. 左：任务下发时基线画像；
2. 中：现场主张、证据和采集完整性；
3. 右：当前权威画像及其他并发变更。

审核动作包括全部通过、部分通过、驳回补采、标记无法判定、合并重复主张、提交二审。每个命题单独决定，不能因为“任务完成”自动通过所有字段。

采用 `profile_revision` 乐观锁。若其他审核人先发布，当前审核必须重新加载差异；系统不能静默以最后写入者覆盖。通过后新增 Claim 或 supersede 旧 Claim，再异步重建读模型。

二审触发建议：

- 跨台区或跨村迁移；
- 导航点/表箱点跳变超过配置阈值；
- 新增、拆除、合并或拆分表箱；
- 扫描表号与任务目标不符但声明“当前正确”；
- 当前在运安装关系变化；
- 涉及多人并发任务冲突；
- 证据完整性异常或疑似重复照片。

### 15.14 回写建议

发布后的画像只生成面向各来源系统的字段级建议：来源对象、原值、建议值、有效时间、证据引用、审核人、规则/Schema 版本和幂等键。

回写流程为 `待生成 → 待审批 → 已导出/已调用 → 来源已接收 → 来源已生效 → 对账完成`。来源拒绝时保留原因，不能通过再次导入快照让本系统“假装已生效”。

### 15.15 后台作业系统

导入、哈希、压缩/加密、地图索引、画像重建、统计和备份均为后台作业。统一接口包含：

- `job_id`、类型、参数摘要和发起人；
- `QUEUED/RUNNING/SUCCEEDED/FAILED/CANCELLED`；
- 进度、阶段、吞吐、预计剩余时间；
- 可取消点、重试策略和断点；
- 结构化错误码与脱敏诊断文件；
- UI 订阅的不可变进度事件。

CPU 密集任务放 Isolate；本地 I/O 采用流式处理；不得在 UI Isolate 读取整个大包或一次解析几十万行 JSON。

### 15.16 PC 本地数据与索引

严格单机试点使用 `sqlite3` 直连 SQLite；首期以显式 SQL 审计少量核心表的
`staging → active` 事务顺序，表和查询规模增长后再单独评估 Drift：

- WAL 模式与明确事务边界；
- 来源表、领域事实表、Claim/Review 表、读模型投影分层；
- FTS5 支持表号、地址别名、地标和备注的脱敏全文检索；
- R*Tree 或等价空间索引支持视口和邻近查询；
- 附件为加密内容寻址文件，数据库保存元数据和引用；
- 数据库与附件做一致性备份，恢复后重建派生索引；
- 每次升级先备份并执行可回滚的 Schema migration。

禁止把 SQLite 文件放共享盘供多人同时使用。只要首期存在两个办公人员并发派工/审核，就切换到中心服务部署，Flutter PC 仅作为客户端。

### 15.17 PC 性能目标

试点验收目标：

| 场景 | 目标 |
|---|---:|
| 冷启动至可操作 | ≤ 3 秒（不含首次迁移） |
| 精确表号/任务查询 P95 | ≤ 300 ms |
| 常用组合筛选 P95 | ≤ 800 ms |
| 画像页首屏 P95 | ≤ 1 s |
| 50 万标准记录导入 | ≤ 5 分钟，硬件基线需记录 |
| 10 万地图对象 | 视口/聚类加载，交互保持流畅 |
| 1 GB 包生成/导入 | 流式完成，内存不随包体线性增长 |

性能测试必须记录 CPU、内存、磁盘类型、操作系统和数据分布，不能只写“正常电脑”。

### 15.18 PC 平台适配

支持矩阵在 M0 冻结，至少验证：

- Windows 10/11 的受管终端、DPI、中文输入法、证书库、打印/文件选择；
- 如需统信 UOS/麒麟：CPU 架构、Flutter 引擎、图形栈、文件选择、系统密钥库和离线安装；
- WebView、浏览器或公网地图不是默认依赖；
- 安装包签名、白名单、增量/全量升级、回滚和离线依赖源；
- 崩溃恢复、进程被杀、磁盘满、只读目录和数据库锁异常。

---

## 16. 外勤 App 详细设计（Flutter，Android 优先）

### 16.1 App 职责与边界

App 的唯一核心目标是：在弱网/无网和复杂城中村环境中，帮助外勤人员更快找到正确的**当前安装位置**，现场记录最少但充分的证据，并可靠回传。

App 负责：

- 导入和验证分配给本设备的任务包；
- 任务准备、四阶段查找、异常分流和草稿恢复；
- 表箱/电表扫码、前台位置采样、App 相机拍摄；
- 生成观察、命题、证据和 append-only 事件；
- 导出加密回传包、导入 ACK、按策略清理；
- 展示本设备存储、权限、密钥、包和同步诊断。

App 不负责：多源数据治理、全局风险计算、最终审核、权威画像发布、上游系统回写或复杂统计。

### 16.2 本地核心对象

| 对象 | 作用 | 可变性 |
|---|---|---|
| `TaskAssignment` | 任务、版本、指派 epoch、有效期 | 下发只读 |
| `TargetInstallation` | 目标电表与当前安装关系摘要 | 下发只读 |
| `ServiceSiteCard` | 匿名化入口、地址、地标和联系方式权限 | 下发只读 |
| `MicroRoute` | 从入口至表箱的步骤图 | 下发只读 |
| `MeterBoxCandidate` | Top-N 表箱候选及区分特征 | 下发只读 |
| `EnclosureLayout` | 表箱布局、槽位与阅读方向 | 下发只读 |
| `FieldVisit` | 本次到访、开始/暂停/结束与原因 | 本地工作区 |
| `StageRun` | 四阶段每阶段状态和结果 | 本地工作区 |
| `ScanObservation` | 条码/二维码/人工输入观察 | append-only |
| `LocationObservation` | 原始采样、质量和用途 | append-only |
| `Evidence` | 照片、标注、摘要和附件引用 | append-only |
| `Proposal` | 外勤提出的命题，不是权威更新 | append-only |
| `OutboxEvent` | 待回传领域事件 | append-only |
| `SyncReceipt` | 办公端签名 ACK | append-only |

任务包对象与本地采集对象分区存储。App 不能在任务表上直接写“新坐标”或“新表号”，必须创建 Observation/Proposal/Event。

### 16.3 页面与导航

```text
设备激活/解锁
  └─ 包与同步中心
      ├─ 任务列表
      │   └─ 任务准备
      │       ├─ S1 找到用电点/入口
      │       ├─ S2 找到表箱
      │       ├─ S3 找到槽位
      │       └─ S4 核验当前电表
      ├─ 异常处理
      ├─ 证据复核
      └─ 设备诊断
```

采集流程使用嵌套路由或受控流程控制器；系统返回键只能回到安全的上一步，不能绕过必填证据策略。每一步自动保存草稿，进程被杀后恢复到最近一次已提交的本地事件。

### 16.4 包与同步中心

展示：

- 可导入的任务包及安全校验结果；
- 当前有效任务包、任务数、到期时间和数据水印；
- 待回传事件/附件数量与预计包体；
- 已导出但未 ACK 的回传批次；
- 可导入 ACK 和可清理数据；
- 存储空间、密钥、权限、相机、扫码、位置和时钟诊断。

文件模式通过 Android Storage Access Framework 让用户选择受控包文件和导出目录；App 不申请全盘存储权限，不扫描相册或下载目录。

### 16.5 任务列表与准备页

任务列表按建议执行顺序分组，显示最少字段：任务号、匿名目标、区域/入口摘要、状态、到期时间、预计难度和离线资料是否完整。支持表号后四位、任务号、地址片段和已授权地标检索。

准备页包括：

- 目标类型与本次必须确认的命题；
- 最近可导航入口、合法底图或文字路线；
- 预计表箱和槽位摘要；
- 现场风险、门禁/联系人访问权限与查看审计；
- 当前定位/相机/扫码权限状态；
- “开始到访”按钮。

开始到访写入自动时间。暂停时选择原因，如等待用户、门禁、安全处置、用餐/交通或其他；这些时间从纯查找耗时中分离。

### 16.6 S1：找到用电点或入口

页面信息优先级：入口照片/外观 → 地标与门牌 → 微路径起点 → 导航点 → 掩码联系方式。操作：

- `已到达入口`：记录到达时间和可选前台位置样本；
- `入口已变化`：拍入口照片、采导航点、填写结构化变化；
- `地址存在但无法进入`：选择门禁、无人、危险、施工等原因；
- `疑似错误地点`：进入异常流程，不能强行继续确认目标表；
- `需要联系`：按权限短时显示联系方式并写查看审计。

入口确认不等于表箱确认，更不等于目标电表确认。

### 16.7 S2：找到表箱

App 展示 Top-N 候选，而不是只给一个“系统认定表箱”。每个候选包含：匿名编号、相对方位、层高/走廊、外观、参考照片、标签尾号、与入口的路线步骤和最近确认时间。

候选状态：

- `UNSEEN`：尚未检查；
- `MATCHED`：标签或外观支持目标候选；
- `NOT_MATCHED`：已查看但身份不符；
- `ACCESS_BLOCKED`：存在但无法打开/接近，不能当作“不存在”；
- `MISSING`：经检查未发现，需说明范围；
- `NEW_CANDIDATE`：发现未建档表箱，需按策略采集。

优先扫码表箱标签；无码时按外观和位置选择，并要求人工可读编号或异常原因。若发现新表箱，App 创建 Claim，不能在本地直接加入权威表箱目录。

### 16.8 微路径执行

`MicroRoute` 表达为步骤图，而非长文本：

```text
入口锚点 → 进入第 2 巷 → 右转约 12 米
→ 蓝色铁门内左侧 → 上二楼 → 走廊尽头表箱
```

每个 RouteStep 支持方向、距离区间、地标、楼层变化、局部照片、有效期和“地标已失效”反馈。页面一次突出当前步骤，可前后切换并全览；无地图也能执行。

外勤可提出结构化修改：改方向、改距离、地标失效、新增步骤或照片标注。修改生成 Route Claim，审核前不覆盖原路线。

### 16.9 S3：找到槽位

App 根据布局类型渲染：

- `GRID`：突出目标行列、阅读方向和邻位尾号；
- `LINEAR`：显示第 N 位及起算方向；
- `FREEFORM`：在表箱参考图上突出热点区域。

槽位操作结果：已定位目标槽、布局正确但目标槽为空、布局已变化、无固定槽位、无法开箱、目标可能在其他表箱。

为防止同址多表混淆，可展示相邻槽位的掩码资产号或匿名标记，但不展示其他用户姓名、电话或完整户号。

### 16.10 S4：核验当前电表

优先顺序：扫描电表条码/二维码 → 识读人工可读资产号 → 按异常策略记录无法读取。扫描结果独立判断两件事：

1. 扫到的设备是谁；
2. 它是否是任务所指的**当前安装设备**。

| 扫描情况 | 身份结论 | 当前安装结论 | App 动作 |
|---|---|---|---|
| 与目标设备和当前安装均匹配 | 支持 | 支持 | 按策略完成证据 |
| 匹配设备，但任务关系已过期 | 支持 | 不支持 | 提示可能换表，采集新旧关系证据 |
| 扫到同槽不同表 | 识别到其他设备 | 冲突 | 记录实际表号与槽位，需审核 |
| 扫到目标表但位于其他箱/槽 | 支持 | 冲突 | 记录实际安装位置，需二审 |
| 标签无法读取 | 未确认 | 未确认 | 人工录入并拍可读铭牌或选原因 |
| 发现多块可能目标 | 部分支持 | 未确认 | 保留候选，禁止强制选择“正确” |

最终声明包括：`FOUND_AND_MATCHED`、`FOUND_RELATION_CONFLICT`、`FOUND_IDENTITY_CONFLICT`、`NOT_FOUND_AFTER_SEARCH`、`ACCESS_BLOCKED`、`UNSAFE_TO_PROCEED`、`INSUFFICIENT_EVIDENCE`。

### 16.11 反向扫码模式

现场人员可能先碰到一块表，再问“它属于哪个任务/位置”。扫描后本地匹配：

- 当前任务目标；
- 当前包中其他任务目标；
- 同表箱匿名锚点；
- 已知历史设备；
- 完全未知设备。

若命中其他有效任务，App 可跳转对应任务，但不得自动把扫描观察复制到两个任务；需要通过同一 Observation 的显式引用关联。未知设备只创建“发现未知资产”主张，不能展示超出当前包范围的任何用户资料。

### 16.12 位置采样

位置仅在用户主动执行“采入口点”或“采表箱点”时前台采集，不做持续轨迹和后台定位。推荐 10–15 秒窗口多样本，记录：

- provider；
- 原始经纬度与原始 CRS；
- `horizontal_accuracy_m`、fix age、样本数；
- 设备时间、单调时间和采集时长；
- mock-location 可用信号；
- `PositionRole`；
- 质量等级 `USABLE/LOW_QUALITY/UNUSABLE`；
- 聚合算法与版本。

聚合可先采用去异常后的中位数或稳健中心，但保留原始样本。`accuracy=6.5m` 只代表平台估计，不是实际误差保证。室内无信号时允许“位置不可用 + 微路径/照片/槽位证据”正常完成。

地图坐标转换集中在共享 `geo_contract`，保存原始 CRS、目标 CRS 和转换版本。禁止在页面代码中自行加偏移。

### 16.13 照片与附件

照片类型至少包括入口、路线地标、表箱外观、箱内全景、槽位局部、表铭牌、异常现场。默认通过 App 相机现场拍摄；如将来允许相册导入，必须标 `IMPORTED_MEDIA` 且证据完整性等级低于现场拍摄。

采集流程：

1. 检查策略是否需要及最小范围提示；
2. App 相机拍摄；
3. 原图写入应用私有加密目录；
4. 计算协议指定的内容摘要、感知哈希、尺寸和采集会话；
5. 检测模糊、过暗、强反光、重复图并提示重拍；
6. 生成脱敏预览和可选箭头/框标注；
7. 写 Evidence 元数据和 Outbox 事件。

不得把照片写入系统相册。EXIF 只作为不可信输入，不作为拍摄地点证明。若画面包含人脸、车牌或居民室内，应提供重拍提示和受控遮挡；普通审核人优先查看脱敏预览，原图访问单独审计。

### 16.14 异常分流

所有异常采用结构化原因码 + 可选短备注，常用分支：

- 地址不存在/入口变化；
- 门禁、无人、现场危险、施工或天气；
- 表箱不存在、无法打开、标签损坏；
- 槽位布局变化、无固定槽位、目标槽为空；
- 换表、移表、跨箱、同号/重复标签；
- 条码损坏、扫描权限/相机故障；
- GPS 不可用或低质量；
- 包过期、任务撤销、设备时间异常；
- 存储不足、电量过低、App 被系统中断。

`NOT_FOUND_AFTER_SEARCH` 必须记录已检查的候选/范围和停止原因；“没找到”不能等同于“资产不存在”。

### 16.15 证据复核与完成

完成页按命题展示证据覆盖，而不是只列文件：

| 命题 | 当前结论 | 支持证据 | 缺口/冲突 |
|---|---|---|---|
| 已到正确入口 | 支持/未知/冲突 | 入口结果、位置、照片 | 低精度、地标失效 |
| 已找到正确表箱 | 支持/未知/冲突 | 表箱扫码、外观、路线 | 标签不符 |
| 已找到目标槽位 | 支持/未知/冲突 | 布局、槽位观察 | 布局已变化 |
| 已识别设备 | 支持/未知/冲突 | 电表扫码、铭牌照片 | 条码不可读 |
| 当前安装关系正确 | 支持/未知/冲突 | 四阶段组合证据 | 任务基线过期 |

App 校验下发的证据策略，允许“无法满足但给出受控原因”完成，不能诱导外勤伪造照片或随便点选。完成只表示外勤提交，后台任务仍需导入和审核。

### 16.16 本地状态、数据库与 Outbox

Drift/SQLite 分三类表：

1. `task_*`：经验证任务包的只读投影；
2. `workspace_*`：当前到访和未提交草稿；
3. `event_*`、`attachment_*`、`outbox_*`、`receipt_*`：append-only 同步事实。

写入一次业务动作时，在同一事务中：更新草稿投影、追加领域事件、增加附件引用和写 Outbox。导出成功只把事件标记为 `EXPORTED`；收到有效 ACK 后才标 `ACKNOWLEDGED`。

数据库、附件、包缓存均在应用私有存储并加密；禁用系统自动备份或明确排除敏感目录。卸载导致数据删除属于可接受策略前，必须有“尚未 ACK 数据”醒目警告和受控交接流程。

### 16.17 任务包原子导入

```text
SAF 选包 → 复制至私有隔离区 → 验证收件设备/签名/哈希
→ 流式解密 → Schema/能力/版本/空间检查 → staging 数据库
→ 冲突与任务版本检查 → 单事务激活 → 写导入审计
```

导入中断时保留可识别的 staging 作业并在下次启动清理或恢复；任何失败都不能让半个包出现在任务列表。新包与本地未 ACK 证据冲突时不得覆盖，需显示“旧任务证据待回传”。

### 16.18 同步传输抽象

```dart
abstract interface class SyncTransport {
  Future<ImportResult> importTaskPackage();
  Future<ExportResult> exportReturnPackage(ReturnBatch batch);
  Future<AckImportResult> importAcknowledgement();
}

final class FilePackageTransport implements SyncTransport { /* SAF */ }
final class SecureApiTransport implements SyncTransport { /* 二期网关 */ }
```

业务用例只认识 `SyncTransport`，但两种传输不是运行时随意混用的“选项”。项目在 M0 冻结唯一 MVP 通道，并形成对应审计和运维流程。

API 模式需要分块/断点上传、服务端幂等、证书固定或组织批准的信任策略、前后台限制和重试退避。文件模式需要受控交付、介质登记和 ACK 回带。

### 16.19 平台能力抽象

建议接口：

```dart
abstract interface class ScannerPort {
  Stream<ScanCandidate> get candidates;
  Future<void> start(ScanPurpose purpose);
  Future<void> stop();
}

abstract interface class ForegroundLocationPort {
  Future<LocationSessionResult> sample(LocationRequest request);
}

abstract interface class SecureCameraPort {
  Future<CapturedMedia> capture(CapturePolicy policy);
}

abstract interface class SecureKeyPort {
  Future<Signature> sign(Uint8List canonicalMessage);
  Future<Uint8List> unwrapKey(WrappedKey key);
}
```

平台插件可能变更频繁，因此通过 interface package 隔离。若第三方插件不能满足私有存储、生命周期、前台采样或受管设备要求，使用 Pigeon 编写窄桥接；不要让 `BuildContext`、插件对象或平台异常进入领域层。

### 16.20 Android 权限与系统适配

MVP 最小权限：

- `CAMERA`：扫码和现场拍照；
- 前台精确/近似位置：仅主动采点；
- 网络权限：仅网关模式需要；
- 不申请后台位置；
- 不申请 `MANAGE_EXTERNAL_STORAGE`；
- 文件导入/导出通过 SAF URI 授权；
- 不依赖读取相册权限；
- 不把 Google Play Services 作为不可替代依赖。

权限拒绝时 App 应说明影响并允许进入不依赖该能力的分支。例如 GPS 被拒绝仍可用微路径和现场异常完成；相机被拒绝且策略要求扫码/照片时只能保存草稿或提交受控异常，不能崩溃。

需用真实目标设备验证：Android 版本、CPU/内存、相机对焦、条码在低光/反光条件表现、GNSS、Keystore、SAF、厂商后台限制、无 Google Play、工作资料空间、MDM 策略和共享设备换班。

### 16.21 生命周期与容错

- 相机/扫码页面进入后台立即停流并保存草稿；
- App 被杀后，从本地事务一致状态恢复，不重放已完成副作用；
- 低存储在拍照前预警，达到硬阈值禁止继续生成大附件；
- 低电量仅提示，不丢失已采集事件；
- 包导入、照片写入和回传导出使用临时文件 + fsync/关闭 + 原子重命名；
- 崩溃报告去敏，只包含错误码、版本、设备能力和 correlation ID；
- 全局错误页提供重试、返回任务、导出诊断三种安全动作。

### 16.22 可用性要求

- 户外高亮主题、大字号、高对比状态，不只靠颜色区分；
- 高频主操作位于单手可触区域，按钮最小触控尺寸符合平台指南；
- 戴手套、湿手、强光、夜间、窄巷和金属箱反光纳入走查；
- 每页只突出当前阶段的 1–2 个主动作；
- 避免长文本输入，优先结构化选项、语音转文字可列为二期；
- 表号匹配同时提供声音/震动/视觉反馈，并可在设置中关闭；
- 重要冲突明确写“扫描到 A，任务目标为 B”，不能只显示红色错误。

### 16.23 App 性能与容量目标

| 场景 | 目标 |
|---|---:|
| 冷启动至任务列表 | ≤ 3 秒 |
| 任务列表本地查询 P95 | ≤ 300 ms |
| 打开任务首屏 P95 | ≤ 500 ms |
| 扫码候选反馈 | 稳定识别后 ≤ 300 ms |
| 页面草稿落盘 | 用户动作后 ≤ 200 ms |
| 任务包导入 | 200 MB 包可流式处理，内存峰值受控 |
| 崩溃/强杀恢复 | 已提交动作不丢，最近草稿可恢复 |

容量预算在试点数据摸底后冻结：单任务参考照片数、现场照片上限、分辨率、压缩质量、单附件/任务/包上限、离线天数、最小剩余空间和 ACK 后保留期。

### 16.24 App 分期

MVP：任务包导入、任务列表、四阶段找表、表箱/电表扫码、App 相机、前台 GPS、异常、证据复核、加密回传、ACK 和诊断。

二期候选：合法离线底图、照片箭头标注、语音转结构化路线、OCR 候选、图片质量/重复辅助、API 网关断点同步。

仅经真实设备验证后考虑 BLE 接近提示。无人机、自动判责、持续人员轨迹和以 RSSI 证明坐标不进入当前范围。

---

## 17. 隐私、数据最小化与留存

### 17.1 数据分级

| 级别 | 示例 | 默认控制 |
|---|---|---|
| L1 公开/低敏 | 产品版本、字典版本、匿名统计 | 普通授权可见 |
| L2 内部 | 台区、匿名表箱 ID、问题标签 | 按组织和任务范围 |
| L3 敏感业务 | 完整表号、精确位置、现场照片、历史备注 | 任务级下发、加密、查看审计 |
| L4 高敏个人 | 姓名、电话、完整户号、居民室内影像 | 明确目的、最小下发、短时查看、严格留存 |

最终分级以单位制度和适用法律为准；系统字段必须在 Schema 中带 `data_classification` 或由版本化字段目录映射，不能只在文档里口头约定。

### 17.2 角色—任务—字段下发矩阵

任务包生成时同时满足三项才可下发：角色有权、任务确有需要、字段属于该任务模板。

示例：

| 字段 | 普通找表任务 | 联系用户任务 | 同箱相邻锚点 |
|---|---:|---:|---:|
| 匿名用电点 ID | 是 | 是 | 是 |
| 完整户号 | 否 | 按需掩码 | 否 |
| 姓名 | 否 | 经审批按需 | 否 |
| 电话 | 默认否 | 短时解锁查看 | 否 |
| 完整表号 | 目标可见 | 目标可见 | 否，保留尾号/随机锚点 |
| 精确入口/表箱位置 | 是 | 是 | 仅完成路线所需 |
| 历史原始备注 | 否 | 否 | 否 |
| 脱敏结构化摘要 | 是 | 是 | 最小化 |

历史工单 `source_raw` 进入隔离和短期留存区，只提取完成任务所需的结构化摘要；默认不进入任务包。

### 17.3 照片最小化

- 拍摄前提示照片目的和建议构图；
- 尽量只拍入口、表箱、槽位和铭牌，不拍居民生活区域；
- 人脸、车牌、门牌与室内细节超出目的时提示重拍或遮挡；
- 原图与脱敏预览分离授权；
- 图片下载、导出、截图和完整查看分别记审计；
- 不用照片做考勤、轨迹或绩效监控的二次用途，除非重新完成合法性和必要性评估。

### 17.4 留存策略

每类数据需配置 `retention_policy_id`，至少定义：业务目的、起算点、App/PC/备份各自期限、是否冻结、清理方式、审批人和法律保留例外。

建议在 M0 明确下列期限，而不是由开发自行填写：

- 未导入/失败任务包；
- App 已 ACK 事件和附件；
- PC 隔离包与拒绝样本；
- 原始照片与脱敏预览；
- 来源原始文件和 `source_raw`；
- 已 supersede 的 Claim；
- 审计日志与敏感查看日志；
- 数据库/附件备份；
- 离职、遗失或报废设备上的本地数据。

清理作业产生不可逆清除证明摘要，但证明中不保留被删敏感内容。备份过期同样要清理，不能只删在线库。

### 17.5 共享设备与设备遗失

共享设备换班流程：回传并取得 ACK → 清理上班任务 → 退出/锁定 → 新人员重新认证和领取包。禁止多个外勤共用同一长期账号。

设备遗失后：暂停设备和人员绑定、停止生成新包、登记未 ACK 包范围、在设备重连时执行擦除/撤销、分析可能暴露字段并走事件响应。由于设备可能完全离线，风险处置不能只依赖“远程擦除成功”。

---

## 18. 中心服务模式与 API 预留

### 18.1 何时启用中心服务

满足任一条件就不再使用严格单机模式：

- 两名及以上办公人员并发派工或审核；
- 多个区局需要统一画像和设备目录；
- 需要移动安全网关在线/间歇同步；
- 要求集中身份、权限、审计、备份和高可用；
- 数据量或后台作业超过单机可接受范围。

Flutter PC 和 App 保持客户端；中心服务负责权威任务、事件接收、审核并发、投影和包生成。中心服务实现语言不由本 Flutter 文档绑定，但必须实现相同协议与领域约束。

### 18.2 逻辑服务

| 服务边界 | 职责 |
|---|---|
| Identity & Device | 账号、角色、组织、设备、证书、撤销 |
| Snapshot Ingestion | 来源快照、映射、staging、质量报告 |
| Profile | 时态实体、安装关系、Claim 与读模型 |
| Task | 问题池、任务、指派、证据策略、状态机 |
| Package | 安全包、密钥封装、导出/下载登记 |
| Field Sync | 事件/附件接收、幂等、ACK、冲突标记 |
| Review | 审核、二审、乐观锁、发布 |
| Writeback | 字段级建议、导出/API、对账 |
| Audit & Metrics | 审计、可观测性、试点指标 |

MVP 可以模块化单体部署，逻辑边界不等于一开始拆成微服务。优先保证事务一致性、可运维和协议清晰。

### 18.3 API 约定

在线同步可采用下列资源语义：

```text
POST   /v1/devices/activate
GET    /v1/task-packages/{packageId}
POST   /v1/return-sessions
PUT    /v1/return-sessions/{sessionId}/chunks/{index}
POST   /v1/return-sessions/{sessionId}/complete
GET    /v1/return-sessions/{sessionId}/ack
GET    /v1/tasks/{taskId}
POST   /v1/reviews/{claimId}/decisions
POST   /v1/writeback-batches
```

约束：

- `Idempotency-Key` 用于创建会话、完成上传和审核命令；
- 使用 ETag/`If-Match` 或显式 `revision` 做乐观并发；
- 错误体包含稳定 `code`、用户安全消息、`correlation_id` 和可重试标志；
- 分块上传先登记总摘要，完成时服务端复核全部块与整体哈希；
- API 返回 UTC 时间、显式分页游标、稳定排序；
- 列表接口不给出无范围的全量导出；
- 附件 URL 短时有效并与调用者、用途和对象绑定。

示例错误：

```json
{
  "code": "TASK_ASSIGNMENT_STALE",
  "message": "任务已被重新指派，当前证据将进入人工审核。",
  "correlation_id": "01J...",
  "retryable": false,
  "details": {"expected_epoch": 4, "received_epoch": 3}
}
```

`details` 不得包含调用者无权看到的当前执行人或个人信息。

### 18.4 服务端数据原则

- 原始事件不可变；纠错通过新事件或 supersede Claim；
- 画像、问题池、任务摘要和统计均为可重建投影；
- 事件接收与幂等记录同事务提交；
- 附件写入对象存储后，元数据提交前验证哈希与加密状态；
- 数据库使用行版本或等价 MVCC 控制审核并发；
- 读写分离、缓存和搜索索引不得改变权威写模型语义；
- 跨服务一致性若无法单事务，采用 Outbox/Inbox 和可审计补偿。

### 18.5 版本与兼容

需要独立管理：

| 版本 | 控制内容 | 兼容原则 |
|---|---|---|
| App/PC 版本 | 客户端实现 | 锁定构建与升级通道 |
| `protocol_version` | 包/API 业务语义 | 主版本破坏兼容，次版本只增可忽略字段 |
| `schema_version` | 记录结构 | 解析器按类型和版本注册 |
| `container_version` | 安全封装 | 与业务 Schema 解耦 |
| `rule_set_version` | 问题识别/评分 | 保存特征快照，可复算 |
| `evidence_policy_version` | App 必采/条件采 | 任务版本固定 |
| `layout_revision` | 表箱布局 | 历史证据不迁移覆盖 |
| `profile_revision` | 当前画像投影 | 乐观锁与冲突判断 |

兼容测试必须覆盖：旧 App + 新包、新 App + 旧包、未知可选字段、未知必需能力、未知枚举、重复导入、部分坏附件和主版本不支持。

---

## 19. 可观测性、错误与运维

### 19.1 结构化错误模型

错误分为：

- `USER_ACTION_REQUIRED`：权限关闭、选错文件、证据缺失；
- `DATA_INVALID`：Schema、来源键、CRS、关系约束失败；
- `SECURITY_REJECTED`：签名、收件人、密钥、路径或资源上限异常；
- `CONFLICT`：旧版本、并发审核、重复指派；
- `TRANSIENT_IO`：介质断开、网络、磁盘暂时失败；
- `RESOURCE_EXHAUSTED`：存储、内存、图片/包上限；
- `PLATFORM_UNAVAILABLE`：Keystore、相机、扫码、定位能力不可用；
- `INTERNAL`：未预期异常。

领域错误使用稳定码，UI 文案可以本地化。任何“未知错误”页面都显示 correlation ID 和安全恢复动作。

### 19.2 日志

日志字段：时间、级别、组件、事件码、correlation ID、任务/包的不可逆短摘要、版本、耗时、结果。禁止记录姓名、电话、完整户号、完整地址、精确经纬度、照片路径、密钥、Token、包明文或任意源数据整行。

开发调试日志和正式审计日志分离；正式环境默认不开放 verbose。用户导出诊断前生成预览摘要，诊断包再次加密给指定运维收件人。

### 19.3 指标

技术指标：

- 包生成/导入成功率、耗时和失败码；
- 事件积压、ACK 延迟、重复率、冲突率；
- 后台作业队列、重试、取消和失败；
- App 崩溃/ANR、启动、页面响应、草稿恢复；
- 数据库大小、附件大小、磁盘余量和备份新鲜度；
- API 请求 P50/P95/P99、错误率和分块重传率；
- 密钥/证书到期和设备失联。

业务指标见第 21 章。技术指标不得混入个人查找速度排行榜。

### 19.4 备份与恢复

单机模式：在一致性点备份 SQLite、附件清单、加密附件、配置版本和密钥封装信息；不直接复制正在写入的数据库文件。恢复演练验证数据库、附件引用、投影重建、搜索/空间索引和包审计一致。

中心模式：定义 RPO/RTO、数据库时间点恢复、对象存储版本/保留、密钥备份与灾难恢复。备份密钥与数据权限分离，定期执行不依赖生产主机的恢复演练。

### 19.5 发布与升级

- Flutter/Dart SDK 使用项目启动时批准的 stable 精确版本，并提交锁文件；
- 第三方包逐个评估许可证、维护性、平台支持和安全记录；
- PC/App 构建使用可复现流水线、签名制品和 SBOM；
- 数据库 migration、协议兼容和回滚均为发布门；
- App 强制最低版本通过任务包 `min_app_version` 控制，但需预留旧包回传；
- 灰度顺序：开发测试设备 → 内部验收设备 → 小批试点 → 全试点；
- 回滚不得删除新版本已采事件，必要时切只读/只回传模式。

---

## 20. 测试与验收设计

### 20.1 测试分层

| 层级 | 对象 | 重点 |
|---|---|---|
| 单元测试 | 值对象、状态机、规则、坐标转换、策略解析 | 边界、不变量、错误码 |
| 属性/模糊测试 | 包解析、Schema、路径、压缩和 JSONL | 任意输入不崩溃、不越界 |
| Repository 测试 | Drift/SQLite、事务、migration、索引 | 原子性、幂等、恢复 |
| Widget 测试 | 高频页面和权限/异常状态 | 交互、可访问性、草稿 |
| Golden 测试 | PC DPI、App 字号、强光主题 | 稳定布局，不替代交互测试 |
| 集成测试 | 相机、扫码、位置、SAF、Keystore、桌面文件 | 真机/真系统能力 |
| 契约测试 | PC—App—服务端协议 | 版本、签名、兼容、错误 |
| E2E | 快照至回写建议全链路 | 审计、角色、失败恢复 |
| 性能/耐久 | 大数据、大包、长离线、低存储 | 内存、耗时、泄漏、续传 |
| 安全测试 | 权限、包、密钥、隐私、日志 | 篡改、越权、泄露、重放 |
| 现场可用性 | 真实村、设备和外勤人员 | 找得到、少误导、可恢复 |

### 20.2 领域不变量测试

至少覆盖：

- 同一设备不能存在时间重叠的两个 `ACTIVE` 安装关系；
- 同一固定槽位在同一时间不能被两个安装关系占用；
- `valid_from < valid_to`，开放结束时间使用显式空值；
- 画像只由已接受 Claim/正式来源事实投影；
- 扫码身份匹配不自动让空间/当前安装结论通过；
- `TaskCompleted` 不自动变更后台权威状态；
- 旧 assignment epoch 只能生成 stale 证据；
- 重复 event_id 不重复创建 Claim、附件引用或统计；
- supersede 保留历史链且不能形成环；
- 未知 CRS 的坐标不能参与距离排序或地图偏移转换。

推荐对状态机和时态区间做属性测试，随机生成事件序列验证不变量。

### 20.3 协议金样与兼容矩阵

仓库维护不含真实个人数据的 golden fixtures：

- 最小有效任务包、回传包、ACK；
- 各支持的 minor 版本；
- 空任务、最大边界、Unicode/NFC、时区边界；
- 未知可选字段、未知枚举、缺少必需能力；
- 错误收件设备、过期、撤销、时钟回拨；
- 签名错、密文错、哈希错、附件缺失/重复；
- 路径穿越、绝对路径、符号链接、重复文件名；
- 压缩炸弹、超长 JSON 行、巨型图片像素、伪 MIME；
- 中途断电、介质拔出、重复导入、导入一半；
- 旧任务回传、新画像冲突和旧 ACK。

PC、App 和中心服务分别运行同一组 fixtures；任何一方升级都要通过交叉版本矩阵。

### 20.4 PC 测试矩阵

- 10 万/50 万/100 万来源记录，不同重复与脏数据比例；
- 复杂字段映射、编码、日期、科学计数法表号、前导零；
- 全量、增量、更正、tombstone、事务回滚；
- 1 万以上问题列表的虚拟滚动、排序和批量选择；
- 10 万空间点视口/聚类和 CRS 转换；
- 两次并发审核、画像 revision 变化、部分通过与二审；
- 1 GB 包生成、取消、恢复、磁盘满和受控介质拔出；
- Windows DPI 100/125/150/200%、中文输入法、多显示器；
- 如适用，UOS/麒麟目标架构和离线安装；
- 备份、升级 migration、失败回滚和恢复演练。

### 20.5 App 真机矩阵

至少选择低、中、高三档目标机型，并覆盖实际受管设备：

- 支持范围内最低/最高 Android 版本；
- 无 Google Play Services；
- 工作资料/MDM、共享设备、锁屏与换班；
- 日光、夜间、反光表牌、污损码、小码、倾斜码；
- 室外 GNSS、窄巷多路径、室内无定位、模拟位置开关；
- 相机/位置拒绝、仅近似位置、权限使用中被撤销；
- SAF 不同文件提供者、URI 权限失效、介质拔出；
- 低电、低存储、飞行模式、时钟回拨、重启；
- 拍照/扫码时切后台、系统杀进程、崩溃后恢复；
- 200 MB 包、数百附件、连续多天离线、重复导出和 ACK；
- 字体放大、色觉辅助、戴手套和单手操作。

### 20.6 端到端关键场景

1. 正常：导入快照 → 生成任务 → 四阶段匹配 → 回传 → 审核 → 发布；
2. 换表：找到槽位但扫描新表 → 关系冲突 → 二审 → 新安装关系；
3. 移箱：目标表身份正确但表箱变化 → 路线/箱/槽多 Claim；
4. 无 GPS：室内按路线和槽位完成，位置维度保持未知而非失败；
5. 门禁：入口正确但无法接近表箱 → 可审计失败，不误删资产；
6. 任务重派：旧设备离线采集后回传 → stale 保存，不覆盖新画像；
7. 重复包：同一回传多次导入 → 一个业务结果，多次导入审计；
8. 并发审核：两人审核同一 Claim → 第二人必须重载；
9. 坏包：签名或附件异常 → 隔离，无部分入库；
10. ACK 丢失：App 重发同一事件 → 服务端去重并再次 ACK；
11. 设备遗失：停发新包、登记暴露范围、替换设备继续任务；
12. 快照变化：现场基于旧画像回传 → 三方差异合并。

### 20.7 安全与隐私验收

- 静态检查密钥、Token、调试证书和真实数据不得进入仓库；
- App 数据目录、数据库、附件和包均为加密状态；
- 非本设备包不可导入，篡改后明确拒绝；
- 过期/撤销/旧版本按设计降级，不绕过状态机；
- 角色越权在用例层被拒绝，即使直接构造路由或 API；
- 日志、崩溃、诊断包、截图和导出抽样不含禁止字段；
- 照片原图、预览、下载和删除权限符合矩阵；
- 包解析安全用例和资源上限全部通过；
- 密钥轮换、失效、设备换绑和恢复演练通过；
- 外勤无法审核自己的证据，二审条件不能由前端绕过。

### 20.8 现场可用性验收

在开发前先让 3–5 名真实外勤人员用低保真原型走通典型场景；每轮记录误解点、返回次数、需要口头解释的字段和单手操作问题。

试点发布前，以 5–10 个不同难度的真实位置做影子演练，至少覆盖无门牌、同址多户、楼层/巷道、多个表箱、室内无 GPS、标签损坏和换表。发现流程会诱导错误确认时，应修改领域/交互而不是仅增加培训材料。

---

## 21. 试点指标与效果评估

### 21.1 指标口径

系统要证明的是“更快且更准确地找到当前目标”，不是让外勤更快点击完成。核心指标分四类：

| 类型 | 指标 | 建议口径 |
|---|---|---|
| 效率 | 纯查找时长 | `找到/停止时间 - 开始找表时间 - 等待/门禁/安全暂停` |
| 效率 | 一次到访完成率 | 无需再次到现场即可形成可审核结论的任务占比 |
| 质量 | 错表/错箱确认率 | 审核或复查发现身份/安装关系错误的比例 |
| 质量 | 证据一次通过率 | 无需补采即可审核的任务比例 |
| 协同 | 每百任务内勤协助次数 | 外勤主动求助且与找表相关的次数 |
| 协同 | 重复到访率 | 同一目标在观察窗口内因资料/证据不足再次到访 |
| 数据 | 四阶段画像完整率 | 入口、路线、表箱、槽位、当前安装分别统计 |
| 数据 | 数据新鲜度 | 自最近现场/权威确认以来的时间分布 |
| 系统 | 包/回传/ACK 成功率 | 按首次成功与最终成功分别统计 |

查找时长报告中位数、P75、P90，不只报告平均值；按任务类型、区域难度、新旧人员、首次/复访、是否有成熟画像分层。

### 21.2 基线设计

在 App 正式辅助前，用相同的开始/暂停/找到口径采集基线。可选方法：

1. 同区域前后对比，并控制任务难度和人员构成；
2. 同期匹配对照，把相似台区/任务分为辅助组与原流程组；
3. 同一外勤人员交叉执行，减少个人熟悉度偏差。

20–50 个真实任务足以暴露产品和流程问题，但通常不足以稳定证明“缩短 20%–30%”的统计效果。若该比例是正式考核目标，应在看到基线方差和任务分层后再计算样本量与观察周期。

### 21.3 事件埋点

自动记录：任务打开、开始到访、每阶段开始/完成、暂停/恢复、找到、停止、联系协助、扫码结果、异常、完成、导出、ACK。人工只选择无法自动判断的暂停原因和结果原因。

埋点用于流程改善和试点评估，不生成个人速度排名；精确轨迹不进入 MVP。

### 21.4 试点成功门槛

在 M0 由业务负责人冻结，建议至少包含：

- P0 安全/数据错误为 0：错收件人包、未加密敏感数据、重复导入覆盖、证据丢失；
- 关键 E2E 场景通过率 100%；
- 包首次导入和回传最终成功率达到批准门槛；
- 证据一次通过率、错表率、重复到访率相对基线不恶化并达到目标；
- 查找时长按预先约定分层达到目标或得到可解释结论；
- 真实外勤关键流程无需开发人员现场指导；
- 备份恢复、设备遗失和旧任务回传演练通过。

---

## 22. 研发里程碑与交付物

里程碑采用“退出条件”而非仅按日期推进。

### M0：决策冻结与现场摸底

交付：

- 第 24 章决策表全部关闭或有批准的临时假设；
- 真实来源字段样本、数据量、脏数据和坐标系报告；
- 目标 PC/Android 硬件与系统矩阵；
- 唯一同步拓扑和安全/隐私评审记录；
- 四阶段找表低保真原型与外勤走查结果；
- KPI 基线采集方案和试点样本框。

退出条件：治理主对象、换表/移箱历史、同步通道、设备管理、字段下发和审核责任已明确。未退出前不冻结数据库表和正式包格式。

### M1：共享领域与协议骨架

交付：

- Dart monorepo、CI、代码规范和依赖治理；
- ID/值对象、时态安装、位置、Claim、任务状态机；
- Task/Return/ACK Schema V1 与 golden fixtures；
- `CryptoProvider`、`SyncTransport`、平台能力接口；
- 两端独立 SQLite migration 基线和测试数据工厂；
- 版本兼容与解析安全测试。

退出条件：PC 和 App 分别能读取同一最小任务 fixture、App 生成回传、PC 幂等导入并生成 ACK。

### M2：PC 数据接入与治理基础

交付：

- 快照导入、字段映射、质量报告和原子回滚；
- 表位画像、来源对照、关系时间线；
- 固定版本问题规则与问题池；
- 表箱/槽位布局编辑；
- 单机备份恢复和后台作业框架。

退出条件：真实脱敏数据可完整导入，所有拒绝/隔离记录可解释，画像不丢来源和有效时间。

### M3：App 离线找表闭环

交付：

- 设备激活、任务包导入、任务/准备页；
- 四阶段查找、微路径、Top-N 表箱、槽位布局；
- 表箱/电表扫码、相机、前台位置采样；
- 异常、草稿恢复、证据复核；
- Outbox、加密回传、ACK 和安全清理；
- 目标真机矩阵测试。

退出条件：飞行模式下可以从导入包到生成回传完整执行，强杀/低存储/权限拒绝不会丢已提交证据或产生错误确认。

### M4：PC 派工、回传与审核闭环

交付：

- 任务编排、证据策略、最小字段预览；
- 安全包生成与导出登记；
- 回传检疫、幂等、冲突和 ACK；
- Claim 审核、部分通过、补采、二审、乐观锁；
- 回写建议和审计。

退出条件：第 20.6 节关键 E2E 全部自动/人工验收通过，旧任务和并发审核不会覆盖当前画像。

### M5：试点硬化

交付：

- 性能、耐久、安全、隐私和恢复测试；
- Windows/国产桌面（如适用）与受管 Android 适配；
- 运维手册、设备遗失、介质摆渡、密钥轮换和升级回滚；
- 外勤/调度/审核培训材料；
- 试点指标看板与基线冻结。

退出条件：所有 P0 缺陷关闭，P1 有风险接受人；发布、回滚、恢复和应急演练完成。

### M6：现场试点与复盘

交付：

- 1 个城中村、1–3 个台区、2–5 台受管 Android 的受控试点；
- 每周问题清单、数据质量和业务指标；
- 错误确认/失败任务逐例复盘；
- 扩面、修订或停止的决策报告；
- 协议/领域/交互 V1.1 变更建议。

退出条件：达到第 21.4 节门槛，且扩面所需的中心服务、设备、人员和隐私治理成本可接受。

---

## 23. MVP 范围与需求追踪

### 23.1 硬边界

- 范围：1 个城中村、1–3 个台区；
- 任务：先做 20–50 个可用性/流程任务，再按 KPI 设计扩大评估样本；
- 办公端：若严格一人操作可单机，否则直接中心服务；
- 设备：2–5 台单位受管 Android；
- 同步：只选一个批准通道；
- 数据：单一标准快照链路，其他来源先适配为相同标准格式；
- 审核：人工审核，外勤不能自审；
- 输出：字段级回写建议，不直接写生产业务库。

### 23.2 MVP 必做

| 编号 | 能力 | PC | App | 验收关联 |
|---|---|---:|---:|---|
| FR-01 | 快照导入、来源/时态/质量报告 | 是 | 否 | M2 |
| FR-02 | 四阶段表位画像和问题池 | 是 | 只读任务摘要 | M2/M3 |
| FR-03 | 任务、唯一指派、证据策略 | 是 | 执行 | M4 |
| FR-04 | 收件设备绑定的加密签名任务包 | 生成 | 导入 | 协议/安全测试 |
| FR-05 | 微路径和 Top-N 表箱候选 | 编辑/下发 | 执行/反馈 | 现场测试 |
| FR-06 | 表箱/电表扫码与槽位确认 | 审核 | 采集 | E2E 1–4 |
| FR-07 | App 相机与前台多样本位置 | 审核 | 采集 | 真机测试 |
| FR-08 | 异常、草稿恢复和命题化证据 | 审核 | 采集 | E2E 2–6 |
| FR-09 | 加密回传、幂等导入和 ACK | 导入/签发 | 导出/接收 | E2E 7/10 |
| FR-10 | Claim 审核、二审和乐观锁 | 是 | 否 | E2E 8/12 |
| FR-11 | CSV/标准文件回写建议 | 是 | 否 | M4 |
| FR-12 | 试点指标与审计 | 是 | 事件采集 | M5/M6 |

### 23.3 MVP 明确不做

- 通用规则可视化编排器；
- 完整企业 GIS 或复杂空间编辑；
- 多种同步通道同时上线；
- iOS、Web 和小程序客户端；
- BLE 自动定位、无人机、持续轨迹；
- OCR/AI 自动确认或自动审核；
- 以照片/GPS 单独证明当前安装关系；
- 多人实时协同编辑；
- 直接自动写入营销/GIS/计量生产库；
- 以平均查找时长作为个人绩效排名。

### 23.4 需求变更门

新需求进入 MVP 前必须回答：

1. 是否直接改善四阶段找表或闭环安全？
2. 是否需要新增敏感字段、权限或留存？
3. 是否改变协议、领域不变量或同步拓扑？
4. 是否有真实现场样本证明必要？
5. 延后到试点后会产生不可逆成本吗？

若只是“未来可能有用”，进入 backlog，不在 MVP 预埋未验证复杂度。

---

## 24. 开发前必须关闭的决策清单

| # | 决策问题 | 影响 | 建议责任人 | 最晚关闭 |
|---:|---|---|---|---|
| 1 | 主治理对象是计量点、当前电表、安装关系还是表箱？ | ID、表结构、历史继承 | 业务+计量 | M0 |
| 2 | 换表、移表、并/拆箱的历史证据如何继承？ | 时态模型、审核 | 业务+资产 | M0 |
| 3 | 营销/GIS/计量各字段谁权威？冲突谁优先？ | 导入、Claim、回写 | 数据治理 | M0 |
| 4 | 实际坐标系、底图来源、许可和容许误差？ | 地图、转换、包体 | GIS+合规 | M0 |
| 5 | Android 型号、版本、MDM、共享/专人设备？ | 插件、密钥、测试 | 运维+安全 | M0 |
| 6 | 唯一批准的数据交换通道和最长离线时长？ | 包协议、运维、撤销 | 安全+运维 | M0 |
| 7 | 是否允许取消、重派、多人协查？晚到证据如何受理？ | 状态机、冲突 | 调度+审核 | M0 |
| 8 | 威胁目标只防误操作，还是防代拍/模拟定位/复制码？ | 设备与证据成本 | 安全+业务 | M0 |
| 9 | 外勤必须看哪些个人字段？照片/备注/日志保留多久？ | 隐私、包结构 | 合规+业务 | M0 |
| 10 | 谁审核谁，哪些命题二审，SLA 多久？ | 权限、页面、积压 | 业务负责人 | M0 |
| 11 | 办公端是严格单人还是多人并发？ | SQLite/中心服务 | 项目负责人 | M0 |
| 12 | 单包任务/照片/大小、离线天数和总数据量？ | 性能、容量 | 业务+技术 | M0 |
| 13 | PC 目标 OS、CPU 架构、安装/白名单/升级能力？ | Flutter Desktop 适配 | 桌面运维 | M0 |
| 14 | KPI 基线、分层、样本量和成功门槛？ | 试点评价 | 业务+数据分析 | M0 |
| 15 | 正式密码套件、证书/密钥管理与国密要求？ | 包互操作与合规 | 密码/安全负责人 | M1 前 |

这些不是“开发过程中再看看”的普通细节；其中任一项都可能改变数据库、协议、页面或部署形态。

---

## 25. 工程规范与官方参考

### 25.1 代码规范

- 开启严格静态分析，领域 package 禁止依赖 Flutter；
- 不在 Widget 中直接读写数据库、插件或网络；
- Use Case 输入/输出使用不可变类型，错误使用 sealed result；
- 所有跨端 DTO 显式版本化，禁止复用数据库 Row 作为协议对象；
- 时间、距离、坐标、置信度使用值对象，不用裸 `String/double` 传播；
- 公共枚举提供未知值处理；
- UI 文案、原因码和业务字典分离；
- 日志通过统一门面自动去敏；
- 关键状态机、协议和 migration 变更必须代码评审；
- 提交生成代码与锁文件，CI 校验未生成差异。

### 25.2 Flutter 与 Dart 官方资料

- [Flutter App Architecture Guide](https://docs.flutter.dev/app-architecture/guide)：推荐清晰的 UI/Data 分层、Repository、Service 与可测试架构；本设计在其基础上增加独立领域与应用层。
- [Flutter Offline-first Support](https://docs.flutter.dev/app-architecture/design-patterns/offline-first)：离线读写、同步状态和本地优先模式参考。
- [Flutter SQL Architecture](https://docs.flutter.dev/app-architecture/design-patterns/sql)：本地 SQL、Repository 与 UI 隔离参考。
- [Flutter Desktop Support](https://docs.flutter.dev/platform-integration/desktop)：Windows/Linux 桌面构建、插件和平台集成参考。
- [Flutter Platform Channels](https://docs.flutter.dev/platform-integration/platform-channels)：访问 Android/桌面原生能力；本项目优先使用类型安全封装。
- [Dart Pub Workspaces](https://dart.dev/tools/pub/workspaces)：双 App、多 package monorepo 管理参考。
- [Flutter Testing](https://docs.flutter.dev/testing)：单元、Widget 与集成测试体系参考。

### 25.3 Android 官方资料

- [App-specific storage](https://developer.android.com/training/data-storage/app-specific)：敏感数据库、照片和工作文件使用应用私有存储。
- [Storage Access Framework](https://developer.android.com/training/data-storage/shared/documents-files)：受控选择任务包和导出回传文件，不申请全盘存储权限。
- [Android Keystore](https://developer.android.com/privacy-and-security/keystore)：设备密钥保护与不可导出密钥能力。
- [Location permissions](https://developer.android.com/develop/sensors-and-location/location/permissions)：前台定位、精确/近似权限和最小权限设计。

### 25.4 依赖选择规则

具体 Flutter/Dart 和 package 版本不在本文写死。M0/M1 时选择当前组织批准的 stable SDK，并对每个关键依赖建立记录：

- 最后发布和维护活跃度；
- Android/Windows/目标 Linux 支持；
- 原生代码与权限；
- 是否支持后台/生命周期和私有存储要求；
- 许可证、漏洞和替换成本；
- 是否有最小互操作 PoC；
- 锁定版本、升级节奏和退出方案。

相机、扫码、定位、地图、数据库、加密和文件选择均属于关键依赖，不能只因社区下载量高就直接采用。

---

## 26. 最终架构结论

本项目可以让 PC 与 App 都使用 Flutter，但应坚持以下边界：

1. **共享稳定语义，不共享业务流程。** 两端共用 ID、值对象、协议、密码接口、校验和设计令牌；PC 的治理/审核和 App 的现场查找各自拥有 application、repository、状态机和页面。
2. **定位对象是时态安装关系，不是一张电表表上的单个经纬度。** 用电点入口、微路径、表箱、槽位和当前电表组成可查找链路。
3. **身份、安装关系、空间、可查找性分开判断。** 扫码、GPS 或照片均不能单独成为“强确认”。
4. **离线交换是正式安全协议。** 任务、回传和 ACK 都需收件人绑定、加密、签名、版本、幂等、冲突和资源限制。
5. **App 交证据，PC 做治理和审核。** 外勤完成不等于权威画像自动更新；所有变化通过 Claim、Review 和 supersede 发布。
6. **先冻结拓扑与治理，再开发大量页面。** 单机/多人、设备管理、坐标系、数据权威、隐私留存和密码要求是架构决策，不是实现细节。
7. **MVP 只验证找表闭环。** 先证明四阶段流程在真实城中村能减少误导、失败和复访，再考虑 AI、BLE、复杂 GIS 和多通道同步。

按本设计推进时，建议立即启动 M0 的真实数据摸底、设备 PoC 和外勤原型走查；在第 24 章决策关闭后，再冻结 V1 数据库 Schema、任务包协议和首轮迭代计划。
