# locator_crypto

纯 Dart 密码能力契约。该包只定义算法标识、摘要值、安全负载与
CryptoProvider，不提供“临时可用”的自制密码实现。

正式实现必须位于平台适配层，由 Android Keystore、Windows 系统密钥库或
单位批准的密码模块保护私钥。业务代码不得根据平台自行拼装算法。

