# locator_ids

城中村电能表定位系统的强类型内部标识。生产代码零第三方依赖。

## 约束

- 不同实体 ID 是不同 Dart 类型，禁止用裸 `String` 混传。
- 内部 ID 长度为 1～128，只允许 ASCII 字母、数字及 `._:@-`。
- 首字符必须是字母或数字；不接受前后空白、路径分隔符和控制字符。
- JSON 表示始终是字符串；解析失败会抛出带 `LOCATOR_ID_INVALID` 前缀的
  `FormatException`。
- `ExternalIdentifier` 的厂家条码、户号等业务标识不受本包字符集约束；它们属于领域值对象，
  不能冒充内部实体 ID。

```dart
final taskId = TaskId('TASK-20260819-001');
final json = taskId.toJson();
final restored = TaskId.fromJson(json);
```

