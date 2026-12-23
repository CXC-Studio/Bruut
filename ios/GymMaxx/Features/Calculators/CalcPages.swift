import SwiftUI

// The calculators. Each opens on what the app knows, shows its result
// first and moves as you change a value. Rough estimates to read: nothing
// here is a target, and nothing is saved unless you tap to save it.

/// Words more than one calculator uses. Pure, for the tests.
nonisolated enum CalcWords {
    /// The three goals in the order and the words every calculator shows
    /// them in: "Cut", "Maintain", "Lean bulk".
    static let proteinGoals: [ProteinEstimate.Goal] = [.cut, .maintain, .leanBulk]

    static func goal(_ goal: TDEE.Goal) -> String { ProteinEstimate.Goal(goal).rawValue }

    /// The one sentence under the range: the figure for the goal picked, and
    /// what it is a meal. A lean bulk has Maintain's range, so it says the
    /// figure is the top of it. `older` is 65 and over, where each meal
    /// needs a floor of its own.
    static func protein(_ goal: ProteinEstimate.Goal, grams: Int, perMeal: Int, older: Bool = false) -> String {
        let figure = switch goal {
        case .leanBulk: "About \(grams) g, the top end"
        case .maintain: "About \(grams) g to maintain"
        case .cut: "About \(grams) g on a cut"
        }
        return older ? "\(figure), 35–40 g+ a meal" : "\(figure): \(ProteinEstimate.meals) meals of \(perMeal) g"
    }

    /// The low end of a range with its dash ("125–"), drawn grey on a lean
    /// bulk, whose figure is the top. Nil for the goals inside the range.
    static func proteinQuiet(_ goal: ProteinEstimate.Goal, _ range: ClosedRange<Int>) -> String? {
        guard goal == .leanBulk, range.lowerBound < range.upperBound else { return nil }
        return range.lowerBound.formatted() + "–"
    }

    /// How the protein page works its range out, with your figure per lb
    /// (or kg) of body weight.
    static func proteinHow(_ goal: ProteinEstimate.Goal, perBodyWeight: String?, kilograms: Bool) -> String {
        var parts = ["From lean mass, capped at a very muscular build for your height."]
        if let perBodyWeight {
            parts.append("Yours is \(perBodyWeight) g per \(kilograms ? "kg" : "lb") of body weight.")
            if goal == .leanBulk { parts.append("Most of the gain comes by \(kilograms ? "1.6–2.0" : "0.7–0.9").") }
        }
        parts.append("Age only changes the meals.")
        return parts.joined(separator: " ")
    }

    /// "About 2,880 in the middle · 1,860 at rest".
    static func energy(middle: Int, rest: Int) -> String {
        "About \(middle.formatted()) in the middle · \(rest.formatted()) at rest"
    }

    /// "About 2,380 · 500 under maintenance".
    static func macros(_ goal: TDEE.Goal, kcal: Int) -> String {
        let about = "About \(kcal.formatted()) · "
        switch goal {
        case .lose: return about + "500 under maintenance"
        case .maintain: return about + "your maintenance"
        case .gain: return about + "300 over maintenance"
        }
    }

    /// "2,700 to 3,100", for VoiceOver.
    static func spoken(_ range: ClosedRange<Int>) -> String {
        CalcRange.text(range).replacingOccurrences(of: "–", with: " to ")
    }

    /// Where most people are, for the sex picked: "Most men are 17–20.
    /// Over 25 is rare."
    static func ffmi(_ sex: TDEE.Sex?) -> String {
        guard let sex else { return "Pick a sex to see the usual range" }
        let scale = CalcScaleMarks.ffmi(sex)
        let most = "\(Units.trim(scale.usual.lowerBound))–\(Units.trim(scale.usual.upperBound))"
        return "Most \(sex == .male ? "men" : "women") are \(most). Over \(Units.trim(scale.marks.last ?? 0)) is rare."
    }

    /// The tape's method, and the number the hub shows when there is one.
    static func bodyFat(logged: Double?) -> String {
        let method = "US Navy tape method"
        return logged.map { "\(method) · last logged \(Units.trim($0))%" } ?? method
    }
}

// MARK: - Maintenance

/// How many calories a day keep your weight: a rough range, the middle and
/// the resting figure behind it, and the ranges for a cut and a lean bulk.
struct EnergyCalcPage: View {
    @State private var input = CalcInput.known()
    /// The screenshot walk's look at the number pad (-screen calcPad).
    @State private var editing: CalcField? = Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "calcPad" ? .weight : nil
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.age, .height, .weight, .bodyFat]

    var body: some View {
        let energy = input.energy
        let range = energy.map { CalcRange.kcal($0.kcal(.maintain)) }
        CalcPage(kind: .maintenance, result: range.map { "\(CalcRange.text($0)) kcal a day" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            // A rough range first, never one number to hit.
            CalcResult(note: "a day", value: range.map { CalcRange.text($0) }, unit: "kcal",
                       caption: energy.map { CalcWords.energy(middle: $0.kcal(.maintain), rest: $0.restingKcal) }
                           ?? input.missing(Self.fields.filter { $0 != .bodyFat }) ?? "Check your numbers",
                       identifier: "energyResult", spoken: range.map { "\(CalcWords.spoken($0)) calories" },
                       bottom: energy == nil ? nil : 4, m: m) {
                if let energy {
                    VStack(spacing: 0) {
                        BruutColor.hair.frame(height: 1)
                        CalcValueRow(title: CalcWords.goal(.lose), value: goalText(energy, .lose), m: m)
                        CalcValueRow(title: CalcWords.goal(.gain), value: goalText(energy, .gain), last: true, m: m)
                    }
                    .padding(.top, 12)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("energyGoals")
                }
            }
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            CalcActivityChoice(input: $input, m: m)
            CalcHow(text: "Resting calories × \(Units.trim(input.activity.factor)). With body fat it counts your lean mass, without it your height, weight and age. The range is 7% either side. Cut is 500 under, lean bulk 300 over.")
            CalcRemember(input: input, m: m)
        }
    }

    /// "2,200–2,550 kcal".
    private func goalText(_ energy: TDEE, _ goal: TDEE.Goal) -> String {
        "\(CalcRange.text(CalcRange.kcal(energy.kcal(goal)))) kcal"
    }
}

// MARK: - Protein

/// Protein a day from lean mass (`ProteinEstimate`): the range, and one
/// sentence with the figure for your goal. Lean bulk has Maintain's range
/// and its figure is the top of it, so the low end goes grey; Maintain's and
/// Cut's sit inside theirs. It opens on Maintain, as Macros does.
struct ProteinCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var goal: ProteinEstimate.Goal = ProteinCalcPage.startGoal
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.weight, .height, .bodyFat, .age]

    /// The screenshot walk opens it on Cut with -proteinGoal cut, on Lean
    /// bulk with -proteinGoal bulk.
    private static var startGoal: ProteinEstimate.Goal {
        guard Motion.uiTesting, let raw = UserDefaults.standard.string(forKey: "proteinGoal") else { return .maintain }
        return raw == "cut" ? .cut : raw == "bulk" ? .leanBulk : .maintain
    }

    var body: some View {
        let protein = input.protein(goal)
        let older = (input.age ?? 0) >= ProteinEstimate.olderAge
        let perBodyWeight: String? = protein.flatMap { p in
            input.weightKg.map { p.perBodyWeight(weightLb: $0 / ProteinEstimate.kgPerLb, kilograms: input.units == .metric) }
        }
        CalcPage(kind: .protein, result: protein.map { "Protein \(CalcRange.text($0.range)) g" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(note: "a day", value: protein.map { CalcRange.text($0.range) }, unit: "g",
                       caption: protein.map { CalcWords.protein(goal, grams: $0.grams, perMeal: $0.perMeal, older: older) }
                           ?? input.missing([.weight, .height]) ?? "Check your numbers",
                       identifier: "proteinRange",
                       spoken: protein.map { "\(CalcWords.spoken($0.range)) grams" },
                       quiet: protein.flatMap { CalcWords.proteinQuiet(goal, $0.range) }, m: m)
            CalcChoice(label: "Goal", options: CalcWords.proteinGoals.map { ($0, $0.rawValue) }, selected: $goal,
                       identifier: { "proteinGoal-\(Self.key($0))" }, m: m)
            if let protein, protein.asksForBodyFat {
                PrgNote(text: "Muscular? Add your body fat to count your full weight.", color: BruutColor.text)
                    .padding(.top, 14)
                    .accessibilityIdentifier("proteinBodyFat")
            }
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat, .age], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            if input.sex == .skip {
                PrgNote(text: "No sex picked: uses the men’s numbers.")
                    .padding(.top, 6)
                    .accessibilityIdentifier("proteinSexAssumed")
            }
            CalcHow(text: CalcWords.proteinHow(goal, perBodyWeight: perBodyWeight, kilograms: input.units == .metric))
            PrgNote(text: "Kidney disease? Ask your doctor first.")
                .padding(.top, 8)
                .accessibilityIdentifier("proteinKidney")
            CalcRemember(input: input, m: m)
        }
    }

    private static func key(_ goal: ProteinEstimate.Goal) -> String {
        switch goal {
        case .leanBulk: "bulk"
        case .maintain: "maintain"
        case .cut: "cut"
        }
    }

}

// MARK: - Macros

/// A day's calories as protein, fat and carbs, each a rough range.
struct MacroCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var goal: TDEE.Goal = .maintain
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.age, .height, .weight, .bodyFat]

    var body: some View {
        let macros = input.macros(goal)
        let protein = input.protein(ProteinEstimate.Goal(goal))
        let range = macros.map { CalcRange.kcal($0.kcal) }
        CalcPage(kind: .macros, result: range.map { "Macros \(CalcRange.text($0)) kcal" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(note: "a day", value: range.map { CalcRange.text($0) }, unit: "kcal",
                       caption: macros.map { CalcWords.macros(goal, kcal: $0.kcal) }
                           ?? input.missing(Self.fields.filter { $0 != .bodyFat }) ?? "Check your numbers",
                       identifier: "macroResult", spoken: range.map { "\(CalcWords.spoken($0)) calories" }, m: m) {
                if let macros, let protein, let range {
                    let split = CalcRange.macros(kcal: range, protein: protein.range)
                    CalcShareBar(shares: macros.shares)
                        .padding(.top, 12)
                    CalcSplit(parts: [.init(label: "Protein", value: CalcRange.text(protein.range), unit: "g"),
                                      .init(label: "Fat", value: CalcRange.text(split.fat), unit: "g"),
                                      .init(label: "Carbs", value: CalcRange.text(split.carbs), unit: "g")], m: m)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("macroGrams")
                }
            }
            CalcChoice(label: "Goal", options: TDEE.Goal.allCases.map { ($0, CalcWords.goal($0)) }, selected: $goal,
                       identifier: { "macroGoal-\($0.rawValue.lowercased())" }, m: m)
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            CalcActivityChoice(input: $input, m: m)
            CalcHow(text: "Protein from its calculator, a quarter of the calories from fat, the rest carbs.")
            CalcRemember(input: input, m: m)
        }
    }
}

/// Protein, fat and carbs as shares of one bar, white to grey.
struct CalcShareBar: View {
    let shares: [Double]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let inks = [BruutColor.text, BruutColor.grey1, BruutColor.grey3]
        GeometryReader { g in
            let room = max(0, g.size.width - 3 * CGFloat(max(0, shares.count - 1)))
            HStack(spacing: 3) {
                ForEach(shares.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(inks[min(i, inks.count - 1)])
                        .frame(width: room * CGFloat(shares[i]))
                }
            }
        }
        .frame(height: 8)
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: shares)
        .accessibilityHidden(true)
    }
}

// MARK: - BMI

/// Weight over height squared, on the usual scale.
struct BMICalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.weight, .height]

    var body: some View {
        let bmi = input.bmi
        CalcPage(kind: .bmi, result: bmi.map { "BMI \(BodyFormat.one($0))" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(label: "Your BMI", value: bmi.map { BodyFormat.one($0) },
                       caption: bmi == nil ? (input.missing(Self.fields) ?? "Check your numbers") : "Usual range 18.5–25. Muscle reads high.",
                       identifier: "bmiResult", m: m) {
                if let bmi {
                    CalcScale(value: bmi, scale: .bmi)
                        .padding(.top, 14)
                }
            }
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            CalcHow(text: "Kilograms ÷ meters²")
        }
    }
}

/// A scale's ends, the marks written under it, and the usual range between
/// two of them.
nonisolated struct CalcScaleMarks: Equatable, Sendable {
    let span: ClosedRange<Double>
    let marks: [Double]
    let usual: ClosedRange<Double>

    static let bmi = CalcScaleMarks(span: 15...40, marks: [18.5, 25, 30], usual: 18.5...25)

    /// Lean mass for height. The usual range is the middle of healthy
    /// adults (Kyle 2003, Schutz 2002: about 17–20 for men, 15–17 for
    /// women); the last mark is where few get without drugs (Kouri 1995 for
    /// men) and the lean cap the protein calculator uses.
    static func ffmi(_ sex: TDEE.Sex) -> CalcScaleMarks {
        switch sex {
        case .male: CalcScaleMarks(span: 14...28, marks: [17, 20, 25], usual: 17...20)
        case .female: CalcScaleMarks(span: 12...24, marks: [15, 17, 21], usual: 15...17)
        }
    }

    /// Where a value sits, 0 to 1, held at the ends.
    func share(_ value: Double) -> Double {
        let held = min(span.upperBound, max(span.lowerBound, value))
        return (held - span.lowerBound) / (span.upperBound - span.lowerBound)
    }
}

/// The scale drawn: its marks, the usual range filled in between two of
/// them, and where you are.
struct CalcScale: View {
    let value: Double
    let scale: CalcScaleMarks
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func share(_ v: Double) -> CGFloat { CGFloat(scale.share(v)) }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let w = g.size.width
                let from = share(scale.usual.lowerBound) * w
                let to = share(scale.usual.upperBound) * w
                ZStack(alignment: .leading) {
                    Capsule().fill(BruutColor.track).frame(height: 6)
                    Rectangle().fill(BruutColor.key)
                        .frame(width: max(0, to - from), height: 6)
                        .position(x: (from + to) / 2, y: 8)
                    ForEach(scale.marks, id: \.self) { mark in
                        Rectangle().fill(BruutColor.surface)
                            .frame(width: 3, height: 6)
                            .position(x: share(mark) * w, y: 8)
                    }
                    Circle().fill(BruutColor.text)
                        .frame(width: 14, height: 14)
                        .overlay { Circle().strokeBorder(BruutColor.surface, lineWidth: 2) }
                        .position(x: min(w - 7, max(7, share(value) * w)), y: 8)
                }
            }
            .frame(height: 16)
            GeometryReader { g in
                ForEach(scale.marks, id: \.self) { mark in
                    Text(Units.trim(mark))
                        // On a scale of fixed marks, so it stops growing.
                        .font(BruutFont.text(11, .semibold, min(type, .xxLarge)))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .fixedSize()
                        .position(x: share(mark) * g.size.width, y: 7)
                }
            }
            .frame(height: 14)
        }
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: value)
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: scale)
        .accessibilityHidden(true)
    }
}

// MARK: - Body fat

/// Body fat from a tape: the US Navy method, on your own measurements.
struct BodyFatCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var store = BodyStore.shared
    /// The result that was saved, so a change offers Save again.
    @State private var saved: Double?
    @State private var failed = false
    @State private var m = BruutMetrics.phone

    /// Men's formula has no hips in it.
    private var fields: [CalcField] { input.sex == .male ? [.height, .neck, .waist] : [.height, .neck, .waist, .hips] }

    var body: some View {
        let fat = input.tapeBodyFat
        CalcPage(kind: .bodyFat, result: fat.map { "Body fat \(BodyFormat.one($0))%" }, fields: fields, input: $input, editing: $editing, m: $m) {
            CalcResult(value: fat.map { BodyFormat.one($0) + "%" },
                       caption: fat == nil ? (input.missing(fields) ?? "Check your numbers") : CalcWords.bodyFat(logged: saved ?? input.bodyFat),
                       identifier: "bodyFatResult", spoken: fat.map { BodyFormat.one($0) + " percent" }, m: m)
            CalcSexChoice(input: $input, m: m)
            BruutSectionHeader(title: "Your tape")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            if let fat {
                CalcKey(title: "Save \(BodyFormat.one(fat))% as body fat", doneTitle: "Saved to measurements", done: saved == fat,
                        identifier: "saveBodyFat", m: m) {
                    failed = store.addMeasurements([.bodyFat: fat], screenUnits: input.units).isEmpty
                    saved = failed ? nil : fat
                }
                .padding(.top, 24)
                if failed {
                    BodySaveWarning(changedUnits: store.units != input.units)
                        .padding(.top, 8)
                }
            }
            CalcHow(text: input.sex == .female ? "Waist at its narrowest, hips at their widest" : "Waist at the navel, tape level")
        }
    }
}

// MARK: - FFMI

/// Lean mass for your height. Needs a body fat, yours or typed here.
struct FFMICalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.weight, .height, .bodyFat]

    var body: some View {
        let lean = input.lean
        CalcPage(kind: .ffmi, result: lean.map { "FFMI \(BodyFormat.one($0.adjusted))" }, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(value: lean.map { BodyFormat.one($0.adjusted) },
                       caption: lean == nil ? (input.missing(Self.fields) ?? "Check your numbers") : CalcWords.ffmi(input.sex.sex),
                       identifier: "ffmiResult", m: m) {
                if let lean {
                    if let sex = input.sex.sex {
                        CalcScale(value: lean.adjusted, scale: .ffmi(sex))
                            .padding(.top, 14)
                    }
                    CalcSplit(parts: [.init(label: "Lean mass", value: BodyFormat.one(input.units.mass(lean.leanKg)), unit: input.units.massSymbol),
                                      .init(label: "Fat", value: BodyFormat.one(input.units.mass(fatKg(lean))), unit: input.units.massSymbol)], m: m)
                }
            }
            BruutSectionHeader(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            CalcHow(text: "Lean mass for your height: lean kilograms ÷ meters², adjusted to 1.8 m tall. Sex only changes the usual range.")
        }
    }

    /// What the lean mass leaves of the weight.
    private func fatKg(_ lean: LeanIndex) -> Double {
        max(0, (input.weightKg ?? lean.leanKg) - lean.leanKg)
    }
}
