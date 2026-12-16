import SwiftUI

/// The dumbbell rack in the load sheet: every size you own, rendered, in a
/// row that snaps one size at a time. The size in the middle lifts a little
/// out of the rack and is the selection. Sizes you don't own aren't there
/// at all.
///
/// It feels like a rack (`RackFeel`): a crisp detent as each size reaches
/// the middle, firmer for heavier bells, never more than about 20 a second
/// however fast you flick; a heavier thunk with the plate clank (when
/// sounds are on) once the rack settles on a new size; and a soft bump when
/// you pull past either end. All of it follows the Haptics and Sounds
/// settings.
///
/// The weight is per hand, as the logger takes it. The pair total is a
/// label only ("110 lb total"); nothing here doubles what gets logged.
///
/// Non-gesture and VoiceOver: − and + either side of the number step to the
/// next size you own, and the rack is one adjustable element (swipe up or
/// down) that speaks the size.
///
/// `inline`: the rack row alone, for the logger's dock, where it opens in
/// place under the set instead of as a sheet. The readout and the edit
/// link stay in the sheet.
struct DumbbellSelector: View {
    let lift: Lift
    @Binding var selection: Int
    var inline = false

    @AppStorage(Loading.dumbbellRackKey) private var rackText = ""
    @AppStorage(Loading.dumbbellRackKgKey) private var rackKgText = ""
    /// The size at the middle of the rack: the scroll view's position.
    @State private var centered: Int?
    /// Keeps detents to about 20 a second on a fast flick.
    @State private var detents = DetentGate()
    /// What the scroll view is doing: the finger on it, coasting, animating.
    @State private var phase: ScrollPhase = .idle
    /// The size when the rack last started moving, so it thunks only when it
    /// settles somewhere new.
    @State private var settleFrom: Int?
    /// True while pulled past an end, so the bump plays once per pull.
    @State private var atEdge = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One rack slot: the 96 pt render.
    static let slot: CGFloat = 96
    /// Room for the slot, its lift and its scale.
    static let rackHeight: CGFloat = 104

    init(lift: Lift, selection: Binding<Int>, inline: Bool = false) {
        self.lift = lift
        _selection = selection
        self.inline = inline
        _centered = State(initialValue: selection.wrappedValue)
    }

    /// The saved rack, or the one built from the old setting. Read live, so
    /// sizes edited in Settings show when you come back.
    /// In kilograms it's the kilogram rack, never the pound one.
    private var rack: DumbbellRack {
        if Units.current == .kg {
            return DumbbellRack(storageText: rackKgText).flatMap { $0.unit == .kg ? $0 : nil } ?? Loading.dumbbellRack
        }
        return DumbbellRack(storageText: rackText) ?? Loading.dumbbellRack
    }

    var body: some View {
        Group {
            if inline {
                rackOrEmpty
            } else {
                VStack(spacing: Space.g3) {
                    readout
                    rackOrEmpty
                    NavigationLink {
                        EquipmentSettingsView()
                    } label: {
                        // A quiet action, never the primary: the sheet's one primary
                        // action is "Use 55 lb" at its foot.
                        QuietButton(title: "Edit my dumbbells", icon: "pencil")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("editDumbbells")
                }
            }
        }
        .onChange(of: centered) { _, new in
            // The scroll view moved to another size: select it, one detent.
            guard let new, new != selection else { return }
            selection = new
            detent(new)
        }
        // The weight changed from outside (the logger's pad under the dock's
        // rack): the rack follows when it's a size you own.
        .onChange(of: selection) { _, new in
            guard new != centered, rack.owns(new) else { return }
            withAnimation(EquipmentMotion.animation(EquipmentMotion.select, reduceMotion: reduceMotion)) {
                centered = new
            }
        }
        .onChange(of: rackText) {
            // Sizes changed in Settings: stay on a size you still have.
            let snapped = Self.start(for: selection, in: rack)
            if snapped != selection { selection = snapped }
            centered = snapped
        }
    }

    /// The rack, or a line saying there's nothing on it.
    @ViewBuilder
    private var rackOrEmpty: some View {
        let sizes = rack.pounds
        if sizes.isEmpty {
            Text("No dumbbells on your rack yet.").lgrSub()
                .frame(maxWidth: .infinity, minHeight: Self.rackHeight)
        } else {
            rackRow(sizes)
        }
    }

    // MARK: Readout

    /// − , "55 lb each" with the pair total under it, + .
    private var readout: some View {
        let w = selection
        let down = rack.previous(before: w)
        let up = rack.next(after: w)
        return HStack(spacing: Space.g3) {
            stepButton("minus", label: "Lighter dumbbell", id: "loadMinus", up: false, enabled: down != nil)
            VStack(spacing: 2) {
                BruutEyebrow(text: lift.hands >= 2 ? "Per hand" : "One dumbbell")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Self.number(w, rack.unit)).font(BruutFont.wide(40, typeSize)).foregroundStyle(BruutColor.text)
                        .contentTransition(.numericText(value: Double(w)))
                    Text(Self.unit(hands: lift.hands, unit: rack.unit)).font(BruutFont.text(15, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
                }
                .animation(reduceMotion ? nil : Motion.settle, value: w)
                if let line = Self.detail(weight: w, hands: lift.hands, unilateral: lift.unilateral, unit: rack.unit) {
                    Text(line).lgrSub()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenReadout(w))
            stepButton("plus", label: "Heavier dumbbell", id: "loadPlus", up: true, enabled: up != nil)
        }
    }

    private func stepButton(_ symbol: String, label: String, id: String, up: Bool, enabled: Bool) -> some View {
        LgrRoundKey(symbol: symbol, label: label) { step(up: up) }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
            .accessibilityIdentifier(id)
    }

    /// The next size you own up or down, from where the rack is heading
    /// now, so quick taps each move one size. Past the end of the rack (a
    /// VoiceOver swipe), the soft end-of-rack bump.
    private func step(up: Bool) {
        let from = centered ?? selection
        let target = up ? rack.next(after: from) : rack.previous(before: from)
        if let target {
            move(to: target)
        } else {
            Feel.rollTick()
        }
    }

    private func spokenReadout(_ w: Int) -> String {
        let u = rack.unit
        let bits = [Self.title(weight: w, hands: lift.hands, unilateral: lift.unilateral, unit: u),
                    Self.detail(weight: w, hands: lift.hands, unilateral: lift.unilateral, unit: u)]
        return bits.compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Feel

    /// One crisp detent for a size reaching the middle, weighted by the bell.
    private func detent(_ w: Int) {
        guard detents.allow(at: ProcessInfo.processInfo.systemUptime) else { return }
        EquipmentMotion.clunk(RackFeel.detent(for: w))
    }

    /// The rack starts or stops moving. When it comes to rest on a new size,
    /// one heavier thunk and the plate clank: the pair going back in the rack.
    private func phaseChanged(from old: ScrollPhase, to new: ScrollPhase) {
        phase = new
        if (old == .idle) && (new != .idle) && (settleFrom == nil) {
            settleFrom = selection
        }
        guard (new == .idle) && (old != .idle) else { return }
        let from = settleFrom
        settleFrom = nil
        atEdge = false
        if let from, from != selection {
            Feel.plateOn(RackFeel.thunk(for: selection))
        }
    }

    /// Pulled past either end by a finger (or a fling): one soft bump, like
    /// the rack's end stop. Nothing for a programmatic scroll.
    private func pulled(_ over: Double) {
        if over > RackFeel.edgeThreshold {
            let byHand: Bool = (phase == .interacting) || (phase == .decelerating)
            guard byHand, !atEdge else { return }
            atEdge = true
            Feel.rollTick()
        } else if over < 1 {
            atEdge = false
        }
    }

    // MARK: Rack

    /// The row of owned sizes. Content margins of half the leftover width
    /// put the snapped slot in the middle; view-aligned snapping stops on a
    /// slot, and the position binding is the size at the middle.
    private func rackRow(_ sizes: [Int]) -> some View {
        GeometryReader { geo in
            let side = max(0, (geo.size.width - Self.slot) / 2)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(sizes, id: \.self) { w in
                            slot(w)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, side, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $centered, anchor: .center)
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { (old: ScrollPhase, new: ScrollPhase) in
                    phaseChanged(from: old, to: new)
                }
                .onScrollGeometryChange(for: Double.self) { (geo: ScrollGeometry) -> Double in
                    RackFeel.overscroll(offset: Double(geo.contentOffset.x),
                                        content: Double(geo.contentSize.width),
                                        container: Double(geo.containerSize.width),
                                        leading: Double(geo.contentInsets.leading),
                                        trailing: Double(geo.contentInsets.trailing))
                } action: { (_: Double, over: Double) in
                    pulled(over)
                }
                .onAppear {
                    // Belt and braces: open centred on the selected size.
                    proxy.scrollTo(selection, anchor: .center)
                }
            }
        }
        .frame(height: Self.rackHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dumbbell rack")
        .accessibilityValue(Self.spoken(weight: selection, hands: lift.hands, unit: rack.unit))
        .accessibilityHint("Swipe up or down for the next size you have.")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                step(up: true)
            case .decrement:
                step(up: false)
            @unknown default:
                break
            }
        }
        .accessibilityIdentifier("dumbbellRack")
    }

    /// One size in the rack. The selected one lifts about 6 pt and grows a
    /// little with the `select` spring; under Reduce Motion it only brightens.
    private func slot(_ w: Int) -> some View {
        let on = w == selection
        let lifted = on && !reduceMotion
        return Button { move(to: w) } label: {
            DumbbellArtView(pounds: w, unit: WeightUnit(rawValue: rack.unit.rawValue) ?? .lb, compact: true)
                .frame(width: Self.slot - 12)
                .scaleEffect(lifted ? 1.08 : 0.9)
                .offset(y: lifted ? -EquipmentMotion.lift : 0)
                .opacity(on ? 1 : 0.5)
                .frame(width: Self.slot, height: Self.rackHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(EquipmentMotion.animation(EquipmentMotion.select, reduceMotion: reduceMotion), value: on)
        .accessibilityIdentifier("dumbbell-\(w)")
    }

    /// Scrolls the rack to a size; the position change selects it and
    /// plays the detent, and the settle plays the thunk.
    private func move(to w: Int) {
        guard w != centered else { return }
        // A tap or step selects before the scroll starts animating, so
        // remember where it came from for the settle.
        if settleFrom == nil { settleFrom = selection }
        withAnimation(EquipmentMotion.animation(EquipmentMotion.select, reduceMotion: reduceMotion)) {
            centered = w
        }
    }

    // MARK: Words and starting size

    /// The size the selector opens on: the size you own nearest the weight
    /// (a tie goes lighter, over the rack it's your heaviest). The weight
    /// as given when you own no whole sizes.
    static func start(for weight: Int, in rack: DumbbellRack) -> Int {
        rack.pounds.isEmpty ? weight : rack.nearest(weight)
    }

    /// Where that size sits in the rack row.
    static func startIndex(for weight: Int, in rack: DumbbellRack) -> Int? {
        rack.pounds.firstIndex(of: start(for: weight, in: rack))
    }

    /// "lb each" over a pair's number, "lb" over one dumbbell's.
    static func unit(hands: Int, unit: DumbbellRack.Unit = .lb) -> String {
        let u = LoadUnit.symbol(unit)
        return hands >= 2 ? "\(u) each" : u
    }

    /// "55 lb each", or "One 55 lb dumbbell".
    static func title(weight: Int, hands: Int, unilateral: Bool, unit: DumbbellRack.Unit = .lb) -> String {
        let u = LoadUnit.symbol(unit)
        let n = Self.number(weight, unit)
        return hands >= 2 ? "\(n) \(u) each" : "One \(n) \(u) dumbbell"
    }

    /// A stored weight as the rack's unit says it: "50", or "22.5" in kg.
    static func number(_ weight: Int, _ unit: DumbbellRack.Unit) -> String {
        Units.number(weight, unit == .kg ? .kg : .lb)
    }

    /// The line under the number. A pair's total is a label, never the
    /// logged weight. A one-side lift with one dumbbell uses it on each side
    /// in turn.
    static func detail(weight: Int, hands: Int, unilateral: Bool, unit: DumbbellRack.Unit = .lb) -> String? {
        let u = LoadUnit.symbol(unit)
        let total = unit == .kg ? Units.trim(Units.value(weight, .kg) * 2) : "\(weight * 2)"
        switch (hands >= 2, unilateral) {
        case (true, false): return "\(total) \(u) total"
        case (true, true): return "\(total) \(u) total · one side at a time"
        case (false, true): return "Each side uses one"
        case (false, false): return nil
        }
    }

    /// The rack's spoken value: "55 pounds each", "one 55 pound dumbbell".
    static func spoken(weight: Int, hands: Int, unit: DumbbellRack.Unit = .lb) -> String {
        hands >= 2
            ? "\(number(weight, unit)) \(LoadUnit.spoken(unit)) each"
            : "one \(number(weight, unit)) \(LoadUnit.spoken(unit, plural: false)) dumbbell"
    }
}
