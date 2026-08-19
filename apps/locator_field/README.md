# locator_field 外勤端 M1

城中村电能表定位系统的 Android-first Flutter 外勤应用。M1 以“可离线演示、状态不可越级、现场事实不被覆盖”为目标，完成任务列表、任务准备、四阶段定位、暂停/恢复、异常/冲突阻断和完成待回传闭环。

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
6. 四阶段完成后进入“完成待回传”，结果只保存在本地演示仓储，不直接改写主数据。

任务同时携带 `taskRevision`、`assignmentEpoch` 和 `expiresAt`。过期任务在准备页明确提示并禁止启动，避免用陈旧任务覆盖更新后的分配关系。

演示仓储内置四条数据：待执行任务、已暂停且完成入口阶段的任务、完成待回传任务，以及自由布局任务。

## 代码边界

```text
lib/src/
├── app/             # Flutter 应用装配与根页面切换
├── application/     # 外勤用例控制器、准备检查和页面状态
├── data/            # 仓储接口与内存演示实现
├── domain/          # 任务模型、四阶段状态机、阻断与审计事件
└── presentation/    # Material 3 页面、户外主题和组件
```

- `domain` 不依赖 Flutter UI，也不依赖 PC 端逻辑。
- `application` 通过 `FieldTaskRepository` 使用数据，不知道具体存储实现。
- M1 未把相机、扫码、定位或文件插件放入业务层。身份阶段用手工录入模拟扫码。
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

若从不含 Android runner 的源码包开始，可在本目录执行一次：

```bash
flutter create --platforms=android .
flutter run -d android
```

M1 已使用 Flutter 3.44.7 / Dart 3.12.2 实测通过 `flutter analyze
--fatal-infos` 和全部 8 项测试；仓库 CI 使用固定的 Flutter 3.44.8 再次验证。

## M1 之后的适配点

- 使用 Drift/SQLite 实现只读任务区、现场工作区和同步 outbox，原子导入任务包。
- 在 `data/platform` 适配层接入扫码、照片、GPS 多点采样和 Android Keystore。
- 实现 `FilePackageTransport` 与 `SecureApiTransport`，但保持应用用例不感知传输方式。
- 将 App 本地模型与共享 `*Id`、`TaskPackageManifest`、`ReturnEvent`、`AckManifest` 显式映射。
- 生成 Android runner 后，在目标机型上验证相机、定位、存储访问框架、断电恢复和中文字体回退。
