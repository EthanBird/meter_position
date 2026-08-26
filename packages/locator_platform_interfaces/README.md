# locator_platform_interfaces

相机、扫码、前台定位和设备密钥能力的纯 Dart 端口。平台插件、
`BuildContext`、权限弹窗和 Android/Windows 异常不得穿过这些接口。

实现端必须把插件错误转换为 `PlatformCapabilityException` 的稳定错误码；
业务端只根据错误码选择降级、保存草稿或受控异常。

扫码器由基类签发不可由业务层构造的 `ScanSession`。候选值绑定并回显同一
session/purpose，`stop` 只接受当前句柄；停止后的原生回调会被丢弃，不能绑定到
下一任务。相机请求和结果必须共同回显业务 subject/capture session；返回 URI 只
是应用私有临时对象，原始 EXIF 一律按不可信数据处理，并须在消费或到期后删除。

`SecureKeyDescriptor` 会如实报告 `hardwareBacked` 与 `exportable`。生产回传
签名必须由业务用例再次要求“硬件保护且不可导出”；软件开发密钥不能只因实现
了接口就被视为正式设备身份。签名实现必须签署 `SigningRequest` 的域分离
preimage，不能只把 purpose/domain 当作未签名元数据。

`openDecryptStream` 为原生/批准密码模块提供不暴露内容密钥的流式句柄。
`unwrapKey` 仅为迁移兼容而保留并已废弃；所有发布构建都必须失败关闭，禁止把
内容密钥导出到 Dart heap。`flutter_secure_storage` 本身不等于硬件不可导出密钥。
