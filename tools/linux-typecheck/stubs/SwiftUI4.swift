import UniformTypeIdentifiers
// MARK: controls
public struct ButtonRole: Equatable, Sendable { public static let destructive=ButtonRole(), cancel=ButtonRole(), confirm=ButtonRole(), close=ButtonRole() }
public struct Button<Label: View>: View { public var body: Never { nb() } }
extension Button { public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label){}; public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label){} }
extension Button where Label == Text { public init(_ t: LocalizedStringKey, action: @escaping @MainActor () -> Void){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, action: @escaping @MainActor () -> Void){}; public init(_ t: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, role: ButtonRole?, action: @escaping @MainActor () -> Void){} }
extension Button where Label == SwiftUI.Label<Text, Image> { public init(_ t: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, systemImage: String, action: @escaping @MainActor () -> Void){}; public init(_ t: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void){} }
extension Button where Label == PrimitiveButtonStyleConfiguration.Label { public init(_ c: PrimitiveButtonStyleConfiguration){} }
public struct ButtonStyleConfiguration { public struct Label: View { public var body: Never { nb() } }; public let role: ButtonRole?; public let label: Label; public let isPressed: Bool }
public struct PrimitiveButtonStyleConfiguration { public struct Label: View { public var body: Never { nb() } }; public let role: ButtonRole?; public let label: Label; public func trigger(){} }
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ButtonStyleConfiguration }
@MainActor @preconcurrency public protocol PrimitiveButtonStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = PrimitiveButtonStyleConfiguration }
public struct PlainButtonStyle: PrimitiveButtonStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
public struct BorderlessButtonStyle: PrimitiveButtonStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
public struct BorderedButtonStyle: PrimitiveButtonStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
public struct GlassButtonStyle: PrimitiveButtonStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle {.init()} }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: BorderlessButtonStyle {.init()} }
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { public static var bordered: BorderedButtonStyle {.init()} }
extension PrimitiveButtonStyle where Self == GlassButtonStyle { public static var glass: GlassButtonStyle {.init()} }
public struct Label<Title: View, Icon: View>: View { public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon){}; public var body: Never { nb() } }
extension Label where Title == Text, Icon == Image { public init(_ t: LocalizedStringKey, systemImage: String){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, systemImage: String){}; public init(_ t: LocalizedStringKey, image: String){} }
public protocol LabelStyle {}
public struct TitleAndIconLabelStyle: LabelStyle { public init(){} }
public struct TitleOnlyLabelStyle: LabelStyle { public init(){} }
public struct IconOnlyLabelStyle: LabelStyle { public init(){} }
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: Self {.init()} }
extension LabelStyle where Self == TitleOnlyLabelStyle { public static var titleOnly: Self {.init()} }
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: Self {.init()} }
public struct LabeledContent<L: View, C: View>: View { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L){}; public var body: Never { nb() } }
extension LabeledContent where L == Text { public init(_ t: LocalizedStringKey, @ViewBuilder content: () -> C){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, @ViewBuilder content: () -> C){} }
extension LabeledContent where L == Text, C == Text { public init<S: StringProtocol>(_ t: LocalizedStringKey, value: S){}; @_disfavoredOverload public init<S: StringProtocol, S2: StringProtocol>(_ t: S, value: S2){} }
public struct Toggle<Label: View>: View { public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension Toggle where Label == Text { public init(_ t: LocalizedStringKey, isOn: Binding<Bool>){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, isOn: Binding<Bool>){} }
extension Toggle where Label == ToggleStyleConfiguration.Label { public init(_ c: ToggleStyleConfiguration){} }
public struct ToggleStyleConfiguration { public struct Label: View { public var body: Never { nb() } }; public let label: Label; public var isOn: Bool { get {false} nonmutating set {} } }
@MainActor @preconcurrency public protocol ToggleStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ToggleStyleConfiguration }
public struct SwitchToggleStyle: ToggleStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension ToggleStyle where Self == SwitchToggleStyle { public static var `switch`: Self {.init()} }
public struct Picker<Label: View, Sel: Hashable, Content: View>: View { public init(selection: Binding<Sel>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension Picker where Label == Text { public init(_ t: LocalizedStringKey, selection: Binding<Sel>, @ViewBuilder content: () -> Content){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, selection: Binding<Sel>, @ViewBuilder content: () -> Content){} }
public protocol PickerStyle {}
public struct WheelPickerStyle: PickerStyle {}; public struct MenuPickerStyle: PickerStyle {}; public struct InlinePickerStyle: PickerStyle {}; public struct SegmentedPickerStyle: PickerStyle {}; public struct NavigationLinkPickerStyle: PickerStyle {}
extension PickerStyle where Self == WheelPickerStyle { public static var wheel: Self {.init()} }
extension PickerStyle where Self == MenuPickerStyle { public static var menu: Self {.init()} }
extension PickerStyle where Self == InlinePickerStyle { public static var inline: Self {.init()} }
extension PickerStyle where Self == SegmentedPickerStyle { public static var segmented: Self {.init()} }
extension PickerStyle where Self == NavigationLinkPickerStyle { public static var navigationLink: Self {.init()} }
public struct DatePickerComponents: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt){self.rawValue=rawValue}; public static let hourAndMinute=DatePickerComponents(rawValue:1), date=DatePickerComponents(rawValue:2) }
public struct DatePicker<Label: View>: View { public typealias Components=DatePickerComponents; public init(selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute,.date], @ViewBuilder label: () -> Label){}; public init(selection: Binding<Date>, in: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute,.date], @ViewBuilder label: () -> Label){}; public init(selection: Binding<Date>, in: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute,.date], @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension DatePicker where Label == Text { public init(_ t: LocalizedStringKey, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}; public init(_ t: LocalizedStringKey, selection: Binding<Date>, in: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}; public init(_ t: LocalizedStringKey, selection: Binding<Date>, in: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}; public init(_ t: LocalizedStringKey, selection: Binding<Date>, in: PartialRangeFrom<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}
 @_disfavoredOverload public init<S: StringProtocol>(_ t: S, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, selection: Binding<Date>, in: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute,.date]){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, selection: Binding<Date>, in: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute,.date]){} }
public protocol DatePickerStyle {}
public struct GraphicalDatePickerStyle: DatePickerStyle {}; public struct WheelDatePickerStyle: DatePickerStyle {}; public struct CompactDatePickerStyle: DatePickerStyle {}
extension DatePickerStyle where Self == GraphicalDatePickerStyle { public static var graphical: Self {.init()} }
extension DatePickerStyle where Self == WheelDatePickerStyle { public static var wheel: Self {.init()} }
extension DatePickerStyle where Self == CompactDatePickerStyle { public static var compact: Self {.init()} }
public struct Slider<Label: View, V: View>: View { public var body: Never { nb() } }
extension Slider where Label == EmptyView, V == EmptyView { public init<T: BinaryFloatingPoint>(value: Binding<T>, in: ClosedRange<T> = 0...1, onEditingChanged: @escaping (Bool) -> Void = {_ in}) where T.Stride: BinaryFloatingPoint {}; public init<T: BinaryFloatingPoint>(value: Binding<T>, in: ClosedRange<T>, step: T.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = {_ in}) where T.Stride: BinaryFloatingPoint {} }
public struct Stepper<Label: View>: View { public init<V: Strideable>(value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = {_ in}){}; public init(@ViewBuilder label: () -> Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = {_ in}){}; public var body: Never { nb() } }
extension Stepper where Label == Text { public init<V: Strideable>(_ t: LocalizedStringKey, value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = {_ in}){}; @_disfavoredOverload public init<S: StringProtocol, V: Strideable>(_ t: S, value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = {_ in}){} }
public struct TextField<Label: View>: View { public var body: Never { nb() } }
extension TextField where Label == Text { public init(_ t: LocalizedStringKey, text: Binding<String>){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, text: Binding<String>){}; public init(_ t: LocalizedStringKey, text: Binding<String>, prompt: Text?){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, text: Binding<String>, prompt: Text?){}; public init(_ t: LocalizedStringKey, text: Binding<String>, axis: Axis){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, text: Binding<String>, axis: Axis){}; public init(_ t: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, text: Binding<String>, prompt: Text?, axis: Axis){}; public init<F: ParseableFormatStyle>(_ t: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F.FormatOutput == String {}; public init<F: ParseableFormatStyle>(_ t: LocalizedStringKey, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where F.FormatOutput == String {} }
public struct SecureField<Label: View>: View { public var body: Never { nb() } }
public struct TextEditor: View { public init(text: Binding<String>){}; public var body: Never { nb() } }
public protocol TextFieldStyle {}
public struct PlainTextFieldStyle: TextFieldStyle {}; public struct RoundedBorderTextFieldStyle: TextFieldStyle {}
extension TextFieldStyle where Self == PlainTextFieldStyle { public static var plain: Self {.init()} }
extension TextFieldStyle where Self == RoundedBorderTextFieldStyle { public static var roundedBorder: Self {.init()} }
public struct ProgressView<L: View, C: View>: View { public var body: Never { nb() } }
extension ProgressView where L == EmptyView, C == EmptyView { public init(){}; public init<V: BinaryFloatingPoint>(value: V?, total: V = 1){} }
extension ProgressView where C == EmptyView { public init(@ViewBuilder label: () -> L){} }
extension ProgressView where L == Text, C == EmptyView { public init(_ t: LocalizedStringKey){}; public init<V: BinaryFloatingPoint>(_ t: LocalizedStringKey, value: V?, total: V = 1){} }
extension ProgressView where L == EmptyView, C == EmptyView { public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true){} }
extension ProgressView { public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> C){} }
@MainActor @preconcurrency public protocol ProgressViewStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ProgressViewStyleConfiguration }
public struct ProgressViewStyleConfiguration { public let fractionCompleted: Double? }
public struct LinearProgressViewStyle: ProgressViewStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
public struct CircularProgressViewStyle: ProgressViewStyle { public init(){}; public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension ProgressViewStyle where Self == LinearProgressViewStyle { public static var linear: Self {.init()} }
extension ProgressViewStyle where Self == CircularProgressViewStyle { public static var circular: Self {.init()} }
public struct Menu<Label: View, Content: View>: View { public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label){}; public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping () -> Void){}; public var body: Never { nb() } }
extension Menu where Label == Text { public init(_ t: LocalizedStringKey, @ViewBuilder content: () -> Content){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, @ViewBuilder content: () -> Content){} }
extension Menu where Label == SwiftUI.Label<Text, Image> { public init(_ t: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content){} }
public struct DisclosureGroup<Label: View, Content: View>: View { public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label){}; public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension DisclosureGroup where Label == Text { public init(_ t: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, @ViewBuilder content: @escaping () -> Content){}; public init(_ t: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content){} }
public struct Link<Label: View>: View { public init(destination: URL, @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension Link where Label == Text { public init(_ t: LocalizedStringKey, destination: URL){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, destination: URL){} }
public protocol TransferRepresentation: Sendable { associatedtype Item }
public struct DataRepresentation<Item>: TransferRepresentation { public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data){}; public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item){} }
public struct ProxyRepresentation<Item>: TransferRepresentation { public init<P: Transferable>(exporting: @escaping @Sendable (Item) throws -> P){} }
extension TransferRepresentation { public func suggestedFileName(_ s: String) -> some TransferRepresentation {self} }
public struct EditButton: View { public init(){}; public var body: Never { nb() } }
extension AttributedString { public var font: Font? { get {nil} set {} }; public var foregroundColor: Color? { get {nil} set {} }; public var tracking: CGFloat? { get {nil} set {} } }
public protocol Transferable: Sendable { associatedtype Rep: TransferRepresentation; static var transferRepresentation: Rep {get} }
public struct _SelfRep: TransferRepresentation { public typealias Item=Data }
extension Transferable where Rep == _SelfRep { public static var transferRepresentation: _SelfRep {_SelfRep()} }
extension String: Transferable {}; extension Data: Transferable {}; extension URL: Transferable {}; extension Image: Transferable {}
public struct SharePreview<I: Transferable, C: Transferable>: Sendable { }
extension SharePreview where I == Never, C == Never { public init(_ t: LocalizedStringKey){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S){} }
extension SharePreview where C == Never { public init(_ t: LocalizedStringKey, image: I){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, image: I){} }
extension Never: Transferable {}
public struct ShareLink<D: RandomAccessCollection, PI: Transferable, PC: Transferable, Label: View>: View { public var body: Never { nb() } }
extension ShareLink where PI == Never, PC == Never { public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where D == CollectionOfOne<URL> {}; public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) where D == CollectionOfOne<String> {} }
extension ShareLink { public init<I: Transferable>(item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PI,PC>, @ViewBuilder label: () -> Label) where D == CollectionOfOne<I> {} }
extension ShareLink where Label == Text { public init<I: Transferable>(_ t: LocalizedStringKey, item: I, subject: Text? = nil, message: Text? = nil, preview: SharePreview<PI,PC>) where D == CollectionOfOne<I> {} }
extension ShareLink where Label == Text, PI == Never, PC == Never { public init(_ t: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) where D == CollectionOfOne<URL> {}; public init(_ t: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) where D == CollectionOfOne<String> {} }
public struct ContentUnavailableView<L: View, D: View, A: View>: View { public init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = {EmptyView()}, @ViewBuilder actions: () -> A = {EmptyView()}){}; public var body: Never { nb() } }
// MARK: nav
public struct NavigationPath: Equatable { public init(){}; public var count: Int {0}; public var isEmpty: Bool {true}; public mutating func append<V: Hashable>(_ v: V){}; public mutating func removeLast(_ k: Int = 1){} }
public struct NavigationStack<Data, Root: View>: View { public var body: Never { nb() } }
extension NavigationStack { public init(@ViewBuilder root: () -> Root) where Data == NavigationPath {}; public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) where Data == NavigationPath {}; public init(path: Binding<Data>, @ViewBuilder root: () -> Root) where Data: MutableCollection & RandomAccessCollection & RangeReplaceableCollection, Data.Element: Hashable {} }
public struct NavigationLink<Label: View, Destination: View>: View { public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label){}; public init(destination: Destination, @ViewBuilder label: () -> Label){}; public var body: Never { nb() } }
extension NavigationLink where Destination == Never { public init<P: Hashable>(value: P?, @ViewBuilder label: () -> Label){} }
extension NavigationLink where Label == Text, Destination == Never { public init<P: Hashable>(_ t: LocalizedStringKey, value: P?){}; @_disfavoredOverload public init<S: StringProtocol, P: Hashable>(_ t: S, value: P?){} }
extension NavigationLink where Label == Text { public init(_ t: LocalizedStringKey, @ViewBuilder destination: () -> Destination){}; @_disfavoredOverload public init<S: StringProtocol>(_ t: S, @ViewBuilder destination: () -> Destination){}; public init(_ t: LocalizedStringKey, destination: Destination){} }
public protocol NavigationTransition {}
public struct ZoomNavigationTransition: NavigationTransition {}; public struct AutomaticNavigationTransition: NavigationTransition {}
extension NavigationTransition where Self == ZoomNavigationTransition { public static func zoom(sourceID: some Hashable, in: Namespace.ID) -> Self {.init()} }
extension NavigationTransition where Self == AutomaticNavigationTransition { public static var automatic: Self {.init()} }
public struct ToolbarItemPlacement { public static let automatic=ToolbarItemPlacement(), principal=ToolbarItemPlacement(), topBarLeading=ToolbarItemPlacement(), topBarTrailing=ToolbarItemPlacement(), cancellationAction=ToolbarItemPlacement(), confirmationAction=ToolbarItemPlacement(), destructiveAction=ToolbarItemPlacement(), primaryAction=ToolbarItemPlacement(), keyboard=ToolbarItemPlacement(), bottomBar=ToolbarItemPlacement(), navigation=ToolbarItemPlacement() }
@MainActor @preconcurrency public protocol ToolbarContent { associatedtype Body: ToolbarContent; @ToolbarContentBuilder var body: Body {get} }
extension Never: ToolbarContent {}
public struct ToolbarItem<ID, Content: View>: ToolbarContent { public typealias Body = Never; public var body: Never { nb() } }
extension ToolbarItem where ID == () { public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content){} }
public struct ToolbarItemGroup<Content: View>: ToolbarContent { public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content){}; public var body: Never { nb() } }
public struct ToolbarSpacer: ToolbarContent { public init(_ s: Int = 0, placement: ToolbarItemPlacement = .automatic){}; public var body: Never { nb() } }
public struct TupleTC<T>: ToolbarContent { public var body: Never { nb() } }
extension Optional: ToolbarContent where Wrapped: ToolbarContent { public var body: Never { nb() } }
extension _ConditionalContent: ToolbarContent where A: ToolbarContent, B: ToolbarContent { public var body: Never { nb() } }
@resultBuilder public struct ToolbarContentBuilder { public static func buildExpression<C: ToolbarContent>(_ c: C) -> C {c}; public static func buildBlock<C: ToolbarContent>(_ c: C) -> C {c}; public static func buildBlock<A: ToolbarContent,B: ToolbarContent>(_ a: A,_ b: B) -> some ToolbarContent {TupleTC<(A,B)>()}; public static func buildBlock<A: ToolbarContent,B: ToolbarContent,C: ToolbarContent>(_ a: A,_ b: B,_ c: C) -> some ToolbarContent {TupleTC<(A,B,C)>()}; public static func buildIf<C: ToolbarContent>(_ c: C?) -> C? {c}; public static func buildEither<T: ToolbarContent, F: ToolbarContent>(first: T) -> _ConditionalContent<T,F> {_ConditionalContent(.a(first))}; public static func buildEither<T: ToolbarContent, F: ToolbarContent>(second: F) -> _ConditionalContent<T,F> {_ConditionalContent(.b(second))} }
public struct ToolbarPlacement { public static let navigationBar=ToolbarPlacement(), tabBar=ToolbarPlacement(), bottomBar=ToolbarPlacement(), automatic=ToolbarPlacement() }
public struct NavigationBarItem { public enum TitleDisplayMode: Sendable { case automatic, inline, large } }
public enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }
public struct SearchFieldPlacement: Sendable { public static let automatic=SearchFieldPlacement(); public struct NavigationBarDrawerDisplayMode: Sendable { public static let always=NavigationBarDrawerDisplayMode(), automatic=NavigationBarDrawerDisplayMode() }; public static func navigationBarDrawer(displayMode: NavigationBarDrawerDisplayMode) -> SearchFieldPlacement {.automatic} }
public struct PresentationDetent: Hashable, Sendable { public static let large=PresentationDetent(), medium=PresentationDetent(); public static func height(_ h: CGFloat) -> PresentationDetent {.large}; public static func fraction(_ h: CGFloat) -> PresentationDetent {.large} }
public struct PresentationAdaptation: Sendable { public static let none=PresentationAdaptation(), sheet=PresentationAdaptation(), popover=PresentationAdaptation(), automatic=PresentationAdaptation() }
public struct PresentationBackgroundInteraction: Sendable { public static let enabled=PresentationBackgroundInteraction(), disabled=PresentationBackgroundInteraction() }
public struct PresentationContentInteraction: Sendable { public static let scrolls=PresentationContentInteraction(), resizes=PresentationContentInteraction() }
public enum PopoverAttachmentAnchor { case rect(Anchor<CGRect>.Source), point(UnitPoint) }
public protocol ListStyle {}
public struct PlainListStyle: ListStyle {}; public struct InsetGroupedListStyle: ListStyle {}; public struct GroupedListStyle: ListStyle {}
extension ListStyle where Self == PlainListStyle { public static var plain: Self {.init()} }
extension ListStyle where Self == InsetGroupedListStyle { public static var insetGrouped: Self {.init()} }
extension ListStyle where Self == GroupedListStyle { public static var grouped: Self {.init()} }
// MARK: gestures
@MainActor @preconcurrency public protocol Gesture<Value> { associatedtype Value; associatedtype Body: Gesture; var body: Body {get} }
extension Never: Gesture { public typealias Value = Never }
public struct _EndedGesture<G: Gesture>: Gesture { public typealias Value=G.Value; public var body: Never { nb() } }
public struct GestureStateGesture<G: Gesture, S>: Gesture { public typealias Value=G.Value; public var body: Never { nb() } }
extension Gesture { public nonisolated func onEnded(_ a: @escaping (Value) -> Void) -> _EndedGesture<Self> {.init()}; public nonisolated func onChanged(_ a: @escaping (Value) -> Void) -> _EndedGesture<Self> where Value: Equatable {.init()}; public nonisolated func updating<S>(_ s: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void) -> GestureStateGesture<Self,S> {.init()}; public nonisolated func simultaneously<O: Gesture>(with: O) -> SimultaneousGesture<Self,O> {.init()}; public nonisolated func sequenced<O: Gesture>(before: O) -> SequenceGesture<Self,O> {.init()}; public nonisolated func exclusively<O: Gesture>(before: O) -> ExclusiveGesture<Self,O> {.init()} }
public struct SimultaneousGesture<A: Gesture,B: Gesture>: Gesture { public struct Value { public var first: A.Value?, second: B.Value? }; public var body: Never { nb() } }
public struct SequenceGesture<A: Gesture,B: Gesture>: Gesture { public enum Value { case first(A.Value), second(A.Value, B.Value?) }; public var body: Never { nb() } }
extension SequenceGesture.Value: Equatable where A.Value: Equatable, B.Value: Equatable {}
public struct ExclusiveGesture<A: Gesture,B: Gesture>: Gesture { public enum Value { case first(A.Value), second(B.Value) }; public var body: Never { nb() } }
public struct DragGesture: Gesture { public struct Value: Equatable, Sendable { public var time: Date {Date()}; public var location: CGPoint {.zero}; public var startLocation: CGPoint {.zero}; public var translation: CGSize {.zero}; public var velocity: CGSize {.zero}; public var predictedEndLocation: CGPoint {.zero}; public var predictedEndTranslation: CGSize {.zero} }; public nonisolated init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local){}; public nonisolated init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local){}; public var body: Never { nb() } }
public struct TapGesture: Gesture { public typealias Value=Void; public nonisolated init(count: Int = 1){}; public var body: Never { nb() } }
public struct SpatialTapGesture: Gesture { public struct Value: Equatable, Sendable { public var location: CGPoint {.zero} }; public nonisolated init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local){}; public var body: Never { nb() } }
public struct LongPressGesture: Gesture { public typealias Value=Bool; public nonisolated init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10){}; public var body: Never { nb() } }
public struct MagnifyGesture: Gesture { public struct Value: Equatable, Sendable { public var magnification: CGFloat {1}; public var startAnchor: UnitPoint {.center} }; public nonisolated init(minimumScaleDelta: CGFloat = 0.01){}; public var body: Never { nb() } }
public struct GestureMask: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32){self.rawValue=rawValue}; public static let none=GestureMask([]), gesture=GestureMask(rawValue:1), subviews=GestureMask(rawValue:2), all=GestureMask(rawValue:3) }
// MARK: canvas
public struct Canvas<Symbols: View>: View { public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void, @ViewBuilder symbols: () -> Symbols){}; public var body: Never { nb() } }
extension Canvas where Symbols == EmptyView { public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void){} }
public struct GraphicsContext { public struct Shading: Sendable { public static func color(_ c: Color) -> Shading {.init()}; public static func color(white: Double, opacity: Double = 1) -> Shading {.init()}; public static func color(red: Double, green: Double, blue: Double, opacity: Double = 1) -> Shading {.init()}; public static func style<S: ShapeStyle>(_ s: S) -> Shading {.init()}; public static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint, options: GradientOptions = .init()) -> Shading {.init()}; public static func radialGradient(_ g: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, options: GradientOptions = .init()) -> Shading {.init()}; public static func conicGradient(_ g: Gradient, center: CGPoint, angle: Angle = Angle(), options: GradientOptions = .init()) -> Shading {.init()}; public static var foreground: Shading {.init()}; public static func palette(_ a: [Shading]) -> Shading {.init()}; public static func tiledImage(_ i: Image, origin: CGPoint = .zero, sourceRect: CGRect = .zero, scale: CGFloat = 1) -> Shading {.init()} }
 public struct GradientOptions: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32){self.rawValue=rawValue} }; public struct ClipOptions: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32){self.rawValue=rawValue}; public static let inverse=ClipOptions(rawValue:1) }; public struct BlendMode: Equatable, Sendable { public static var normal: Self {.init()}; public static var destinationOut: Self {.init()}; public static var plusLighter: Self {.init()}; public static var screen: Self {.init()}; public static var multiply: Self {.init()}; public static var overlay: Self {.init()}; public static var sourceAtop: Self {.init()}; public static var softLight: Self {.init()}; public static var clear: Self {.init()}; public static var lighten: Self {.init()} ; public static var copy: Self {.init()} }
 public struct Filter: Sendable { public static func blur(radius: CGFloat, options: Int = 0) -> Filter {.init()}; public static func shadow(color: Color = Color(white:0,opacity:0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0, blendMode: BlendMode = .normal, options: Int = 0) -> Filter {.init()}; public static func colorMultiply(_ c: Color) -> Filter {.init()}; public static func brightness(_ d: Double) -> Filter {.init()}; public static func saturation(_ d: Double) -> Filter {.init()}; public static func grayscale(_ d: Double) -> Filter {.init()}; public static func contrast(_ d: Double) -> Filter {.init()} }
 public struct ResolvedText { public var shading: Shading; public func measure(in: CGSize) -> CGSize {.zero}; public func firstBaseline(in: CGSize) -> CGFloat {0} }; public struct ResolvedImage { public var size: CGSize {.zero}; public var shading: Shading?; public let baseline: CGFloat = 0 }; public struct ResolvedSymbol { public var size: CGSize {.zero} }
 public var opacity: Double = 1; public var blendMode: BlendMode = .normal; public var environment: EnvironmentValues {EnvironmentValues()}; public var transform: CGAffineTransform = .identity; public var clipBoundingRect: CGRect {.zero}
 public mutating func translateBy(x: CGFloat, y: CGFloat){}; public mutating func scaleBy(x: CGFloat, y: CGFloat){}; public mutating func rotate(by: Angle){}; public mutating func concatenate(_ t: CGAffineTransform){}; public mutating func clip(to: Path, style: FillStyle = FillStyle(), options: ClipOptions = .init()){}; public mutating func clipToLayer(opacity: Double = 1, options: ClipOptions = .init(), content: (inout GraphicsContext) throws -> Void) rethrows {}; public mutating func addFilter(_ f: Filter, options: Int = 0){}; public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {}
 public func fill(_ p: Path, with: Shading, style: FillStyle = FillStyle()){}; public func stroke(_ p: Path, with: Shading, style: StrokeStyle){}; public func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1){}; public func resolve(_ t: Text) -> ResolvedText {ResolvedText(shading:.init())}; public func resolve(_ t: Image) -> ResolvedImage {ResolvedImage()}; public func resolveSymbol<I: Hashable>(id: I) -> ResolvedSymbol? {nil}; public func draw(_ t: ResolvedText, in: CGRect){}; public func draw(_ t: ResolvedText, at: CGPoint, anchor: UnitPoint = .center){}; public func draw(_ t: Text, in: CGRect){}; public func draw(_ t: Text, at: CGPoint, anchor: UnitPoint = .center){}; public func draw(_ t: Image, in: CGRect, style: FillStyle = FillStyle()){}; public func draw(_ t: Image, at: CGPoint, anchor: UnitPoint = .center){}; public func draw(_ t: ResolvedImage, in: CGRect, style: FillStyle = FillStyle()){}; public func draw(_ t: ResolvedImage, at: CGPoint, anchor: UnitPoint = .center){}; public func draw(_ s: ResolvedSymbol, at: CGPoint, anchor: UnitPoint = .center){}; public func draw(_ s: ResolvedSymbol, in: CGRect){}; public func draw(_ l: Text.Layout.Line, options: Int = 0){}; public func draw(_ l: Text.Layout.Run, options: Int = 0){}; public func draw(_ l: Text.Layout.RunSlice, options: Int = 0){}; public func withCGContext(content: (CGContext) throws -> Void) rethrows {} }
// MARK: timeline
public protocol TimelineSchedule { associatedtype Entries: Sequence where Entries.Element == Date; func entries(from: Date, mode: TimelineScheduleMode) -> Entries; typealias Mode = TimelineScheduleMode }
public enum TimelineScheduleMode: Sendable { case normal, lowFrequency }
public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable { public init(from: Date, by: TimeInterval){}; public func entries(from: Date, mode: TimelineScheduleMode) -> [Date] {[]} }
public struct AnimationTimelineSchedule: TimelineSchedule, Sendable { public init(minimumInterval: Double? = nil, paused: Bool = false){}; public func entries(from: Date, mode: TimelineScheduleMode) -> [Date] {[]} }
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable { public func entries(from: Date, mode: TimelineScheduleMode) -> [Date] {[]} }
public struct ExplicitTimelineSchedule<E: Sequence>: TimelineSchedule where E.Element == Date { public func entries(from: Date, mode: TimelineScheduleMode) -> [Date] {[]} }
extension TimelineSchedule where Self == PeriodicTimelineSchedule { public static func periodic(from: Date, by: TimeInterval) -> Self {.init(from:from,by:by)} }
extension TimelineSchedule where Self == AnimationTimelineSchedule { public static var animation: Self {.init()}; public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> Self {.init()} }
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: Self {.init()} }
extension TimelineSchedule { public static func explicit<S: Sequence>(_ d: S) -> ExplicitTimelineSchedule<S> where Self == ExplicitTimelineSchedule<S>, S.Element == Date {.init()} }
public enum TimelineViewCadence: Comparable, Sendable { case live, seconds, minutes }
public struct TimelineViewContext { public let date: Date; public let cadence: TimelineViewCadence }
public struct TimelineView<S: TimelineSchedule, C: View>: View { public typealias Context=TimelineViewContext; public init(_ s: S, @ViewBuilder content: @escaping (TimelineViewContext) -> C){}; public var body: Never { nb() } }
// MARK: representable
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType: UIView; associatedtype Coordinator = Void; func makeUIView(context: Context) -> UIViewType; func updateUIView(_ v: UIViewType, context: Context); func makeCoordinator() -> Coordinator; static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator); func sizeThatFits(_ p: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize?; typealias Context = UIViewRepresentableContext<Self> }
extension UIViewRepresentable { public static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator){}; public func sizeThatFits(_ p: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? {nil}; public var body: Never { nb() } }
extension UIViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public struct UIViewRepresentableContext<R: UIViewRepresentable> { public var coordinator: R.Coordinator; public var environment: EnvironmentValues; public var transaction: Transaction }
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never { associatedtype UIViewControllerType: UIViewController; associatedtype Coordinator = Void; func makeUIViewController(context: Context) -> UIViewControllerType; func updateUIViewController(_ v: UIViewControllerType, context: Context); func makeCoordinator() -> Coordinator; static func dismantleUIViewController(_ v: UIViewControllerType, coordinator: Coordinator); typealias Context = UIViewControllerRepresentableContext<Self> }
extension UIViewControllerRepresentable { public static func dismantleUIViewController(_ v: UIViewControllerType, coordinator: Coordinator){}; public var body: Never { nb() } }
extension UIViewControllerRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> { public var coordinator: R.Coordinator; public var environment: EnvironmentValues }
@MainActor @preconcurrency public protocol UIGestureRecognizerRepresentable: Gesture where Value == Void, Body == Never { associatedtype UIGestureRecognizerType: UIGestureRecognizer; associatedtype Coordinator = Void; func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType; func updateUIGestureRecognizer(_ r: UIGestureRecognizerType, context: Context); func handleUIGestureRecognizerAction(_ r: UIGestureRecognizerType, context: Context); func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator; typealias Context = UIGestureRecognizerRepresentableContext<Self>; typealias CoordinateSpaceConverter = UIGestureRecognizerRepresentableCoordinateSpaceConverter }
extension UIGestureRecognizerRepresentable { public func updateUIGestureRecognizer(_ r: UIGestureRecognizerType, context: Context){}; public func handleUIGestureRecognizerAction(_ r: UIGestureRecognizerType, context: Context){}; public var body: Never { nb() } }
extension UIGestureRecognizerRepresentable where Coordinator == Void { public func makeCoordinator(converter: CoordinateSpaceConverter) {} }
@MainActor @preconcurrency public struct UIGestureRecognizerRepresentableContext<R: UIGestureRecognizerRepresentable> { public let coordinator: R.Coordinator; public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter }
@MainActor @preconcurrency public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter { public var localLocation: CGPoint {.zero}; public var localTranslation: CGPoint? {nil}; public var localVelocity: CGPoint? {nil}; public func location(in: some CoordinateSpaceProtocol) -> CGPoint {.zero} }
@MainActor public class UIHostingController<C: View>: UIViewController { public init(rootView: C){super.init(nibName:nil,bundle:nil)}; public var rootView: C { fatalError() }; public func sizeThatFits(in s: CGSize) -> CGSize {s}; public var sizingOptions: Int = 0 }
// MARK: app
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; @SceneBuilder var body: Body {get}; init() }
extension App { public static func main(){} }
@MainActor @preconcurrency public protocol Scene { associatedtype Body: Scene; @SceneBuilder var body: Body {get} }
extension Never: Scene {}
@resultBuilder public struct SceneBuilder { public static func buildBlock<C: Scene>(_ c: C) -> C {c}; public static func buildExpression<C: Scene>(_ c: C) -> C {c} }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: @escaping () -> C){}; public var body: Never { nb() } }
extension Scene { nonisolated public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V,V) -> Void) -> some Scene {self}; nonisolated public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some Scene {self}; nonisolated public func environment<T: AnyObject & Observable>(_ t: T?) -> some Scene {self}; nonisolated public func backgroundTask<D,R>(_ t: BackgroundTask<D,R>, action: @escaping @Sendable (D) async -> R) -> some Scene {self} }
public struct BackgroundTask<D: Sendable,R: Sendable> { }
extension BackgroundTask { public static func appRefresh(_ s: String) -> BackgroundTask<Void,Void> {.init()} }
@MainActor @preconcurrency @propertyWrapper public struct UIApplicationDelegateAdaptor<D: NSObject & UIApplicationDelegate>: DynamicProperty { public init(_ t: D.Type = D.self){}; public var wrappedValue: D { fatalError() } }
public struct AccessibilityTraits: SetAlgebra, Sendable { var s: Swift.Set<Int> = []; public init(){}; init(_ i: Int){s=[i]}; public typealias Element=AccessibilityTraits; public typealias ArrayLiteralElement=AccessibilityTraits; public static let isButton=AccessibilityTraits(1), isHeader=AccessibilityTraits(2), isSelected=AccessibilityTraits(3), isLink=AccessibilityTraits(4), isImage=AccessibilityTraits(5), isStaticText=AccessibilityTraits(6), updatesFrequently=AccessibilityTraits(7), allowsDirectInteraction=AccessibilityTraits(8), isModal=AccessibilityTraits(9), isToggle=AccessibilityTraits(10), isSummaryElement=AccessibilityTraits(11), startsMediaSession=AccessibilityTraits(12), isKeyboardKey=AccessibilityTraits(13), isSearchField=AccessibilityTraits(14), playsSound=AccessibilityTraits(15), isTabBar=AccessibilityTraits(16)
 public func union(_ o: Self) -> Self {var x=self;x.formUnion(o);return x}; public mutating func formUnion(_ o: Self){s.formUnion(o.s)}; public func intersection(_ o: Self) -> Self {var x=self;x.s.formIntersection(o.s);return x}; public func symmetricDifference(_ o: Self) -> Self {self}; public mutating func formIntersection(_ o: Self){}; public mutating func formSymmetricDifference(_ o: Self){}; public func contains(_ m: Self) -> Bool {m.s.isSubset(of:s)}; public mutating func insert(_ n: Self) -> (inserted: Bool, memberAfterInsert: Self) {formUnion(n);return (true,n)}; public mutating func remove(_ m: Self) -> Self? {nil}; public mutating func update(with n: Self) -> Self? {nil} }
public struct AccessibilityChildBehavior: Hashable, Sendable { public static let ignore=AccessibilityChildBehavior(), contain=AccessibilityChildBehavior(), combine=AccessibilityChildBehavior() }
public struct AccessibilityActionKind: Equatable, Sendable { public static let `default`=AccessibilityActionKind(), escape=AccessibilityActionKind(), magicTap=AccessibilityActionKind(); public init(named: Text){}; init(){} }
public enum AccessibilityAdjustmentDirection: Hashable, Sendable { case increment, decrement }
public enum AccessibilityHeadingLevel: UInt, Sendable { case unspecified, h1, h2, h3 }
public struct AccessibilityNotification { public struct Announcement: Sendable { public init(_ s: String){}; public init(_ s: LocalizedStringResource){}; public init(_ s: AttributedString){}; public func post(){} }; public struct ScreenChanged { public init(_ x: Any? = nil){}; public func post(){} }; public struct LayoutChanged { public init(_ x: Any? = nil){}; public func post(){} } }
public struct SubmitLabel: Sendable { public static var done: Self {.init()}; public static var next: Self {.init()}; public static var search: Self {.init()}; public static var go: Self {.init()}; public static var `continue`: Self {.init()}; public static var `return`: Self {.init()} }
public struct TextInputAutocapitalization: Sendable { public static var never: Self {.init()}; public static var words: Self {.init()}; public static var sentences: Self {.init()}; public static var characters: Self {.init()} }
public struct ButtonRepeatBehavior: Hashable, Sendable { public static let automatic=ButtonRepeatBehavior(), enabled=ButtonRepeatBehavior(), disabled=ButtonRepeatBehavior() }
public struct MenuOrder: Equatable, Hashable, Sendable { public static let automatic=MenuOrder(), priority=MenuOrder(), fixed=MenuOrder() }
public struct ControlSize: Hashable, Sendable { public static let mini=ControlSize(), small=ControlSize(), regular=ControlSize(), large=ControlSize(), extraLarge=ControlSize() }
public struct TextSelectability { }
public protocol TextSelectabilityP {}
public struct EnabledTextSelectability: TextSelectabilityP {}
public struct DisabledTextSelectability: TextSelectabilityP {}
extension TextSelectabilityP where Self == EnabledTextSelectability { public static var enabled: Self {.init()} }
extension TextSelectabilityP where Self == DisabledTextSelectability { public static var disabled: Self {.init()} }
public enum BlendMode: Sendable { case normal, multiply, screen, overlay, darken, lighten, plusLighter, plusDarker, destinationOut, destinationOver, softLight, hardLight, luminosity, color, sourceAtop }
public enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
public struct MatchedGeometryProperties: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32){self.rawValue=rawValue}; public static let position=MatchedGeometryProperties(rawValue:1), size=MatchedGeometryProperties(rawValue:2), frame=MatchedGeometryProperties(rawValue:3) }
public struct ContentShapeKinds: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int){self.rawValue=rawValue}; public static let interaction=ContentShapeKinds(rawValue:1), dragPreview=ContentShapeKinds(rawValue:2), contextMenuPreview=ContentShapeKinds(rawValue:4), hoverEffect=ContentShapeKinds(rawValue:8), accessibility=ContentShapeKinds(rawValue:16) }
public struct SafeAreaRegions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt){self.rawValue=rawValue}; public static let container=SafeAreaRegions(rawValue:1), keyboard=SafeAreaRegions(rawValue:2), all=SafeAreaRegions(rawValue:3) }
public struct Glass: Equatable, Sendable { public static var regular: Glass {.init()}; public static var clear: Glass {.init()}; public static var identity: Glass {.init()}; public func tint(_ c: Color?) -> Glass {self}; public func interactive(_ b: Bool = true) -> Glass {self} }
public struct DefaultGlassEffectShape: Shape { public nonisolated init(){}; public nonisolated func path(in r: CGRect) -> Path {Path(r)} }
public struct SensoryFeedback: Equatable, Sendable { public static let success=SensoryFeedback(), selection=SensoryFeedback() }
public struct HoverEffect {}
public struct TextSizeCategory {}
public struct PhaseAnimator<P: Equatable, C: View>: View { public init(_ p: some Sequence<P>, trigger: some Equatable, @ViewBuilder content: @escaping (P) -> C, animation: @escaping (P) -> Animation? = {_ in .default}){}; public init(_ p: some Sequence<P>, @ViewBuilder content: @escaping (P) -> C, animation: @escaping (P) -> Animation? = {_ in .default}){}; public var body: Never { nb() } }
public struct UTTypeStub {}
public struct EquatableView<C: View & Equatable>: View { public init(content: C){}; public var body: Never { nb() } }
public struct SwipeActionsStub {}
public struct EnabledAccessoryStub {}
public struct ListSectionSpacing: Sendable { public static let `default`=ListSectionSpacing(), compact=ListSectionSpacing(); public static func custom(_ c: CGFloat) -> ListSectionSpacing {.default} }
public struct DropSession {}
public struct ColorRenderingStub {}

public struct ProjectionTransform: Equatable, Sendable { public var m11: CGFloat=1, m12: CGFloat=0, m13: CGFloat=0, m21: CGFloat=0, m22: CGFloat=1, m23: CGFloat=0, m31: CGFloat=0, m32: CGFloat=0, m33: CGFloat=1; public init(){}; public init(_ t: CGAffineTransform){} }
@MainActor @preconcurrency public protocol MatchedTransitionSourceConfiguration {}
public struct EmptyMTSC: MatchedTransitionSourceConfiguration { public func clipShape(_ r: RoundedRectangle) -> some MatchedTransitionSourceConfiguration {self}; public func background(_ c: Color) -> some MatchedTransitionSourceConfiguration {self} }
extension View { nonisolated public func matchedTransitionSource(id: some Hashable, in: Namespace.ID, configuration: (EmptyMTSC) -> some MatchedTransitionSourceConfiguration) -> some View {self}
 nonisolated public func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {self}
 nonisolated public func projectionEffect(_ t: ProjectionTransform) -> some View {self} }
public final class FileWrapper { public init(regularFileWithContents: Data){}; public var regularFileContents: Data? {nil} }
public struct FileDocumentReadConfiguration { public let file: FileWrapper }
public struct FileDocumentWriteConfiguration {}
public protocol FileDocument { typealias ReadConfiguration = FileDocumentReadConfiguration; typealias WriteConfiguration = FileDocumentWriteConfiguration; static var readableContentTypes: [UTType] {get}; init(configuration: ReadConfiguration) throws; func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper }
