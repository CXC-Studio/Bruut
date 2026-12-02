import SwiftUI

/// What to pick up or load for one weight, opened from the logger's load
/// strip (and, look-only, from the lift sheet). Medium detent. What it shows
/// depends on the lift's kit:
///
/// - Dumbbells: the rack of sizes you own (`DumbbellSelector`), centred on
///   the weight. The weight is per hand; the pair total is shown, never used.
/// - Barbell: the rendered bar loaded with exactly what `Plates.perSide`
///   returns for your bar and plates, and steps to the next load you can make.
/// - Bells, stacks and bodyweight lifts: the bell, pin or belt in words, with
///   the app's usual ± steps. No art.
///
/// "Use 55 lb" hands the weight back through `onPick` and closes. The logger
/// stays numeric-first: this sheet is optional and never in the set rows.
struct LoadDetailSheet: View {
    let lift: Lift
    /// Nil when opened look-only (from the lift sheet): the button just closes.
    private let onPick: ((Int) -> Void)?

    @State private var weight: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(lift: Lift, weight: Int, onPick: @escaping (Int) -> Void) {
        self.lift = lift
        self.onPick = onPick
        _weight = State(initialValue: Self.opening(weight, lift.equipment))
    }

    /// Look only: shows the load for a weight, with nothing to apply it to.
    init(lift: Lift, weight: Int) {
        self.lift = lift
        self.onPick = nil
        _weight = State(initialValue: Self.opening(weight, lift.equipment))
    }

    /// Dumbbells open on the nearest size you own; everything else as given.
    private static func opening(_ weight: Int, _ e: Equipment) -> Int {
        let w = max(0, weight)
        return e == .dumbbell ? DumbbellSelector.start(for: w, in: Loading.dumbbellRack) : w
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.g3) {
                header
                ScrollView {
                    content
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, Space.g2)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                Button(useTitle) { use() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("loadUse")
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Sprint.bg)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("loadSheet")
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(Sprint.bg)
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: caption, color: Sprint.coral)
                Text(lift.name).font(.display(24, .heavy)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
            CloseButton { dismiss() }
        }
    }

    private var caption: String {
        switch lift.equipment {
        case .dumbbell: "Your dumbbells"
        case .barbell: "Your bar and plates"
        default: lift.kitLabel
        }
    }

    @ViewBuilder
    private var content: some View {
        switch lift.equipment {
        case .dumbbell:
            DumbbellSelector(lift: lift, selection: $weight)
        case .barbell:
            plateLoader
        default:
            simpleLoader
        }
    }

    private var useTitle: String {
        guard onPick != nil, lift.equipment.hasWeight else { return "Done" }
        return "Use \(weight) lb"
    }

    private func use() {
        onPick?(weight)
        dismiss()
    }

    /// − and + beside the readout: drawn at 40, tappable at 44.
    private func stepButton(_ symbol: String, label: String, id: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        IconButton(systemName: symbol, label: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
            .accessibilityIdentifier(id)
    }

    /// The number, big, with its unit and a line under it.
    private func readout(number: String, unit: String, line: String?, spoken: String) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(number).font(.display(44, .heavy)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(weight)))
                Text(unit).tTitle().foregroundStyle(Sprint.muted)
            }
            .animation(reduceMotion ? nil : Motion.brisk, value: weight)
            if let line {
                Text(line).tCap()
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    // MARK: Barbell

    private var plateLoader: some View {
        let bar = Loading.bar
        let plates = Loading.plates
        let list = BarLoad.shown(weight: weight, bar: bar, plates: plates)
        let down = BarLoad.step(from: weight, up: false, bar: bar, plates: plates)
        let up = BarLoad.step(from: weight, up: true, bar: bar, plates: plates)
        let closest = BarLoad.closest(weight: weight, bar: bar, plates: plates)
        return VStack(spacing: Space.g3) {
            HStack(spacing: Space.g3) {
                stepButton("minus", label: "Lighter", id: "loadMinus", enabled: down != weight) {
                    stepBar(up: false)
                }
                readout(number: "\(weight)", unit: "lb", line: BarLoad.split(bar: bar, list: list),
                        spoken: BarLoad.readout(weight: weight, bar: bar, plates: plates))
                    .accessibilityIdentifier("plateReadout")
                stepButton("plus", label: "Heavier", id: "loadPlus", enabled: up != weight) {
                    stepBar(up: true)
                }
            }

            // Draws exactly the list above: the app's plate maths, never its own.
            BarbellLoadView(perSide: list, barWeight: Int(bar), animated: true)
                .frame(maxWidth: .infinity, maxHeight: 170)

            plateChips(list)

            Group {
                if let closest {
                    Text("Closest you can load is \(Plates.text(closest))")
                        .foregroundStyle(Sprint.coral)
                } else {
                    Text("Steps of \(Plates.text(BarLoad.increment(plates))) lb, a \(Plates.text(BarLoad.increment(plates) / 2)) each side")
                        .foregroundStyle(Sprint.muted)
                }
            }
            .font(.caption.weight(.semibold))
            .multilineTextAlignment(.center)
        }
    }

    /// One side's plates as small capsules, heaviest first: 45 · 45 · 10.
    private func plateChips(_ list: [Double]) -> some View {
        HStack(spacing: Space.g1) {
            if list.isEmpty {
                chip("Just the bar")
            } else {
                Caps(text: "A side")
                    .padding(.trailing, Space.g1)
                ForEach(Array(BarLoad.chips(list).enumerated()), id: \.offset) { _, text in
                    chip(text)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(list.isEmpty ? "Just the bar" : "Plates a side: \(Plates.line(list))")
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold)).monospacedDigit()
            .padding(.horizontal, Space.g2).padding(.vertical, 4)
            .background(Sprint.s2, in: .capsule)
    }

    /// One tap: the next load the plates make, worked out from the weight as
    /// it is now (not as last drawn), and one clunk. The bar animates only
    /// the plates that differ; taps faster than the slide still land on the
    /// last weight, since the plates always come from `weight`.
    private func stepBar(up: Bool) {
        let bar = Loading.bar
        let plates = Loading.plates
        let next = BarLoad.step(from: weight, up: up, bar: bar, plates: plates)
        guard next != weight else { return }
        let before = BarLoad.shown(weight: weight, bar: bar, plates: plates)
        let after = BarLoad.shown(weight: next, bar: bar, plates: plates)
        weight = next
        EquipmentMotion.clunk(BarLoad.heaviestChange(from: before, to: after) ?? 10)
    }

    // MARK: Bells, stacks, bodyweight

    private var simpleLoader: some View {
        let e = lift.equipment
        let down = Loading.nudge(weight, up: false, e)
        let up = Loading.nudge(weight, up: true, e)
        let words = SimpleLoad.words(lift: lift, weight: weight)
        return VStack(spacing: Space.g3) {
            if e.hasWeight {
                HStack(spacing: Space.g3) {
                    stepButton("minus", label: "Less", id: "loadMinus", enabled: down != weight) {
                        stepSimple(up: false)
                    }
                    readout(number: e == .weighted ? "+\(weight)" : "\(weight)",
                            unit: SimpleLoad.unit(lift), line: nil, spoken: lift.weightText(weight))
                    stepButton("plus", label: "More", id: "loadPlus", enabled: up != weight) {
                        stepSimple(up: true)
                    }
                }
            }
            VStack(spacing: Space.g1) {
                Text(words.title).font(.display(22, .heavy)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(words.note).tCap().multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    /// The app's own ± step for the kit: the next bell, pin or 5 lb.
    private func stepSimple(up: Bool) {
        let next = Loading.nudge(weight, up: up, lift.equipment)
        guard next != weight else { return }
        weight = next
        Feel.selection()
    }
}

// MARK: - Barbell maths for the sheet

/// Thin helpers over `Plates`, so the sheet shows exactly what the app's
/// plate maths returns, including a load the plates can't make.
enum BarLoad {
    /// The smallest change your plates make: two of the smallest plate.
    static func increment(_ plates: [Double]) -> Double {
        2 * (plates.min() ?? 2.5)
    }

    /// The plates on one side, heaviest first: `Plates.perSide`'s list, as is.
    static func shown(weight: Int, bar: Double, plates: [Double]) -> [Double] {
        Plates.perSide(Double(weight), bar: bar, plates: plates).list
    }

    /// True when the bar and your plates make exactly this total.
    static func loadable(_ total: Int, bar: Double, plates: [Double]) -> Bool {
        let t = Double(total)
        if t + 0.001 < bar { return false }
        let side = Plates.perSide(t, bar: bar, plates: plates)
        if side.left > 0.001 { return false }
        return abs(bar + 2 * side.list.reduce(0, +) - t) < 0.001
    }

    /// The next total up or down that the plates make exactly. Stays put
    /// when there's none (at the bar going down).
    static func step(from w: Int, up: Bool, bar: Double, plates: [Double]) -> Int {
        if up {
            let reach = max(50, Int((increment(plates) * 10).rounded(.up)))
            var t = w + 1
            while t <= w + reach {
                if loadable(t, bar: bar, plates: plates) { return t }
                t += 1
            }
            return w
        }
        let lowest = Int(bar.rounded(.up))
        var t = w - 1
        while t >= lowest {
            if loadable(t, bar: bar, plates: plates) { return t }
            t -= 1
        }
        return w
    }

    /// What the plates actually make when that isn't the weight asked for
    /// (a leftover the plates can't load, or under the bar). Nil when exact.
    static func closest(weight: Int, bar: Double, plates: [Double]) -> Double? {
        let made = bar + 2 * shown(weight: weight, bar: bar, plates: plates).reduce(0, +)
        return abs(made - Double(weight)) < 0.001 ? nil : made
    }

    /// "bar 45 + 90 a side", or "just the bar".
    static func split(bar: Double, list: [Double]) -> String {
        guard !list.isEmpty else { return "just the bar" }
        return "bar \(Plates.text(bar)) + \(Plates.text(list.reduce(0, +))) a side"
    }

    /// "225 lb · bar 45 + 90 a side".
    static func readout(weight: Int, bar: Double, plates: [Double]) -> String {
        "\(weight) lb · " + split(bar: bar, list: shown(weight: weight, bar: bar, plates: plates))
    }

    /// Chip text, one per plate: ["45", "45", "2.5"].
    static func chips(_ list: [Double]) -> [String] { list.map(Plates.text) }

    /// The heaviest plate that goes on or comes off, for the clunk's weight.
    /// Plates come off the outside, so the shared inner run doesn't count.
    static func heaviestChange(from old: [Double], to new: [Double]) -> Double? {
        var kept = 0
        let shared = min(old.count, new.count)
        while (kept < shared) && (abs(old[kept] - new[kept]) < 0.001) { kept += 1 }
        let moved = Array(old.dropFirst(kept)) + Array(new.dropFirst(kept))
        return moved.max()
    }
}

// MARK: - Other kit

/// Bells, stacks and bodyweight in words, as the logger's load strip says them.
enum SimpleLoad {
    static func unit(_ lift: Lift) -> String {
        switch lift.equipment {
        case .assisted: "lb assist"
        default: lift.isPair ? "lb each" : "lb"
        }
    }

    static func words(lift: Lift, weight w: Int) -> (title: String, note: String) {
        switch lift.equipment {
        case .kettlebell:
            let bell = Loading.kettlebell(for: w)
            let title = lift.isPair ? "Two \(bell) lb bells" : "The \(bell) lb bell"
            let kg = Int((Double(bell) / 2.2046).rounded())
            return (title, bell != w ? "Bells jump in sizes. Closest is \(bell)" : "About \(kg) kg")
        case .cable, .machine:
            let pin = Loading.pin(for: w, lift.equipment)
            let step = Loading.step(lift.equipment)
            return ("Pin at \(pin)", pin != w ? "Stack moves in \(step)s. Closest is \(pin)" : "Steps of \(step)")
        case .weighted:
            return (w == 0 ? "Body weight only" : "Add \(w) on the belt",
                    "Moving \(Loading.bodyweight + w) lb with your body weight")
        case .assisted:
            return ("Set the assist to \(w)", "Less assist is harder. You lift \(max(0, Loading.bodyweight - w))")
        case .bodyweight:
            return ("Body weight only", "Nothing to load. Log your reps.")
        case .barbell, .dumbbell:
            return ("\(w) lb", "")
        }
    }
}

#Preview("Load sheet") {
    Color.black.sheet(isPresented: .constant(true)) {
        LoadDetailSheet(lift: Mock.lifts[0], weight: 227) { _ in }
    }
}
