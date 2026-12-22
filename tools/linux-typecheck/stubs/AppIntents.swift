@_exported import SwiftUI
import WidgetKit
public protocol IntentResult: Sendable {}
public protocol ProvidesDialog {}
public protocol PersistentlyIdentifiable {}
public struct IntentDescription: Sendable, ExpressibleByStringLiteral { public init(_ s: LocalizedStringResource){}; public init(stringLiteral: String){} }
public struct IntentDialog: Sendable, ExpressibleByStringInterpolation { public init(_ s: LocalizedStringResource){}; public init(stringLiteral: String){} }
public protocol AppIntent: Sendable { associatedtype R: IntentResult; static var title: LocalizedStringResource {get}; static var description: IntentDescription? {get}; init(); func perform() async throws -> R; static var openAppWhenRun: Bool {get} }
extension AppIntent { public static var description: IntentDescription? {nil}; public static var openAppWhenRun: Bool {false} }
public protocol OpenIntent: AppIntent {}
public protocol LiveActivityIntent: AppIntent {}
public struct ResX: IntentResult {}; public struct ResD: IntentResult, ProvidesDialog {}
extension IntentResult where Self == ResX { public static func result() -> Self {.init()} }
extension IntentResult where Self == ResD { public static func result(dialog: IntentDialog) -> Self {.init()} }
public struct TypeDisplayRepresentation: Sendable, ExpressibleByStringInterpolation { public init(stringLiteral: String){}; public init(name: LocalizedStringResource){} }
public struct DisplayRepresentation: Sendable, ExpressibleByStringInterpolation { public init(stringLiteral: String){}; public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil){} }
public protocol AppEnum: Sendable, Hashable, CaseIterable, RawRepresentable { static var typeDisplayRepresentation: TypeDisplayRepresentation {get}; static var caseDisplayRepresentations: [Self: DisplayRepresentation] {get} }
public protocol EntityQuery: Sendable { init() }; public protocol AppEntity: Sendable, Identifiable {}
@propertyWrapper public final class IntentParameter<V: Sendable>: @unchecked Sendable { public var wrappedValue: V { get {fatalError()} set {} }; public init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default d: V? = nil){}; public var projectedValue: IntentParameter<V> {self} }
extension AppIntent { public typealias Parameter = IntentParameter }
public struct AppShortcutPhrase: ExpressibleByStringInterpolation { public init(stringLiteral: String){}; public enum T { case applicationName }; public struct StringInterpolation: StringInterpolationProtocol { public init(literalCapacity: Int, interpolationCount: Int){}; public mutating func appendLiteral(_ s: String){}; public mutating func appendInterpolation(_ t: T){} }; public init(stringInterpolation: StringInterpolation){} }
public struct AppShortcut { public init(intent: some AppIntent, phrases: [AppShortcutPhrase], shortTitle: LocalizedStringResource, systemImageName: String){} }
@resultBuilder public struct AppShortcutsBuilder { public static func buildBlock(_ s: AppShortcut...) -> [AppShortcut] {s} }
public protocol AppShortcutsProvider { @AppShortcutsBuilder static var appShortcuts: [AppShortcut] {get}; static var shortcutTileColor: ShortcutTileColor {get} }
extension AppShortcutsProvider { public static var shortcutTileColor: ShortcutTileColor {.red}; public static func updateAppShortcutParameters(){} }
public enum ShortcutTileColor: Sendable { case red, blue, navy, grayBlue }
extension Button { public init<I: AppIntent>(intent: I, @ViewBuilder label: () -> Label){fatalError()} }

// What only the widget extension uses. (The real ones are in WidgetKit.)
public protocol WidgetConfigurationIntent: AppIntent {}
extension WidgetConfigurationIntent { public func perform() async throws -> some IntentResult { ResX() } }
public protocol AppIntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: WidgetConfigurationIntent
    typealias Context = TimelineProviderContext
    func placeholder(in context: Context) -> Entry
    func snapshot(for configuration: Intent, in context: Context) async -> Entry
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry>
}
public struct AppIntentConfiguration<C: View>: WidgetConfiguration { public init<P: AppIntentTimelineProvider>(kind: String, intent: P.Intent.Type = P.Intent.self, provider: P, @ViewBuilder content: @escaping (P.Entry) -> C){} }
public struct StaticControlConfiguration: ControlWidgetConfiguration {
    public init<C: View>(kind: String, @ViewBuilder content: @escaping () -> C){}
    public init<P: ControlValueProvider, C: View>(kind: String, provider: P, @ViewBuilder content: @escaping (P.Value) -> C){}
}
public struct ControlWidgetButton<L: View>: View { public init<A: AppIntent>(action: A, @ViewBuilder label: @escaping () -> L){}; public var body: Never {fatalError()} }
