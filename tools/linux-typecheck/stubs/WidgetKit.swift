@_exported import SwiftUI
public struct WidgetRenderingMode: Equatable, Sendable { let n: Int; public static let fullColor=Self(n:0), accented=Self(n:1), vibrant=Self(n:2) }
extension EnvironmentValues { public var widgetRenderingMode: WidgetRenderingMode { get {.fullColor} set {} }; public var widgetFamily: WidgetFamily { get {.systemSmall} set {} }; public var showsWidgetContainerBackground: Bool {true} }
public enum WidgetFamily: Int, Sendable, CaseIterable { case systemSmall, systemMedium, systemLarge, accessoryCircular, accessoryRectangular, accessoryInline }
public final class WidgetCenter: Sendable { public static let shared=WidgetCenter(); public func currentConfigurations() async throws -> [WidgetInfo] {[]}; public func reloadAllTimelines(){}; public func reloadTimelines(ofKind: String){} }
public struct WidgetAccentedRenderingMode: Sendable { public static let accented=Self(), desaturated=Self(), accentedDesaturated=Self(), fullColor=Self() }
extension View { nonisolated public func widgetAccentable(_ b: Bool = true) -> some View {self}; nonisolated public func widgetURL(_ u: URL?) -> some View {self}; nonisolated public func containerBackground<V: View>(for: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {self}; nonisolated public func containerBackground<S: ShapeStyle>(_ s: S, for: ContainerBackgroundPlacement) -> some View {self} }
public struct ContainerBackgroundPlacement: Sendable { public static let widget=Self() }
extension Image { public func widgetAccentedRenderingMode(_ m: WidgetAccentedRenderingMode?) -> some View {self} }
public struct WidgetInfo: Sendable, Hashable { public var kind: String {""}; public var family: WidgetFamily {.systemSmall} }
public final class ControlCenter: Sendable { public static let shared=ControlCenter(); public func reloadControls(ofKind: String){}; public func reloadAllControls(){} }
public struct AccessoryWidgetBackground: View { public init(){}; public var body: Never {fatalError()} }

// What only the widget extension uses.
public protocol TimelineEntry { var date: Date { get } }
public struct TimelineReloadPolicy: Equatable, Sendable { public static let atEnd=Self(), never=Self(); public static func after(_ d: Date) -> Self {.init()} }
public struct Timeline<E: TimelineEntry> { public init(entries: [E], policy: TimelineReloadPolicy){} }
extension Timeline: Sendable where E: Sendable {}
public struct TimelineProviderContext: Sendable { public var family: WidgetFamily {.systemSmall}; public var isPreview: Bool {false}; public var displaySize: CGSize {.zero} }
public protocol TimelineProvider {
    associatedtype Entry: TimelineEntry
    typealias Context = TimelineProviderContext
    func placeholder(in context: Context) -> Entry
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void)
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void)
}
@MainActor @preconcurrency public protocol WidgetConfiguration {}
@MainActor @preconcurrency public protocol Widget { associatedtype Body: WidgetConfiguration; var body: Body {get}; init() }
@MainActor @preconcurrency public protocol ControlWidgetConfiguration {}
@MainActor @preconcurrency public protocol ControlWidget { associatedtype Body: ControlWidgetConfiguration; var body: Body {get}; init() }
@MainActor @preconcurrency public protocol WidgetBundle { associatedtype Body: Widget; @WidgetBundleBuilder var body: Body {get}; init() }
extension WidgetBundle { public static func main(){} }
public struct ConfigurationX: WidgetConfiguration { public init(){} }
public struct WidgetX: Widget { public init(){}; public var body: ConfigurationX {.init()} }
@resultBuilder public struct WidgetBundleBuilder {
    public static func buildExpression<W: Widget>(_ w: W) -> WidgetX {fatalError()}
    public static func buildExpression<W: ControlWidget>(_ w: W) -> WidgetX {fatalError()}
    // Ten at a time, as the real one.
    public static func buildBlock(_ a: WidgetX, _ b: WidgetX? = nil, _ c: WidgetX? = nil, _ d: WidgetX? = nil, _ e: WidgetX? = nil, _ f: WidgetX? = nil,
                                  _ g: WidgetX? = nil, _ h: WidgetX? = nil, _ i: WidgetX? = nil, _ j: WidgetX? = nil) -> WidgetX {a}
}
public struct StaticConfiguration<C: View>: WidgetConfiguration { public init<P: TimelineProvider>(kind: String, provider: P, @ViewBuilder content: @escaping (P.Entry) -> C){} }
extension WidgetConfiguration {
    public func configurationDisplayName(_ s: LocalizedStringKey) -> some WidgetConfiguration { ConfigurationX() }
    public func description(_ s: LocalizedStringKey) -> some WidgetConfiguration { ConfigurationX() }
    public func supportedFamilies(_ f: [WidgetFamily]) -> some WidgetConfiguration { ConfigurationX() }
    public func contentMarginsDisabled() -> some WidgetConfiguration { ConfigurationX() }
}
extension ControlWidgetConfiguration {
    public func displayName(_ s: LocalizedStringResource) -> some ControlWidgetConfiguration { self }
    public func description(_ s: LocalizedStringResource) -> some ControlWidgetConfiguration { self }
}
public protocol ControlValueProvider: Sendable { associatedtype Value; var previewValue: Value {get}; func currentValue() async throws -> Value }
