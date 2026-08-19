# locator_sync

离线文件摆渡和后续安全网关共用的应用层端口。该包不弹文件选择器、不访问
网络、不依赖 Flutter；具体通道由 PC/App 各自的 adapter 实现。

`EXPORTED` 不等于可清理。ACK 导入结果保留 `return_package_id`、逐事件/附件
disposition 和 `safe_to_clean_after`；只有办公端签名 ACK 通过验证，并由端侧
仓储在事务中核对任务修订、分配纪元和清理时间后，才能把对应数据转为
`ACKNOWLEDGED` 或进入清理租约。计数不能替代逐项回执。
