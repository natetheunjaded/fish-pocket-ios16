#if canImport(AVFoundation)
import AVFoundation
#endif
import Combine
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - iOS 16 兼容层
// 原实现使用的 iOS 17+/16.4+ API 在这里的替代品。接口形状与系统版一致。
//
// 用 iOS 17 SDK 编（默认）时走 `#available` 分支：系统版可用就用系统版。
// 用 iOS 16 SDK 编（`-D DSH_SDK16`，见 docs/ios16-port.md）时那些符号在 SDK 里
// 根本不存在，`#available` 也过不了类型检查，于是直接走降级实现。

// MARK: ContentUnavailableView (iOS 17) 兼容版

/// iOS 17 `ContentUnavailableView` 的兼容版：外观与系统版相近（图标、标题、说明、操作）。
struct CompatContentUnavailableView: View {
    private let icon: AnyView
    private let label: AnyView
    private let description: AnyView
    private let actions: AnyView

    private init(icon: AnyView, label: AnyView, description: AnyView, actions: AnyView) {
        self.icon = icon
        self.label = label
        self.description = description
        self.actions = actions
    }

    init(_ title: some StringProtocol, systemImage: String, description: Text? = nil) {
        self.init(icon: AnyView(Image(systemName: systemImage)),
                  label: AnyView(Text(title)),
                  description: AnyView(description ?? Text("")),
                  actions: AnyView(EmptyView()))
    }

    init(_ title: some StringProtocol, description: Text?, systemImage: String) {
        self.init(title, systemImage: systemImage, description: description)
    }

    init<Content: View, Description: View, Actions: View>(
        @ViewBuilder content: () -> Content,
        @ViewBuilder description: () -> Description = { EmptyView() },
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.init(icon: AnyView(EmptyView()),
                  label: AnyView(content()),
                  description: AnyView(description()),
                  actions: AnyView(actions()))
    }

    /// 对应 `ContentUnavailableView.search(text:)`。
    static func search(text: String) -> CompatContentUnavailableView {
        CompatContentUnavailableView("没有找到「\(text)」",
                                     systemImage: "magnifyingglass",
                                     description: Text("换个词再试一次。"))
    }

    var body: some View {
        VStack(spacing: 10) {
            icon
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
            label
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            description
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            actions.padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: 视图外变化监听（iOS 17 `withObservationTracking` 的替代）

/// 监听一组 ObservableObject 的变更，变更落定后（下一轮主循环）调用 `onChange`。
/// 原代码用 `withObservationTracking` 做精确的「读过的属性变了再回调」；这里的近似是
/// 监听对象级 `objectWillChange`（覆盖其全部 `@Published`），语义略宽但方向一致。
/// 一个 ObservableObject 的 `objectWillChange`，擦成 `Void` 的 publisher。
/// 必须带泛型参数：`any ObservableObject` 上的 `objectWillChange` 只是
/// `any Publisher`，而订阅（`map` / `sink`）要具体类型。
func willChange<Object: ObservableObject>(_ object: Object) -> AnyPublisher<Void, Never> {
    object.objectWillChange.map { _ in () }.eraseToAnyPublisher()
}

func observeChanges(of publishers: [AnyPublisher<Void, Never>],
                    debounceMilliseconds: Int? = nil,
                    onChange: @escaping () -> Void) -> AnyCancellable {
    let base: AnyPublisher<Void, Never>
    if publishers.isEmpty {
        base = Empty<Void, Never>().eraseToAnyPublisher()
    } else {
        base = Publishers.MergeMany(publishers).eraseToAnyPublisher()
    }
    if let ms = debounceMilliseconds {
        return base
            .debounce(for: DispatchQueue.SchedulerTimeType.Stride.milliseconds(ms),
                      scheduler: DispatchQueue.main)
            .sink { _ in onChange() }
    }
    return base
        .sink { _ in DispatchQueue.main.async { onChange() } }
}

// MARK: 可选模型在 iOS 16 下的刷新

extension View {
    /// `@State` 里的可选模型不会被观察（那是 iOS 17 `@Observable` 才有的性质）。
    /// 这里监听模型自己的 `objectWillChange`，收到就递增 `revision`；body 里读一次
    /// `revision` 即让 SwiftUI 重算这一层，于是 `if let model { … }` 里的读值能跟着变。
    /// 用法：`@State private var revision = 0`，body 开头 `let _ = revision`，
    /// 末尾 `.refreshOnChange(of: model, revision: $revision)`。
    func refreshOnChange<Model: ObservableObject>(
        of model: Model?, revision: Binding<Int>
    ) -> some View {
        let publisher: AnyPublisher<Void, Never>
        if let model {
            publisher = model.objectWillChange.map { _ in () }.eraseToAnyPublisher()
        } else {
            publisher = Empty<Void, Never>().eraseToAnyPublisher()
        }
        return onReceive(publisher) { _ in
            revision.wrappedValue &+= 1
        }
    }
}

// MARK: iOS 17 `onChange(of:initial:)` 的兼容版

extension View {
    /// iOS 17 的 `onChange(of:initial:)`：`initial` 为真时出现先执行一次。
    /// iOS 16 用 `onAppear` 补首次执行，`onChange(of:perform:)` 挂常规监听。
    /// iOS 17 双参 `onChange(of:) { old, new in }` 的兼容版：自行记录上一轮值。
    func onChangeWithOldCompat<V: Equatable>(of value: V,
                                             _ action: @escaping (V, V) -> Void) -> some View {
        modifier(OnChangeWithOldModifier(value: value, action: action))
    }

    func onChangeCompat<V: Equatable>(of value: V, initial: Bool = false,
                                      _ action: @escaping (V) -> Void) -> some View {
        if initial {
            return AnyView(
                self.onAppear { action(value) }
                    .onChange(of: value, perform: action)
            )
        }
        return AnyView(self.onChange(of: value, perform: action))
    }
}

// MARK: iOS 17+ / 16.4+ 修饰符的可用性守卫

/// `containerBackground(for:content:)`（iOS 17 / widget 背景）的兼容版：
/// 低版本退回普通 `background`。
enum CompatContainerBackground { case widget }

extension View {
    @ViewBuilder
    func containerBackgroundCompat(_ style: some ShapeStyle,
                                   for placement: CompatContainerBackground) -> some View {
        #if DSH_SDK16 || !canImport(WidgetKit)
        self.background(style)
        #else
        if #available(iOS 17.0, watchOS 10.0, *) {
            self.containerBackground(style, for: .widget)
        } else {
            self.background(style)
        }
        #endif
    }

    @ViewBuilder
    func containerBackgroundCompat(for placement: CompatContainerBackground,
                                   @ViewBuilder content: () -> some View) -> some View {
        #if DSH_SDK16 || !canImport(WidgetKit)
        self.background(content())
        #else
        if #available(iOS 17.0, watchOS 10.0, *) {
            self.containerBackground(for: .widget, content: content)
        } else {
            self.background(content())
        }
        #endif
    }

    /// `scrollBounceBehavior`（iOS 16.4）的兼容版：低版本原样返回。
    @ViewBuilder
    func scrollBounceBehaviorCompat(_ behavior: CompatScrollBounce,
                                    axes: Axis.Set = [.vertical]) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 16.4, *) {
            switch behavior {
            case .basedOnSize: self.scrollBounceBehavior(.basedOnSize, axes: axes)
            case .always: self.scrollBounceBehavior(.always, axes: axes)
            case .never: self.scrollBounceBehavior(.basedOnSize, axes: axes)
            }
        } else {
            self
        }
        #endif
    }

    /// `defaultScrollAnchor`（iOS 17）的兼容版：低版本原样返回。
    @ViewBuilder
    func defaultScrollAnchorCompat(_ anchor: UnitPoint) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 17.0, *) {
            self.defaultScrollAnchor(anchor)
        } else {
            self
        }
        #endif
    }

    /// `scrollClipDisabled`（iOS 17）的兼容版：低版本原样返回。
    @ViewBuilder
    func scrollClipDisabledCompat(_ disabled: Bool = true) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 17.0, *) {
            self.scrollClipDisabled(disabled)
        } else {
            self
        }
        #endif
    }

    /// `presentationBackground`（iOS 16.4）的兼容版：低版本原样返回。
    @ViewBuilder
    func presentationBackgroundCompat(_ style: some ShapeStyle) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 16.4, *) {
            self.presentationBackground(style)
        } else {
            self
        }
        #endif
    }

    /// `presentationBackgroundInteraction`（iOS 16.4）的兼容版。
    @ViewBuilder
    func presentationBackgroundInteractionCompat(
        _ interaction: CompatPresentationBackgroundInteraction) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 16.4, *) {
            switch interaction {
            case .automatic: self.presentationBackgroundInteraction(.automatic)
            case .enabled: self.presentationBackgroundInteraction(.enabled)
            case .disabled: self.presentationBackgroundInteraction(.disabled)
            case .enabledUpThroughHeight(let h): self.presentationBackgroundInteraction(.enabled(upThrough: .height(h)))
            }
        } else {
            self
        }
        #endif
    }
}

private struct OnChangeWithOldModifier<V: Equatable>: ViewModifier {
    let value: V
    let action: (V, V) -> Void
    @State private var previous: V

    init(value: V, action: @escaping (V, V) -> Void) {
        self.value = value
        self.action = action
        _previous = State(initialValue: value)
    }

    func body(content: Content) -> some View {
        content.onChange(of: value) { newValue in
            let oldValue = previous
            previous = newValue
            action(oldValue, newValue)
        }
    }
}

/// 系统枚举 `PresentationBackgroundInteraction` 是 iOS 16.4+，这里是本地镜像。
enum CompatPresentationBackgroundInteraction {
    case automatic, enabled, disabled
    case enabledUpThroughHeight(CGFloat)
}

/// `scrollBounceBehavior` 的行为枚举（系统枚举是 iOS 16.4+，这里用本地镜像，
/// 调用点的 `.basedOnSize` 等裸字面量会自动解析到它）。
enum CompatScrollBounce {
    case basedOnSize, always, never
}

enum CompatPresentationAdaptation {
    case automatic, none, popover, sheet, fullScreenCover
}

extension View {
    @ViewBuilder
    func optionalEnvironmentObject<T: ObservableObject>(_ object: T?) -> some View {
        if let object {
            self.environmentObject(object)
        } else {
            self
        }
    }
}

#if os(iOS)
enum CompatAudioPermission {
    enum State { case granted, denied, undetermined }

    static var recordPermission: State {
        if #available(iOS 17.0, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            default: return .undetermined
            }
        } else {
            switch AVAudioSession.sharedInstance().recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            default: return .undetermined
            }
        }
    }

    static func requestRecordPermission() async -> Bool {
        if #available(iOS 17.0, *) {
            return await AVAudioApplication.requestRecordPermission()
        } else {
            return await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }
    }
}

extension View {
    @ViewBuilder
    func presentationCornerRadiusCompat(_ radius: CGFloat?) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 16.4, *) {
            self.presentationCornerRadius(radius)
        } else {
            self
        }
        #endif
    }

    @ViewBuilder
    func presentationCompactAdaptationCompat(_ adaptation: CompatPresentationAdaptation) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 16.4, *) {
            switch adaptation {
            case .automatic: self.presentationCompactAdaptation(.automatic)
            case .none: self.presentationCompactAdaptation(.none)
            case .popover: self.presentationCompactAdaptation(.popover)
            case .sheet: self.presentationCompactAdaptation(.sheet)
            case .fullScreenCover: self.presentationCompactAdaptation(.fullScreenCover)
            }
        } else {
            self
        }
        #endif
    }

    @ViewBuilder
    func navigationDestinationCompat<V: Hashable, D: View>(
        item: Binding<V?>,
        @ViewBuilder destination: @escaping (V) -> D
    ) -> some View {
        #if DSH_SDK16
        self.navigationDestination(isPresented: Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
        )) {
            if let value = item.wrappedValue {
                destination(value)
            }
        }
        #else
        if #available(iOS 17.0, *) {
            self.navigationDestination(item: item, destination: destination)
        } else {
            self.navigationDestination(isPresented: Binding(
                get: { item.wrappedValue != nil },
                set: { if !$0 { item.wrappedValue = nil } }
            )) {
                if let value = item.wrappedValue {
                    destination(value)
                }
            }
        }
        #endif
    }

    @ViewBuilder
    func searchableCompat(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        placement: SearchFieldPlacement = .automatic,
        prompt: LocalizedStringKey
    ) -> some View {
        #if DSH_SDK16
        self.searchable(text: text, placement: placement, prompt: prompt)
        #else
        if #available(iOS 17.0, *) {
            self.searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
        } else {
            self.searchable(text: text, placement: placement, prompt: prompt)
        }
        #endif
    }

    @ViewBuilder
    func searchableCompat(
        text: Binding<String>,
        isPresented: Binding<Bool>,
        placement: SearchFieldPlacement = .automatic,
        prompt: Text
    ) -> some View {
        #if DSH_SDK16
        self.searchable(text: text, placement: placement, prompt: prompt)
        #else
        if #available(iOS 17.0, *) {
            self.searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
        } else {
            self.searchable(text: text, placement: placement, prompt: prompt)
        }
        #endif
    }

    @ViewBuilder
    func contentMarginsCompat(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        #if DSH_SDK16
        self.padding(edges, length)
        #else
        if #available(iOS 17.0, *) {
            self.contentMargins(edges, length, for: .scrollContent)
        } else {
            self.padding(edges, length)
        }
        #endif
    }

    @ViewBuilder
    func containerRelativeFrameCompat(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        #if DSH_SDK16
        self.frame(minHeight: axes.contains(.vertical) ? UIScreen.main.bounds.height * 0.7 : nil, alignment: alignment)
        #else
        if #available(iOS 17.0, *) {
            self.containerRelativeFrame(axes, alignment: alignment)
        } else {
            self.frame(minHeight: axes.contains(.vertical) ? UIScreen.main.bounds.height * 0.7 : nil, alignment: alignment)
        }
        #endif
    }

    @ViewBuilder
    func scrollIndicatorsFlashCompat(onAppear: Bool) -> some View {
        #if DSH_SDK16
        self
        #else
        if #available(iOS 17.0, *) {
            self.scrollIndicatorsFlash(onAppear: onAppear)
        } else {
            self
        }
        #endif
    }
}
#endif

extension GeometryProxy {
    func scrollViewBoundsCompat() -> CGRect? {
        #if DSH_SDK16
        return nil
        #else
        if #available(iOS 17.0, watchOS 10.0, *) {
            return self.bounds(of: .scrollView)
        } else {
            return nil
        }
        #endif
    }
}

extension Path {
    func unionCompat(_ other: Path, eoFill: Bool = false) -> Path {
        #if DSH_SDK16
        var combined = self
        combined.addPath(other)
        return combined
        #else
        if #available(iOS 17.0, watchOS 10.0, *) {
            return self.union(other, eoFill: eoFill)
        } else {
            var combined = self
            combined.addPath(other)
            return combined
        }
        #endif
    }

    func subtractingCompat(_ other: Path, eoFill: Bool = false) -> Path {
        #if DSH_SDK16
        return self
        #else
        if #available(iOS 17.0, watchOS 10.0, *) {
            return self.subtracting(other, eoFill: eoFill)
        } else {
            return self
        }
        #endif
    }
}

// MARK: - 同名补位：SDK 16 里不存在的 iOS 17/18 成员
//
// 这两组 API 在 SDK 16 里连 `#available` 都写不了（符号不存在），而调用点
// 遍布 30 多个视图。与其改 100 多处调用，这里用同名扩展补上：iOS 17 SDK
// 编时系统版存在，扩展不参与（`#if` 关掉），调用点无需分叉。

#if DSH_SDK16

extension Animation {
    /// iOS 17 的 `.snappy`：近似的弹簧曲线（响应快、几乎不过冲）。
    static var snappy: Animation { .spring(response: 0.3, dampingFraction: 0.86) }

    static func snappy(duration: Double) -> Animation {
        .spring(response: duration, dampingFraction: 0.9)
    }

    /// iOS 17 的 `.smooth`：无过冲的缓动。
    static var smooth: Animation { .easeInOut(duration: 0.35) }

    static func smooth(duration: Double) -> Animation {
        .easeInOut(duration: duration)
    }
}

/// `onGeometryChange` 的取值载体：子视图量到的值顺 preference 上去。
private struct DshGeometryChangeKey<T: Equatable>: PreferenceKey {
    static var defaultValue: T? { nil }
    static func reduce(value: inout T?, nextValue: () -> T?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    /// iOS 18 的 `onGeometryChange(for:transform:action:)`：`background` 里挂一个
    /// `GeometryReader` 量尺寸，值经 preference 回到这里。它不改布局（背景层不参与
    /// 尺寸计算），回调时机与系统版一致（布局完成之后）。
    func onGeometryChange<T: Equatable>(
        for type: T.Type,
        transform: @escaping (GeometryProxy) -> T,
        action: @escaping (T) -> Void
    ) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(key: DshGeometryChangeKey<T>.self,
                                       value: transform(proxy))
            }
        )
        .onPreferenceChange(DshGeometryChangeKey<T>.self) { value in
            if let value { action(value) }
        }
    }
}

#endif
