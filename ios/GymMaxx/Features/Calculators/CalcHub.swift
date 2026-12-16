import SwiftUI

// Every calculator as a tile with your own number on it: four on Health
// (`CalcSection`), all of them on the hub (`YourNumbersView`).

/// What a tile says.
struct CalcFact: Equatable {
    /// Nil shows a dash, and the caption says what is missing.
    var value: String? = nil
    var unit = ""
    let caption: String
    var spoken: String? = nil
    /// Three numbers in one: a size smaller.
    var long = false
}

/// Your number for each calculator, from what the app already knows.
struct CalcFacts {
    private let all: [CalcKind: CalcFact]

    subscript(kind: CalcKind) -> CalcFact { all[kind] ?? CalcFact(caption: "") }

    /// The hub's tiles. FFMI is there only once there is a body fat to
    /// work it out from.
    var kinds: [CalcKind] { CalcKind.allCases.filter { $0 != .ffmi || all[.ffmi] != nil } }

    init(input: CalcInput, lifts: [BodyNumbers.BestSet], scoreGoal: String = "") {
        var out: [CalcKind: CalcFact] = [:]
        let basis = "Age \(input.age ?? CalcInput.startAge) · \(input.activity.title.lowercased())"
        if let energy = input.energy {
            out[.maintenance] = CalcFact(value: energy.kcal(.maintain).formatted(), unit: "kcal", caption: basis,
                                         spoken: "\(energy.kcal(.maintain).formatted()) calories a day")
        } else {
            out[.maintenance] = CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        if let protein = input.protein(losing: false) {
            out[.protein] = CalcFact(value: "\(protein.range.lowerBound)–\(protein.range.upperBound)", unit: "g", caption: "A day",
                                     spoken: "\(protein.range.lowerBound) to \(protein.range.upperBound) grams")
        } else {
            out[.protein] = CalcFact(caption: input.missing([.weight]) ?? "Check your details")
        }
        if let macros = input.macros(.maintain) {
            out[.macros] = CalcFact(value: "\(macros.protein)/\(macros.fat)/\(macros.carbs)", unit: "g", caption: "Protein/fat/carbs",
                                    spoken: "\(macros.protein) protein, \(macros.fat) fat, \(macros.carbs) carbs, in grams", long: true)
        } else {
            out[.macros] = CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        if let bmi = input.bmi {
            out[.bmi] = CalcFact(value: BodyFormat.one(bmi), caption: "Height and weight")
        } else {
            out[.bmi] = CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        if let fat = input.bodyFat {
            out[.bodyFat] = CalcFact(value: Units.trim(fat), unit: "%", caption: "Last logged")
        } else if let fat = input.tapeBodyFat {
            out[.bodyFat] = CalcFact(value: BodyFormat.one(fat), unit: "%", caption: "From your tape")
        } else {
            out[.bodyFat] = CalcFact(caption: "From a tape")
        }
        if input.bodyFat != nil {
            out[.ffmi] = input.lean.map { CalcFact(value: BodyFormat.one($0.adjusted), caption: "Muscle for height") }
                ?? CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        let unit = input.liftUnit
        if let best = lifts.first(where: { $0.lift.hasPrefix("Bench") }) ?? lifts.first,
           let max = OneRepMax(weight: Units.value(best.weight, unit), reps: min(OneRepMax.reps.upperBound, best.reps)) {
            out[.max] = CalcFact(value: CalcInput.lifted(max.epley, unit), unit: unit.symbol, caption: best.lift)
        } else {
            out[.max] = CalcFact(caption: "From any set")
        }
        if let dots = CalcScore.points(.dots, lifts: lifts, weightKg: input.weightKg, sex: input.sex.sex) {
            out[.score] = CalcFact(value: "\(Int(dots.rounded()))", caption: scoreGoal.isEmpty ? "DOTS points" : "Goal \(scoreGoal)")
        } else {
            out[.score] = CalcFact(caption: "Squat, bench, deadlift")
        }
        all = out
    }

    /// The three lifts' best recent sets, from one read of the log.
    static func lifts() -> [BodyNumbers.BestSet] {
        let numbers = BodyNumbers.shared
        return LiftHistory.withSnapshot { [numbers.bestSets] }.first ?? []
    }
}

extension CalcInput {
    /// A lifted weight worked out, not loaded: whole pounds, half kilos.
    static func lifted(_ value: Double, _ unit: WeightUnit) -> String {
        Units.trim(BodyMath.round(value, to: unit == .kg ? Units.kgGrid : 1))
    }
}

// MARK: - On Health

/// Health's Calculators: the four used most, and the way to all of them.
struct CalcSection: View {
    let m: BruutMetrics
    let showAll: () -> Void
    @State private var store = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var details = CalcDetails.shared
    @State private var lifts: [BodyNumbers.BestSet] = []

    var body: some View {
        // Read here so a new weigh-in, reading or remembered detail redraws the tiles.
        let _ = (store.changeCount, numbers.stats, details.saved)
        VStack(alignment: .leading, spacing: 0) {
            PrgSection(title: "Calculators", link: "All", linkIdentifier: "healthCalculators", action: showAll)
            CalcGrid(kinds: CalcKind.onHealth, facts: CalcFacts(input: .known(), lifts: lifts), m: m,
                     identifier: { Self.identifier($0) })
                .padding(.top, 4)
        }
        .onAppear {
            details.reload()
            lifts = CalcFacts.lifts()
        }
    }

    /// "healthMaintenance", "healthProtein"...
    static func identifier(_ kind: CalcKind) -> String {
        "health" + kind.rawValue.prefix(1).uppercased() + kind.rawValue.dropFirst()
    }
}

// MARK: - The hub

/// Every calculator, from Health's "All", Body weight and the profile.
struct YourNumbersView: View {
    @State private var store = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var details = CalcDetails.shared
    @State private var lifts: [BodyNumbers.BestSet] = []
    /// The strength-score goal its page sets, like "DOTS 412".
    @AppStorage(BodyKeys.scoreGoal) private var scoreGoal = ""
    @State private var m = BruutMetrics.phone

    var body: some View {
        let _ = (store.changeCount, numbers.stats, details.saved)
        let facts = CalcFacts(input: .known(), lifts: lifts, scoreGoal: scoreGoal)
        PrgPage(title: "Calculators", identifier: "yourNumbersPage") {
            PrgTitleBlock(label: "Rough estimates", title: "Calculators", m: m)
                .padding(.horizontal, m.gutter)
            CalcGrid(kinds: facts.kinds, facts: facts, m: m)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 12 : 16)
            if numbers.canConnect, numbers.stats.heightCm == nil {
                Button { Task { await numbers.connect() } } label: {
                    PrgRow(glyph: .heart, title: "Fill in from Apple Health", sub: "Height, sex, body fat", last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
                .accessibilityIdentifier("calcConnect")
            }
            if store.healthReadFailed {
                PrgNote(text: "Apple Health didn’t refresh")
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 16)
            }
        }
        .prgMetrics($m)
        .onAppear {
            details.reload()
            lifts = CalcFacts.lifts()
        }
        .task { await numbers.refresh() }
    }
}

/// A calculator's page, by kind: what `Route.calculator` pushes.
struct CalcRoutePage: View {
    let kind: CalcKind

    var body: some View {
        switch kind {
        case .maintenance: EnergyCalcPage()
        case .protein: ProteinCalcPage()
        case .macros: MacroCalcPage()
        case .bmi: BMICalcPage()
        case .bodyFat: BodyFatCalcPage()
        case .ffmi: FFMICalcPage()
        case .max: MaxCalcPage()
        case .score: ScoreCalcPage()
        }
    }
}
