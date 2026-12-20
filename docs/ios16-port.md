# iOS 16 兼容版移植说明

本仓库是 [Fish Pocket](https://fish.deepseek1024.com)（`imsai-sh/fish-pocket`，MIT）的 **iOS 16 兼容分支**。
官方基线是 iOS 17.0；这里把它降到 **iOS 16.0**（Live Activity 扩展 16.1），功能对齐官方版本。

改动全部是「同一套界面 + 换一层观察机制」，没有删功能，没有改产品设计。

---

## 一、结论先说

| 项目 | 官方 | 本分支 |
|---|---|---|
| App 部署目标 | iOS 17.0 | **iOS 16.0** |
| Live Activity 扩展 | iOS 17.0 | **iOS 16.1**（ActivityKit 的下限） |
| 手表 App | watchOS 10（需 iOS 17 配对） | 不变（iOS 16 手机不会安装它） |
| 语言模式 | Swift 5 | Swift 5（不变） |
| 依赖 | 无新增 | 无新增 |

`SWIFT_VERSION` 仍是 `"5.0"`，因此 `@Published`、`ObservableObject` 都不涉及并发标注问题。

---

## 二、核心改造：`@Observable` → `ObservableObject`

iOS 17 的 Observation 宏是这次降级的唯一大障碍。全仓 **60 个 `@Observable` 类**改成了 `ObservableObject`。

| 改动 | 数量 |
|---|---|
| `@Observable class` → `class … : ObservableObject` | 60 个类 |
| 类内存储属性加 `@Published` | 391 处 |
| `@Environment(X.self)` → `@EnvironmentObject` | 224 处 |
| 视图里裸持有的模型属性 → `@ObservedObject` | 101 处 |
| `@State` 持有模型 → `@StateObject` | 42 处（含 3 个自定义 `init` 里的 `State(initialValue:)` → `StateObject(wrappedValue:)`） |
| `@Bindable` → `@ObservedObject` | 7 处（`$x` 绑定在 `ObservedObject` 上依然可用） |
| `.environment(x)` → `.environmentObject(x)` | 全部 |
| `withObservationTracking` → Combine 订阅 | 6 处 |

### 语义补丁（重要）

Observation 的跟踪是「读到哪里就订阅哪里」，`ObservableObject` 只有对象级 `objectWillChange`。
机械替换会留下三处语义缺口，本分支都补了：

1. **父对象读子模型**（`app.remote.xxx`、`app.plugins.xxx`）——
   `AppModel` 里加了 `forwardChildChanges(_:)`，把 `remote`、`account`、`fishPocket`、`cordis`、
   `settings`、`plugins`、`pluginInstall`、`imageGen` 的 `objectWillChange` 转发给 `AppModel`。
   比原来「宽」（子模型任何变化都会让读 `app` 的视图重算），但方向一致。
2. **`@State` 里的可选模型**（`SessionModel?`、`BrowserModel?`、`TerminalConnection?` 等）——
   `ObservableObject` 无法用 `@StateObject` 持有可选值。**真正在 body 里读属性**的 5 处
   （会话页、思考弹窗、远程会话、DeepSeek 导入、工作台终端）改用
   `Compat.swift` 里的 `.refreshOnChange(of:revision:)`：模型变化时递增一个 `@State` 计数，
   body 里读一次该计数即触发重算。
3. **计算属性读单例**（`private var reports: PluginReports { PluginReports.shared }`）——
   改为 `@ObservedObject private var reports = PluginReports.shared`。

---

## 三、iOS 17+ 视图 API 的降级

新增 `app/Shared/Compat.swift`（App、Live Activity、分享扩展都编译它），按「系统版可用就用系统的」写法提供替代品：

| 原 API | 下限 | 处理 |
|---|---|---|
| `ContentUnavailableView` | iOS 17 | `CompatContentUnavailableView`（同样的 icon/title/description/actions 形状），44 处 |
| `onChange(of:initial:)` | iOS 17 | `onChangeCompat(of:initial:)`（`onAppear` 补首次执行），12 处 |
| `onChange` 双参数闭包 | iOS 17 | 单参数版本；3 处真要用旧值的，自己记上一轮（`prevQueued`、`prevAttachCount`、`lastMood`、`lastWaiting…`） |
| `containerBackground(for:content:)` | iOS 17 | `containerBackgroundCompat`（低版本退回 `background`） |
| `scrollClipDisabled` / `defaultScrollAnchor` | iOS 17 | `…Compat`，低版本原样返回 |
| `scrollBounceBehavior` / `presentationBackground` / `presentationBackgroundInteraction` | iOS 16.4 | 本地枚举镜像 + `#available` 守卫 |
| `.symbolEffect(...)` / `.contentTransition(.symbolEffect(...))` | iOS 17 | 去掉动效（静态图标 / `.opacity` 转场） |
| `phaseAnimator` / `keyframeAnimator` | iOS 17 | 改成 `withAnimation` + 显式状态的一次性动画（同样的「弹一下」） |
| `WidgetKit` 交互按钮 `Button(intent:)` | iOS 17 | 锁屏 / 灵动岛的「允许 / 拒绝 / 静音 / 挂断」在 iOS 16 上退化为静态文字，提示到 App 内操作 |

`withObservationTracking` 的 6 处改成 `observeChanges(of:)`（监听 `objectWillChange`，`debounceMilliseconds` 复刻原来的 300ms 节流）。

---

## 四、iOS 16 上会少掉什么

都在运行时按 `#available` 关掉，不会崩，只是没有：

- **交互式实时活动**：锁屏/灵动岛上不能直接点「允许/拒绝/静音/挂断」，要点进 App。
- **舞台/手表联动**：watchOS 10 的 App 需要 iOS 17 的手机配对，iOS 16 上不会安装（手表代码未改）。
- **iOS 17 的动效**：`symbolEffect`、`phaseAnimator`、`keyframeAnimator` 的细节动画被替换为简化版。
- **系统 `ContentUnavailableView` 的字号/间距**：用自绘版，视觉接近但非逐像素一致。
- 依赖 iOS 17.4+ 的「操控手机」相关能力在 iOS 16 设备上本来就不可用（与本次改动无关，官方同样要求 17.4）。

---

## 五、构建

本仓库不含 `.xcodeproj`（由 `project.yml` 生成），也不含 nodejs-mobile / Python / FFmpeg 产物。

```bash
# 0. 依赖
brew install xcodegen cmake node@24

# 1. 原生依赖与引擎（顺序与 app/ci_scripts/ci_post_clone.sh 一致）
./scripts/fetch-nodejs-mobile.sh
./scripts/fetch-python.sh
./scripts/build-libgit2.sh
./scripts/fetch-ffmpeg.sh
./scripts/build-engine.sh

# 2. 生成工程
cd app && xcodegen generate

# 3. 打开并编译
open DshIOS.xcodeproj
```

- Xcode：**16 或更新**（代码里有 `nonisolated(unsafe)`、正则字面量、if/switch 表达式等 Swift 5.9+ 语法，
  Xcode 15 的 Swift 5.9 也能编；官方 CI 用 Xcode 27）。
- 部署目标已在 `project.yml` 里设为 16.0，`xcodegen generate` 后各 target 随之生效；
  Live Activity 扩展单独设了 `IPHONEOS_DEPLOYMENT_TARGET: 16.1`。
- 真机运行记得在 `project.yml` 的 `DEVELOPMENT_TEAM` 或 Xcode 里填自己的 Team。

---

## 六、验证到什么程度

本分支是在没有 iOS SDK 的环境里做的移植，如实说明验证边界：

- **全量语法检查**：248 个 Swift 文件逐个 `swiftc -parse`，与**原始仓库**做对照实验——
  失败文件集合完全一致（34 个，全部是 Swift 5.7 编译器不认识的新语法：if/switch 表达式、正则字面量、
  `nonisolated(unsafe)` 等）。也就是说**移植本身没有引入任何语法错误**。
- **类型级检查**：改动的结构逐项人工核对（包装器类型是否都是 `ObservableObject`、
  `@Published` 是否落在类里、`@State` 是否还持有模型、双参数 `onChange` 是否清干净、`Compat` 签名与调用点是否一致）。
- **未做**：真机/模拟器编译与运行。首次编译若有零星报错（多半是某个自定义 `init` 与 `@StateObject` 的细节），
  按报错位置微调即可。

---

## 七、改动清单（按文件）

- `app/project.yml`：部署目标 16.0；Live Activity 16.1；分享扩展补 `Shared/Compat.swift`。
- `app/Shared/Compat.swift`：**新增**，兼容层（CUV、onChange、滚动/背景修饰符、`observeChanges`、`refreshOnChange`）。
- `app/DshIOS/Models/AppModel.swift`：`ObservableObject` 化、`forwardChildChanges` 观察桥、`Tracked` 泛型修正。
- `app/DshIOS/Models/*.swift`：60 个模型类 `ObservableObject` 化（`@Published`）。
- `app/DshIOS/Views/*.swift`、`app/DshIOS/Remote/*.swift`：`@EnvironmentObject` / `@ObservedObject` /
  `@StateObject` 替换，`onChange`、`Bindable`、动效 API 降级，可选模型刷新。
- `app/LiveActivity/*.swift`：交互按钮加 `#available(iOS 17)`，`activityFamily` / `isDynamicIslandLimitedInWidth` 等 18+ API 保持原有守卫。
- `app/ShareExtension/`、`app/Watch/`：同步替换（手表代码未改部署目标）。

---

## 八、许可

上游为 MIT。本分支沿用同一许可，保留原 `LICENSE` 与版权声明。
