# ADR-0002：Flutter 工具链基线

- 状态：已接受
- 日期：2026-08-19

## 决策

M1 锁定 Flutter `3.44.8`，配套 Dart 3.12 系列。CI 不使用浮动的
`stable` 作为唯一版本选择，`.fvmrc` 与 CI 同步维护。

## 原因

- Pub Workspace 已稳定可用；
- Android、Windows 与 Linux 均属于该版本的受支持目标；
- 固定 patch 能让插件、分析器和 Golden 测试结果可复现；
- 安全修复升级仍可进行，但必须在独立提交中完成兼容测试。

## 升级门

升级前必须完成：协议兼容、数据库迁移、PC Widget、App 真机、平台桥接和
构建制品回滚测试。不得只修改 CI 版本而不更新本 ADR 与 `.fvmrc`。

