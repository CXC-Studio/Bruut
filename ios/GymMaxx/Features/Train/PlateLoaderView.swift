import SwiftUI

/// The barbell half of the load sheet: a plate calculator you can touch.
///
/// - The big number is the total. It rolls as plates go on and off, and a
///   tap on it types a weight (the fast path); − and + step to the next load
///   your plates make.
/// - The rendered bar shows one side's plates. Tap a plate on it, or drag it
///   off the end of the sleeve, to take it off both sides.
/// - The tray under it holds the plate sizes you own (Settings > Equipment).
///   Tap one to slide it onto both sides. One clunk per plate.
/// - The chips name the plates on a side; each one takes that plate off.
/// - "Fewest plates" swaps to the same total with the fewest plates.
///
/// All of the maths is `PlateStack`; this view only shows it. VoiceOver and
/// Switch Control get buttons for everything a gesture does ("Add 25 per
/// side", "Remove 25 per side", the bar's "Take off the outside plate").
struct PlateLoaderView: View {
    @Binding var weight: Int
    let unit: DumbbellRack.Unit
    /// Which bar is drawn.
    let drawn: BarType

    @State private var stack: PlateStack
    @State private var typing = false
    @State private var typed = ""
    @State private var rejectedEntry = false
    /// The weight before typing began, back again if the field is cleared.
    @State private var beforeTyping: Int?
    @FocusState private var typingFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The opening (motion spec S8): how many plates a side are drawn on
    /// so far, nil once they're all on. Only the drawing waits; the weight
    /// and the plates are the real ones throughout.
    @State private var seated: Int?

    /// How far a plate is dragged out along the sleeve before it comes off.
    private static let dragOff: CGFloat = 36

    /// `bar` is the one the lift uses; the one in Settings when not given.
    init(weight: Binding<Int>, unit: DumbbellRack.Unit = LoadUnit.barbell, bar: LiftBar? = nil) {
        _weight = weight
        self.unit = unit
        drawn = bar?.type ?? .standard
        let start = PlateStack.fewest(for: Double(max(0, weight.wrappedValue)), bar: bar?.weight ?? Loading.bar, owned: Loading.plates)
        _stack = State(initialValue: start)
        // Empty at first when the plates will slide on, so the drawing never
        // shows them all for a frame before they go on.
        let opens = !start.perSide.isEmpty && !Motion.uiTesting && !UIAccessibility.isReduceMotionEnabled
        _seated = State(initialValue: opens ? 0 : nil)
    }

    var body: some View {
        let down: Int = BarLoad.step(from: weight, up: false, bar: stack.bar, plates: stack.owned)
        let up: Int = BarLoad.step(from: weight, up: true, bar: stack.bar, plates: stack.owned)
        let upFits: Bool = Self.fits(up, in: stack)
        VStack(spacing: Space.g3) {
            HStack(spacing: Space.g3) {
                stepButton("minus", label: "Lighter", id: "loadMinus", enabled: down != weight) {
                    stepBar(up: false)
                }
                readout
                    .frame(maxWidth: .infinity)
                stepButton("plus", label: "Heavier", id: "loadPlus", enabled: (up != weight) && upFits) {
                    stepBar(up: true)
                }
            }

            if rejectedEntry {
                Text("Weight unchanged. Enter up to four digits in whole pounds.")
                    .font(BruutFont.text(13, .semibold, typeSize))
                    .foregroundStyle(Sprint.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            touchBar

            onBar

            tray

            footer
        }
        .onAppear(perform: seatPlates)
    }

    /// The plates slide on one at a time, 70 ms apart from 180 ms, on the
    /// seat spring, with one Plate haptic each sized to the plate (S8).
    /// Under Reduce Motion they're simply there; the haptic still plays.
    private func seatPlates() {
        let plates = stack.perSide
        guard !plates.isEmpty, !Motion.uiTesting else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            Feel.lgrPlates(plates, kilograms: unit == .kg)
        }
        guard seated == 0 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            for i in plates.indices {
                guard seated != nil else { return }
                withAnimation(BruutSpring.seat) { seated = i + 1 }
                try? await Task.sleep(for: .milliseconds(70))
            }
            seated = nil
        }
    }

    // MARK: Readout

    @ViewBuilder
    private var readout: some View {
        if typing {
            typingField
        } else {
            Button { startTyping() } label: {
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        RollNumber(weight, font: BruutFont.wide(40, typeSize), color: BruutColor.text)
                        Text(LoadUnit.symbol(unit)).font(BruutFont.text(15, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
                    }
                    Text(stack.weight == weight ? BarLoad.split(bar: stack.bar, list: stack.perSide)
                         : "Preview shows \(Plates.text(stack.total)) \(LoadUnit.symbol(unit))").lgrSub()
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: Space.minHit)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(stack.weight == weight ? stack.spoken(unit: unit) : "\(weight) \(LoadUnit.spoken(unit)) requested. Preview shows \(stack.spoken(unit: unit))")
            .accessibilityHint("Double-tap to type a weight.")
            .accessibilityIdentifier("plateReadout")
        }
    }

    /// The number as a field: every digit loads the bar as you type.
    private var typingField: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
            TextField("\(weight)", text: Binding(get: { typed }, set: { typedChanged($0) }))
                .keyboardType(.numberPad)
                .focused($typingFocused)
                .font(BruutFont.wide(40, typeSize))
                .foregroundStyle(BruutColor.text)
                .multilineTextAlignment(.center)
                .frame(minWidth: 72, maxWidth: 140, minHeight: Space.minHit)
                .onAppear { typingFocused = true }
                .onChange(of: typingFocused) { (_: Bool, focused: Bool) in
                    if !focused { finishTyping() }
                }
                .accessibilityLabel("Weight in \(LoadUnit.spoken(unit))")
                .accessibilityIdentifier("plateTyped")
            Button("Done") { finishTyping() }
                .buttonStyle(BruutPillStyle())
                .accessibilityIdentifier("plateTypedDone")
        }
    }

    private func startTyping() {
        rejectedEntry = false
        beforeTyping = weight
        typed = ""
        typing = true
    }

    /// Reject an entire invalid paste. Removing punctuation can turn
    /// 47.5 into 475 or a negative value into a positive one.
    static func acceptsEntry(_ text: String) -> Bool {
        text.utf8.count <= 4 && text.utf8.allSatisfy { (48...57).contains($0) }
    }

    private func typedChanged(_ text: String) {
        guard Self.acceptsEntry(text) else {
            rejectedEntry = true
            return
        }
        rejectedEntry = false
        typed = text
        let value = Int(text) ?? (beforeTyping ?? weight)
        load(PlateStack.fewest(for: Double(value), bar: stack.bar, owned: stack.owned, pairs: stack.pairs),
             weight: value, typed: true)
    }

    private func finishTyping() {
        guard typing else { return }
        typing = false
        typingFocused = false
        typed = ""
        beforeTyping = nil
    }

    // MARK: Bar

    /// The render, with taps and drags read off it: a tap takes off the
    /// plate under the finger, a drag out along the sleeve slides it off.
    private var touchBar: some View {
        BarbellLoadView(perSide: seated.map { Array(stack.perSide.prefix($0)) } ?? stack.perSide,
                        barWeight: Int(stack.bar.rounded()), bar: drawn, animated: true)
            .accessibilityAction(named: "Take off the outside plate") { removeOutside() }
            .aspectRatio(EquipmentGeometry.Bar.aspect, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    let size: CGSize = geo.size
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture(coordinateSpace: .local) { (point: CGPoint) in
                            tapBar(at: point, size: size)
                        }
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 16, coordinateSpace: .local)
                                .onEnded { (value: DragGesture.Value) in
                                    dragEnded(value, size: size)
                                }
                        )
                }
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, maxHeight: 170)
            .accessibilityIdentifier("plateBar")
    }

    private func tapBar(at point: CGPoint, size: CGSize) {
        guard let i = BarTouch.plate(at: point, in: size, perSide: stack.perSide, sleeve: BarbellLoadView.art(drawn).sleeve) else { return }
        remove(at: i)
    }

    /// Out along the sleeve (to the right), mostly sideways, far enough.
    private func dragEnded(_ value: DragGesture.Value, size: CGSize) {
        let dx: CGFloat = value.translation.width
        let dy: CGFloat = value.translation.height
        guard (dx > Self.dragOff), (abs(dx) > abs(dy) * 1.5) else { return }
        guard let i = BarTouch.plate(at: value.startLocation, in: size, perSide: stack.perSide, sleeve: BarbellLoadView.art(drawn).sleeve) else { return }
        remove(at: i)
    }

    // MARK: Plates on the bar

    /// One side's plates, heaviest first. Each chip takes its plate off.
    @ViewBuilder
    private var onBar: some View {
        let list: [Double] = stack.perSide
        if list.isEmpty {
            Text("Just the bar").lgrSub()
                .frame(minHeight: Space.minHit)
        } else {
            ViewThatFits(in: .horizontal) {
                chipRow(list)
                ScrollView(.horizontal) { chipRow(list) }
                    .scrollIndicators(.hidden)
            }
        }
    }

    private func chipRow(_ list: [Double]) -> some View {
        HStack(spacing: 0) {
            BruutEyebrow(text: "A side")
                .padding(.trailing, Space.g1)
                .accessibilityHidden(true)
            ForEach(Array(list.enumerated()), id: \.offset) { (pair: (offset: Int, element: Double)) in
                chip(pair.element, at: pair.offset)
            }
        }
    }

    private func chip(_ plate: Double, at index: Int) -> some View {
        Button { remove(at: index) } label: {
            Text(Plates.text(plate))
                .font(BruutFont.text(13, .semibold, typeSize)).monospacedDigit()
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(BruutColor.key))
                .frame(minWidth: Space.minHit, minHeight: Space.minHit)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlateStack.removeLabel(plate))
        .accessibilityIdentifier("onBar-\(index)")
    }

    // MARK: Tray

    /// The plate sizes you own, each a button that loads one a side.
    private var tray: some View {
        VStack(spacing: Space.g2) {
            BruutEyebrow(text: stack.isFull ? "Preview limit · \(PlateStack.maxPerSide) a side" : "Plate sizes · tap to load")
            ViewThatFits(in: .horizontal) {
                trayRow
                ScrollView(.horizontal) { trayRow }
                    .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
    }

    private var trayRow: some View {
        HStack(alignment: .center, spacing: Space.g1) {
            ForEach(stack.owned, id: \.self) { (plate: Double) in
                trayPlate(plate)
            }
        }
    }

    private func trayPlate(_ plate: Double) -> some View {
        let can: Bool = stack.canAdd(plate)
        let d: CGFloat = Self.disc(plate)
        let hint: String = can ? "Loads one on each side." : "Preview limit reached."
        return Button { add(plate) } label: {
            ZStack {
                Circle().fill(BruutColor.key)
                Circle().strokeBorder(BruutColor.rim2, lineWidth: 1)
                Circle().strokeBorder(BruutColor.hair, lineWidth: 1)
                    .padding(d * 0.14)
                Text(Plates.text(plate))
                    .font(BruutFont.text(13, .heavy, typeSize)).monospacedDigit()
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: d, height: d)
            .frame(minWidth: Space.minHit, minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!can)
        .opacity(can ? 1 : 0.35)
        .accessibilityLabel(PlateStack.addLabel(plate))
        .accessibilityHint(hint)
        .accessibilityIdentifier("tray-\(Plates.text(plate))")
    }

    /// A tray plate's size: 44 pt for the smallest, up to 52 for a 45.
    static func disc(_ plate: Double) -> CGFloat {
        let share: Double = min(1, max(0, plate / 45)).squareRoot()
        return 44 + 8 * CGFloat(share)
    }

    // MARK: Footer

    private var footer: some View {
        let made: Double = stack.total
        let exact: Bool = abs(made - Double(weight)) < 0.001
        let symbol: String = LoadUnit.symbol(unit)
        let required = Plates.perSide(Double(weight), bar: stack.bar, plates: stack.owned)
        return VStack(spacing: Space.g2) {
            Group {
                if exact {
                    Text("Check the number of pairs and sleeve space. Settings lists plate sizes only.")
                        .foregroundStyle(BruutColor.grey2)
                } else if required.left == 0 && required.list.count > PlateStack.maxPerSide {
                    Label("\(weight) \(symbol) needs \(required.list.count) plates per side. The preview stops at \(Plates.text(made)) \(symbol). Check pairs and sleeve space.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Sprint.warning)
                } else {
                    // Caution is amber, always with an icon and words.
                    Label("Preview shows \(Plates.text(made)) \(symbol) · up to 10 plates per side", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Sprint.warning)
                }
            }
            .font(BruutFont.text(13, .medium, typeSize))
            .multilineTextAlignment(.center)

            Button("Fewest plates") { simplify() }
                .buttonStyle(BruutPillStyle())
                .disabled(!stack.canSimplify)
                .opacity(stack.canSimplify ? 1 : 0.35)
                .accessibilityHint("Same total with the fewest plates.")
                .accessibilityIdentifier("fewestPlates")
        }
    }

    // MARK: Changes

    /// − and + beside the readout: drawn at 40, tappable at 44.
    private func stepButton(_ symbol: String, label: String, id: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        LgrRoundKey(symbol: symbol, label: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
            .accessibilityIdentifier(id)
    }

    /// True when the sleeve takes the fewest plates for this weight.
    private static func fits(_ w: Int, in stack: PlateStack) -> Bool {
        let next = PlateStack.fewest(for: Double(w), bar: stack.bar, owned: stack.owned, pairs: stack.pairs)
        return abs(next.total - Double(w)) < 0.001
    }

    /// One tap of − or +: the next load the plates make, worked out from the
    /// weight as it is now, and one clunk for the plate that moves.
    private func stepBar(up: Bool) {
        let next: Int = BarLoad.step(from: weight, up: up, bar: stack.bar, plates: stack.owned)
        guard next != weight else { return }
        let before: [Double] = stack.perSide
        let fresh = PlateStack.fewest(for: Double(next), bar: stack.bar, owned: stack.owned, pairs: stack.pairs)
        load(fresh, weight: next)
        EquipmentMotion.clunk(BarLoad.heaviestChange(from: before, to: fresh.perSide) ?? 10)
    }

    private func add(_ plate: Double) {
        var next = stack
        guard next.add(plate) else { return }
        load(next, weight: next.weight)
        Feel.plateOn(plate)
    }

    private func remove(at index: Int) {
        var next = stack
        guard let plate = next.remove(at: index) else { return }
        load(next, weight: next.weight)
        EquipmentMotion.clunk(plate)
    }

    private func removeOutside() {
        var next = stack
        guard let plate = next.removeOutside() else { return }
        load(next, weight: next.weight)
        EquipmentMotion.clunk(plate)
    }

    private func simplify() {
        let before: [Double] = stack.perSide
        let fewest = stack.simplified()
        guard fewest.perSide != before else { return }
        load(fewest, weight: fewest.weight)
        EquipmentMotion.clunk(BarLoad.heaviestChange(from: before, to: fewest.perSide) ?? 10)
    }

    /// The one place the plates and the weight change together. A plate
    /// edit leaves the typing field, so the number shows what's loaded.
    private func load(_ next: PlateStack, weight w: Int, typed fromField: Bool = false) {
        if !fromField { rejectedEntry = false; finishTyping() }
        seated = nil
        stack = next
        weight = w
    }
}

// MARK: - Touch on the render

/// Which plate a point on the bar render is over, from the render's own
/// layout (`BarbellLoadView.stack` and the sleeve axis), so taps land on the
/// plate drawn there.
enum BarTouch {
    /// The plate nearest the point along the sleeve, as an index into
    /// `perSide`. Nil on an empty bar or well left of the shoulder.
    static func plate(at point: CGPoint, in size: CGSize, perSide: [Double], sleeve: CGFloat = 1) -> Int? {
        guard !perSide.isEmpty, (size.width > 0), (size.height > 0) else { return nil }
        let start: CGPoint = EquipmentGeometry.Bar.axisStart
        let end: CGPoint = EquipmentGeometry.Bar.axisEnd
        let sx: CGFloat = start.x * size.width
        let sy: CGFloat = start.y * size.height
        let ax: CGFloat = (end.x - start.x) * size.width
        let ay: CGFloat = (end.y - start.y) * size.height
        let lengthSquared: CGFloat = ax * ax + ay * ay
        guard lengthSquared > 0 else { return nil }
        let t: CGFloat = ((point.x - sx) * ax + (point.y - sy) * ay) / lengthSquared
        guard t > -0.08 else { return nil }
        let layout = BarbellLoadView.stack(perSide, sleeve: sleeve)
        var best: Int?
        var bestGap: CGFloat = .infinity
        for i in perSide.indices {
            let inner: CGFloat = (i < layout.positions.count) ? layout.positions[i] : layout.collar
            let outer: CGFloat = (i + 1 < layout.positions.count) ? layout.positions[i + 1] : layout.collar
            let gap: CGFloat = abs((inner + outer) / 2 - t)
            if gap < bestGap {
                bestGap = gap
                best = i
            }
        }
        return best
    }
}

#Preview("Plate loader") {
    @Previewable @State var weight = 185
    ScrollView {
        PlateLoaderView(weight: $weight)
            .padding()
    }
    .background(Color.black)
}
