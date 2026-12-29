import Foundation

// The days of a program, as the Train tab first drew them (AD1,
// design/bruut-ahead/train-tab.html) and Home counts them now, worked out
// as plain values so every rule is tested without a screen: which days
// have a card and in what order, what sits in the slot for the card in
// view, the program tile's bars and line, the lifts a trained day shows,
// and when a workout started now would be done. Nothing here is sampled:
// the screens hand in the log, the program and the session.

/// One day with something on it: trained, today, or to come.
nonisolated struct TrainDay: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        /// A workout was saved that day.
        case trained
        /// Today, a training day not trained yet (or under way).
        case today
        /// Today, a rest day.
        case rest
        /// A day the program trains, still to come: `ahead` program
        /// workouts after the one Start opens next (0 is that one).
        case planned(ahead: Int)
    }

    /// Days from this week's Monday: 0 to 6 this week, 7 to 13 next.
    let index: Int
    let kind: Kind
    let isToday: Bool
    var id: Int { index }
    /// 0 for Monday.
    var weekday: Int { index % 7 }
    var nextWeek: Bool { index >= 7 }

    var isPlanned: Bool {
        if case .planned = kind { return true }
        return false
    }

    var ahead: Int? {
        if case .planned(let k) = kind { return k }
        return nil
    }
}

/// Today, as the slot reads it.
nonisolated enum TrainToday: Equatable, Sendable {
    /// A training day not trained yet.
    case toDo
    /// A workout is under way.
    case underWay
    /// A workout was saved today.
    case done
    /// A rest day (readiness asked, or the program rests and the week is on track).
    case rest

    /// Home's state for the day, in these words.
    static func from(_ day: HomeDay) -> TrainToday {
        switch day {
        case .underWay: .underWay
        case .trained: .done
        case .rest: .rest
        case .dayOne, .comeback, .plan: .toDo
        }
    }

    /// Something is still to do today: the other cards lead back to it.
    var pending: Bool { self == .toDo || self == .underWay }
}

nonisolated enum TrainDays {
    /// The days with a card, in order: this week's days already trained,
    /// today always, then the days the program trains for the rest of this
    /// week and all of next. The program's days are counted, not dated: the
    /// first one to come is the workout Start opens next, unless today is
    /// that workout (still to do or under way), then the one after it.
    /// - Parameters:
    ///   - trained: days trained this week, 0 for Monday (today included
    ///     when a workout was saved today).
    ///   - plan: the program's week, a letter per day and "-" for rest; nil
    ///     with no program.
    ///   - today: today, 0 for Monday.
    static func make(trained: Set<Int>, plan: [Character]?, today rawToday: Int, state: TrainToday) -> [TrainDay] {
        let today = min(6, max(0, rawToday))
        var out: [TrainDay] = []
        for i in 0..<today where trained.contains(i) {
            out.append(TrainDay(index: i, kind: .trained, isToday: false))
        }
        let todayKind: TrainDay.Kind
        switch state {
        case .done: todayKind = .trained
        case .rest: todayKind = .rest
        case .toDo, .underWay: todayKind = .today
        }
        out.append(TrainDay(index: today, kind: todayKind, isToday: true))
        guard let plan, !plan.isEmpty else { return out }
        var ahead = state.pending ? 1 : 0
        for i in (today + 1)..<14 {
            let d = i % 7
            guard d < plan.count, plan[d] != "-" else { continue }
            out.append(TrainDay(index: i, kind: .planned(ahead: ahead), isToday: false))
            ahead += 1
        }
        return out
    }

    /// The first day to come with a card: what "NEXT" points to.
    static func next(in days: [TrainDay]) -> TrainDay? {
        days.first { $0.isPlanned }
    }
}

/// What sits in the slot under the card in view (the owner's rule, as
/// drawn): the white Start only on today's card while today is to do; no
/// start on a past day, no "Start early" on a day to come while today is
/// to do, and none at all once today is trained; "Train anyway" in grey on
/// a rest day; every other card a dark strip, back to today while today is
/// to do, on to what's next once it's done.
nonisolated enum TrainSlot: Equatable, Sendable {
    /// White: "▶ Start Pull".
    case start
    /// White: "▶ Resume", a workout under way.
    case resume
    /// Grey: "▶ Train anyway · Pull".
    case trainAnyway
    /// The strip "TODAY Pull · not started" with a chip back to today:
    /// "Today ›" when today is to the right of the card in view.
    case backToToday(todayIsRight: Bool)
    /// The strip "NEXT Push · Mon"; `target` is the card to swipe to, nil
    /// when that card is the one in view or there is none.
    case next(target: Int?)

    static func pick(view: TrainDay, today: TrainToday, days: [TrainDay]) -> TrainSlot {
        let nextIndex = TrainDays.next(in: days)?.index
        if view.isToday {
            switch today {
            case .toDo: return .start
            case .underWay: return .resume
            case .rest: return .trainAnyway
            case .done: return .next(target: nextIndex)
            }
        }
        if today.pending {
            let todayIndex = days.first(where: \.isToday)?.index ?? view.index
            return .backToToday(todayIsRight: view.index < todayIndex)
        }
        return .next(target: nextIndex == view.index ? nil : nextIndex)
    }

    /// The slot starts a workout.
    var starts: Bool {
        switch self {
        case .start, .resume, .trainAnyway: true
        case .backToToday, .next: false
        }
    }
}

/// When a workout started now would be done: now plus its minutes.
nonisolated enum TrainFinish {
    static func doneBy(now: Date, minutes: Int) -> Date {
        now.addingTimeInterval(TimeInterval(max(0, minutes) * 60))
    }
}

// MARK: - A trained day's lifts

/// One lift as a trained day shows it: its sets, and the set that stands
/// for it (the record when it set one, else the heaviest).
nonisolated struct TrainDoneLift: Equatable, Sendable {
    let name: String
    let sets: Int
    let weight: Int
    let reps: Int
    let record: Bool
    /// Every set the same weight and reps.
    let even: Bool
    var repsRight: Int? = nil
    var equipment: String? = nil

    private var repText: String { repsRight.map { "\(reps)/\($0)" } ?? "\(reps)" }
    private var assisted: Bool { equipment == Equipment.assisted.rawValue }
    private var weighted: Bool { equipment == Equipment.weighted.rawValue }

    /// "3 × 10", or "3 sets · top set" when the sets climbed.
    var scheme: String { even ? "\(sets) × \(repText)" : "\(sets) sets · top set" }

    /// The number on the right: the weight, or the reps for a body weight lift.
    var value: String { weight > 0 ? Units.number(weight) : repText }

    /// Weekly rows and Done share this formatter. The saved number is
    /// always pounds, even when the lifter views the recap in kilograms.
    func labeledValue(_ unit: WeightUnit = Units.current) -> String {
        if assisted { return "\(Units.text(weight, unit)) assist" }
        if weighted { return "+\(Units.text(weight, unit))" }
        return weight > 0 ? Units.text(weight, unit) : value
    }

    /// After the number: "× 5", "× 10 each hand" for a pair, "reps" with no weight.
    func tail(pair: Bool) -> String {
        guard weight > 0 || assisted || weighted else { return reps == 1 ? "rep" : "reps" }
        return pair ? "× \(repText) each hand" : "× \(repText)"
    }

    /// The day's working sets (drop sets left out) grouped by lift in the
    /// order they were first done, each workout after the one before.
    static func lifts(_ sets: [LoggedSet]) -> [TrainDoneLift] {
        let working = sets.filter { $0.dropOf == nil }
            .sorted { a, b in a.date == b.date ? (a.position < b.position) : (a.date < b.date) }
        var order: [String] = []
        var groups: [String: [LoggedSet]] = [:]
        for s in working {
            let key = s.lift.lowercased()
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(s)
        }
        return order.compactMap { key -> TrainDoneLift? in
            guard let list = groups[key], let first = list.first else { return nil }
            // Match the report on help pins and one-side work. Keep a
            // record as the featured row when the session earned one.
            let help = list.allSatisfy { $0.equipment == Equipment.assisted.rawValue }
            let weaker: (LoggedSet, LoggedSet) -> Bool = { a, b in
                if a.weight != b.weight { return help ? a.weight > b.weight : a.weight < b.weight }
                return min(a.reps, a.repsRight ?? a.reps) < min(b.reps, b.repsRight ?? b.reps)
            }
            let records = list.filter(\.record)
            guard let top = records.max(by: weaker) ?? list.max(by: weaker) else { return nil }
            let even = list.allSatisfy {
                $0.weight == first.weight && $0.reps == first.reps && $0.repsRight == first.repsRight
            }
            return TrainDoneLift(name: first.lift, sets: list.count, weight: top.weight, reps: top.reps,
                                 record: !records.isEmpty, even: even, repsRight: top.repsRight, equipment: top.equipment)
        }
    }
}

// MARK: - The program tile

/// The program tile under the card: its caps, its action word, the bars
/// and the one line at its foot.
nonisolated struct TrainTile: Equatable, Sendable {
    nonisolated enum BarState: Equatable, Sendable { case done, now, toCome }
    nonisolated struct Bar: Equatable, Sendable {
        let label: String
        let state: BarState
    }

    let caps: String
    let action: String
    let bars: [Bar]
    let line: TileWords
}

nonisolated enum TrainTileRules {
    /// The waves' four weeks: done before this one, this one now (done once
    /// its last day is trained), the rest to come; the fourth is LIGHTER.
    static func wavesBars(week rawWeek: Int, weekDone: Bool) -> [TrainTile.Bar] {
        let week = min(3, max(0, rawWeek))
        return (0..<4).map { i in
            let state: TrainTile.BarState = i < week ? .done : i == week ? (weekDone ? .done : .now) : .toCome
            return TrainTile.Bar(label: i == 3 ? "LIGHTER" : "WEEK \(i + 1)", state: state)
        }
    }

    /// A block's weeks ("WEEK 1" to "WEEK 4", the last LIGHTER on a block
    /// with a lighter week).
    static func blockBars(week rawWeek: Int, weeks: Int, lighterLast: Bool) -> [TrainTile.Bar] {
        let count = max(1, weeks)
        let week = min(count - 1, max(0, rawWeek))
        return (0..<count).map { i in
            let state: TrainTile.BarState = i < week ? .done : i == week ? .now : .toCome
            let label = (lighterLast && i == count - 1) ? "LIGHTER" : "WEEK \(i + 1)"
            return TrainTile.Bar(label: label, state: state)
        }
    }

    /// A program that runs on: this week's training days, Monday first,
    /// green once trained, white the next one to train, dark the rest.
    static func dayBars(plan: [Character], trained: Set<Int>, today: Int, todayDone: Bool) -> [TrainTile.Bar] {
        let names = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
        let days = (0..<min(7, plan.count)).filter { plan[$0] != "-" || trained.contains($0) }
        var nowDay: Int? = nil
        for d in days where !trained.contains(d) && (d > today || (d == today && !todayDone)) {
            nowDay = d
            break
        }
        return days.map { d in
            let state: TrainTile.BarState = trained.contains(d) ? .done : d == nowDay ? .now : .toCome
            return TrainTile.Bar(label: names[d], state: state)
        }
    }

    /// Your own plan: the week's target as workouts, done ones green, the
    /// next one white.
    static func targetBars(done: Int, target: Int) -> [TrainTile.Bar] {
        let count = max(1, min(7, max(target, done)))
        return (0..<count).map { i in
            let state: TrainTile.BarState = i < done ? .done : i == done ? .now : .toCome
            return TrainTile.Bar(label: "\(i + 1)", state: state)
        }
    }

    /// The waves' line about the next waves day. `when` is "today",
    /// "tomorrow" or "on Mon"; `top` is that day's top set. The heavy week
    /// (the third) is the test: 3 reps or more on its 95% set raises the
    /// max at the end of the wave (+10 lower body, +5 upper:
    /// `ProgramMath.endWave`). A set readiness eased doesn't count either
    /// way: the max holds.
    static func wavesLine(week: Int, lift: String, trainingMax: Int, lower: Bool,
                          top: (weight: Int, reps: Int)?, eased: Bool, when: String,
                          bar: Int? = nil, plates: [Double]? = nil) -> TileWords {
        let name = lift.lowercased()
        if eased {
            return TileWords([.bold("Temporary session."), .plain(" It won’t count, so your \(name) max holds.")])
        }
        switch week {
        case 2:
            let weight = top?.weight ?? ProgramMath.round(Double(trainingMax) * 0.95)
            let up = ProgramMath.endWave(lift: lift, lower: lower, tm: trainingMax, topReps: 3, bar: bar, plates: plates).new
            if up == trainingMax { return TileWords([.plain("Your \(name) max holds. The next step is too large.")]) }
            return TileWords([.plain("Hit "), .bold("\(Units.number(weight)) × 3+"), .plain(" \(when): \(name) max goes "),
                              .bold("\(Units.number(trainingMax)) → \(Units.number(up))"), .plain(".")])
        case 3:
            return TileWords([.bold("Lighter week."), .plain(" Only completed test days can raise a max.")])
        default:
            guard let top else { return TileWords([.plain("Your \(name) max is "), .bold(Units.number(trainingMax)), .plain(".")]) }
            return TileWords([.plain("Top set \(when): "), .bold("\(Units.number(top.weight)) × \(top.reps)+"), .plain(" on a "),
                              .bold(Units.number(trainingMax)), .plain(" \(name) max.")])
        }
    }

    /// The waves' line after a heavy-week day was trained: what its top set
    /// did to the max (`ProgramMath.endWave`).
    static func wavesResult(_ result: ProgramMath.WaveResult, weekDone: Bool, week: Int) -> TileWords {
        let head: TileWords.Run = .bold(weekDone ? "Week \(week + 1) done." : "\(result.lift) done.")
        if result.old == result.new {
            return TileWords([head, .plain(" \(result.lift) max holds for the next wave.")])
        }
        if result.reset {
            return TileWords([head, .plain(" Under 3 reps: \(result.lift.lowercased()) resets to "), .bold("\(result.new)"),
                              .plain(" next wave.")])
        }
        return TileWords([head, .plain(" \(result.lift) max: "), .bold("\(result.old) → \(result.new)"), .plain(" next wave.")])
    }

    /// A program without waves: today's day and the next one.
    static func nextLine(today: TrainToday, todayName: String, next: (name: String, when: String)?) -> TileWords {
        switch today {
        case .toDo, .underWay:
            guard let next else { return TileWords([.bold(todayName), .plain(" today.")]) }
            return TileWords([.bold(todayName), .plain(" today, then "), .bold(next.name), .plain(" \(next.when).")])
        case .done:
            guard let next else { return TileWords([.bold("Done today."), .plain(" Same plan next time.")]) }
            return TileWords([.bold("Done today."), .plain(" Next: "), .bold(next.name), .plain(" \(next.when).")])
        case .rest:
            guard let next else { return TileWords([.bold("Rest today.")]) }
            return TileWords([.bold("Rest today."), .plain(" Next: "), .bold(next.name), .plain(" \(next.when).")])
        }
    }

    /// Your own plan: the week's count and where the weights come from.
    static func planLine(done: Int, target: Int) -> TileWords {
        TileWords([.bold(target > 0 ? "\(done) of \(target)" : "\(done)"), .plain(" this week. Weights from your log.")])
    }

    /// The rest day's sentence: "3 of 4 this week. Pull tomorrow closes it."
    static func restLine(done: Int, target: Int, next: (name: String, when: String)?) -> TileWords {
        var runs: [TileWords.Run] = [.bold(target > 0 ? "\(done) of \(target)" : "\(done)"), .plain(" this week.")]
        if let next {
            let closes = target > 0 && done < target && done + 1 >= target
            runs.append(.plain(closes ? " \(next.name) \(next.when) closes it." : " Next: \(next.name) \(next.when)."))
        }
        return TileWords(runs)
    }

    /// "today", "tomorrow", or "on Mon": a day to come, from today.
    static func when(dayIndex: Int, today: Int) -> String {
        if dayIndex == today { return "today" }
        if dayIndex == today + 1 { return "tomorrow" }
        return "on \(HomeWeek.names[dayIndex % 7])"
    }
}

// MARK: - The program page's week

/// One day on the program page's THE WEEK card (train-page-program.png),
/// Monday first: its caps, the day's name and its top set, a green disc
/// once trained this week, TODAY on today, rest days grey.
nonisolated struct ProgramWeekRow: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        /// A workout was saved that day this week (from the log).
        case trained
        /// Today, a training day not trained yet (or under way).
        case today
        /// A day the program trains, still to come.
        case toCome
        /// A rest day.
        case rest
        /// A day gone by that the program's week trains, with nothing logged.
        case notTrained
    }

    /// 0 for Monday.
    let weekday: Int
    let kind: Kind
    /// The day's short name ("Pull"); nil on a rest day or a day not trained.
    let name: String?
    /// "Deadlift · top 385 × 3+": what was lifted, or what the day asks.
    let top: String?
    let isToday: Bool
    var id: Int { weekday }

    /// "MON".
    var caps: String { HomeWeek.names[min(6, max(0, weekday))].uppercased() }
    /// Rest days and days gone by without a workout read grey.
    var quiet: Bool { kind == .rest || kind == .notTrained }
}

nonisolated enum ProgramWeekRows {
    /// What a day holds: its name and its top set line.
    nonisolated struct Day: Equatable, Sendable {
        let name: String
        let top: String?
    }

    /// The seven rows. Nothing is sampled: `trained` is this week's log by
    /// weekday, `todayWorkout` the workout Start opens, and `ahead(k)` the
    /// program's workout `k` after it (`TrainBoardState.workout(ahead:)`),
    /// counted as `TrainDays.make` counts them.
    /// - Parameters:
    ///   - plan: the program's week, a letter per day and "-" for rest.
    ///   - today: today, 0 for Monday.
    static func make(plan: [Character], trained: [Int: Day], today rawToday: Int, state: TrainToday,
                     todayWorkout: Day?, ahead: (Int) -> Day?) -> [ProgramWeekRow] {
        let today = min(6, max(0, rawToday))
        let trains: (Int) -> Bool = { d in d < plan.count && plan[d] != "-" }
        var k = state.pending ? 1 : 0
        return (0..<7).map { d -> ProgramWeekRow in
            let isToday = d == today
            if let t = trained[d], d <= today {
                return ProgramWeekRow(weekday: d, kind: .trained, name: t.name, top: t.top, isToday: isToday)
            }
            if isToday {
                switch state {
                case .rest:
                    return ProgramWeekRow(weekday: d, kind: .rest, name: nil, top: nil, isToday: true)
                case .toDo, .underWay, .done:
                    return ProgramWeekRow(weekday: d, kind: .today, name: todayWorkout?.name, top: todayWorkout?.top,
                                          isToday: true)
                }
            }
            if d < today {
                return ProgramWeekRow(weekday: d, kind: trains(d) ? .notTrained : .rest, name: nil, top: nil, isToday: false)
            }
            guard trains(d) else {
                return ProgramWeekRow(weekday: d, kind: .rest, name: nil, top: nil, isToday: false)
            }
            let w = ahead(k)
            k += 1
            return ProgramWeekRow(weekday: d, kind: .toCome, name: w?.name, top: w?.top, isToday: false)
        }
    }

    /// "Bench Press · top 220 × 3+", "DB Press · top 65 × 10 each hand", or
    /// "Pull-Up · 8 reps" with no weight.
    static func top(lift: String, weight: Int, reps: Int, allOut: Bool, pair: Bool) -> String {
        let plus = allOut ? "+" : ""
        guard weight > 0 else { return "\(lift) · \(reps)\(plus) reps" }
        return "\(lift) · top \(Units.number(weight)) × \(reps)\(plus)\(pair ? " each hand" : "")"
    }
}

// MARK: - The card's words

nonisolated enum TrainCardWords {
    /// A planned lift's scheme: "4 × 8", or "3 sets · top set 3+" when the
    /// sets climb to a top set.
    static func scheme(reps: [Int], allOut: Bool, topReps: Int? = nil, weights: [Int] = []) -> String {
        guard let last = topReps ?? reps.last else { return "" }
        let even = reps.allSatisfy { $0 == last } && !allOut && Set(weights).count <= 1
        if even { return "\(reps.count) × \(last)" }
        return "\(reps.count) sets · top set \(last)\(allOut ? "+" : "")"
    }

    /// Each set of a lift whose weights change set to set: "160 × 5 · 185
    /// × 5 · 235 × 1+", the last set's "+" when it's as many as you can.
    /// Nil when every set is the same weight (the row's weight says it) or
    /// a set has no weight.
    static func sets(_ list: [(weight: Int, reps: Int, allOut: Bool)]) -> String? {
        guard list.count > 1, let first = list.first, list.allSatisfy({ $0.weight > 0 }),
              list.contains(where: { $0.weight != first.weight }) else { return nil }
        return list.map { "\(Units.number($0.weight)) × \($0.reps)\($0.allOut ? "+" : "")" }.joined(separator: " · ")
    }

    /// The card's eyebrow: "SUN 6 · TODAY", "FRI 4 · 6:12 PM", "MON 7".
    static func eyebrow(weekday: Int, day: Int, tail: String?) -> String {
        let head = "\(HomeWeek.names[min(6, max(0, weekday))]) \(day)"
        guard let tail, !tail.isEmpty else { return head }
        return "\(head) · \(tail)"
    }
}
