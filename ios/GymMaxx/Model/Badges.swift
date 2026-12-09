import Foundation

// Badges, both families, as one model. The lift badges' rules live here and
// are pure: the workout log, the saved sets, the Plate Wall's record dates,
// the weeks and your body weight are handed in, so tests give them their own.
// The step awards' rules live beside the Steps screen (StepAwards.swift) and
// hand back the same `BadgeInfo`. Nothing is earned until it happens in the
// real log; the screenshot walk (-uiTesting) shows `LiftBadge.demo`.
//
// Sound data only. A rule ignores what can't be a real set or day: sets
// with no reps or more than 100, barbells over 1,000 lb, dumbbells over
// 250 lb, a workout's volume past 150,000 lb, step days over 100,000.
// A typo can't hand out a badge.

// MARK: - Sections

/// Where a badge sits in All badges, in this order.
nonisolated enum BadgeSection: String, CaseIterable, Hashable, Sendable {
    case records, plates, dumbbells, bodyweight, weeks, totals
    case stepDays, stepGoal, distance, lifetime

    var title: String {
        switch self {
        case .records: "Records"
        case .plates: "Barbell plates"
        case .dumbbells: "Dumbbells"
        case .bodyweight: "Body weight"
        case .weeks: "Weeks on target"
        case .totals: "Workouts and volume"
        case .stepDays: "Big days"
        case .stepGoal: "Step goal"
        case .distance: "Distance"
        case .lifetime: "Lifetime steps"
        }
    }

    var isSteps: Bool { [.stepDays, .stepGoal, .distance, .lifetime].contains(self) }
}

// MARK: - One badge, either family

/// What the shared row cell, All badges, the detail sheet and the earn
/// moment show, for a lift badge or a step award alike.
nonisolated struct BadgeInfo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let section: BadgeSection
    let spec: MedalSpec
    /// What it is.
    let rule: String
    /// How it's counted.
    let source: String
    /// How it was earned, in full: "Deadlift 315 × 3, Nov 25".
    let earned: String?
    /// The date under the medal: "Nov 25".
    let earnedShort: String?
    let earnedOn: Date?
    /// 0 to 1 while not earned, with what's left in words.
    let progress: Double
    let toGo: String
    /// The rung above this one: "Four plates: 405 lb on a barbell lift".
    let next: String?

    var locked: Bool { earned == nil }

    /// The UI test id of its cell: Profile's `badge-…`, Steps' `stepAward-…`.
    var cellID: String { section.isSteps ? "stepAward-\(id)" : "badge-\(id)" }

    /// "Rung 2 of 4 · Bronze", or "Record · Gold". Gold is only ever a record.
    var tierLine: String {
        if spec.family == .record || spec.metal == .gold { return "Record · Gold" }
        return "Rung \(spec.rung) of \(spec.rungs) · \(spec.metal.name)"
    }

    /// The cell's VoiceOver label.
    var spoken: String {
        if let earned { return "\(name), earned. \(earned)." }
        return toGo.isEmpty ? "\(name), not yet earned." : "\(name), not yet earned. \(toGo)"
    }
}

// MARK: - Lift badges

/// One lift badge, earned or not, worked out from your log. Home's weekly
/// recap reads `all`, `id`, `name`, `earned` and `earnedOn`.
nonisolated struct LiftBadge: Identifiable, Hashable, Sendable {
    /// Kept for older callers: gold for gold medals, red for streaks.
    nonisolated enum Tone: Sendable { case gold, red, white }
    nonisolated enum Mark: Hashable, Sendable { case text(String), flame }

    let id: String
    let name: String
    let family: MedalFamily
    let section: BadgeSection
    /// Badges in one ladder share it: "plates", "bw-bench", "weeks".
    let ladder: String
    let numeral: String
    let caption: String?
    let rung: Int
    let rungs: Int
    let rule: String
    let source: String
    /// "Deadlift 315 × 3, Nov 25" once earned.
    var earned: String?
    /// 0 to 1 toward it while locked, with what's left in words.
    var progress: Double = 0
    var toGo: String = ""
    /// When it was earned, so the weekly recap can show one earned that week.
    var earnedOn: Date? = nil
    /// The rung above, in words.
    var next: String? = nil

    var locked: Bool { earned == nil }

    /// Records are always gold; ladders climb to platinum at the top.
    var metal: MedalMetal { family == .record ? .gold : .ladder(rung, of: rungs) }
    var tone: Tone { metal == .gold ? .gold : (family == .flame ? .red : .white) }
    var mark: Mark { family == .flame ? .flame : .text(numeral) }

    var spec: MedalSpec {
        let state: MedalState = earned != nil ? .earned : (progress > 0 ? .progress(progress) : .locked)
        return MedalSpec(family: family, metal: metal, state: state, numeral: numeral, caption: caption, rung: rung, rungs: rungs)
    }

    var info: BadgeInfo {
        BadgeInfo(id: id, name: name, section: section, spec: spec, rule: rule, source: source, earned: earned,
                  earnedShort: earnedOn.map { $0.formatted(.dateTime.month(.abbreviated).day()) }, earnedOn: earnedOn,
                  progress: max(0, min(1, progress)), toGo: toGo, next: next)
    }

    /// Every lift badge, earned or not, from this phone's log. The
    /// screenshot walk reads the demo log (`DemoLog`), so its badges agree
    /// with its records, maxes and calendar.
    @MainActor static var all: [LiftBadge] { LiftBadgeRules.fromPhone() }

    @MainActor static var earnedCount: Int { all.filter { !$0.locked }.count }

    /// Profile's row: the newest three earned, then what's closest, one per
    /// ladder (the next rung only), up to eight in all.
    static func featured(_ all: [LiftBadge], limit: Int = 8) -> [LiftBadge] {
        let earned = all.filter { !$0.locked }
            .sorted { ($0.earnedOn ?? .distantPast) > ($1.earnedOn ?? .distantPast) }
        var nextUp: [LiftBadge] = []
        var ladders: Set<String> = []
        for b in all where b.locked && !ladders.contains(b.ladder) {
            ladders.insert(b.ladder)
            nextUp.append(b)
        }
        nextUp.sort { $0.progress > $1.progress }
        let shownEarned = Array(earned.prefix(nextUp.isEmpty ? limit : 3))
        return Array((shownEarned + nextUp).prefix(limit))
    }
}

// MARK: - The rules

enum LiftBadgeRules {
    static let maxReps = 100
    static let maxBarbell = 1_000
    static let maxDumbbell = 250
    static let maxWorkoutVolume = 150_000

    /// What a lift is, for the rules: its kit and its movement.
    struct Kind {
        let equipment: Equipment
        let pattern: Exercise.Pattern
        let unilateral: Bool
    }

    /// Everything the rules read.
    struct Input {
        var logs: [WorkoutLog]
        var sets: [LoggedSet]
        /// The library's lift for a logged name; nil for lifts it doesn't know.
        var kind: (String) -> Kind?
        /// Your trend body weight in lb on a day, nil when none is known by then.
        var bodyWeight: (Date) -> Double?
        /// Every week since the first workout, oldest first, and the streak now.
        var weeks: [TrainingWeek]
        var streak: Int
        /// When each Plate Wall record was set.
        var records: [Date]
    }

    /// The badges from this phone: the log, the saved sets, the Plate Wall
    /// and Health › Body's trend weight.
    static func fromPhone() -> [LiftBadge] {
        let store = BodyStore.shared
        let now = BodyNumbers.shared.lb
        // Now, or the screenshot walk's moment (-homeNow), so the badges
        // agree with the streak and the wall at that moment.
        let at = HomeDemo.now
        let input = Input(
            logs: TrainingLog.logs.filter { $0.date <= at },
            sets: PlateWall.currentSets(now: at).filter { $0.date <= at },
            kind: { name in
                ExerciseLibrary.named(name).map { Kind(equipment: $0.equipment, pattern: $0.pattern, unilateral: $0.unilateral) }
            },
            bodyWeight: { date in
                // The trend on that day; with no weigh-in by then, the
                // first one after it if it's within a month, else today's
                // weight from Health only when nothing at all is logged.
                if let kg = store.trend(on: date) { return kg / BodyUnits.kgPerLb }
                if let first = store.trendDays.first, (first.day.timeIntervalSince(date) < 31 * 86_400) {
                    return first.trend / BodyUnits.kgPerLb
                }
                return store.trendDays.isEmpty ? now : nil
            },
            weeks: TrainingLog.summary(now: at, weeksBack: 600).weeks,
            streak: TrainingLog.summary(now: at).streak,
            records: PlateWall.current(now: at).filter { $0.date <= at }.map(\.date))
        return evaluate(input)
    }

    static func day(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day()) }

    /// Sets that can be real, in the order they were done.
    static func sound(_ sets: [LoggedSet]) -> [LoggedSet] {
        sets.filter { (1...maxReps).contains($0.reps) && $0.weight > 0 }
            .sorted { a, b in a.date != b.date ? a.date < b.date : a.position < b.position }
    }

    /// Every lift badge, in All badges' order, each filled from `input`.
    static func evaluate(_ input: Input) -> [LiftBadge] {
        var out: [LiftBadge] = []
        out += records(input.records)
        out += plates(input)
        out += dumbbells(input)
        out += bodyweight(input)
        out += weeks(input.weeks, streak: input.streak)
        out += workouts(input.logs)
        out += volume(input.logs)
        return linked(out)
    }

    /// Fills each badge's `next` from the rung above it in its ladder.
    static func linked(_ list: [LiftBadge]) -> [LiftBadge] {
        var out = list
        for i in out.indices {
            if let up = list.first(where: { $0.ladder == out[i].ladder && $0.rung == out[i].rung + 1 }) {
                out[i].next = "\(up.name): \(up.rule)"
            }
        }
        return out
    }

    // MARK: Records

    static let recordLadder = [1, 10, 25, 50, 100]

    static func records(_ dates: [Date]) -> [LiftBadge] {
        let sorted = dates.sorted()
        return recordLadder.enumerated().map { i, n in
            var b = LiftBadge(id: "rec-\(n)", name: n == 1 ? "First record" : "\(n) records", family: .record,
                              section: .records, ladder: "records", numeral: "\(n)", caption: n == 1 ? "RECORD" : "RECORDS",
                              rung: i + 1, rungs: recordLadder.count,
                              rule: n == 1 ? "Beat one of your own bests: your first plate on the Plate Wall."
                                           : "Hang \(n) gold plates on the Plate Wall.",
                              source: "One record per lift per workout, the same count as the Plate Wall and your profile. A lift's first workout is its baseline, so it never counts.")
            if sorted.count >= n {
                let d = sorted[n - 1]
                b.earned = n == 1 ? "First record, \(day(d))" : "Record number \(n), \(day(d))"
                b.earnedOn = d
            } else {
                b.progress = Double(sorted.count) / Double(n)
                b.toGo = "\(sorted.count) of \(n) records."
            }
            return b
        }
    }

    // MARK: Kilograms

    /// Badge thresholds stay in pounds whatever the unit: the plate ladder
    /// is 45 lb plates, the dumbbell ladder pound bells, the volume ladder
    /// pounds moved. So a badge earned is never taken back or moved by
    /// switching units, and the same sets earn the same badges. In
    /// kilograms each one shows its kilogram equivalent (225 lb is 102 kg),
    /// with the pound figure in its rule.
    static var kilos: Bool { Units.current == .kg }

    /// A big pound total in kilograms to three figures: 100,000 lb is
    /// "45,400".
    static func roundKilos(_ lb: Int) -> String {
        let kg = Double(lb) * Units.kgPerLb
        let scale = pow(10, max(0, floor(log10(max(1, kg))) - 2))
        return Int((kg / scale).rounded() * scale).formatted()
    }

    // MARK: Barbell plates

    static let plateLadder: [(id: String, name: String, lb: Int)] = [
        ("one-plate", "One plate", 135), ("two-plates", "Two plates", 225),
        ("three-plates", "Three plates", 315), ("four-plates", "Four plates", 405),
    ]

    /// The big barbell lifts: squats, hinges and presses, both hands on the bar.
    static func countsForPlates(_ k: Kind) -> Bool {
        k.equipment == .barbell && !k.unilateral && [.squat, .hinge, .horizontalPush, .verticalPush].contains(k.pattern)
    }

    static func plates(_ input: Input) -> [LiftBadge] {
        let sets = sound(input.sets).filter { s in
            guard s.weight <= maxBarbell, let k = input.kind(s.lift) else { return false }
            return countsForPlates(k)
        }
        let best = sets.max { $0.weight < $1.weight }
        return plateLadder.enumerated().map { i, p in
            let rule = kilos
                ? "\(Units.text(p.lb, .kg)) (\(p.lb) lb) on a squat, deadlift or barbell press for at least one rep: \(i + 1) × 45 lb plates a side."
                : "\(p.lb) lb on a squat, deadlift or barbell press for at least one rep: \(i + 1) × 45 lb a side."
            var b = LiftBadge(id: p.id, name: p.name, family: .plate, section: .plates, ladder: "plates",
                              numeral: kilos ? Units.number(p.lb, .kg) : "\(p.lb)", caption: kilos ? "KG" : "LB",
                              rung: i + 1, rungs: plateLadder.count, rule: rule,
                              source: "Your logged barbell sets of squats, hinges and presses. Curls, rows and hip thrusts don't count, and nothing over \(kilos ? "453 kg" : "1,000 lb") does.")
            if let s = sets.first(where: { $0.weight >= p.lb }) {
                b.earned = "\(s.lift) \(Units.number(s.weight)) × \(s.reps), \(day(s.date))"
                b.earnedOn = s.date
            } else if let best {
                b.progress = min(1, Double(best.weight) / Double(p.lb))
                b.toGo = "\(best.lift) \(Units.number(best.weight)) now. \(Units.gap(p.lb, best.weight)) \(Units.current.symbol) to go."
            } else {
                b.toGo = "No squat, deadlift or barbell press logged yet."
            }
            return b
        }
    }

    // MARK: Dumbbells

    static let dumbbellLadder = [25, 50, 75, 100]

    /// Dumbbell presses, rows, squats, hinges and lunges: the lifts where a
    /// heavier bell is a real milestone, not a curl or a raise.
    static func countsForDumbbells(_ k: Kind) -> Bool {
        k.equipment == .dumbbell && [.horizontalPush, .verticalPush, .horizontalPull, .squat, .hinge, .lunge].contains(k.pattern)
    }

    static func dumbbells(_ input: Input) -> [LiftBadge] {
        let sets = sound(input.sets).filter { s in
            guard s.weight <= maxDumbbell, let k = input.kind(s.lift) else { return false }
            return countsForDumbbells(k)
        }
        let best = sets.max { $0.weight < $1.weight }
        return dumbbellLadder.enumerated().map { i, lb in
            let n = Units.number(lb)
            var b = LiftBadge(id: "db-\(lb)", name: "The \(n)s", family: .hex, section: .dumbbells, ladder: "dumbbells",
                              numeral: n, caption: kilos ? "KG EACH" : "LB EACH", rung: i + 1, rungs: dumbbellLadder.count,
                              rule: kilos ? "Press, row, squat or lunge with \(n) kg (\(lb) lb) dumbbells: one in each hand, or one for a single-arm lift."
                                  : "Press, row, squat or lunge with \(lb) lb dumbbells: one in each hand, or one for a single-arm lift.",
                              source: "Your logged dumbbell sets, by the weight of one dumbbell, the way you log them. Curls, raises and flyes don't count.")
            if let s = sets.first(where: { $0.weight >= lb }) {
                b.earned = "\(s.lift) \(Units.number(s.weight))s × \(s.reps), \(day(s.date))"
                b.earnedOn = s.date
            } else if let best {
                b.progress = min(1, Double(best.weight) / Double(lb))
                b.toGo = "\(best.lift) with \(Units.number(best.weight))s now. \(Units.gap(lb, best.weight)) \(Units.current.symbol) to go."
            } else {
                b.toGo = "No dumbbell presses or rows logged yet."
            }
            return b
        }
    }

    // MARK: Body weight

    static let bodyweightLadder: [(id: String, lift: String, word: String, times: Double, rung: Int, name: String)] = [
        ("bw-bench", "Bench Press", "bench", 1.0, 1, "1× bench"),
        ("bw-bench-15", "Bench Press", "bench", 1.5, 2, "1.5× bench"),
        ("bw-squat-15", "Back Squat", "squat", 1.5, 1, "1.5× squat"),
        ("bw-squat", "Back Squat", "squat", 2.0, 2, "2× squat"),
        ("bw-dead-2", "Deadlift", "deadlift", 2.0, 1, "2× deadlift"),
        ("bw-dead-25", "Deadlift", "deadlift", 2.5, 2, "2.5× deadlift"),
    ]

    /// "1×", "1.5×", "2×".
    static func times(_ t: Double) -> String {
        (t.rounded() == t ? "\(Int(t))" : String(format: "%.1f", t)) + "×"
    }

    static func bodyweight(_ input: Input) -> [LiftBadge] {
        let all = sound(input.sets)
        return bodyweightLadder.map { r in
            var b = LiftBadge(id: r.id, name: r.name, family: .shield, section: .bodyweight, ladder: "bw-\(r.word)",
                              numeral: times(r.times), caption: r.word.uppercased(), rung: r.rung, rungs: 2,
                              rule: "\(r.lift) \(times(r.times)) your body weight for at least one rep.",
                              source: "Your logged \(r.lift) sets against your trend weight on the day of each set (Health › Body: what you log and what Apple Health has), so gaining or losing weight later never takes it back.")
            let mine = all.filter { $0.lift.caseInsensitiveCompare(r.lift) == .orderedSame && $0.weight <= maxBarbell }
            var bestRatio = 0.0
            var bestSet: LoggedSet?
            var bestBody = 0.0
            for s in mine {
                guard let body = input.bodyWeight(s.date), (60...600).contains(body) else { continue }
                let ratio = Double(s.weight) / body
                if ratio >= r.times {
                    b.earned = "\(s.lift) \(Units.number(s.weight)) × \(s.reps) at \(Self.bodyText(body)), \(day(s.date))"
                    b.earnedOn = s.date
                    return b
                }
                if ratio > bestRatio { bestRatio = ratio; bestSet = s; bestBody = body }
            }
            if let s = bestSet {
                b.progress = min(1, bestRatio / r.times)
                let goal = Int((bestBody * r.times).rounded(.up))
                b.toGo = "Best \(Units.number(s.weight)) at \(Self.bodyText(bestBody)) body weight: \(String(format: "%.2f", bestRatio))×. \(Units.text(goal)) gets it."
            } else if mine.isEmpty {
                b.toGo = "No \(r.lift) logged yet."
            } else {
                b.toGo = "Needs your body weight. Log it in Health › Body."
            }
            return b
        }
    }

    /// A body weight in pounds as the unit shows it: "184 lb", "83 kg".
    static func bodyText(_ lb: Double) -> String {
        kilos ? "\(Int((lb * Units.kgPerLb).rounded())) kg" : "\(Int(lb.rounded())) lb"
    }

    // MARK: Weeks on target

    static let weekLadder = [4, 12, 26, 52]

    /// The first week each run length on target was reached, from every
    /// week oldest first. A run grows a week at a time, so a run of 12
    /// passed 4 on the way. A snowflake week keeps the run going; this week
    /// counts once its target is hit.
    static func runsReached(_ weeks: [TrainingWeek]) -> [Int: Date] {
        var run = 0
        var reached: [Int: Date] = [:]
        for week in weeks {
            switch week.state {
            case .hit, .frozen: run += 1
            case .missed: run = 0
            case .current: if week.sessions >= week.target { run += 1 }
            }
            if run > 0, reached[run] == nil { reached[run] = week.start }
        }
        return reached
    }

    /// The longest run of weeks on target ever reached, the way the week
    /// badges count it. The Emerald icon reads it.
    static func longestRun(_ weeks: [TrainingWeek]) -> Int {
        runsReached(weeks).keys.max() ?? 0
    }

    static func weeks(_ weeks: [TrainingWeek], streak: Int) -> [LiftBadge] {
        let reached = runsReached(weeks)
        return weekLadder.enumerated().map { i, n in
            var b = LiftBadge(id: "weeks-\(n)", name: n == 52 ? "A year on target" : "\(n) weeks", family: .flame,
                              section: .weeks, ladder: "weeks", numeral: "\(n)", caption: "WEEKS",
                              rung: i + 1, rungs: weekLadder.count,
                              rule: "Hit your weekly workout target \(n) weeks running.",
                              source: "Your weekly target from setup. A snowflake covers a missed week and keeps the run going; rest days readiness asked for lower that week's target. Snowflakes are earned, never sold.")
            if let start = reached[n] {
                b.earned = "Week of \(day(start))"
                b.earnedOn = start
            } else {
                b.progress = min(1, Double(streak) / Double(n))
                b.toGo = "\(streak) of \(n) weeks."
            }
            return b
        }
    }

    // MARK: Workouts and volume

    static let workoutLadder = [1, 10, 25, 50, 100, 250, 500]

    static func workouts(_ logs: [WorkoutLog]) -> [LiftBadge] {
        let sorted = logs.sorted { $0.date < $1.date }
        return workoutLadder.enumerated().map { i, n in
            let id = n == 1 ? "first" : (n == 100 ? "hundred" : "workouts-\(n)")
            var b = LiftBadge(id: id, name: n == 1 ? "First workout" : "\(n) workouts", family: .octagon,
                              section: .totals, ladder: "workouts", numeral: "\(n)", caption: n == 1 ? "WORKOUT" : "WORKOUTS",
                              rung: i + 1, rungs: workoutLadder.count,
                              rule: n == 1 ? "Finish your first workout in Bruut." : "Finish \(n) workouts in Bruut.",
                              source: "Workouts you finished and saved. One that's saved twice still counts once.")
            if sorted.count >= n {
                b.earned = n == 1 ? day(sorted[0].date) : "Workout \(n), \(day(sorted[n - 1].date))"
                b.earnedOn = sorted[n - 1].date
            } else {
                b.progress = Double(sorted.count) / Double(n)
                b.toGo = sorted.isEmpty ? "Log your first session." : "\(sorted.count) of \(n)."
            }
            return b
        }
    }

    static let volumeLadder: [(id: String, lb: Int, numeral: String, name: String)] = [
        ("volume-100k", 100_000, "100K", "100,000 lb moved"), ("volume-500k", 500_000, "500K", "500,000 lb moved"),
        ("volume-1m", 1_000_000, "1M", "A million pounds"), ("volume-5m", 5_000_000, "5M", "Five million pounds"),
    ]

    static func volume(_ logs: [WorkoutLog]) -> [LiftBadge] {
        let sorted = logs.sorted { $0.date < $1.date }
        var total = 0
        var crossed: [Int: Date] = [:]
        for log in sorted {
            total += min(max(0, log.volume), maxWorkoutVolume)
            for v in volumeLadder where crossed[v.lb] == nil && total >= v.lb { crossed[v.lb] = log.date }
        }
        return volumeLadder.enumerated().map { i, v in
            let kgName = "About \(roundKilos(v.lb)) kg moved"
            let kgNumeral = v.lb >= 2_000_000 ? "\(Units.trim((Double(v.lb) * Units.kgPerLb / 100_000).rounded() / 10))M"
                : "\(Int((Double(v.lb) * Units.kgPerLb / 1000).rounded()))K"
            var b = LiftBadge(id: v.id, name: kilos ? kgName : v.name, family: .octagon, section: .totals, ladder: "volume",
                              numeral: kilos ? kgNumeral : v.numeral, caption: kilos ? "KG MOVED" : "LB MOVED",
                              rung: i + 1, rungs: volumeLadder.count,
                              rule: kilos ? "Move about \(roundKilos(v.lb)) kg (\(v.lb.formatted()) lb) in all: every set's weight times its reps, added up."
                                  : "Move \(v.lb.formatted()) lb in all: every set's weight times its reps, added up.",
                              source: "Each saved workout's volume, as the Done screen counts it (both dumbbells of a pair, your body weight on bodyweight lifts). A workout counts for \(kilos ? "68,000 kg" : "150,000 lb") at most.")
            if let d = crossed[v.lb] {
                b.earned = kilos ? "Passed \(roundKilos(v.lb)) kg, \(day(d))" : "Passed \(v.lb.formatted()) lb, \(day(d))"
                b.earnedOn = d
            } else {
                b.progress = Double(total) / Double(v.lb)
                b.toGo = kilos ? "\(Units.total(total, .kg)) of \(roundKilos(v.lb)) kg."
                    : "\(total.formatted()) of \(v.lb.formatted()) lb."
            }
            return b
        }
    }

    // MARK: Demo (UI tests only)

    /// The screenshot walk's lifter, about two months in: 14 of 34 earned.
    /// Never shown outside -uiTesting.
    static func demo(now: Date = .now) -> [LiftBadge] {
        var earned: [String: (days: Int, text: String)] = [
            "first": (56, "Oct 7"), "workouts-10": (30, "Workout 10"),
            "one-plate": (50, "Bench Press 135 × 8"), "two-plates": (16, "Back Squat 225 × 3"),
            "three-plates": (8, "Deadlift 315 × 3"),
            "rec-1": (52, "First record"), "rec-10": (12, "Record number 10"),
            "db-25": (54, "Incline DB Press 25s × 10"), "db-50": (20, "Incline DB Press 55s × 8"),
            "weeks-4": (40, "Week of"), "weeks-12": (9, "Week of"),
            "volume-100k": (45, "Passed 100,000 lb"), "volume-500k": (14, "Passed 500,000 lb"),
            "bw-squat-15": (18, "Back Squat 285 × 2 at 184 lb"),
        ]
        var progress: [String: (Double, String)] = [
            "four-plates": (0.93, "Deadlift 375 now. 30 lb to go."),
            "bw-bench": (0.86, "Best 160 at 184 lb body weight: 0.87×. 184 lb gets it."),
            "workouts-25": (0.84, "21 of 25."), "rec-25": (0.56, "14 of 25 records."),
            "db-75": (0.73, "Incline DB Press with 55s now. 20 lb to go."),
            "weeks-26": (12.0 / 26, "12 of 26 weeks."), "volume-1m": (0.61, "612,400 of 1,000,000 lb."),
            "bw-dead-2": (0.86, "Best 315 at 184 lb body weight: 1.71×. 368 lb gets it."),
        ]
        // The same lifter's words on a phone set to kilograms.
        let earnedKg: [String: String] = [
            "one-plate": "Bench Press 61 × 8", "two-plates": "Back Squat 102 × 3", "three-plates": "Deadlift 143 × 3",
            "db-25": "Incline DB Press 11.5s × 10", "db-50": "Incline DB Press 25s × 8",
            "volume-100k": "Passed 45,400 kg", "volume-500k": "Passed 227,000 kg",
            "bw-squat-15": "Back Squat 129.5 × 2 at 83 kg",
        ]
        let progressKg: [String: String] = [
            "four-plates": "Deadlift 170 now. 13.5 kg to go.",
            "bw-bench": "Best 72.5 at 83 kg body weight: 0.87×. 83 kg gets it.",
            "db-75": "Incline DB Press with 25s now. 9 kg to go.",
            "volume-1m": "277,780 of 454,000 kg.",
            "bw-dead-2": "Best 143 at 83 kg body weight: 1.71×. 167 kg gets it.",
        ]
        if kilos {
            for (id, text) in earnedKg { if let e = earned[id] { earned[id] = (e.days, text) } }
            for (id, text) in progressKg { if let p = progress[id] { progress[id] = (p.0, text) } }
        }
        let blank = Input(logs: [], sets: [], kind: { _ in nil }, bodyWeight: { _ in nil }, weeks: [], streak: 0, records: [])
        return evaluate(blank).map { b in
            var b = b
            b.progress = 0
            b.toGo = ""
            if let e = earned[b.id], let d = Calendar.current.date(byAdding: .day, value: -e.days, to: now) {
                b.earnedOn = d
                b.earned = e.text == "Week of" ? "Week of \(day(d))" : "\(e.text), \(day(d))"
            } else if let p = progress[b.id] {
                b.progress = p.0
                b.toGo = p.1
            }
            return b
        }
    }
}

extension LiftBadge {
    /// The screenshot walk's lifter (see `LiftBadgeRules.demo`).
    @MainActor static var demo: [LiftBadge] { LiftBadgeRules.demo() }
}
