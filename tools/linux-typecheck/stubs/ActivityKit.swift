@_exported import SwiftUI
import WidgetKit
public protocol ActivityAttributes: Codable, Hashable { associatedtype ContentState: Codable, Hashable, Sendable }
public enum ActivityState: Sendable { case active, ended, dismissed, stale, pending }
public struct ActivityContent<S: Codable & Hashable & Sendable>: Sendable { public var state: S; public var staleDate: Date?; public init(state: S, staleDate: Date?, relevanceScore: Double = 0){self.state=state;self.staleDate=staleDate} }
public struct ActivityUIDismissalPolicy: Sendable { public static let `default`=Self(), immediate=Self(); public static func after(_ d: Date) -> Self {.init()} }
public struct AlertConfiguration: Sendable {}
public struct ActivityAuthorizationInfo { public init(){}; public var areActivitiesEnabled: Bool {false} }
public final class Activity<A: ActivityAttributes>: @unchecked Sendable, Identifiable { init(){}; public var id: String {""}; public var attributes: A { fatalError() }; public var content: ActivityContent<A.ContentState> { fatalError() }; public var activityState: ActivityState {.active}; public static var activities: [Activity<A>] {[]}; public static func request(attributes: A, content: ActivityContent<A.ContentState>, pushType: Int? = nil) throws -> Activity<A> { fatalError() }; public func update(_ c: ActivityContent<A.ContentState>, alertConfiguration: AlertConfiguration? = nil) async {}; public func end(_ c: ActivityContent<A.ContentState>?, dismissalPolicy: ActivityUIDismissalPolicy = .default) async {} }

// What only the widget extension uses. (The real ones are in WidgetKit.)
public struct ActivityViewContext<A: ActivityAttributes> { public var attributes: A {fatalError()}; public var state: A.ContentState {fatalError()}; public var isStale: Bool {false}; public var activityID: String {""} }
public struct ActivityConfiguration<A: ActivityAttributes>: WidgetConfiguration { public init<C: View>(for: A.Type, @ViewBuilder content: @escaping (ActivityViewContext<A>) -> C, dynamicIsland: @escaping (ActivityViewContext<A>) -> DynamicIsland){} }
public struct DynamicIslandExpandedRegionPosition: Sendable { public static let leading=Self(), trailing=Self(), center=Self(), bottom=Self() }
public struct DynamicIslandMode: Sendable { public static let compactLeading=Self(), compactTrailing=Self(), expanded=Self(), minimal=Self() }
public struct DynamicIslandExpandedRegion<C: View> { public init(_ p: DynamicIslandExpandedRegionPosition, priority: Double = 0, @ViewBuilder content: () -> C){} }
public struct DynamicIslandExpandedContent {}
@resultBuilder public struct DynamicIslandExpandedContentBuilder { public static func buildBlock<each C: View>(_ c: repeat DynamicIslandExpandedRegion<each C>) -> DynamicIslandExpandedContent {.init()} }
public struct DynamicIsland {
    public init<L: View, T: View, M: View>(@DynamicIslandExpandedContentBuilder expanded: @escaping () -> DynamicIslandExpandedContent, @ViewBuilder compactLeading: @escaping () -> L, @ViewBuilder compactTrailing: @escaping () -> T, @ViewBuilder minimal: @escaping () -> M){}
    public func contentMargins(_ e: Edge.Set, _ l: CGFloat, for: DynamicIslandMode) -> DynamicIsland {self}
    public func keylineTint(_ c: Color?) -> DynamicIsland {self}
    public func widgetURL(_ u: URL?) -> DynamicIsland {self}
}
extension View { nonisolated public func activityBackgroundTint(_ c: Color?) -> some View {self}; nonisolated public func activitySystemActionForegroundColor(_ c: Color?) -> some View {self} }
