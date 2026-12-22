import Combine
extension View {
  nonisolated public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
  nonisolated public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
  nonisolated public func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { self }
  nonisolated public func padding(_ l: CGFloat) -> some View { self }
  nonisolated public func padding(_ i: EdgeInsets) -> some View { self }
  nonisolated public func opacity(_ o: Double) -> some View { self }
  nonisolated public func offset(_ s: CGSize) -> some View { self }
  nonisolated public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
  nonisolated public func position(_ p: CGPoint) -> some View { self }
  nonisolated public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
  nonisolated public func fixedSize() -> some View { self }
  nonisolated public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }
  nonisolated public func layoutPriority(_ v: Double) -> some View { self }
  nonisolated public func zIndex(_ v: Double) -> some View { self }
  nonisolated public func hidden() -> some View { self }
  nonisolated public func clipped(antialiased: Bool = false) -> some View { self }
  nonisolated public func clipShape<S: Shape>(_ s: S, style: FillStyle = FillStyle()) -> some View { self }
  nonisolated public func containerShape<S: InsettableShape>(_ s: S) -> some View { self }
  nonisolated public func cornerRadius(_ r: CGFloat, antialiased: Bool = true) -> some View { self }
  nonisolated public func mask<M: View>(alignment: Alignment = .center, @ViewBuilder _ m: () -> M) -> some View { self }
  nonisolated public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
  nonisolated public func background(ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
  nonisolated public func background<S: ShapeStyle, T: Shape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { self }
  nonisolated public func background<S: ShapeStyle, T: InsettableShape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { self }
  nonisolated public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func overlay<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
  nonisolated public func overlay<S: ShapeStyle, T: Shape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { self }
  nonisolated public func scaleEffect(_ s: CGSize, anchor: UnitPoint = .center) -> some View { self }
  nonisolated public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { self }
  nonisolated public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { self }
  nonisolated public func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some View { self }
  nonisolated public func rotation3DEffect(_ a: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View { self }
  nonisolated public func transformEffect(_ t: CGAffineTransform) -> some View { self }
  nonisolated public func blur(radius: CGFloat, opaque: Bool = false) -> some View { self }
  nonisolated public func brightness(_ d: Double) -> some View { self }
  nonisolated public func contrast(_ d: Double) -> some View { self }
  nonisolated public func saturation(_ d: Double) -> some View { self }
  nonisolated public func grayscale(_ d: Double) -> some View { self }
  nonisolated public func colorMultiply(_ c: Color) -> some View { self }
  nonisolated public func blendMode(_ b: BlendMode) -> some View { self }
  nonisolated public func compositingGroup() -> some View { self }
  nonisolated public func drawingGroup(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) -> some View { self }
  nonisolated public func geometryGroup() -> some View { self }
  nonisolated public func shadow(color: Color = Color(white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
  nonisolated public func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { self }
  nonisolated public func aspectRatio(_ r: CGSize, contentMode: ContentMode) -> some View { self }
  nonisolated public func scaledToFit() -> some View { self }
  nonisolated public func scaledToFill() -> some View { self }
  nonisolated public func font(_ f: Font?) -> some View { self }
  nonisolated public func fontWeight(_ w: Font.Weight?) -> some View { self }
  nonisolated public func fontWidth(_ w: Font.Width?) -> some View { self }
  nonisolated public func fontDesign(_ w: Font.Design?) -> some View { self }
  nonisolated public func bold(_ b: Bool = true) -> some View { self }
  nonisolated public func italic(_ b: Bool = true) -> some View { self }
  nonisolated public func strikethrough(_ a: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View { self }
  nonisolated public func underline(_ a: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View { self }
  nonisolated public func monospacedDigit() -> some View { self }
  nonisolated public func monospaced(_ b: Bool = true) -> some View { self }
  nonisolated public func kerning(_ k: CGFloat) -> some View { self }
  nonisolated public func tracking(_ k: CGFloat) -> some View { self }
  nonisolated public func baselineOffset(_ k: CGFloat) -> some View { self }
  nonisolated public func textCase(_ c: Text.Case?) -> some View { self }
  nonisolated public func textRenderer<T: TextRenderer>(_ t: T) -> some View { self }
  nonisolated public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }
  nonisolated public func foregroundStyle<S: ShapeStyle, S2: ShapeStyle>(_ s: S, _ t: S2) -> some View { self }
  nonisolated public func foregroundColor(_ c: Color?) -> some View { self }
  nonisolated public func tint(_ c: Color?) -> some View { self }
  nonisolated public func tint<S: ShapeStyle>(_ s: S) -> some View { self }
  nonisolated public func lineLimit(_ n: Int?) -> some View { self }
  nonisolated public func lineLimit(_ n: PartialRangeFrom<Int>) -> some View { self }
  nonisolated public func lineLimit(_ n: PartialRangeThrough<Int>) -> some View { self }
  nonisolated public func lineLimit(_ n: ClosedRange<Int>) -> some View { self }
  nonisolated public func lineLimit(_ n: Int, reservesSpace: Bool) -> some View { self }
  nonisolated public func lineSpacing(_ s: CGFloat) -> some View { self }
  nonisolated public func minimumScaleFactor(_ s: CGFloat) -> some View { self }
  nonisolated public func allowsTightening(_ b: Bool) -> some View { self }
  nonisolated public func multilineTextAlignment(_ a: TextAlignment) -> some View { self }
  nonisolated public func truncationMode(_ m: Text.TruncationMode) -> some View { self }
  nonisolated public func dynamicTypeSize(_ s: DynamicTypeSize) -> some View { self }
  nonisolated public func dynamicTypeSize<T: RangeExpression>(_ s: T) -> some View where T.Bound == DynamicTypeSize { self }
  nonisolated public func contentTransition(_ t: ContentTransition) -> some View { self }
  nonisolated public func symbolEffect<T: SymbolEffect, U: Equatable>(_ e: T, options: SymbolEffectOptions = .default, value: U) -> some View { self }
  nonisolated public func symbolEffect<T: SymbolEffect>(_ e: T, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View { self }
  nonisolated public func symbolRenderingMode(_ m: SymbolRenderingMode?) -> some View { self }
  nonisolated public func imageScale(_ s: Image.Scale) -> some View { self }
  nonisolated public func transition(_ t: AnyTransition) -> some View { self }
  nonisolated public func transition<T: Transition>(_ t: T) -> some View { self }
  nonisolated public func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { self }
  nonisolated public func transaction(_ f: @escaping (inout Transaction) -> Void) -> some View { self }
  nonisolated public func transaction<V: View>(_ f: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View { self }
  nonisolated public func transaction(value: some Equatable, _ f: @escaping (inout Transaction) -> Void) -> some View { self }
  nonisolated public func phaseAnimator<P: Equatable, C: View>(_ p: some Sequence<P>, trigger: some Equatable, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, P) -> C, animation: @escaping (P) -> Animation? = { _ in .default }) -> some View { self }
  nonisolated public func id<I: Hashable>(_ i: I) -> some View { self }
  nonisolated public func tag<V: Hashable>(_ v: V) -> some View { self }
  nonisolated public func onAppear(perform: (() -> Void)? = nil) -> some View { self }
  nonisolated public func onDisappear(perform: (() -> Void)? = nil) -> some View { self }
  nonisolated public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some View { self }
  nonisolated public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some View { self }
  nonisolated public func onReceive<P: Publisher>(_ p: P, perform: @escaping (P.Output) -> Void) -> some View where P.Failure == Never { self }
  nonisolated public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { self }
  nonisolated public func task<T: Equatable>(id: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { self }
  nonisolated public func onOpenURL(perform: @escaping (URL) -> Void) -> some View { self }
  nonisolated public func onPreferenceChange<K: PreferenceKey>(_ k: K.Type, perform: @escaping @Sendable (K.Value) -> Void) -> some View where K.Value: Equatable { self }
  nonisolated public func preference<K: PreferenceKey>(key: K.Type, value: K.Value) -> some View { self }
  nonisolated public func transformPreference<K: PreferenceKey>(_ k: K.Type, _ cb: @escaping (inout K.Value) -> Void) -> some View { self }
  nonisolated public func anchorPreference<A, K: PreferenceKey>(key: K.Type, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View { self }
  nonisolated public func transformAnchorPreference<A, K: PreferenceKey>(key: K.Type, value: Anchor<A>.Source, transform: @escaping (inout K.Value, Anchor<A>) -> Void) -> some View { self }
  nonisolated public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ k: K.Type, alignment: Alignment = .center, @ViewBuilder _ t: @escaping (K.Value) -> V) -> some View { self }
  nonisolated public func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ k: K.Type, alignment: Alignment = .center, @ViewBuilder _ t: @escaping (K.Value) -> V) -> some View { self }
  nonisolated public func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { self }
  nonisolated public func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T, T) -> Void) -> some View { self }
  nonisolated public func visualEffect(_ e: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect) -> some View { self }
  nonisolated public func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { self }
  nonisolated public func environment<T: AnyObject & Observable>(_ t: T?) -> some View { self }
  nonisolated public func transformEnvironment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View { self }
  nonisolated public func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { self }
  nonisolated public func buttonStyle<S: PrimitiveButtonStyle>(_ s: S) -> some View { self }
  nonisolated public func buttonRepeatBehavior(_ b: ButtonRepeatBehavior) -> some View { self }
  nonisolated public func toggleStyle<S: ToggleStyle>(_ s: S) -> some View { self }
  nonisolated public func labelStyle<S: LabelStyle>(_ s: S) -> some View { self }
  nonisolated public func labelsHidden() -> some View { self }
  nonisolated public func pickerStyle<S: PickerStyle>(_ s: S) -> some View { self }
  nonisolated public func datePickerStyle<S: DatePickerStyle>(_ s: S) -> some View { self }
  nonisolated public func textFieldStyle<S: TextFieldStyle>(_ s: S) -> some View { self }
  nonisolated public func progressViewStyle<S: ProgressViewStyle>(_ s: S) -> some View { self }
  nonisolated public func listStyle<S: ListStyle>(_ s: S) -> some View { self }
  nonisolated public func controlSize(_ c: ControlSize) -> some View { self }
  nonisolated public func menuOrder(_ m: MenuOrder) -> some View { self }
  nonisolated public func menuIndicator(_ v: Visibility) -> some View { self }
  nonisolated public func disabled(_ b: Bool) -> some View { self }
  nonisolated public func allowsHitTesting(_ b: Bool) -> some View { self }
  nonisolated public func contentShape<S: Shape>(_ s: S, eoFill: Bool = false) -> some View { self }
  nonisolated public func contentShape<S: Shape>(_ k: ContentShapeKinds, _ s: S, eoFill: Bool = false) -> some View { self }
  nonisolated public func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { self }
  nonisolated public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, perform: @escaping (CGPoint) -> Void) -> some View { self }
  nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { self }
  nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, perform: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { self }
  nonisolated public func gesture<T: Gesture>(_ g: T) -> some View { self }
  nonisolated public func gesture<T: Gesture>(_ g: T, isEnabled: Bool) -> some View { self }
  nonisolated public func gesture<T: Gesture>(_ g: T, including: GestureMask = .all) -> some View { self }
  nonisolated public func gesture(_ g: some UIGestureRecognizerRepresentable) -> some View { self }
  nonisolated public func simultaneousGesture<T: Gesture>(_ g: T, including: GestureMask = .all) -> some View { self }
  nonisolated public func simultaneousGesture<T: Gesture>(_ g: T, isEnabled: Bool) -> some View { self }
  nonisolated public func highPriorityGesture<T: Gesture>(_ g: T, including: GestureMask = .all) -> some View { self }
  nonisolated public func highPriorityGesture<T: Gesture>(_ g: T, isEnabled: Bool) -> some View { self }
  nonisolated public func draggable<T: Transferable>(_ t: @autoclosure @escaping () -> T) -> some View { self }
  nonisolated public func draggable<T: Transferable, V: View>(_ t: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View { self }
  nonisolated public func dropDestination<T: Transferable>(for: T.Type = T.self, action: @escaping ([T], CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View { self }
  nonisolated public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { self }
  nonisolated public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { self }
  nonisolated public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View { self }
  nonisolated public func moveDisabled(_ b: Bool) -> some View { self }
  nonisolated public func deleteDisabled(_ b: Bool) -> some View { self }
  nonisolated public func ignoresSafeArea(_ r: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View { self }
  nonisolated public func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func safeAreaInset<V: View>(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func safeAreaPadding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { self }
  nonisolated public func safeAreaPadding(_ e: CGFloat) -> some View { self }
  nonisolated public func safeAreaPadding(_ e: EdgeInsets) -> some View { self }
  nonisolated public func safeAreaBar<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center) -> some View { self }
  nonisolated public func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center, _ l: @escaping (CGFloat, Axis) -> CGFloat) -> some View { self }
  nonisolated public func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { self }
  nonisolated public func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { self }
  nonisolated public func coordinateSpace(_ n: NamedCoordinateSpace) -> some View { self }
  nonisolated public func coordinateSpace<T: Hashable>(name: T) -> some View { self }
  nonisolated public func gridCellColumns(_ n: Int) -> some View { self }
  nonisolated public func gridCellAnchor(_ n: UnitPoint) -> some View { self }
  nonisolated public func gridCellUnsizedAxes(_ a: Axis.Set) -> some View { self }
  nonisolated public func gridColumnAlignment(_ a: HorizontalAlignment) -> some View { self }
  nonisolated public func scrollIndicators(_ v: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { self }
  nonisolated public func scrollBounceBehavior(_ b: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View { self }
  nonisolated public func scrollDismissesKeyboard(_ m: ScrollDismissesKeyboardMode) -> some View { self }
  nonisolated public func scrollDisabled(_ b: Bool) -> some View { self }
  nonisolated public func scrollClipDisabled(_ b: Bool = true) -> some View { self }
  nonisolated public func scrollContentBackground(_ v: Visibility) -> some View { self }
  nonisolated public func scrollPosition(_ p: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View { self }
  nonisolated public func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View { self }
  nonisolated public func scrollTargetLayout(isEnabled: Bool = true) -> some View { self }
  nonisolated public func scrollTargetBehavior(_ b: some ScrollTargetBehavior) -> some View { self }
  nonisolated public func scrollTransition(_ c: ScrollTransitionConfiguration = .interactive, axis: Axis? = nil, transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View { self }
  nonisolated public func scrollEdgeEffectStyle(_ s: ScrollEdgeEffectStyle?, for: Edge.Set) -> some View { self }
  nonisolated public func scrollEdgeEffectHidden(_ b: Bool = true, for: Edge.Set = .all) -> some View { self }
  nonisolated public func defaultScrollAnchor(_ a: UnitPoint?) -> some View { self }
  nonisolated public func defaultScrollAnchor(_ a: UnitPoint?, for: ScrollAnchorRole) -> some View { self }
  nonisolated public func contentMargins(_ e: Edge.Set = .all, _ l: CGFloat?, for: ContentMarginPlacement = .automatic) -> some View { self }
  nonisolated public func contentMargins(_ l: CGFloat, for: ContentMarginPlacement = .automatic) -> some View { self }
  nonisolated public func contentMargins(_ e: Edge.Set = .all, _ l: EdgeInsets, for: ContentMarginPlacement = .automatic) -> some View { self }
  nonisolated public func onScrollGeometryChange<T: Equatable>(for: T.Type, of: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View { self }
  nonisolated public func onScrollPhaseChange(_ a: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View { self }
  nonisolated public func onScrollPhaseChange(_ a: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> some View { self }
  nonisolated public func onScrollVisibilityChange(threshold: Double = 0.5, _ a: @escaping (Bool) -> Void) -> some View { self }
  nonisolated public func onScrollTargetVisibilityChange<I: Hashable>(idType: I.Type, threshold: Double = 0.5, _ a: @escaping ([I]) -> Void) -> some View { self }
  nonisolated public func refreshable(action: @escaping @Sendable () async -> Void) -> some View { self }
  nonisolated public func navigationTitle(_ t: LocalizedStringKey) -> some View { self }
  @_disfavoredOverload nonisolated public func navigationTitle<S: StringProtocol>(_ t: S) -> some View { self }
  nonisolated public func navigationTitle(_ t: Text) -> some View { self }
  nonisolated public func navigationSubtitle(_ t: LocalizedStringKey) -> some View { self }
  nonisolated public func navigationBarTitleDisplayMode(_ m: NavigationBarItem.TitleDisplayMode) -> some View { self }
  nonisolated public func navigationBarBackButtonHidden(_ b: Bool = true) -> some View { self }
  nonisolated public func navigationDestination<D: Hashable, C: View>(for: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { self }
  nonisolated public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View { self }
  nonisolated public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View { self }
  nonisolated public func navigationTransition(_ t: some NavigationTransition) -> some View { self }
  nonisolated public func matchedTransitionSource(id: some Hashable, in: Namespace.ID) -> some View { self }
  nonisolated public func matchedGeometryEffect<I: Hashable>(id: I, in: Namespace.ID, properties: MatchedGeometryProperties = .frame, anchor: UnitPoint = .center, isSource: Bool = true) -> some View { self }
  nonisolated public func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { self }
  nonisolated public func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { self }
  nonisolated public func toolbar(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func toolbarVisibility(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func toolbarBackground<S: ShapeStyle>(_ s: S, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func toolbarBackground(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func toolbarBackgroundVisibility(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func toolbarColorScheme(_ c: ColorScheme?, for: ToolbarPlacement...) -> some View { self }
  nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { self }
  nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { self }
  @_disfavoredOverload nonisolated public func searchable<S: StringProtocol>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View { self }
  nonisolated public func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
  nonisolated public func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
  nonisolated public func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
  nonisolated public func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
  nonisolated public func popover<C: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
  nonisolated public func popover<I: Identifiable, C: View>(item: Binding<I?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
  nonisolated public func alert<A: View>(_ t: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
  @_disfavoredOverload nonisolated public func alert<S: StringProtocol, A: View>(_ t: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
  nonisolated public func alert<A: View, M: View>(_ t: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
  @_disfavoredOverload nonisolated public func alert<S: StringProtocol, A: View, M: View>(_ t: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
  nonisolated public func alert<A: View, M: View, T>(_ t: LocalizedStringKey, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
  @_disfavoredOverload nonisolated public func alert<S: StringProtocol, A: View, M: View, T>(_ t: S, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
  @_disfavoredOverload nonisolated public func alert<S: StringProtocol, A: View, T>(_ t: S, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
  nonisolated public func confirmationDialog<A: View>(_ t: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { self }
  @_disfavoredOverload nonisolated public func confirmationDialog<S: StringProtocol, A: View>(_ t: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { self }
  nonisolated public func confirmationDialog<A: View, M: View>(_ t: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
  @_disfavoredOverload nonisolated public func confirmationDialog<S: StringProtocol, A: View, M: View>(_ t: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
  @_disfavoredOverload nonisolated public func confirmationDialog<S: StringProtocol, A: View, T>(_ t: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
  @_disfavoredOverload nonisolated public func confirmationDialog<S: StringProtocol, A: View, M: View, T>(_ t: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
  nonisolated public func interactiveDismissDisabled(_ b: Bool = true) -> some View { self }
  nonisolated public func presentationDetents(_ d: Set<PresentationDetent>) -> some View { self }
  nonisolated public func presentationDetents(_ d: Set<PresentationDetent>, selection: Binding<PresentationDetent>) -> some View { self }
  nonisolated public func presentationDragIndicator(_ v: Visibility) -> some View { self }
  nonisolated public func presentationBackground<S: ShapeStyle>(_ s: S) -> some View { self }
  nonisolated public func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
  nonisolated public func presentationBackgroundInteraction(_ b: PresentationBackgroundInteraction) -> some View { self }
  nonisolated public func presentationContentInteraction(_ b: PresentationContentInteraction) -> some View { self }
  nonisolated public func presentationCornerRadius(_ r: CGFloat?) -> some View { self }
  nonisolated public func presentationCompactAdaptation(_ a: PresentationAdaptation) -> some View { self }
  nonisolated public func statusBarHidden(_ b: Bool = true) -> some View { self }
  nonisolated public func persistentSystemOverlays(_ v: Visibility) -> some View { self }
  nonisolated public func preferredColorScheme(_ c: ColorScheme?) -> some View { self }
  nonisolated public func colorScheme(_ c: ColorScheme) -> some View { self }
  nonisolated public func listRowBackground<V: View>(_ v: V?) -> some View { self }
  nonisolated public func listRowInsets(_ i: EdgeInsets?) -> some View { self }
  nonisolated public func listRowSeparator(_ v: Visibility, edges: VerticalEdge.Set0 = .init()) -> some View { self }
  nonisolated public func listRowSeparatorTint(_ c: Color?, edges: VerticalEdge.Set0 = .init()) -> some View { self }
  nonisolated public func listRowSpacing(_ s: CGFloat?) -> some View { self }
  nonisolated public func listSectionSpacing(_ s: ListSectionSpacing) -> some View { self }
  nonisolated public func listSectionSpacing(_ s: CGFloat) -> some View { self }
  nonisolated public func listSectionSeparator(_ v: Visibility, edges: VerticalEdge.Set0 = .init()) -> some View { self }
  nonisolated public func keyboardType(_ k: UIKeyboardType) -> some View { self }
  nonisolated public func textContentType(_ k: UITextContentType?) -> some View { self }
  nonisolated public func textInputAutocapitalization(_ k: TextInputAutocapitalization?) -> some View { self }
  nonisolated public func autocorrectionDisabled(_ b: Bool = true) -> some View { self }
  nonisolated public func submitLabel(_ s: SubmitLabel) -> some View { self }
  nonisolated public func onSubmit(of: Int = 0, _ a: @escaping () -> Void) -> some View { self }
  nonisolated public func focused(_ b: FocusState<Bool>.Binding) -> some View { self }
  nonisolated public func focused<V: Hashable>(_ b: FocusState<V>.Binding, equals: V) -> some View { self }
  nonisolated public func textSelection<S: TextSelectabilityP>(_ s: S) -> some View { self }
  nonisolated public func redacted(reason: RedactionReasons) -> some View { self }
  nonisolated public func unredacted() -> some View { self }
  nonisolated public func privacySensitive(_ b: Bool = true) -> some View { self }
  nonisolated public func help(_ t: LocalizedStringKey) -> some View { self }
  nonisolated public func glassEffect(_ g: Glass = .regular, in: some Shape = DefaultGlassEffectShape()) -> some View { self }
  nonisolated public func glassEffectID(_ i: (some Hashable & Sendable)?, in: Namespace.ID) -> some View { self }
  nonisolated public func backgroundExtensionEffect() -> some View { self }
  nonisolated public func tabBarMinimizeBehavior(_ i: Int) -> some View { self }
  nonisolated public func defersSystemGestures(on: Edge.Set) -> some View { self }
  nonisolated public func onContinueUserActivity(_ s: String, perform: @escaping (Any) -> Void) -> some View { self }
  nonisolated public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
  nonisolated public func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { self }
  nonisolated public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { self }
  nonisolated public func accessibilityRotor<C>(_ s: String, @ViewBuilder entries: () -> C) -> some View { self }
  nonisolated public func accessibilityShowsLargeContentViewer() -> some View { self }
  nonisolated public func accessibilityShowsLargeContentViewer<V: View>(@ViewBuilder _ v: () -> V) -> some View { self }
  nonisolated public func mask<M: View>(_ m: M) -> some View { self }
  @_disfavoredOverload nonisolated public func background<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
  @_disfavoredOverload nonisolated public func overlay<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
  nonisolated public func accessibilityLabel(_ t: Text) -> some View { self }
  nonisolated public func accessibilityLabel(_ t: LocalizedStringKey) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityLabel<S: StringProtocol>(_ t: S) -> some View { self }
  nonisolated public func accessibilityLabel(_ t: LocalizedStringKey, isEnabled: Bool) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityLabel<S: StringProtocol>(_ t: S, isEnabled: Bool) -> some View { self }
  nonisolated public func accessibilityValue(_ t: Text) -> some View { self }
  nonisolated public func accessibilityValue(_ t: LocalizedStringKey) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityValue<S: StringProtocol>(_ t: S) -> some View { self }
  nonisolated public func accessibilityHint(_ t: Text) -> some View { self }
  nonisolated public func accessibilityHint(_ t: LocalizedStringKey) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityHint<S: StringProtocol>(_ t: S) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityHint<S: StringProtocol>(_ t: S, isEnabled: Bool) -> some View { self }
  nonisolated public func accessibilityHidden(_ b: Bool) -> some View { self }
  nonisolated public func accessibilityHidden(_ b: Bool, isEnabled: Bool) -> some View { self }
  nonisolated public func accessibilityIdentifier(_ s: String) -> some View { self }
  nonisolated public func accessibilityIdentifier(_ s: String, isEnabled: Bool) -> some View { self }
  nonisolated public func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { self }
  nonisolated public func accessibilityRemoveTraits(_ t: AccessibilityTraits) -> some View { self }
  nonisolated public func accessibilitySortPriority(_ d: Double) -> some View { self }
  nonisolated public func accessibilityAction(_ k: AccessibilityActionKind = .default, _ h: @escaping () -> Void) -> some View { self }
  nonisolated public func accessibilityAction(named: Text, _ h: @escaping () -> Void) -> some View { self }
  nonisolated public func accessibilityAction(named: LocalizedStringKey, _ h: @escaping () -> Void) -> some View { self }
  @_disfavoredOverload nonisolated public func accessibilityAction<S: StringProtocol>(named: S, _ h: @escaping () -> Void) -> some View { self }
  nonisolated public func accessibilityHeading(_ l: AccessibilityHeadingLevel) -> some View { self }
  nonisolated public func accessibilityInputLabels(_ l: [String]) -> some View { self }
  nonisolated public func accessibilityActivationPoint(_ p: CGPoint) -> some View { self }
  nonisolated public func accessibilityActivationPoint(_ p: UnitPoint) -> some View { self }
  nonisolated public func accessibilityRespondsToUserInteraction(_ b: Bool = true) -> some View { self }
  nonisolated public func accessibilityCustomContent(_ k: String, _ v: String) -> some View { self }
  nonisolated public func accessibilityActions<C: View>(@ViewBuilder _ c: () -> C) -> some View { self }
  nonisolated public func accessibilityAdjustableAction(_ h: @escaping (AccessibilityAdjustmentDirection) -> Void) -> some View { self }
}
public struct ScrollEdgeEffectStyle: Hashable, Sendable { public static var automatic: Self {.init()}; public static var hard: Self {.init()}; public static var soft: Self {.init()} }
extension VerticalEdge { public struct Set0: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8){self.rawValue=rawValue}; public init(){rawValue=3}; public static let top=Set0(rawValue:1), bottom=Set0(rawValue:2), all=Set0(rawValue:3) } }
extension View where Self: Equatable { nonisolated public func equatable() -> EquatableView<Self> { fatalError() } }