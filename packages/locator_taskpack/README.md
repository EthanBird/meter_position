# locator_taskpack

安全包导入的纯 Dart 编排核心。M2 已覆盖：

- 有界读取并解析 `envelope.json`，检查容器版本、收件人、类型、密码套件以及
  `sender_id -> signature_key_id` 本地授权策略；
- 通过注入的 `StreamDigestVerifier` 校验 `payload.enc` 和每个明文文件摘要；
- 通过共享 contracts/validation 解析并校验 TASK/RETURN manifest；
- 在内容膨胀前检查路径穿越、符号链接、大小、数量、MIME、重复路径与压缩比；
- 仅向隔离 staging 写入，逐文件校验实际字节数和摘要后请求原子激活；
- 失败回滚、并发激活冲突和相同包重试幂等返回；关闭或回滚失败只作为
  `details` 中的次要错误，不覆盖原始错误码。

`maxCiphertextBytes` 是密文实际流字节数的硬上限，摘要读取和 opener 的二次
读取都必须经过限流包装；不能相信文件元数据中的声明长度。V1 包内路径限定为
ASCII 安全字符，并拒绝 `..`、反斜杠、冒号/ADS、Windows 保留名和尾随点或
空格，以避免跨 Windows/Android/Linux 的路径别名以及 Unicode NFC/NFD 差异。

## 认证输入协议

`CanonicalJsonSecureEnvelopeEncoder` 产生无空白、固定字段顺序的 V1 envelope
JSON。V1 不接受未知字段或任何对象层级的重复 JSON key。签名输入（`||` 表示
字节拼接）严格为：

```text
UTF8("METER_POSITION_SECURE_CONTAINER_SIGNATURE_V1") || 0x00
|| canonical_envelope_json
|| UTF8(ciphertext_digest_algorithm ":" ciphertext_digest_lower_hex)
```

AEAD associated data 严格为：

```text
UTF8("METER_POSITION_SECURE_CONTAINER_AEAD_AAD_V1") || 0x00
|| canonical_envelope_json
```

`AuthenticatedPackageContext` 提供上述字节、已验证的密文摘要和全部硬限制。
opener 必须使用授权的 `signature_key_id` 验证签名，并将 context 中的 AAD 原样
交给 AEAD；不能自行重新序列化 envelope。

激活记录还必须持久化下列 preimage 经批准摘要算法计算出的
`authenticatedIdentityDigest`：

```text
UTF8("METER_POSITION_SECURE_CONTAINER_AUTHENTICATED_IDENTITY_V1") || 0x00
|| canonical_envelope_json
|| UTF8(ciphertext_digest_algorithm ":" ciphertext_digest_lower_hex)
```

幂等命中必须同时匹配 package id/revision、密文摘要和该认证身份摘要。即使密文
完全相同，只要已签 envelope 元数据不同，也必须返回冲突而非 `alreadyActive`。

## 重要安全边界

本包不实现 ZIP 解压、签名算法、解密算法、密钥管理或生产文件系统事务。
`AuthenticatedPayloadOpener` 必须由平台/基础设施层实现，并在返回 payload 前
完成可信密钥校验、签名验证和获批密码模块解密。`AtomicPackageActivator` 必须
保证 staging 内容与活动注册表在同一原子提交中生效。

受限容器实现只能在枚举阶段读取 header，必须在解压前拒绝链接和非法路径，且
在流式解压过程中按 `payloadSafetyLimits` 对单文件、总量、数量和压缩比再次执行
硬限制；header 声明大小不能用于一次性分配内存。

普通 ZIP、仅能成功 JSON 解析的 envelope、测试 Fake CryptoProvider 都不构成
安全包。生产环境不得把测试实现或“跳过验签”的 opener 注入本流水线。

运行测试：

```bash
dart analyze packages/locator_taskpack packages/locator_crypto
dart test packages/locator_taskpack packages/locator_crypto
```
