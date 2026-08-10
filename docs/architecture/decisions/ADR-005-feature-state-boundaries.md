# ADR-005：Feature 状态与基础设施边界

状态：`ACCEPTED`  
日期：2026-08-10

## 背景

UI 包含导航、导入、资料库、搜索、播放器和设置。若 View 直接访问文件、数据库或播放器，
将难以测试并容易违反安全作用域生命周期。

## 决定

采用 Feature Store/Coordinator + Domain Protocol + Infrastructure Adapter 的边界。View 只
渲染状态并发送意图。安全作用域、bookmark、目录枚举、SwiftData、AVFoundation 和 Quick
Look 适配器位于基础设施层。

## 替代方案

- View 直接调用系统 API：实现快但无法稳定测试，资源生命周期容易泄漏。
- 过度 Clean Architecture 分层：MVP 文件数量和映射成本过高。

## 后果

- 关键边界可注入假实现进行 UI 和单元测试。
- 不为纯展示组件创建无意义协议。
- 持久化模型落地前需要独立 ADR。

## 测试影响

Feature Store 可在无真实文件、网络和播放器的环境中测试；基础设施适配器单独做集成测试。

## 隐私影响

网络和文件访问集中到可审查边界。

## 替代关系

无。

