import Foundation

/// What onboarding's strip shows after each answer (R1, "The question
/// leads"; DESIGN.md "Onboarding"): a slim strip of Home's own card, built
/// from Home's model (`HomeCardContent`) and drawn by `HomeCardStrip`.
/// Name types into the greeting; Goal lights the figure and adds the goal
/// to the stats line; Experience adds the years; Days lights the week the
/// program the answers so far would pick trains, with "0 of 4"; Kit picks
/// the program, so the strip becomes the real day-one card (`dayOne`), the
/// same model the payoff and the first Home show; Apple Health's step adds
/// the dashed READINESS slot.
struct OnboardingStrip: Equatable {
    var greeting: String
    var card: HomeCardContent
    var readinessSlot: Bool

    /// The answers so far: only the steps already answered, up to the step
    /// on screen.
    struct Answers: Equatable {
        /// As typed; empty, or skipped, is "Good morning" with no name.
        var name = ""
        var goal: Int?
        var experience: Int?
        var days: Int?
        /// From Days on: the week the program the answers so far pick
        /// trains, Monday first ("S-B-DP-").
        var plan: [Character]?
        /// From Kit on: the real day-one card, as the payoff and the first
        /// Home show it (`OnboardingPayoff.dayOneCard`).
        var dayOne: HomeCardContent?
        /// On Apple Health's step.
        var onHealth = false
    }

    static func make(_ a: Answers, now: Date, today: Int) -> OnboardingStrip {
        let greeting = HomeView.greeting(now, name: a.name)
        if let card = a.dayOne {
            return OnboardingStrip(greeting: greeting, card: card, readinessSlot: a.onHealth)
        }
        var rows: [HomeCardRow] = []
        if let g = a.goal { rows.append(HomeCardRow(value: OnboardingWords.goalWord(g))) }
        if let e = a.experience {
            let years = OnboardingWords.years(e)
            rows.append(HomeCardRow(value: years.value, word: years.word))
        }
        if let d = a.days { rows.append(HomeCardRow(value: "\(d)", word: "days")) }
        let target = a.days.map { min(6, max(2, $0)) } ?? 0
        let week = HomeWeek.make(trained: [], plan: a.days == nil ? nil : a.plan, today: today, target: target)
        let empty = HomeWeek.make(trained: [], plan: nil, today: today, target: 0)
        let card = HomeCardContent(eyebrow: HomeCardWords.eyebrow(.dayOne, week: empty, trainedToday: false, doneAt: nil, daysOff: nil),
                                   title: "", rows: rows, lit: a.goal.map { OnboardingWords.goalMuscles($0) } ?? [],
                                   week: week, heroID: "obStrip", opens: false)
        return OnboardingStrip(greeting: greeting, card: card, readinessSlot: a.onHealth)
    }
}

/// Onboarding's words and lists, as plain values the tests hold.
enum OnboardingWords {
    // MARK: Goal

    /// The goal as the strip's stats line says it.
    static func goalWord(_ goal: Int) -> String {
        ["Stronger", "Muscle", "Leaner", "Show up"][min(3, max(0, goal))]
    }

    /// Where each goal works, lit on the strip's figure.
    static func goalMuscles(_ goal: Int) -> Set<Muscle> {
        switch goal {
        case 1: [.chest, .frontdelts, .sidedelts, .biceps, .triceps, .lats, .upperback]
        case 2: [.abs, .obliques, .chest, .lats, .lowerback]
        case 3: [.chest, .frontdelts, .sidedelts, .reardelts, .traps, .lats, .upperback, .biceps, .triceps, .abs]
        default: [.chest, .frontdelts, .sidedelts, .reardelts, .traps, .upperback, .lats, .triceps]
        }
    }

    // MARK: Experience

    /// "Under 1 year", "1–3 years", "3+ years", as a number and its word.
    static func years(_ experience: Int) -> (value: String, word: String) {
        switch min(2, max(0, experience)) {
        case 0: return (value: "Under 1", word: "year")
        case 1: return (value: "1–3", word: "years")
        default: return (value: "3+", word: "years")
        }
    }

    // MARK: Days

    /// The Days step's sentence and what it claims, so a test can hold it
    /// to the program that gets picked. It is said before Kit is answered,
    /// so it is true for both kinds of kit the pick can meet: a barbell
    /// station (any program fits) and dumbbells only. It names the days the
    /// picked program runs (inside what it allows) and how long its days
    /// are; never a split.
    struct DaysLine: Equatable {
        /// Bold: "Four days,".
        let lead: String
        /// The rest: " about an hour each."
        let rest: String
        /// Days a week the program runs with a barbell station, and with
        /// dumbbells only.
        let barbellRuns: Int
        let dumbbellRuns: Int
        /// The minutes a day the sentence covers.
        let minutes: ClosedRange<Int>

        var text: String { lead + rest }
    }

    static let numbers = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven"]

    static func number(_ n: Int) -> String { numbers[min(numbers.count - 1, max(0, n))] }

    /// The programs the answers so far can still pick: with a barbell
    /// station, and with dumbbells only (`KitFit.fits`).
    static func candidates(goal: Int, experience: Int, days: Int) -> (barbell: TrainingProgram, dumbbells: TrainingProgram) {
        (ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: { _ in true }),
         ProgramChoice.pick(goal: goal, experience: experience, days: days, fits: { $0.needs == .dumbbells }))
    }

    /// The days a program runs for `days` asked: inside what it allows
    /// (`ProgramRun.start`).
    static func runs(_ p: TrainingProgram, days: Int) -> Int {
        min(p.days.upperBound, max(p.days.lowerBound, days))
    }

    static func daysLine(goal: Int, experience: Int, days: Int) -> DaysLine {
        let picks = candidates(goal: goal, experience: experience, days: days)
        let a = runs(picks.barbell, days: days)
        let b = runs(picks.dumbbells, days: days)
        let lo = min(picks.barbell.minutes, picks.dumbbells.minutes)
        let hi = max(picks.barbell.minutes, picks.dumbbells.minutes)
        let length: String
        let range: ClosedRange<Int>
        if lo >= 55, hi <= 65 {
            length = "about an hour each"
            range = 55...65
        } else if lo == hi {
            length = "\(lo) minutes each"
            range = lo...lo
        } else {
            length = "\(lo) to \(hi) minutes each"
            range = lo...hi
        }
        let said = number(days)
        let lead: String
        let rest: String
        if a == days, b == days {
            lead = "\(said) days,"
            rest = " \(length)."
        } else if a == b {
            lead = "\(said) days:"
            rest = " the closest plan runs \(number(a).lowercased()), \(length)."
        } else if a == days {
            lead = "\(said) days"
            rest = " with a barbell, \(number(b).lowercased()) with dumbbells only, \(length)."
        } else {
            lead = "\(said) days:"
            rest = " the closest plans run \(number(a).lowercased()) with a barbell, \(number(b).lowercased()) with dumbbells only, \(length)."
        }
        return DaysLine(lead: lead, rest: rest, barbellRuns: a, dumbbellRuns: b, minutes: range)
    }

    // MARK: Apple Health

    /// One row of the Apple Health step: what it reads (and saves), and
    /// what Bruut does with it.
    struct HealthRow: Equatable {
        let icon: ObIcon
        let title: String
        let detail: String
        let asks: [HealthAsk]
        /// Bruut saves this kind too (`HealthAsk.save`).
        var saves: Bool { asks.contains { HealthAsk.save.contains($0) } }
    }

    /// Everything the one request covers (`HealthAsk.read` and `.save`),
    /// each kind on exactly one row.
    static let healthRows: [HealthRow] = [
        HealthRow(icon: .sleep, title: "Sleep", detail: "Short night, lighter day", asks: [.sleep]),
        HealthRow(icon: .heart, title: "HRV and resting heart rate", detail: "Your readiness score",
                  asks: [.hrv, .restingHeartRate]),
        HealthRow(icon: .steps, title: "Steps, distance, flights", detail: "And active energy: the Steps tile",
                  asks: [.steps, .distance, .flights, .activeEnergy]),
        HealthRow(icon: .weight, title: "Weight, body fat, waist", detail: "Your trend on Body",
                  asks: [.weight, .bodyFat, .waist]),
        HealthRow(icon: .workouts, title: "Workouts", detail: "Read, and Bruut's saved to your rings", asks: [.workouts]),
    ]
}
