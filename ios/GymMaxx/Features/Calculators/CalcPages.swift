import SwiftUI

// The calculators. Each opens on what the app knows, shows its result
// first and moves as you change a value. Rough estimates to read: nothing
// here is a target, and nothing is saved unless you tap to save it.

// MARK: - Maintenance

/// How many calories a day keep your weight, the resting figure behind it,
/// and the usual lose and gain figures either side.
struct EnergyCalcPage: View {
    @State private var input = CalcInput.known()
    /// The screenshot walk's look at the number pad (-screen calcPad).
    @State private var editing: CalcField? = Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "calcPad" ? .weight : nil
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.age, .height, .weight, .bodyFat]

    var body: some View {
        let energy = input.energy
        CalcPage(kind: .maintenance, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(note: "a day", value: energy.map { $0.kcal(.maintain).formatted() }, unit: "kcal",
                       caption: energy.map { "\($0.restingKcal.formatted()) at rest · \($0.formula.plain)" }
                           ?? input.missing(Self.fields.filter { $0 != .bodyFat }) ?? "Check your numbers",
                       identifier: "energyResult", m: m) {
                if let energy {
                    CalcSplit(parts: TDEE.Goal.allCases.map { goal in
                        CalcSplit.Part(label: goal.rawValue, value: energy.kcal(goal).formatted(), strong: goal == .maintain)
                    }, m: m)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("energyGoals")
                }
            }
            PrgSection(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            CalcActivityChoice(input: $input, m: m)
            CalcHow(text: "Resting calories × \(Units.trim(input.activity.factor)). With body fat it counts your lean mass, without it your height, weight and age. Lose is 500 under, gain 300 over.")
            CalcRemember(input: input, m: m)
        }
    }
}

// MARK: - Protein

/// Protein a day from lean mass (`ProteinEstimate`): one big number, the
/// range under it and a line on what it means. Lean bulk shows the top of
/// the range; Maintain and Cut the middle figure.
struct ProteinCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var goal: ProteinEstimate.Goal = ProteinCalcPage.startGoal
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.weight, .height, .bodyFat, .age]

    /// The screenshot walk opens it on Cut with -proteinGoal cut.
    private static var startGoal: ProteinEstimate.Goal {
        guard Motion.uiTesting, let raw = UserDefaults.standard.string(forKey: "proteinGoal") else { return .leanBulk }
        return raw == "cut" ? .cut : raw == "maintain" ? .maintain : .leanBulk
    }

    var body: some View {
        let protein = input.protein(goal)
        CalcPage(kind: .protein, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(note: "a day", value: protein.map { "\($0.grams)" }, unit: "g",
                       caption: protein.map { "Range \($0.range.lowerBound)–\($0.range.upperBound) g" }
                           ?? input.missing([.weight, .height]) ?? "Check your numbers",
                       identifier: "proteinRange",
                       spoken: protein.map { "\($0.grams) grams" }, m: m) {
                if let protein, let weight = input.weightKg {
                    PrgNote(text: line(protein, weightLb: weight / ProteinEstimate.kgPerLb), size: 15, color: BruutColor.grey1)
                        .padding(.top, 10)
                        .accessibilityIdentifier("proteinLine")
                }
            }
            CalcChoice(label: "Goal", options: ProteinEstimate.Goal.allCases.map { ($0, $0.rawValue) }, selected: $goal,
                       identifier: { "proteinGoal-\(Self.key($0))" }, m: m)
            if let protein {
                VStack(alignment: .leading, spacing: 8) {
                    if protein.asksForBodyFat {
                        PrgNote(text: "Muscular? Add your body fat to count your full weight.", color: BruutColor.text)
                            .accessibilityIdentifier("proteinBodyFat")
                    }
                    if let age = input.age, age >= ProteinEstimate.olderAge {
                        PrgNote(text: "4 meals of at least 35–40 g.", color: BruutColor.grey1)
                            .accessibilityIdentifier("proteinMeals")
                    } else {
                        PrgNote(text: "\(ProteinEstimate.meals) meals of about \(protein.perMeal) g.", color: BruutColor.grey1)
                            .accessibilityIdentifier("proteinMeals")
                    }
                }
                .padding(.top, 14)
            }
            PrgSection(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat, .age], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            if input.sex == .skip {
                PrgNote(text: "No sex picked: uses the men’s numbers.")
                    .padding(.top, 6)
                    .accessibilityIdentifier("proteinSexAssumed")
            }
            CalcHow(text: "From lean mass, capped at a very muscular build for your height. Range 0.8–1.1 × the middle. Age only changes the meal note.")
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

    /// "About 1 g per lb. Most of the gain comes by 0.7–0.9." In g per kg
    /// for kilogram users.
    private func line(_ protein: ProteinEstimate, weightLb: Double) -> String {
        let kg = input.units == .metric
        let about = "About \(protein.perBodyWeight(weightLb: weightLb, kilograms: kg)) g per \(kg ? "kg" : "lb")."
        switch protein.goal {
        case .leanBulk: return about + " Most of the gain comes by \(kg ? "1.6–2.0" : "0.7–0.9")."
        case .maintain: return about + " Enough to keep your muscle."
        case .cut: return about + " The extra holds muscle while you lose fat."
        }
    }
}

// MARK: - Macros

/// A day's calories as protein, fat and carbs.
struct MacroCalcPage: View {
    @State private var input = CalcInput.known()
    @State private var editing: CalcField?
    @State private var goal: TDEE.Goal = .maintain
    @State private var m = BruutMetrics.phone

    private static let fields: [CalcField] = [.age, .height, .weight, .bodyFat]

    var body: some View {
        let macros = input.macros(goal)
        CalcPage(kind: .macros, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(note: "a day", value: macros.map { $0.kcal.formatted() }, unit: "kcal",
                       caption: macros == nil ? (input.missing(Self.fields.filter { $0 != .bodyFat }) ?? "Check your numbers") : caption,
                       identifier: "macroResult", m: m) {
                if let macros {
                    CalcShareBar(shares: macros.shares)
                        .padding(.top, 12)
                    CalcSplit(parts: [.init(label: "Protein", value: "\(macros.protein)", unit: "g"),
                                      .init(label: "Fat", value: "\(macros.fat)", unit: "g"),
                                      .init(label: "Carbs", value: "\(macros.carbs)", unit: "g")], m: m)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("macroGrams")
                }
            }
            CalcChoice(label: "Goal", options: TDEE.Goal.allCases.map { ($0, $0.rawValue) }, selected: $goal,
                       identifier: { "macroGoal-\($0.rawValue.lowercased())" }, m: m)
            PrgSection(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, optional: [.bodyFat], m: m)
                .padding(.top, 4)
            CalcSexChoice(input: $input, m: m)
            CalcActivityChoice(input: $input, m: m)
            CalcHow(text: "Protein from its calculator, a quarter of the calories from fat, the rest carbs.")
            CalcRemember(input: input, m: m)
        }
    }

    private var caption: String {
        switch goal {
        case .lose: "500 under maintenance"
        case .maintain: "Your maintenance"
        case .gain: "300 over maintenance"
        }
    }
}

/// Protein, fat and carbs as shares of one bar, white to grey.
struct CalcShareBar: View {
    let shares: [Double]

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
        CalcPage(kind: .bmi, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(label: "BMI", value: bmi.map { BodyFormat.one($0) },
                       caption: bmi == nil ? (input.missing(Self.fields) ?? "Check your numbers") : "Reads high on muscle",
                       identifier: "bmiResult", m: m) {
                if let bmi {
                    CalcScale(value: bmi)
                        .padding(.top, 14)
                }
            }
            PrgSection(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            CalcHow(text: "Kilograms ÷ metres²")
        }
    }
}

/// BMI's scale from 15 to 40, its three usual marks, and where you are.
struct CalcScale: View {
    let value: Double
    static let span: ClosedRange<Double> = 15...40
    static let marks: [Double] = [18.5, 25, 30]
    @Environment(\.dynamicTypeSize) private var type

    private static func share(_ v: Double) -> CGFloat {
        CGFloat((min(span.upperBound, max(span.lowerBound, v)) - span.lowerBound) / (span.upperBound - span.lowerBound))
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(BruutColor.track).frame(height: 6)
                    ForEach(Self.marks, id: \.self) { mark in
                        Rectangle().fill(BruutColor.surface)
                            .frame(width: 3, height: 6)
                            .position(x: Self.share(mark) * w, y: 8)
                    }
                    Circle().fill(BruutColor.text)
                        .frame(width: 14, height: 14)
                        .overlay { Circle().strokeBorder(BruutColor.surface, lineWidth: 2) }
                        .position(x: min(w - 7, max(7, Self.share(value) * w)), y: 8)
                }
            }
            .frame(height: 16)
            GeometryReader { g in
                ForEach(Self.marks, id: \.self) { mark in
                    Text(Units.trim(mark))
                        .font(BruutFont.text(11, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .fixedSize()
                        .position(x: Self.share(mark) * g.size.width, y: 7)
                }
            }
            .frame(height: 14)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
        CalcPage(kind: .bodyFat, fields: fields, input: $input, editing: $editing, m: $m) {
            CalcResult(value: fat.map { BodyFormat.one($0) }, unit: "%",
                       caption: fat == nil ? (input.missing(fields) ?? "Check your numbers") : "US Navy tape method",
                       identifier: "bodyFatResult", m: m)
            CalcSexChoice(input: $input, m: m)
            PrgSection(title: "Your tape")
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
        CalcPage(kind: .ffmi, fields: Self.fields, input: $input, editing: $editing, m: $m) {
            CalcResult(value: lean.map { BodyFormat.one($0.adjusted) },
                       caption: lean == nil ? (input.missing(Self.fields) ?? "Check your numbers") : "Adjusted to 1.8 m tall",
                       identifier: "ffmiResult", m: m) {
                if let lean {
                    CalcSplit(parts: [.init(label: "Lean mass", value: BodyFormat.one(input.units.mass(lean.leanKg)), unit: input.units.massSymbol),
                                      .init(label: "Unadjusted", value: BodyFormat.one(lean.raw))], m: m)
                }
            }
            PrgSection(title: "About you")
                .padding(.top, m.prgSectionTop)
            CalcFields(fields: Self.fields, input: $input, editing: $editing, m: m)
                .padding(.top, 4)
            CalcHow(text: "Lean kilograms ÷ metres², then adjusted for height")
        }
    }
}
