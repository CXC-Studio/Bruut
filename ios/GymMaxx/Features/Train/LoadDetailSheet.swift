import SwiftUI

/// What to pick up or load for one weight, opened from the logger's load
/// strip (and, look-only, from the lift sheet). Medium detent. What it shows
/// depends on the lift's kit:
///
/// - Dumbbells: the rack of sizes you own (`DumbbellSelector`), centred on
///   the weight. The weight is per hand; the pair total is shown, never used.
/// - Barbell: the plate calculator you can touch (`PlateLoaderView`). It
///   opens on exactly what `Plates.perSide` returns for your bar and plates;
///   tap plates on and off, type a number, or step to the next load.
/// - Bells, stacks and bodyweight lifts: the bell, pin or belt in words, with
///   the app's usual ± steps. No art.
///
/// "Use 55 lb" hands the weight back through `onPick` and closes. The logger
/// stays numeric-first: this sheet is optional and never in the set rows.
struct LoadDetailSheet: View {
    let lift: Lift
    /// Nil when opened look-only (from the lift sheet): the button just closes.
    private let onPick: ((Int) -> Void)?

    @State private var previewRevision = 0
    @State private var weight: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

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
                        .id(previewRevision)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, Space.g2)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                Button(useTitle) { use() }
                    .buttonStyle(LgrKey.primary())
                    .accessibilityIdentifier("loadUse")
            }
            .padding(.horizontal, LgrLook.gutter)
            .padding(.top, 8)
            .padding(.bottom, Space.g2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(BruutColor.page)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("loadSheet")
            .toolbar(.hidden, for: .navigationBar)
        }
        .bruutSheet([.medium, .large])
    }

    // MARK: Parts

    /// The page's head (lg-sheets.js lg-plates): back, the lift's tile, its
    /// name in Unbounded and what kit this is.
    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            LgrBackKey(label: "Back") { dismiss() }
                .padding(.leading, -2)
            LiftThumb(name: lift.name, glyph: lift.glyph, size: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(HomeLiftName.shown(lift.name))
                    .font(BruutFont.wide(20, typeSize))
                    .foregroundStyle(BruutColor.text)
                    // Names wrap, never shrink much.
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                BruutEyebrow(text: caption)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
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

    /// The calculator has a drawing limit in pounds. A typed or historical
    /// load may also be off the selected plate grid. Preview a correction
    /// explicitly and require a second tap before returning any weight.
    static func previewWeight(_ requested: Int, unit: WeightUnit, bar: Double, plates: [Double]) -> Int {
        if unit == .lb {
            return PlateStack.fewest(for: Double(requested), bar: bar, owned: plates).weight
        }
        let shown = Units.value(requested, unit)
        let side = Plates.perSide(shown, bar: bar, plates: plates)
        let available = bar + 2 * side.list.reduce(0, +)
        if abs(shown - available) < 0.001 { return requested }
        // A greedy fallback can strand a smaller plate combination. Search
        // only the gap above that fallback for the highest exact lower mark.
        if shown > available, shown <= 100_000, let smallest = plates.min(), smallest > 0 {
            let floor = max(available, shown - 2 * smallest)
            var mark = shown - 0.5
            while mark > floor {
                if Plates.perSide(mark, bar: bar, plates: plates).left == 0 {
                    return Units.pounds(mark, unit)
                }
                mark -= 0.5
            }
        }
        return Units.pounds(available, unit)
    }

    /// The bar this lift uses.
    private var bar: LiftBar { LiftBars.bar(for: lift) }

    private var previewCorrection: Int? {
        guard onPick != nil, lift.equipment == .barbell else { return nil }
        let value = Self.previewWeight(weight, unit: unit == .kg ? .kg : .lb, bar: bar.weight, plates: Loading.plates)
        return value == weight ? nil : value
    }

    private var useTitle: String {
        guard onPick != nil, lift.equipment.hasWeight else { return "Done" }
        if let value = previewCorrection {
            return "Preview \(Units.number(value, unit == .kg ? .kg : .lb)) \(LoadUnit.symbol(unit)) instead"
        }
        return "Use \(Units.number(weight, unit == .kg ? .kg : .lb)) \(LoadUnit.symbol(unit))"
    }

    /// The unit the number is in: the rack's for dumbbells, else the
    /// barbell's (pounds until plates have a unit of their own).
    private var unit: DumbbellRack.Unit {
        lift.equipment == .dumbbell ? Loading.dumbbellRack.unit : LoadUnit.barbell
    }

    private func use() {
        if let value = previewCorrection {
            weight = value
            previewRevision += 1
            return
        }
        onPick?(weight)
        dismiss()
    }

    /// − and + beside the readout: drawn at 40, tappable at 44.
    private func stepButton(_ symbol: String, label: String, id: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        LgrRoundKey(symbol: symbol, label: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
            .accessibilityIdentifier(id)
    }

    /// The number, big, with its unit and a line under it.
    private func readout(number: String, unit: String, line: String?, spoken: String) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(number).font(BruutFont.wide(40, typeSize)).foregroundStyle(BruutColor.text)
                    .contentTransition(.numericText(value: Double(weight)))
                Text(unit).font(BruutFont.text(15, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
            }
            .animation(reduceMotion ? nil : Motion.settle, value: weight)
            if let line {
                Text(line).lgrSub()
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

    /// The touchable plate calculator: the bar, the tray of plates you own,
    /// and typing or stepping the number. It changes `weight` as plates move.
    @ViewBuilder
    private var plateLoader: some View {
        if Units.current == .kg {
            KiloPlateLoader(weight: $weight, bar: bar)
        } else {
            PlateLoaderView(weight: $weight, unit: LoadUnit.barbell, bar: bar)
        }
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
                    readout(number: e == .weighted ? "+\(Units.number(weight))" : Units.number(weight),
                            unit: SimpleLoad.unit(lift), line: nil, spoken: lift.weightText(weight))
                    stepButton("plus", label: "More", id: "loadPlus", enabled: up != weight) {
                        stepSimple(up: true)
                    }
                }
            }
            VStack(spacing: Space.g1) {
                Text(words.title).font(BruutFont.wide(17, typeSize)).foregroundStyle(BruutColor.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(words.note).lgrSub().multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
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
    static func readout(weight: Int, bar: Double, plates: [Double], unit: DumbbellRack.Unit = .lb) -> String {
        "\(weight) \(LoadUnit.symbol(unit)) · " + split(bar: bar, list: shown(weight: weight, bar: bar, plates: plates))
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
    static func unit(_ lift: Lift, _ unit: WeightUnit = Units.current) -> String {
        let u = unit.symbol
        switch lift.equipment {
        case .assisted: return "\(u) assist"
        default: return lift.isPair ? "\(u) each hand" : u
        }
    }

    static func words(lift: Lift, weight w: Int, unit: WeightUnit = Units.current) -> (title: String, note: String) {
        let n: (Int) -> String = { Units.number($0, unit) }
        let u = unit.symbol
        switch lift.equipment {
        case .kettlebell:
            let bell = Loading.kettlebell(for: w)
            let title = lift.isPair ? "Two \(n(bell)) \(u) bells" : "The \(n(bell)) \(u) bell"
            let other = unit == .kg ? "About \(bell) lb" : "About \(Int((Double(bell) / 2.2046).rounded())) kg"
            return (title, bell != w ? "Bells jump in sizes. Closest is \(n(bell))" : other)
        case .cable, .machine:
            let pin = Loading.pin(for: w, lift.equipment)
            let step = unit == .kg ? Loading.stepText(lift.equipment) : "\(Loading.step(lift.equipment))"
            return ("Pin at \(n(pin))", pin != w ? "Stack moves in \(step)s. Closest is \(n(pin))" : "Steps of \(step)")
        case .weighted:
            // The total only with a body weight you gave; never an assumed one.
            return (w == 0 ? "Body weight only" : "Add \(n(w)) on the belt",
                    Loading.bodyweight.map { "Moving \(n($0 + w)) \(u) with your body weight" } ?? "On top of your body weight")
        case .assisted:
            return ("Set the assist to \(n(w))",
                    Loading.bodyweight.map { "Less assist is harder. You lift \(n(max(0, $0 - w)))" } ?? "Less assist is harder")
        case .bodyweight:
            return ("Body weight only", "Nothing to load. Log your reps.")
        case .band:
            return (BandLevel.text(w), "Bands are logged by level, 1 your lightest. Log your reps.")
        case .barbell, .dumbbell:
            return ("\(n(w)) \(u)", "")
        }
    }
}

// MARK: - Kilograms

/// The barbell in kilograms: the bar drawn with its plates, the total on
/// the half kilo, − and + to the next load your kilogram plates make, and
/// the plates a side. The touchable tray is the pound loader's; here the
/// steps follow the same bar-relative marks as the logger.
struct KiloPlateLoader: View {
    /// The weight as stored: whole pounds.
    @Binding var weight: Int
    let bar: LiftBar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The opening (motion spec S8): plates drawn on so far, nil when all.
    @State private var seated: Int? = Motion.uiTesting || UIAccessibility.isReduceMotionEnabled ? nil : 0

    private var kilos: Double { Units.value(weight, .kg) }
    private var side: (list: [Double], left: Double) {
        let preview = LoadDetailSheet.previewWeight(weight, unit: .kg, bar: bar.weight, plates: Loading.plates)
        return Loading.perSide(preview, bar: bar.weight)
    }

    var body: some View {
        let down = Loading.nudge(weight, up: false, .barbell, bar: bar.weight)
        let up = Loading.nudge(weight, up: true, .barbell, bar: bar.weight)
        let made = bar.weight + 2 * side.list.reduce(0, +)
        VStack(spacing: Space.g3) {
            if side.list.count <= PlateStack.maxPerSide {
                BarbellLoadView(perSide: seated.map { Array(side.list.prefix($0)) } ?? side.list,
                                barWeight: Int(bar.weight), bar: bar.type ?? .standard, animated: !reduceMotion)
                    .frame(height: 120)
                    .padding(.horizontal, Space.g4)
            } else {
                Text("Drawing hidden · \(side.list.count) plates per side")
                    .lgrSub().multilineTextAlignment(.center)
            }
            HStack(spacing: Space.g3) {
                LgrRoundKey(symbol: "minus", label: "Lighter") { step(up: false) }
                    .disabled(down == weight)
                    .accessibilityIdentifier("loadMinus")
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Units.trim(kilos)).font(BruutFont.wide(40, typeSize)).foregroundStyle(BruutColor.text)
                        Text("kg").font(BruutFont.text(15, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
                    }
                    Text(abs(made - kilos) < 0.01 ? BarLoad.split(bar: bar.weight, list: side.list)
                         : "Your plates make \(Units.trim(made)) · " + BarLoad.split(bar: bar.weight, list: side.list))
                        .lgrSub()
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Units.trim(kilos)) kilograms requested, \(Units.trim(made)) kilograms shown, \(BarLoad.split(bar: bar.weight, list: side.list))")
                LgrRoundKey(symbol: "plus", label: "Heavier") { step(up: true) }
                    .disabled(up == weight)
                    .accessibilityIdentifier("loadPlus")
            }
            Text(side.list.isEmpty ? "Just the bar" : "\(SmartSets.plateText(side.list)) a side")
                .font(BruutFont.wide(17, typeSize))
                .foregroundStyle(BruutColor.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
                .accessibilityIdentifier("kiloPlates")
            if !side.list.isEmpty {
                Text("Check the number of pairs and sleeve space. Your settings list plate sizes only.")
                    .lgrSub().multilineTextAlignment(.center)
            }
        }
        .accessibilityIdentifier("kiloPlateLoader")
        .onAppear(perform: seatPlates)
    }

    /// The plates slide on 70 ms apart from 180 ms on the seat spring, and
    /// Plate plays once per plate, sized to it (motion spec S8).
    private func seatPlates() {
        let plates = side.list
        guard !plates.isEmpty, !Motion.uiTesting else { seated = nil; return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            Feel.lgrPlates(plates, kilograms: true)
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

    /// The next total on the plates' grid, never under the bar.
    private func step(up: Bool) {
        let stored = Loading.nudge(weight, up: up, .barbell, bar: bar.weight)
        guard stored != weight else { return }
        seated = nil
        weight = stored
        Feel.selection()
    }
}

#Preview("Load sheet") {
    Color.black.sheet(isPresented: .constant(true)) {
        LoadDetailSheet(lift: Mock.lifts[0], weight: 227) { _ in }
    }
}
