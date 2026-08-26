# locator_contracts

任务包（`.mltp`）、回传包（`.mlrp`）和签收包（`.mlack`）解密后的显式 JSON DTO。
本包无代码生成和运行时第三方依赖。

## 兼容规则

- 每个业务对象显式携带 `protocol_version` / `schema_version` 或
  `event_schema_version`，不以本地数据库版本代替协议版本。
- `task_revision` 与 `assignment_epoch` 独立；取消、重派或换设备提升 epoch。
- `fromJson` 严格检查已知字段的 JSON 类型、UTC 时间和未知枚举；未知附加字段可以被忽略，
  以支持同一主版本内只增字段。
- 业务载荷只接受真正的 JSON 值，并递归冻结，禁止把 Dart 对象、非有限浮点数或可变 Map
  混入事件。
- 本包只做结构解析；协议版本支持范围、资源上限、摘要格式和业务上下文由
  `locator_validation` 统一判定。

