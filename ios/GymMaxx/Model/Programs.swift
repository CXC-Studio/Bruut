import Foundation

/// A training plan. Methods can't be owned, but names and authors' text
/// can, so every program ships under Bruut's own name and wording.
nonisolated struct TrainingProgram: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case waves, tiered, novice, ppl, powerUL, mesocycle, volumeTM, weeklyVI
        case dumbbellFullBody, dumbbellUpperLower, dumbbellPPL
    }

    /// The kit a program is built on. Barbell programs need a bar, a rack
    /// and a bench; dumbbell ones run on dumbbells and the floor, with a
    /// bench used where you have one.
    enum Needs: Hashable, Sendable { case barbell, dumbbells }

    let id: String
    let name: String
    /// The name split for the giant outline title.
    let words: [String]
    let who: String
    let blurb: String
    let daysText: String
    let days: ClosedRange<Int>
    let cycle: String
    let level: String
    let minutes: Int
    /// How it moves, in three plain lines.
    let rules: [String]
    /// What happens when you miss reps.
    let miss: String
    /// Monday to Sunday: a letter per training day, "-" for rest.
    let week: String
    let kind: Kind
    var needs: Needs = .barbell

    var detail: String { "\(daysText) · \(cycle) · \(level)" }

    /// The calendar shows session days only. The engine rotates through
    /// all exercises even when a week ends partway through a rotation.
    func calendar(perWeek: Int) -> [Character] {
        let count = min(days.upperBound, max(days.lowerBound, perWeek))
        switch (kind, count) {
        case (.novice, 2), (.dumbbellFullBody, 2): return Array("A--B---")
        case (.tiered, 4): return Array("AB-CD--")
        case (.mesocycle, 4): return Array("UL-UL--")
        case (.volumeTM, 4): return Array("AB-CD--")
        default: return Array(week)
        }
    }

    static let all: [TrainingProgram] = [
        .init(id: "waves", name: "Training Max Waves", words: ["Training", "Max", "Waves"],
              who: "Intermediates who want strength and size",
              blurb: "Four-week blocks with a top set followed by volume work.",
              daysText: "4 days", days: 4...4, cycle: "4-week waves", level: "Intermediate", minutes: 60,
              rules: ["Weights use a training max you set, or 85% or 90% of your estimate. With no estimate, check the empty bar.",
                      "Finish all three heavy test sets to earn a step of up to 10%.",
                      "Under 3 reps on the 95% set? Keep the same training max."],
              miss: "An incomplete or lighter test day leaves your max unchanged.",
              week: "S-B-DP-", kind: .waves),
        .init(id: "powerUL", name: "Power Upper Lower", words: ["Power", "Upper", "Lower"],
              who: "Strength and muscle together",
              blurb: "Two heavy days of 3 to 5 reps and two muscle days of 8 to 15, upper and lower.",
              daysText: "4 days", days: 4...4, cycle: "Ongoing", level: "Intermediate", minutes: 65,
              rules: ["Power days stay at 3 to 5 reps on the big lifts.",
                      "Muscle days run 8 to 15 reps. Stop before you need to force a rep.",
                      "Reach the top on every set to take the next weight step."],
              miss: "One miss holds. Repeated misses can lower the weight if every set falls below the range.",
              week: "UL-UL--", kind: .powerUL),
        .init(id: "tiered", name: "Tiered LP", words: ["Tiered", "LP"],
              who: "New lifters practising the main lifts",
              blurb: "A heavy main lift, a second lift and a finisher. Progress depends on your sets and available weights.",
              daysText: "3 to 4 days", days: 3...4, cycle: "Ongoing", level: "Beginner", minutes: 55,
              rules: ["Main lift: 5 × 3, then 6 × 2, then 10 × 1 as it gets heavy.",
                      "Second lift: 3 × 10, then 3 × 8, then 3 × 6.",
                      "After every set hits its target, take the next weight step."],
              miss: "One miss holds the stage. Three misses move it on or restart the first stage lighter.",
              week: "A-B-C--", kind: .tiered),
        .init(id: "novice", name: "Barbell Foundations", words: ["Barbell", "Foundations"],
              who: "Your first months under a bar",
              blurb: "Practise five barbell lifts. New plans split 12 sets across two or three days.",
              daysText: "2 to 3 days", days: 2...3, cycle: "Ongoing", level: "Beginner", minutes: 45,
              rules: ["New plans start with 2 sets of 5 per lift each workout. Extra sets are optional.",
                      "Finish every set to earn the next weight step.",
                      "After three missed targets at the same weight, try about 10% less."],
              miss: "One miss keeps the weight. An unfinished lift does not count as a miss.",
              week: "A-B-C--", kind: .novice),
        .init(id: "ppl", name: "6-Day Push Pull Legs", words: ["Push", "Pull", "Legs"],
              who: "Building muscle, lots of time",
              blurb: "Push, pull and legs twice a week. Main lifts can move up after a complete hit.",
              daysText: "6 days", days: 6...6, cycle: "Ongoing", level: "Beginner+", minutes: 65,
              rules: ["Main lifts can add 5 lb, up to 10 lb on deadlift, within the 10% limit.",
                      "Most accessories use 8 to 12 reps. Reach the top on every set before adding weight.",
                      "Three complete misses on a main lift can reduce its load."],
              miss: "A missed rep holds the weight. A main lift may drop about 10% after three misses.",
              week: "PPLPPL-", kind: .ppl),
        .init(id: "meso", name: "Hypertrophy Block", words: ["Hypertrophy", "Block"],
              who: "Building muscle in five-week blocks",
              blurb: "Four weeks that get harder, then a lighter week.",
              daysText: "4 to 5 days", days: 4...5, cycle: "5 weeks", level: "Intermediate", minutes: 60,
              rules: ["Choose a manageable effort. The block adds sets, at most 20 a day, and you can stop early.",
                      "Each unedited lift starts at 2 sets, then 3, 3 and 4. A new set starts at your current reps.",
                      "Week 5 is lighter. Every set at the top of the range takes the next weight, also into the next block."],
              miss: "Check the planned reps and weights before each set.",
              week: "UL-UL-F", kind: .mesocycle),
        .init(id: "volumeTM", name: "High-Volume TM", words: ["High", "Volume", "TM"],
              who: "Intermediate lifters with time for nine main sets",
              blurb: "Nine main sets on heavy days. Set 3 can test your training max. The optional bench volume day has no test.",
              daysText: "4 to 5 days", days: 4...5, cycle: "Ongoing", level: "Intermediate", minutes: 75,
              rules: ["After calibration, heavy days can offer extra reps on sets 3 and 9. Only set 3 can raise your max.",
                      "2 to 3 reps on it adds 5 lb, 4 to 5 adds 5 to 10, 6 or more adds 10 to 15.",
                      "Complete every planned set. Unavailable or oversized jumps can hold the max."],
              miss: "0 or 1 rep on the test set holds your max.",
              week: "ABCD-E-", kind: .volumeTM),
        .init(id: "weeklyVI", name: "Volume and Intensity Week", words: ["Volume", "Intensity"],
              who: "Stuck on adding weight every session",
              blurb: "A hard volume day, a light day and a record day, so progress moves to once a week.",
              daysText: "3 days", days: 3...3, cycle: "Weekly", level: "Intermediate", minutes: 55,
              rules: ["Volume day has 5 × 5 squats and bench presses, plus a deadlift record set.",
                      "Light day has 2 × 5 squats, 3 × 5 overhead presses and chin-ups.",
                      "Record day has one set of 5 each for squat, bench and overhead press."],
              miss: "One missed record set holds the weight. Two complete misses can lower it.",
              week: "V-L-R--", kind: .weeklyVI),
        .init(id: "dbFull", name: "Dumbbell Full Body", words: ["Dumbbell", "Full", "Body"],
              who: "Dumbbells at home, two or three days a week",
              blurb: "Rotate through three full-body workouts. Build reps before trying an available heavier pair.",
              daysText: "2 to 3 days", days: 2...3, cycle: "Ongoing", level: "Beginner", minutes: 55,
              rules: dumbbellRules, miss: dumbbellMiss,
              week: "A-B-C--", kind: .dumbbellFullBody, needs: .dumbbells),
        .init(id: "dbUL", name: "Dumbbell Upper Lower", words: ["Dumbbell", "Upper", "Lower"],
              who: "Dumbbells, four days, upper and lower",
              blurb: "A heavier and a lighter day for each half of the body. Nothing here needs a barbell.",
              daysText: "4 days", days: 4...4, cycle: "Ongoing", level: "Beginner+", minutes: 55,
              rules: dumbbellRules, miss: dumbbellMiss,
              week: "UL-UL--", kind: .dumbbellUpperLower, needs: .dumbbells),
        .init(id: "dbPPL", name: "Dumbbell Push Pull Legs", words: ["Dumbbell", "Push", "Pull", "Legs"],
              who: "Building muscle with a rack of dumbbells",
              blurb: "Push, pull and legs twice a week, built from dumbbells and the floor.",
              daysText: "6 days", days: 6...6, cycle: "Ongoing", level: "Intermediate", minutes: 60,
              rules: dumbbellRules, miss: dumbbellMiss,
              week: "PPLPPL-", kind: .dumbbellPPL, needs: .dumbbells),
    ]

    /// Double progression, said once for the three dumbbell programs.
    private static let dumbbellRules: [String] = [
        "Every lift has a rep range, like 8 to 12.",
        "Build reps within the range. Keep the same weight until every set reaches the top.",
        "At the top, move to the next pair you own and restart the range. Bodyweight work holds at the top.",
    ]
    private static let dumbbellMiss: String = "Repeat after a miss. Three full sessions below the range can mean a lighter pair."

    static func named(_ name: String) -> TrainingProgram? {
        if name == "Novice 5×5" { return all.first { $0.id == "novice" } }
        return all.first { $0.name == name }
    }

    /// A rule's words in your unit: in kilograms the pound jumps read as
    /// the kilogram jumps the app makes (5 lb is 2.5 kg, 10 lb is 5 kg).
    static func inUnit(_ rule: String, _ unit: WeightUnit = Units.current) -> String {
        guard unit == .kg else { return rule }
        let swaps: [(String, String)] = [
            ("+5 upper, +10 lower", "+2.5 kg upper, +5 kg lower"),
            ("adds 5 lb, 4 to 5 adds 5 to 10, 6 or more adds 10 to 15", "adds about 2.5 kg, 4 to 5 adds 2.5 to 5, 6 or more adds 5 to 7.5"),
            ("10 lb", "5 kg"),
            ("5 lb", "2.5 kg"),
        ]
        var out = rule
        for (from, to) in swaps { out = out.replacingOccurrences(of: from, with: to) }
        return out
    }
}

/// The program maths, kept pure so it can be tested on its own.
nonisolated enum ProgramMath {
    /// A weight rounded to what you load: the nearest `step` pounds, or in
    /// kilograms the nearest half that step in kilograms (5 lb is 2.5 kg,
    /// 10 lb is 5 kg), stored as whole pounds. Pounds are as they always were.
    static func round(_ w: Double, step: Int = 5) -> Int { round(w, step: step, unit: Units.current) }

    static func round(_ w: Double, step: Int, unit: WeightUnit) -> Int {
        guard unit == .kg else { return Int((w / Double(step)).rounded()) * step }
        let s = max(0.5, Double(step) / 2)
        return Units.pounds(((w * Units.kgPerLb) / s).rounded() * s, .kg)
    }

    /// Training max from an estimated max, at 85% or 90%.
    static func trainingMax(estimated: Int, percent: Int) -> Int { round(Double(estimated) * Double(percent) / 100) }

    nonisolated struct WaveSet: Hashable, Sendable {
        let percent: Int
        let reps: Int
        let allOut: Bool
    }

    /// Main sets for week 1 to 3 and the deload, as a percentage of the
    /// training max. The heavy week's last set is 95% × 3+: the one rule
    /// the wave's end reads (`waveTest`, `endWave`), 3 reps or more and
    /// the max can rise, under 3 and it holds.
    static func waveWeek(_ i: Int) -> [WaveSet] {
        switch i {
        case 0: [.init(percent: 65, reps: 5, allOut: false), .init(percent: 75, reps: 5, allOut: false), .init(percent: 85, reps: 5, allOut: true)]
        case 1: [.init(percent: 70, reps: 3, allOut: false), .init(percent: 80, reps: 3, allOut: false), .init(percent: 90, reps: 3, allOut: true)]
        case 2: [.init(percent: 75, reps: 5, allOut: false), .init(percent: 85, reps: 3, allOut: false), .init(percent: 95, reps: 3, allOut: true)]
        default: [.init(percent: 40, reps: 5, allOut: false), .init(percent: 50, reps: 5, allOut: false), .init(percent: 60, reps: 5, allOut: false)]
        }
    }

    /// Earlier program adjustment flags, retained for saved plans and
    /// regression comparisons. Live programs start as written.
    enum Readiness: String, CaseIterable, Identifiable, Sendable {
        case green = "Green", amber = "Amber", red = "Red"
        var id: String { rawValue }
        /// What the day becomes, in a few words.
        var tag: String {
            switch self {
            case .green: "As written"
            case .amber: "Volume −⅓"
            case .red: "−10%"
            }
        }
    }

    nonisolated struct DaySet: Hashable, Sendable {
        let weight: Int
        let reps: Int
        /// As many good reps as you can.
        let allOut: Bool
        /// The all-out set held to a number.
        let capped: Bool
        var repsText: String { allOut ? "× \(reps)+" : capped ? "× \(reps) max" : "× \(reps)" }
    }

    /// Resolve the same bar-relative grid as ProgramEngine.snap for every
    /// Wave surface. Plate sizes describe denominations, not pair counts.
    static func loadable(_ requested: Int, bar: Int, unit: WeightUnit, plates: [Double]?) -> Int {
        guard let plates, bar > 0 else { return max(bar, requested) }
        let step = unit == .kg ? KiloKit.barStep : 5
        let floor = Units.value(bar, unit)
        let n = max(0, Int(((Units.value(requested, unit) - floor) / step).rounded()))
        for k in stride(from: n, through: 1, by: -1) {
            let total = floor + Double(k) * step
            if Plates.perSide(total, bar: floor, plates: plates).left == 0 { return Units.pounds(total, unit) }
        }
        return bar
    }

    /// A temporary day never adds reps or asks for an all-out test. No set goes under
    /// `bar`, the empty bar (a light max is still loaded on a bar).
    static func day(_ sets: [WaveSet], tm: Int, readiness: Readiness, bar: Int = 0, comeback: Int = 0, plates: [Double]? = nil) -> [DaySet] {
        let lighterWeek = sets == waveWeek(3)
        return sets.map { s in
            let planned = max(bar, round(Double(tm) * Double(s.percent) / 100))
            let returning = (1...100).contains(comeback)
            let percent = lighterWeek ? 100 : min(readiness == .red ? 90 : 100, returning ? comeback : 100)
            let weight = loadable(round(Double(planned) * Double(percent) / 100), bar: bar, unit: Units.current, plates: plates)
            // An empty-bar start offers practice, without an extra-rep target.
            let full = readiness == .green && !returning && tm > bar && weight > bar
            return DaySet(weight: weight, reps: s.reps, allOut: full && s.allOut, capped: !full && s.allOut)
        }
    }

    /// The volume work after the main sets: 5 × 10 at 50%, trimmed by
    /// readiness, never under the empty bar.
    static func bigVolume(tm: Int, readiness: Readiness, bar: Int = 0, comeback: Int = 0, plates: [Double]? = nil) -> (sets: Int, reps: Int, weight: Int) {
        let w = max(bar, round(Double(tm) * 0.5))
        let percent = min(readiness == .red ? 90 : 100, (1...100).contains(comeback) ? comeback : 100)
        let load = loadable(round(Double(w) * Double(percent) / 100), bar: bar, unit: Units.current, plates: plates)
        return (readiness == .green && comeback == 0 ? 5 : 3, 10, load)
    }

    nonisolated struct WaveResult: Hashable, Sendable {
        let lift: String
        let topSet: String
        let old: Int
        let new: Int
        let reset: Bool
        var change: String { new == old ? "Hold" : reset ? "Reset" : "+" + Units.gap(new, old) }
    }

    /// Require the three original sets at their respective loads. A single
    /// heavy set, an unplanned replacement or a lighter day proves nothing.
    static func waveTest(sets: [(weight: Int, reps: Int)], tm: Int, eased: Bool, bar: Int = 0, plates: [Double]? = nil) -> Int? {
        let targets = day(waveWeek(2), tm: tm, readiness: .green, bar: bar, plates: plates)
        guard !eased, targets.last?.allOut == true, sets.count == targets.count,
              zip(sets, targets).allSatisfy({ $0.weight == $1.weight && $0.reps >= $1.reps }) else { return nil }
        return sets.last?.reps
    }

    /// Check each corresponding load after rounding. One bar step on a set
    /// (45 to 50, 20 to 22.5 kg) is the first equipment step, which the cap
    /// always allows (build 19); before build 20 this check still refused
    /// it, so a max could never pass the point where a set left the bar.
    /// Two bar steps on one set still have to fit ten percent.
    static func allowsMaxStep(from old: Int, to new: Int, percentages: [Int],
                              unit: WeightUnit, bar: Int? = nil, plates: [Double]? = nil) -> Bool {
        let floor = bar ?? (unit == .kg ? Units.pounds(KiloKit.bar, .kg) : 45)
        func within(_ a: Int, _ b: Int) -> Bool {
            guard (1...100_000).contains(a) else { return false }
            let oneStep = Units.adding(unit == .kg ? KiloKit.barStep : 5, to: a, unit)
            return Progression.withinCap(from: a, to: b, unit: unit, firstStep: oneStep)
        }
        guard new > old, within(old, new) else { return false }
        return percentages.allSatisfy { percent in
            func weight(_ tm: Int) -> Int {
                let request = round(Double(tm) * Double(percent) / 100, step: 5, unit: unit)
                return loadable(request, bar: floor, unit: unit, plates: plates)
            }
            return within(weight(old), weight(new))
        }
    }

    /// One miss is insufficient evidence for a reset. Apply the increase
    /// limit to the selected kit marks after rounding every working set.
    static func endWave(lift: String, lower: Bool, tm: Int, topReps: Int, countsAsTest: Bool = true,
                        unit: WeightUnit = Units.current, bar: Int? = nil, plates: [Double]? = nil) -> WaveResult {
        let top = "3+ set: \(topReps) reps"
        guard countsAsTest, topReps >= 3, (1...100_000).contains(tm) else {
            return WaveResult(lift: lift, topSet: top, old: tm, new: tm, reset: false)
        }
        let large = unit == .kg ? Units.adding(lower ? 5 : KiloKit.barStep, to: tm, .kg) : tm + (lower ? 10 : 5)
        let small = unit == .kg ? Units.adding(KiloKit.barStep, to: tm, .kg) : tm + 5
        let percentages = (0...3).flatMap { waveWeek($0).map(\.percent) } + [50]
        // A lower-body lift that cannot take its larger step takes the
        // smaller one: an earned test never leaves a light max where it is.
        var new = tm
        for step in [large, small] where new == tm {
            if allowsMaxStep(from: tm, to: step, percentages: percentages, unit: unit, bar: bar, plates: plates) {
                new = step
            }
        }
        return WaveResult(lift: lift, topSet: top, old: tm, new: new, reset: false)
    }
}
