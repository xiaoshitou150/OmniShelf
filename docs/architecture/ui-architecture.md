# ARC-001：整体 UI 架构设计

任务 ID：`ARC-001`  
架构状态：`READY`  
最后更新：2026-08-10

## 1. 输入

- `docs/product/overall-ui-interaction.md`
- `docs/product/ui-style.md`
- `docs/product/product-rules.md`
- `docs/privacy/data-handling.md`
- iOS 17+、Swift 6、SwiftUI。

## 2. 架构目标

- iPhone 紧凑宽度使用底部标签和独立导航栈。
- iPad 常规宽度使用可收缩侧边栏和主内容区；文件详情作为按需临时呈现。
- 布局变化保留栏目、选择、滚动语义和播放状态。
- 全局只有一个添加入口，直接打开系统项目选择器。
- 资料库页面统一使用可降级的玻璃设计系统。
- 播放状态跨页面和布局共享。
- UI 不直接访问文件、bookmark、媒体元数据或数据库实现。

## 3. 分层

```text
App Shell
├── AdaptiveRootView
├── CompactTabShell
└── RegularSplitShell
        ↓
Feature Views
├── Home
├── Library
├── Search
├── Settings
├── Detail
├── Import
└── Player/Preview
        ↓
Feature State / Use Cases
├── LibraryStore
├── ImportCoordinator
├── SearchStore
├── PlaybackSession
└── SettingsStore
        ↓
Domain Protocols
├── LibraryRepository
├── FileSelectionService
├── ImportServicing
├── PlaybackEngine
├── MetadataProviding
└── ThumbnailProviding
        ↓
Infrastructure
├── SwiftData
├── UIDocumentPickerViewController
├── Security-scoped bookmarks
├── AVFoundation / AVKit
└── Quick Look
```

View 只发送用户意图并渲染状态。文件枚举、权限生命周期、播放引擎和持久化均位于 View
之外。

## 4. 模块结构

```text
OmniShelf/
├── App/
│   ├── OmniShelfApp.swift
│   ├── AppEnvironment.swift
│   └── AppRouter.swift
├── DesignSystem/
│   ├── Theme.swift
│   ├── GlassSurface.swift
│   └── AdaptiveMetrics.swift
├── Features/
│   ├── Shell/
│   ├── Home/
│   ├── Library/
│   ├── Search/
│   ├── Import/
│   ├── Detail/
│   ├── Player/
│   └── Settings/
├── Domain/
│   ├── Models/
│   └── Protocols/
└── Infrastructure/
    └── FileSelection/
```

## 5. 导航状态

`AppRouter` 是 `@MainActor` 的可观察状态，只保存可序列化的导航语义，不保存 View 或 UIKit
控制器。

```swift
enum AppSection: Hashable {
    case home
    case library(LibraryFilter)
    case favorites
    case search
    case settings
}

enum AppDestination: Hashable {
    case preview(UUID)
    case audioPlayer(UUID)
    case videoPlayer(UUID)
    case importProgress(UUID)
    case importResult(UUID)
}

enum AppPresentation: Hashable {
    case itemDetail(UUID)
}
```

紧凑和常规 Shell 映射同一 `AppSection` 与 `AppDestination`。窗口宽度变化时切换呈现结构，
不重置语义状态。

## 6. 自适应 Shell

- `horizontalSizeClass == .compact`：`TabView` + 每标签独立 `NavigationStack`。
- 常规宽度：双栏 `NavigationSplitView`，侧边栏绑定 `AppSection` 且支持系统收缩，主内容使用
  其余全部空间。不得创建永久文件详情栏或空详情占位。
- 实际容器宽度决定网格列数、内容最大宽度和播放器横纵布局。
- iPad 分屏进入紧凑宽度时使用紧凑 Shell；恢复宽度时回到同一栏目和选择。
- 不使用设备型号或 `UIDevice.current.userInterfaceIdiom` 决定核心布局。
- `AppPresentation.itemDetail` 保存按需详情语义：iPad 空间足够时映射为锚定项目的 Popover，
  紧凑宽度、窄分屏或大字体时映射为 Sheet。关闭后清除 presentation，但保留列表状态和焦点。

## 7. 统一添加入口

`FileSelectionService` 只暴露一个选择方法：

```swift
protocol FileSelectionService {
    func selectItems() async throws -> [SelectedFileSystemItem]
}

struct SelectedFileSystemItem: Sendable {
    let url: URL
    let kind: Kind

    enum Kind: Sendable {
        case file
        case folder
        case unsupported
    }
}
```

UIKit 适配器使用 `UIDocumentPickerViewController(forOpeningContentTypes:)`，允许用户选择系统
提供方中的项目。`UTType.item` 是文件和目录的通用基类，返回后仍使用资源值和 `UTType`
确认实际类型。文件和目录进入同一个 `ImportCoordinator`，再按 `kind` 路由：

```text
统一选择结果
→ 逐项读取资源类型
├─ file   → 建立文件引用
├─ folder → 建立文件夹引用并递归扫描
└─ other  → 记录 skipped
→ 汇总为同一个 ImportJob
```

必须针对本地文件、iCloud Drive 和至少一个第三方 File Provider 验证混合类型展示与返回行为。
若特定 Provider 不允许混合多选，保留单一添加按钮和同一选择器，让用户按该 Provider 的
系统能力完成一次选择，不增加 App 自定义类型选择菜单。

## 8. 设计系统

设计 Token 通过静态语义值提供：背景、文字层级、强调色、圆角、间距、缩略图比例和动画
时长。Feature 不得自定义新的全局色彩或圆角体系。

- 资料库语义容器使用 `GlassSurface`。
- 非资料库页面使用 `Color.black`。
- `accessibilityReduceTransparency == true` 时，`GlassSurface` 替换为高对比度不透明深色。
- `accessibilityReduceMotion == true` 时，禁用非必要缩放和视差。
- Material 层数由容器统一控制，列表项不重复叠加昂贵模糊。

## 9. 共享播放状态

`PlaybackSession` 是 `@MainActor` 全局环境依赖，统一驱动：

- 完整播放器。
- 迷你播放器。
- 首页继续播放。
- 锁屏和系统媒体控制。
- 播放进度与完成状态。

View 不持有独立 `AVPlayer`。播放器实现位于 `PlaybackEngine` 后，UI 开发阶段可以注入
`PreviewPlaybackEngine`，生产实现后续替换。

## 10. 状态所有权

| 状态 | 所有者 | 生命周期 |
|---|---|---|
| 一级栏目与导航目的地 | `AppRouter` | App Scene |
| 当前播放和迷你播放器 | `PlaybackSession` | App Scene |
| 资料库内容和筛选 | `LibraryStore` | App Scene/Repository |
| 搜索关键词和筛选 | `SearchStore` | 搜索功能 |
| 导入进度和结果 | `ImportCoordinator` | ImportJob |
| 网络元数据开关 | `SettingsStore` | 持久化设置 |
| 临时 Sheet/Alert | 当前 Feature View | 呈现周期 |

## 11. 并发与安全

- UIKit picker 的创建和回调在 Main Actor。
- URL 分类、bookmark、目录枚举和元数据处理离开 Main Actor。
- 每个成功开始的 security scope 都在同一服务边界内平衡结束。
- `SelectedFileSystemItem` 在离开选择器回调前不长期持有打开的 scope；导入服务按操作周期
  获取权限。
- 导入取消通过结构化并发传播，已完成项目保留。
- UI 只显示安全名称，不显示完整外部路径。

## 12. 可测试性

- `AppRouter`：测试栏目和目的地映射。
- 自适应 Shell：使用紧凑/常规 Size Class 和多种窗口宽度做截图或 UI 测试。
- `FileSelectionService`：注入假选择结果，覆盖文件、文件夹、混合、取消和错误。
- `ImportCoordinator`：覆盖分流、取消、部分失败和汇总。
- `PlaybackSession`：使用假引擎覆盖迷你播放器、继续播放和剩余 3 秒完成。
- `GlassSurface`：覆盖减少透明度和减少动态效果。

## 13. 数据与迁移影响

本阶段 UI 骨架不创建生产持久化模型，因此没有数据迁移。后续 SwiftData 模型至少需要：

- `LibraryItem`
- `FolderSource`
- `ImportJob`
- `PlaybackProgress`
- `MediaMetadata`

模型落地前必须建立独立 ADR 和迁移策略。

## 14. 风险和缓解

- 系统 Provider 对混合项目选择行为可能不同：建立 provider 兼容测试，不增加第二个添加入口。
- 两套 Shell 容易状态分叉：共享 `AppRouter` 和 Feature Store，不在 Shell 内持有业务状态。
- Material 滚动性能：控制模糊层级并建立性能基线。
- 多窗口共享播放：MVP 采用单 Scene 播放会话；多 Scene 行为另建决策。
- UI 骨架容易被误认为完整业务：空状态和假数据必须明确标注为 Preview/开发数据。

## 15. 实现顺序

1. 设计 Token、玻璃容器和响应式指标。
2. `AppRouter`、紧凑 Shell、常规 Split Shell。
3. 首页、资料库、搜索、设置的静态状态和导航。
4. 统一添加按钮与系统项目选择器。
5. 导入进度/结果交互状态。
6. 文件详情、预览/播放器容器和迷你播放器。
7. 无障碍、旋转、分屏、截图和 UI 验证。
