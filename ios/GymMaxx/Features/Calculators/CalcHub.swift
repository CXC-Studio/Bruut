import SwiftUI

// Every calculator as a tile with your own number on it, on the hub
// (`YourNumbersView`): Health's Calculators row and the profile open it.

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
        // Build 29 (owner rule): calories, protein and macros are rough
        // ranges, never a target to hit.
        if let energy = input.energy {
            let kcal = CalcRange.kcal(energy.kcal(.maintain))
            out[.maintenance] = CalcFact(value: CalcRange.text(kcal), unit: "kcal", caption: "Rough · " + basis.lowercased(),
                                         spoken: "roughly \(kcal.lowerBound.formatted()) to \(kcal.upperBound.formatted()) calories a day",
                                         long: true)
        } else {
            out[.maintenance] = CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        if let protein = input.protein(.leanBulk) {
            let grams = CalcRange.grams(low: protein.low, high: protein.high)
            out[.protein] = CalcFact(value: CalcRange.text(grams), unit: "g", caption: "A day · rough",
                                     spoken: "roughly \(grams.lowerBound) to \(grams.upperBound) grams a day", long: true)
        } else {
            out[.protein] = CalcFact(caption: input.missing([.weight, .height]) ?? "Check your details")
        }
        if let energy = input.energy, let protein = input.protein(.maintain) {
            let split = CalcRange.macros(kcal: CalcRange.kcal(energy.kcal(.maintain)),
                                         protein: CalcRange.grams(low: protein.low, high: protein.high))
            out[.macros] = CalcFact(value: CalcRange.text(split.carbs), unit: "g carbs",
                                    caption: "Fat \(CalcRange.text(split.fat)) g · rough",
                                    spoken: "roughly \(CalcRange.text(split.carbs)) grams of carbs and \(CalcRange.text(split.fat)) grams of fat",
                                    long: true)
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

/// Build 29: the hub's rough ranges. A calculator gives an estimate, so
/// the hub shows a span around it, never one number to hit.
nonisolated enum CalcRange {
    /// Calories spread 7 % either side, to the nearest 50.
    static let energySpread = 0.07

    static func kcal(_ centre: Int) -> ClosedRange<Int> {
        let c = Double(max(0, centre))
        let low = Int((c * (1 - energySpread) / 50).rounded()) * 50
        let high = Int((c * (1 + energySpread) / 50).rounded()) * 50
        return low...max(low, high)
    }

    /// Grams to the nearest 5.
    static func grams(low: Double, high: Double) -> ClosedRange<Int> {
        let a = toFive(min(low, high)), b = toFive(max(low, high))
        return a...max(a, b)
    }

    /// Fat at a quarter of the energy; carbs fill the rest after protein.
    static func macros(kcal: ClosedRange<Int>, protein: ClosedRange<Int>) -> (fat: ClosedRange<Int>, carbs: ClosedRange<Int>) {
        let fatLow = toFive(Double(kcal.lowerBound) * MacroSplit.fatShare / MacroSplit.fatKcal)
        let fatHigh = toFive(Double(kcal.upperBound) * MacroSplit.fatShare / MacroSplit.fatKcal)
        func carbs(_ k: Int, _ p: Int, _ f: Int) -> Int {
            toFive(max(0, Double(k) - Double(p) * MacroSplit.proteinKcal - Double(f) * MacroSplit.fatKcal) / MacroSplit.carbKcal)
        }
        let a = carbs(kcal.lowerBound, protein.upperBound, fatLow)
        let b = carbs(kcal.upperBound, protein.lowerBound, fatHigh)
        return (fatLow...max(fatLow, fatHigh), min(a, b)...max(a, b))
    }

    /// "2,450–2,800", or one number when the ends meet.
    static func text(_ r: ClosedRange<Int>) -> String {
        r.lowerBound == r.upperBound ? r.lowerBound.formatted() : "\(r.lowerBound.formatted())–\(r.upperBound.formatted())"
    }

    private static func toFive(_ x: Double) -> Int { Int((x / 5).rounded()) * 5 }
}

extension CalcInput {
    /// A lifted weight worked out, not loaded: whole pounds, half kilos.
    static func lifted(_ value: Double, _ unit: WeightUnit) -> String {
        Units.trim(BodyMath.round(value, to: unit == .kg ? Units.kgGrid : 1))
    }
}

// MARK: - The hub

/// Every calculator, from Health's Calculators row, Body weight and the profile.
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
