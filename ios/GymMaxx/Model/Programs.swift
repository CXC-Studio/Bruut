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

    static let all: [TrainingProgram] = [
        .init(id: "waves", name: "Training Max Waves", words: ["Training", "Max", "Waves"],
              who: "Intermediates who want strength and size",
              blurb: "Heavy top sets that climb every 4 weeks, with volume after. Readiness trims the day when you slept badly.",
              daysText: "4 days", days: 4...4, cycle: "4-week waves", level: "Intermediate", minutes: 60,
              rules: ["Weights come from a training max, 90% of your best.",
                      "Each wave ends with a lighter week, then the max goes up: +5 upper, +10 lower.",
                      "Under 3 reps on the 95% set? That lift resets to a new estimate."],
              miss: "Missing the top set resets only that lift, a little lower, so it keeps climbing.",
              week: "S-B-DP-", kind: .waves),
        .init(id: "powerUL", name: "Power Upper Lower", words: ["Power", "Upper", "Lower"],
              who: "Strength and muscle together",
              blurb: "Two heavy days of 3 to 5 reps and two muscle days of 8 to 15, upper and lower.",
              daysText: "4 days", days: 4...4, cycle: "Ongoing", level: "Intermediate", minutes: 65,
              rules: ["Power days stay at 3 to 5 reps on the big lifts.",
                      "Muscle days run 8 to 15 reps, always with a rep in the tank.",
                      "Hit the top of the range on every set and the weight goes up."],
              miss: "Short of the range? Same weight next time until you own it.",
              week: "UL-UL--", kind: .powerUL),
        .init(id: "tiered", name: "Tiered LP", words: ["Tiered", "LP"],
              who: "New lifters adding weight every session",
              blurb: "A heavy main lift, a lighter second lift and a pump finisher each day, all adding weight.",
              daysText: "3 to 4 days", days: 3...4, cycle: "Ongoing", level: "Beginner", minutes: 55,
              rules: ["Main lift: 5 × 3, then 6 × 2, then 10 × 1 as it gets heavy.",
                      "Second lift: 3 × 10, then 3 × 8, then 3 × 6.",
                      "Add 5 lb a session upper body and 10 lb lower body."],
              miss: "Miss your reps and the lift moves to the next stage instead of stopping.",
              week: "A-B-C--", kind: .tiered),
        .init(id: "novice", name: "Novice 5×5", words: ["Novice", "5×5"],
              who: "Your first months under a bar",
              blurb: "Three big lifts, five sets of five, a little heavier every time you hit them.",
              daysText: "3 days", days: 3...3, cycle: "Ongoing", level: "Beginner", minutes: 45,
              rules: ["Every lift is 5 sets of 5 at one weight. Deadlift is one set of 5.",
                      "Get every rep and it goes up 5 lb next time, 10 lb on deadlift.",
                      "Miss three sessions in a row and it drops about 10%."],
              miss: "Miss reps and you repeat the weight. Three misses in a row and it drops about 10%.",
              week: "A-B-A--", kind: .novice),
        .init(id: "ppl", name: "6-Day Push Pull Legs", words: ["Push", "Pull", "Legs"],
              who: "Building muscle, lots of time",
              blurb: "Push, pull and legs twice a week, main lifts climbing every session.",
              daysText: "6 days", days: 6...6, cycle: "Ongoing", level: "Beginner+", minutes: 65,
              rules: ["Main lifts add 5 lb a session, 10 lb on deadlift, when every rep is done.",
                      "Accessories run 8 to 12 reps and go up once you reach 12.",
                      "Three failed sessions on a lift and it drops 10%."],
              miss: "A missed rep holds the weight. Three in a row and it drops 10%.",
              week: "PPLPPL-", kind: .ppl),
        .init(id: "meso", name: "Hypertrophy Block", words: ["Hypertrophy", "Block"],
              who: "Muscle, steered by your recovery",
              blurb: "Four weeks that get harder, then a lighter week. Sets per muscle climb as you recover.",
              daysText: "4 to 5 days", days: 4...5, cycle: "5 weeks", level: "Intermediate", minutes: 60,
              rules: ["Week 1 leaves 4 reps in the tank, week 4 leaves 1.",
                      "Sets per muscle climb each week, like 10, 13, 16, then 20.",
                      "Week 5 is lighter, then the block starts again a little heavier."],
              miss: "Readiness can trim sets on a bad week. It never adds them.",
              week: "UL-UL-F", kind: .mesocycle),
        .init(id: "volumeTM", name: "High-Volume TM", words: ["High", "Volume", "TM"],
              who: "Late beginners with time to train",
              blurb: "Nine sets around one all-out set each day, and that set decides next week's weights.",
              daysText: "4 to 5 days", days: 4...5, cycle: "Ongoing", level: "Intermediate", minutes: 75,
              rules: ["Each heavy day climbs to one all-out set at 95% of your training max.",
                      "2 to 3 reps on it adds 5 lb, 4 to 5 adds 5 to 10, 6 or more adds 10 to 15.",
                      "A second lift follows at set percentages of its own max."],
              miss: "0 or 1 rep on the all-out set holds the max where it is.",
              week: "ABCD-E-", kind: .volumeTM),
        .init(id: "weeklyVI", name: "Volume and Intensity Week", words: ["Volume", "Intensity"],
              who: "Stuck on adding weight every session",
              blurb: "A hard volume day, a light day and a record day, so progress moves to once a week.",
              daysText: "3 days", days: 3...3, cycle: "Weekly", level: "Intermediate", minutes: 55,
              rules: ["Monday: 5 × 5 at about 90% of your best five.",
                      "Wednesday: 2 × 5 at about 80% of Monday, to recover.",
                      "Friday: one set of 5 that beats last Friday by 5 lb."],
              miss: "Miss Friday's record and the week repeats before the weight drops.",
              week: "V-L-R--", kind: .weeklyVI),
        .init(id: "dbFull", name: "Dumbbell Full Body", words: ["Dumbbell", "Full", "Body"],
              who: "Dumbbells at home, three days a week",
              blurb: "Three full-body days of dumbbell basics. A rep more each time, then the next pair up.",
              daysText: "3 days", days: 3...3, cycle: "Ongoing", level: "Beginner", minutes: 55,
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
        "Same pair until every set reaches the top, one rep more a set each time.",
        "Then the next pair you own, back at the bottom of the range.",
    ]
    private static let dumbbellMiss: String = "Every set under the range? One pair lighter next time. A light day never counts."

    static func named(_ name: String) -> TrainingProgram? { all.first { $0.name == name } }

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
    /// the max goes up, under 3 and it resets.
    static func waveWeek(_ i: Int) -> [WaveSet] {
        switch i {
        case 0: [.init(percent: 65, reps: 5, allOut: false), .init(percent: 75, reps: 5, allOut: false), .init(percent: 85, reps: 5, allOut: true)]
        case 1: [.init(percent: 70, reps: 3, allOut: false), .init(percent: 80, reps: 3, allOut: false), .init(percent: 90, reps: 3, allOut: true)]
        case 2: [.init(percent: 75, reps: 5, allOut: false), .init(percent: 85, reps: 3, allOut: false), .init(percent: 95, reps: 3, allOut: true)]
        default: [.init(percent: 40, reps: 5, allOut: false), .init(percent: 50, reps: 5, allOut: false), .init(percent: 60, reps: 5, allOut: false)]
        }
    }

    /// The program's side of the app's one readiness band (ReadinessBand):
    /// Ready runs green, Hold runs amber, Back off runs red, on the same
    /// thresholds. No readiness at all runs green, as written.
    enum Readiness: String, CaseIterable, Identifiable, Sendable {
        case green = "Green", amber = "Amber", red = "Red"
        var id: String { rawValue }
        init(score: Int) { self.init(ReadinessBand(score: score)) }
        init(_ band: ReadinessBand) {
            switch band {
            case .ready: self = .green
            case .hold: self = .amber
            case .backOff: self = .red
            }
        }
        var band: ReadinessBand {
            switch self {
            case .green: .ready
            case .amber: .hold
            case .red: .backOff
            }
        }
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

    /// Readiness protects, never pushes. Green runs the plan. Amber keeps the
    /// weights and caps the all-out set at the target plus 2. Red takes 10%
    /// off and turns the all-out set into a fixed one. No set goes under
    /// `bar`, the empty bar (a light max is still loaded on a bar).
    static func day(_ sets: [WaveSet], tm: Int, readiness: Readiness, bar: Int = 0) -> [DaySet] {
        sets.map { s in
            let planned = max(bar, round(Double(tm) * Double(s.percent) / 100))
            switch readiness {
            case .green: return DaySet(weight: planned, reps: s.reps, allOut: s.allOut, capped: false)
            case .amber: return DaySet(weight: planned, reps: s.allOut ? s.reps + 2 : s.reps, allOut: false, capped: s.allOut)
            case .red:
                let light = max(bar, round(Double(planned) * 0.9))
                return DaySet(weight: light, reps: s.allOut ? s.reps + 2 : s.reps, allOut: false, capped: false)
            }
        }
    }

    /// The volume work after the main sets: 5 × 10 at 50%, trimmed by
    /// readiness, never under the empty bar.
    static func bigVolume(tm: Int, readiness: Readiness, bar: Int = 0) -> (sets: Int, reps: Int, weight: Int) {
        let w = max(bar, round(Double(tm) * 0.5))
        switch readiness {
        case .green: return (5, 10, w)
        case .amber: return (3, 10, w)
        case .red: return (3, 10, max(bar, round(Double(w) * 0.9)))
        }
    }

    nonisolated struct WaveResult: Hashable, Sendable {
        let lift: String
        let topSet: String
        let old: Int
        let new: Int
        let reset: Bool
        var change: String { reset ? "Reset" : "+" + Units.gap(new, old) }
    }

    /// The heavy week's test: the top set logged on the heavy week's day
    /// of the lift, counted only when the day ran as written (`eased`
    /// false: no readiness trim, no welcome-back percent) and the set was
    /// at 95% of the max, 5 lb of grace. Its reps, or nil: no test, and
    /// the max holds at the wave's end.
    static func waveTest(sets: [(weight: Int, reps: Int)], tm: Int, eased: Bool) -> Int? {
        guard !eased,
              let top = sets.filter({ $0.reps > 0 }).max(by: { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }),
              top.weight >= round(Double(tm) * 0.95) - 5 else { return nil }
        return top.reps
    }

    /// End of a wave, from the heavy week's counted 3+ set (`waveTest`):
    /// 3 reps or more, +5 upper, +10 lower (+2.5 kg and +5 kg in
    /// kilograms). Under 3 re-estimates the max from that set and starts
    /// at 90% of it. A lift with no counted set keeps its max.
    static func endWave(lift: String, lower: Bool, tm: Int, topReps: Int, countsAsTest: Bool = true,
                        unit: WeightUnit = Units.current) -> WaveResult {
        let top = "3+ set: \(topReps) reps"
        guard countsAsTest, topReps < 3 else {
            let up = unit == .kg ? Units.adding(lower ? 5 : KiloKit.barStep, to: tm, .kg) : tm + (lower ? 10 : 5)
            return WaveResult(lift: lift, topSet: top, old: tm, new: up, reset: false)
        }
        let weight = Double(tm) * 0.95
        let estimate = weight * (1 + Double(topReps) / 30)
        return WaveResult(lift: lift, topSet: top, old: tm, new: round(estimate * 0.9), reset: true)
    }

    /// After a week or more off: start at 90%, back to full in two sessions.
    static func welcomeBackPercent(daysOff: Int) -> Int { daysOff >= 7 ? 90 : 100 }

    /// A lighter week, whichever comes first: the program's own schedule,
    /// 2+ stalled lifts in 2 weeks, red on 3 of the last 7 days, or a falling
    /// readiness trend with a stall.
    static func suggestsDeload(weeksSinceDeload: Int, stalledLifts: Int, readiness: [Int]) -> Bool {
        if weeksSinceDeload >= 6 { return true }
        let last7 = readiness.suffix(7)
        let redDays = last7.filter { ReadinessBand(score: $0) == .backOff }.count
        if stalledLifts >= 2 || redDays >= 3 { return true }
        let last14 = Array(readiness.suffix(14))
        guard last14.count >= 8, stalledLifts >= 1 else { return false }
        let half = last14.count / 2
        let early = last14.prefix(half).reduce(0, +) / half
        let late = last14.suffix(half).reduce(0, +) / half
        return late < early - 8
    }
}
