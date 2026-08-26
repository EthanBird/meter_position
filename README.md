# Meter Position

城中村电能表定位辅助与表位可信度治理系统。

当前仓库已完成 **M1 共享工程与协议骨架的主要部分**，并进入
**PC M2 / 外勤 M3 基础实现**；由于跨端 fixture、RETURN 与 ACK 尚未形成
运行闭环，正式 M1 退出条件仍未全部满足。
PC 和外勤 App 均使用 Flutter，但拥有完全独立的应用层、业务状态机、数据库
和页面；仓库只在纯 Dart package 中共享稳定标识、值对象、协议 DTO、校验器、
平台能力端口与离线同步端口。

核心文档：

- [`docs/chengzhongcun_meter_locator_flutter_design_v0.2.md`](docs/chengzhongcun_meter_locator_flutter_design_v0.2.md)
- [`docs/current_architecture_and_progress.md`](docs/current_architecture_and_progress.md)：当前模块、实际进度、风险与下一条纵向闭环

## 工程结构

```text
apps/
  locator_pc/          Flutter Desktop 治理与审核工作台
  locator_field/       Flutter Android 外勤离线找表 App
packages/
  locator_ids/         强类型标识
  locator_domain/      跨端稳定领域值对象与不变量
  locator_contracts/   任务包、回传事件和 ACK DTO
  locator_validation/  协议与资源限制校验
  locator_crypto/      平台无关密码接口与算法标识
  locator_taskpack/    安全包路径、大小和压缩比检查
  locator_platform_interfaces/ 相机、扫码、定位与安全密钥端口
  locator_sync/        文件/网关同步用例端口与稳定结果模型
schemas/v1/            可跨语言实现的 JSON Schema
tool/                  本地与 CI 检查入口
```

## 架构边界

- `apps/locator_pc` 不引用外勤执行状态机。
- `apps/locator_field` 不计算后台可信度、不做审核或回写。
- 共享 package 不依赖 Flutter、Widget、插件或任何一端数据库。
- 跨端交换 JSON/JSONL 业务协议，不复制 SQLite 文件。
- 现场观察以追加事件回传，不能直接覆盖权威画像。

## 开发环境

M1 固定使用 Flutter `3.44.8`（Dart 3.12 系列）。首次初始化：

```bash
flutter --version
flutter pub get
bash tool/check_workspace.sh
```

首批源码已使用临时 Flutter `3.44.7` / Dart `3.12.2` 完成全仓分析与测试，
并以 CI 的 Flutter `3.44.8` 作为合并编译门。后续 SDK 升级必须通过独立
ADR、完整测试和回滚评估，不跟随 `stable` 通道自动漂移。

## 当前源码入口

```bash
cd apps/locator_pc && flutter test
cd apps/locator_field && flutter test
```

PC 入口默认打开应用支持目录内的独立 SQLite 数据库，已实现快照
`staging → active` 的单事务切换、幂等与冲突保护；Windows/Linux runner 已纳入
源码。PC 数据接入页现将正式安全任务包作为独立生产入口，直接绑定
`SecurePackageImportPipeline` 边界；只有单位批准的容器读取、可信发行方策略、
验签、AEAD 解密、隔离暂存与原子激活适配器全部注入后才可用，默认失败关闭。
受限、严格解析的标准快照 JSON V1 保留为明确标注的开发/受控联调入口，绝不作为
安全包回退格式或生产格式。外勤入口使用独立
Drift/SQLite 工作区，业务动作在同一事务内写入草稿、追加事件和 outbox；Android
runner、扫码、前台定位、应用内相机与安全存储适配器已纳入源码。

`locator_taskpack` 已提供安全导入编排骨架：有界 envelope/manifest、密文与资源
摘要、路径/MIME/数量/大小/压缩比校验、隔离 staging、失败回滚、原子激活以及
相同包幂等/异摘要冲突。它刻意不内置“演示加密”作为生产默认实现；正式验签、
解密和密钥封装仍必须由单位批准的平台密码实现注入。

## 提交门

每次提交至少满足：

1. `dart format --output=none --set-exit-if-changed .`；
2. 八个纯 Dart package 的 `dart analyze` 和 `dart test`；
3. 两个 Flutter App 的 `flutter analyze` 和 `flutter test`；
4. JSON Schema 可解析；
5. 禁止把真实户号、电话、地址、照片或密钥提交到仓库。

## 当前验证门

- 双 Flutter 单仓能够解析依赖，纯 Dart 共享包不依赖 Flutter；
- Task/Return/ACK V1 DTO、Schema 与 golden fixture 保持一致；
- PC SQLite 导入失败不会替换当前快照，同 ID 异摘要会拒绝；
- App 业务动作失败时草稿、事件和 outbox 一起回滚，旧修订/纪元不能覆盖新任务；
- 安全包在认证、校验或 staging 任一步失败时不能产生半激活数据；
- CI 完成格式、分析、测试、协议夹具以及 Linux/Android debug 构建冒烟。

## 尚未满足的生产上线门

- 受管设备注册、不可导出的设备签名密钥、正式验签/解密与密钥轮换；
- SQLite 与附件静态加密、照片持久附件库、隐私留存和设备遗失处置；
- 唯一批准的内外网交换通道、真实任务包/回传包/ACK 端到端联调；
- Windows 受控构建机签名、Android 真机权限/相机/GNSS/进程中断测试；
- 真实字段映射、坐标系、底图授权和试点 KPI 基线确认。
