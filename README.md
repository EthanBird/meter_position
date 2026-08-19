# Meter Position

城中村电能表定位辅助与表位可信度治理系统。

当前仓库处于 **M1：共享领域与协议骨架**。PC 和外勤 App 均使用
Flutter，但拥有完全独立的应用层、业务状态机、数据投影与页面；仓库只在
纯 Dart package 中共享稳定标识、值对象、协议 DTO 和校验器。

详细设计见：

- [`docs/chengzhongcun_meter_locator_flutter_design_v0.2.md`](docs/chengzhongcun_meter_locator_flutter_design_v0.2.md)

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

两个入口均先使用演示仓储，用于验证页面和业务状态。M1 尚未提交由
`flutter create` 生成的平台 runner；待 CI 确认源码通过分析与测试后，再分别
生成并审核 Windows/Android runner。正式 SQLite、加密包和平台插件将在后续
里程碑接入。

## 提交门

每次提交至少满足：

1. `dart format --output=none --set-exit-if-changed .`；
2. 六个纯 Dart package 的 `dart analyze` 和 `dart test`；
3. 两个 Flutter App 的 `flutter analyze` 和 `flutter test`；
4. JSON Schema 可解析；
5. 禁止把真实户号、电话、地址、照片或密钥提交到仓库。

## M1 完成定义

- 双 Flutter 单仓能够解析依赖；
- 强类型 ID、时态关系、位置观测和关键不变量有单测；
- Task/Return/ACK V1 DTO 与 Schema 有一致性样例；
- App 四阶段状态机和 PC 独立工作台可运行；
- CI 能完成格式、分析、测试和协议夹具检查。
