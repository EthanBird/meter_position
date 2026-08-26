# locator_validation

共享的语义、安全边界和资源上限验证。所有验证器均返回 `ValidationReport`，业务代码不应解析
人类可读 message，而应依赖稳定的 `ValidationCodes`。

## 稳定性约定

- 已发布错误码不会改名或改变含义；若规则细化则新增错误码。
- `error` 阻止导入/提交，`warning` 允许隔离或人工复核，`info` 只用于诊断。
- DTO 的 JSON 类型错误由 `locator_contracts` 在解析阶段抛出
  `CONTRACT_FORMAT_INVALID`；本包验证成功解析后的业务语义。
- 调用方必须同时应用本地硬上限 `ResourceCeilings`。包内声明的 limits 只能进一步收紧，
  不能放宽解析器硬上限。

## 覆盖范围

- Task / Return / ACK 的协议与 Schema 主版本、revision / epoch、有效期和重复项；
- 路径穿越、摘要、文件数、单文件/总大小、记录数、目录深度、解压量和压缩比；
- ReturnEvent 的上下文绑定、设备序列、哈希链、载荷深度/节点/字节和附件数；
- 半开时态区间，以及同一电表或同一槽位的重叠安装关系。

