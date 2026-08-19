# locator_crypto

纯 Dart 密码能力契约。该包只定义算法标识、摘要值、安全负载与
CryptoProvider，不提供“临时可用”的自制密码实现。

`CryptoProviderDigestVerifier` 只是把流式摘要请求委托给注入的
`CryptoProvider`，供摘要计算及规范化结果比较使用，不包含任何摘要算法实现。

`RecipientKey`、`EncryptedPayload` 和 `SignatureValue` 只提供不可变、运行时校验
的传输值对象：标识必须非空且已 trim，密钥/签名/密文材料不得为空，通用 nonce
边界为 12～64 字节。具体密码套件的 provider 必须再执行更严格的 nonce 长度、
密钥格式、标签长度和算法参数校验；这些值对象本身不是密码实现。

正式实现必须位于平台适配层，由 Android Keystore、Windows 系统密钥库或
单位批准的密码模块保护私钥。业务代码不得根据平台自行拼装算法。
