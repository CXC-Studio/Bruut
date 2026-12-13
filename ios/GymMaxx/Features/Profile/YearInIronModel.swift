import Foundation

// Year in Iron: one calendar year of training, totalled from the workout
// log and the saved sets. Pure: the logs, sets, calendar and "now" are
// handed in, so tests can build any year. Nothing is estimated or made up:
// a number that can't be worked out from what was saved is left off, and
// so is its page.

/// A real-world weight to put a year's total in terms you can picture.
nonisolated struct IronComparison: Hashable, Sendable {
    nonisolated struct Reference: Hashable, Sendable {
        let one: String
        let many: String
        /// What one weighs, in lb.
        let pounds: Int
        /// The figure behind it, said on the page so it can be checked.
        let fact: String
        /// The same figure in kilograms, for a phone set to kilograms.
        var factKg: String = ""

        /// The figure in your unit.
        var shownFact: String { Units.current == .kg && !factKg.isEmpty ? factKg : fact }
    }

    /// Smallest first. Each is a round, published figure.
    static let references: [Reference] = [
        // A concert grand (Steinway Model D) is about 990 lb.
        Reference(one: "grand piano", many: "grand pianos", pounds: 1_000,
                  fact: "A concert grand piano weighs about 1,000 lb.",
                  factKg: "A concert grand piano weighs about 450 kg."),
        // US new light vehicles average a little over 4,000 lb (EPA Automotive Trends).
        Reference(one: "family car", many: "family cars", pounds: 4_000,
                  fact: "A family car weighs about 4,000 lb.",
                  factKg: "A family car weighs about 1,800 kg."),
        // A large bull African elephant is about 6 tonnes.
        Reference(one: "bull elephant", many: "bull elephants", pounds: 13_000,
                  fact: "A big bull African elephant weighs about 13,000 lb.",
                  factKg: "A big bull African elephant weighs about 6,000 kg."),
        // The US federal gross weight limit on Interstates.
        Reference(one: "fully loaded semi truck", many: "fully loaded semi trucks", pounds: 80_000,
                  fact: "A fully loaded semi truck tops out at 80,000 lb on US highways.",
                  factKg: "A fully loaded semi truck tops out at about 36,000 kg on US highways."),
        // National Park Service: the statue weighs 225 tons.
        Reference(one: "Statue of Liberty", many: "Statues of Liberty", pounds: 450_000,
                  fact: "The Statue of Liberty weighs about 450,000 lb.",
                  factKg: "The Statue of Liberty weighs about 204,000 kg."),
        // The tower's iron frame is about 7,300 tonnes.
        Reference(one: "Eiffel Tower frame", many: "Eiffel Tower frames", pounds: 16_000_000,
                  fact: "The Eiffel Tower's iron frame weighs about 16 million lb.",
                  factKg: "The Eiffel Tower's iron frame weighs about 7.3 million kg."),
    ]

    let reference: Reference
    /// How many of them the total makes.
    let count: Double

    /// "2.7" under 10, else a whole number: "112", "1,240".
    var countText: String {
        if count < 9.95 {
            let tenths = (count * 10).rounded() / 10
            if tenths == tenths.rounded() { return "\(Int(tenths))" }
            return String(format: "%.1f", tenths)
        }
        return Int(count.rounded()).formatted(.number.grouping(.automatic))
    }

    /// "2.7 Statues of Liberty", "1 grand piano".
    var phrase: String {
        let text = countText
        return "\(text) \(text == "1" ? reference.one : reference.many)"
    }

    /// The biggest thing the total makes at least two of, so the number
    /// stays easy to picture; one and a bit of the smallest when that's
    /// all there is. Nil under 1,000 lb.
    static func pick(volume: Int) -> IronComparison? {
        guard let smallest = references.first, volume >= smallest.pounds else { return nil }
        let fit = references.last(where: { Double(volume) / Double($0.pounds) >= 2 }) ?? smallest
        return IronComparison(reference: fit, count: Double(volume) / Double(fit.pounds))
    }
}

/// When the recap can be opened, and what Profile says about it.
nonisolated enum YearInIronStatus: Hashable, Sendable {
    /// Nothing to show or say.
    case hidden
    /// December, but not enough workouts yet this year.
    case waiting(year: Int, workouts: Int, needed: Int)
    /// January after a year with too few workouts.
    case nextYear
    /// Enough to tell the year.
    case ready(year: Int)
}

/// The time of day a workout started.
nonisolated enum TrainingSlot: Int, CaseIterable, Hashable, Sendable {
    case morning, midday, afternoon, evening, night

    /// Morning 4 to 11, midday 11 to 2, afternoon 2 to 5, evening 5 to 9,
    /// night 9 to 4.
    init(hour: Int) {
        switch hour {
        case 4..<11: self = .morning
        case 11..<14: self = .midday
        case 14..<17: self = .afternoon
        case 17..<21: self = .evening
        default: self = .night
        }
    }

    var name: String {
        switch self {
        case .morning: "Morning"
        case .midday: "Midday"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .night: "Night"
        }
    }

    /// "mornings", for "Mostly mornings".
    var plural: String {
        switch self {
        case .morning: "mornings"
        case .midday: "middays"
        case .afternoon: "afternoons"
        case .evening: "evenings"
        case .night: "nights"
        }
    }
}

/// One square of the year's heatmap.
nonisolated struct YearCell: Hashable, Sendable {
    let level: HeatmapDay.Level
    /// 1 to 3 for a trained day, by volume against the year's busiest day.
    let tier: Int
}

/// The pages of the story, in order. Each needs its own data.
nonisolated enum YearPage: Hashable, Sendable {
    case cover, volume, topLift, records, streak, habits, heatmap, share
}

struct YearInIron: Identifiable {
    /// The lift done most often this year.
    struct TopLift: Hashable {
        let name: String
        let sets: Int
        let workouts: Int
    }

    /// One lift's best at the start of its records this year against its
    /// best at the end of the year.
    struct Improvement: Hashable {
        let lift: String
        /// "205 × 5", "8 reps", "60 assist × 6".
        let from: String
        let to: String
        /// "+25 lb", "+18 lb est. max", "+3 reps", "−20 lb assist".
        let gain: String
        /// How far it moved as a share of where it started, for the order.
        let share: Double
    }

    nonisolated struct DayCount: Hashable, Sendable {
        /// Calendar weekday, 1 is Sunday.
        let weekday: Int
        let workouts: Int
    }

    nonisolated struct SlotCount: Hashable, Sendable {
        let slot: TrainingSlot
        let workouts: Int
    }

    static let minimumWorkouts = 8

    let year: Int
    let workouts: Int
    let daysTrained: Int
    /// Pounds moved, as the workout log saved it (both bells of a pair).
    let volume: Int
    let comparison: IronComparison?
    /// Records as the workout log counts them: one per lift per workout.
    let records: Int
    /// The year's plates, newest first.
    let plates: [RecordPlate]
    let topLift: TopLift?
    /// Biggest first, up to three.
    let improvements: [Improvement]
    /// The longest run of weeks on target the streak reached this year.
    let longestStreak: Int
    /// Workouts in each month, January first.
    let months: [Int]
    /// 1 to 12; nil with no workouts.
    let busiestMonth: Int?
    let busiestMonthName: String?
    /// In the calendar's week order.
    let weekdays: [DayCount]
    let favouriteWeekday: Int?
    let favouriteWeekdayName: String?
    let slots: [SlotCount]
    let favouriteSlot: TrainingSlot?
    /// The most common starting hour, 0 to 23.
    let favouriteHour: Int?
    /// Twelve rows, January first, each month's days in order.
    let heatmap: [[YearCell]]
    /// Pounds moved in each month, January first.
    var monthVolumes: [Int] = []
    /// Workouts by the hour they started, 0 to 23.
    var hours: [Int] = []
    /// The year's first workout: the days before it are before Bruut.
    var firstWorkout: Date? = nil
    /// Pounds moved per lift from the year's sets (both bells of a pair),
    /// biggest first.
    var liftVolumes: [LiftVolume] = []

    struct LiftVolume: Hashable {
        let name: String
        let pounds: Int
    }

    var id: Int { year }

    /// The pages this year has data for.
    var pages: [YearPage] {
        var out: [YearPage] = [.cover]
        if volume > 0 { out.append(.volume) }
        if topLift != nil { out.append(.topLift) }
        if records > 0 || !improvements.isEmpty { out.append(.records) }
        if longestStreak > 0 || busiestMonth != nil { out.append(.streak) }
        if favouriteWeekday != nil || favouriteSlot != nil { out.append(.habits) }
        out.append(.heatmap)
        out.append(.share)
        return out
    }

    /// "around 6 pm".
    var favouriteHourText: String? {
        favouriteHour.map { "around \(YearInIron.hourText($0))" }
    }

    static func hourText(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h) \(hour < 12 ? "am" : "pm")"
    }

    // MARK: When

    /// The year a recap is for: this year through December, last year
    /// through January. UI test runs always get this year.
    static func recapYear(now: Date, calendar: Calendar, uiTesting: Bool) -> Int? {
        let month = calendar.component(.month, from: now)
        let year = calendar.component(.year, from: now)
        if month == 12 { return year }
        if month == 1 { return year - 1 }
        return uiTesting ? year : nil
    }

    static func status(logs: [WorkoutLog], now: Date, calendar: Calendar, uiTesting: Bool) -> YearInIronStatus {
        guard let year = recapYear(now: now, calendar: calendar, uiTesting: uiTesting),
              let range = yearRange(year, calendar: calendar) else { return .hidden }
        let today = calendar.startOfDay(for: now)
        let count = logs.filter { range.contains($0.date) && calendar.startOfDay(for: $0.date) <= today }.count
        if count >= minimumWorkouts { return .ready(year: year) }
        if count == 0 { return .hidden }
        if calendar.component(.month, from: now) == 12 {
            return .waiting(year: year, workouts: count, needed: minimumWorkouts - count)
        }
        return .nextYear
    }

    static func yearRange(_ year: Int, calendar: Calendar) -> Range<Date>? {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = calendar.date(byAdding: .year, value: 1, to: start) else { return nil }
        return start..<end
    }

    // MARK: The year

    /// The year from the log and sets. Nil with no workouts in it.
    /// `restDays` and `target` feed the weekly streak exactly as Profile
    /// counts it (`TrainingLog.summary`).
    static func make(year: Int, logs allLogs: [WorkoutLog], sets allSets: [LoggedSet], restDays: [Date], target: Int,
                     calendar: Calendar, now: Date, lift resolve: (String) -> Lift?) -> YearInIron? {
        guard let range = yearRange(year, calendar: calendar) else { return nil }
        let today = calendar.startOfDay(for: now)
        let logs = allLogs.filter { range.contains($0.date) && calendar.startOfDay(for: $0.date) <= today }
            .sorted { $0.date < $1.date }
        guard !logs.isEmpty else { return nil }
        let sets = allSets.filter { range.contains($0.date) }

        let volume = logs.reduce(0) { $0 + max(0, $1.volume) }
        let days = Set(logs.map { calendar.startOfDay(for: $0.date) }).count
        let plates = PlateWall.plates(from: allSets.filter { $0.date < range.upperBound }, lift: resolve)
            .filter { range.contains($0.date) }

        // Months.
        var months = Array(repeating: 0, count: 12)
        var monthVolume = Array(repeating: 0, count: 12)
        for log in logs {
            let m = calendar.component(.month, from: log.date) - 1
            guard months.indices.contains(m) else { continue }
            months[m] += 1
            monthVolume[m] += max(0, log.volume)
        }
        let busiest = busiestIndex(months, tieBreak: monthVolume).map { $0 + 1 }
        var named = calendar
        if named.locale == nil || named.locale?.identifier == "" { named.locale = .autoupdatingCurrent }
        let monthNames = named.standaloneMonthSymbols

        // Weekdays, in the calendar's week order.
        var byWeekday = Array(repeating: 0, count: 8)
        for log in logs { byWeekday[calendar.component(.weekday, from: log.date)] += 1 }
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        let weekdays = order.map { DayCount(weekday: $0, workouts: byWeekday[$0]) }
        let favouriteDay = busiestIndex(weekdays.map(\.workouts), tieBreak: nil).map { weekdays[$0].weekday }
        let dayNames = named.standaloneWeekdaySymbols

        // Time of day. Logs saved before 3 Dec 2026 hold the finish time.
        var bySlot = Array(repeating: 0, count: TrainingSlot.allCases.count)
        var byHour = Array(repeating: 0, count: 24)
        for log in logs {
            let hour = calendar.component(.hour, from: log.date)
            bySlot[TrainingSlot(hour: hour).rawValue] += 1
            if byHour.indices.contains(hour) { byHour[hour] += 1 }
        }
        let slots = TrainingSlot.allCases.map { SlotCount(slot: $0, workouts: bySlot[$0.rawValue]) }
        let favouriteSlot = busiestIndex(bySlot, tieBreak: nil).flatMap { TrainingSlot(rawValue: $0) }

        return YearInIron(
            year: year, workouts: logs.count, daysTrained: days, volume: volume,
            comparison: IronComparison.pick(volume: volume),
            records: logs.reduce(0) { $0 + $1.records.count },
            plates: plates,
            topLift: mostTrained(sets),
            improvements: biggestJumps(plates: plates, sets: allSets.filter { $0.date < range.upperBound }, lift: resolve),
            longestStreak: longestRun(logs: allLogs.filter { calendar.startOfDay(for: $0.date) <= today },
                                         restDays: restDays, target: target, range: range, now: now),
            months: months, busiestMonth: busiest,
            busiestMonthName: busiest.flatMap { monthNames.indices.contains($0 - 1) ? monthNames[$0 - 1] : nil },
            weekdays: weekdays, favouriteWeekday: favouriteDay,
            favouriteWeekdayName: favouriteDay.flatMap { dayNames.indices.contains($0 - 1) ? dayNames[$0 - 1] : nil },
            slots: slots, favouriteSlot: favouriteSlot,
            favouriteHour: busiestIndex(byHour, tieBreak: nil),
            heatmap: dayGrid(logs: logs, sets: sets, range: range, calendar: calendar, today: today),
            monthVolumes: monthVolume, hours: byHour, firstWorkout: logs.first?.date,
            liftVolumes: liftVolumes(sets))
    }

    /// Pounds moved per lift (weight × reps, both bells of a pair), biggest first.
    static func liftVolumes(_ sets: [LoggedSet]) -> [LiftVolume] {
        var by: [String: (name: String, lb: Int)] = [:]
        for s in sets where s.weight > 0 && s.reps > 0 {
            let key = s.lift.lowercased()
            let lb = s.weight * s.reps * (SetStyle.of(s.lift) == .pair ? 2 : 1)
            by[key] = (by[key]?.name ?? s.lift, (by[key]?.lb ?? 0) + lb)
        }
        return by.values.map { LiftVolume(name: $0.name, pounds: $0.lb) }
            .sorted { $0.pounds != $1.pounds ? $0.pounds > $1.pounds : $0.name < $1.name }
    }

    /// The year's longest run of weeks on target, its weeks oldest first
    /// (the run that `longestRun` counts). Empty with none.
    static func longestRunWeeks(logs: [WorkoutLog], restDays: [Date], target: Int, range: Range<Date>, now: Date) -> [TrainingWeek] {
        let end = min(now, range.upperBound.addingTimeInterval(-1))
        let summary = TrainingLog.summary(logs: logs.filter { $0.date <= end }, restDays: restDays, target: target,
                                          now: end, weeksBack: 10_000)
        var run: [TrainingWeek] = []
        var best: [TrainingWeek] = []
        for week in summary.weeks {
            switch week.state {
            case .missed: run = []
            case .current: if week.sessions >= week.target { run.append(week) }
            case .hit, .frozen: run.append(week)
            }
            if (week.start < range.upperBound), (week.start.addingTimeInterval(7 * 86_400) > range.lowerBound), run.count > best.count {
                best = run
            }
        }
        return best
    }

    /// The index with the most, ties to the bigger `tieBreak` and then the
    /// earlier index. Nil when every count is zero.
    static func busiestIndex(_ counts: [Int], tieBreak: [Int]?) -> Int? {
        var best: Int? = nil
        for i in counts.indices where counts[i] > 0 {
            guard let b = best else { best = i; continue }
            if counts[i] > counts[b] { best = i; continue }
            if counts[i] == counts[b], let t = tieBreak, t.indices.contains(i), t.indices.contains(b), t[i] > t[b] { best = i }
        }
        return best
    }

    /// The lift with the most sets this year (then the most workouts, then
    /// by name). A program's volume sets count as the same lift.
    static func mostTrained(_ sets: [LoggedSet]) -> TopLift? {
        func base(_ name: String) -> String {
            name.hasSuffix(", volume") ? String(name.dropLast(", volume".count)) : name
        }
        let groups = Dictionary(grouping: sets, by: { base($0.lift).lowercased() })
        let lifts = groups.values.compactMap { list -> TopLift? in
            guard let newest = list.max(by: { $0.date < $1.date }) else { return nil }
            return TopLift(name: base(newest.lift), sets: list.count, workouts: Set(list.map(\.date)).count)
        }
        return lifts.max { a, b in
            if a.sets != b.sets { return a.sets < b.sets }
            if a.workouts != b.workouts { return a.workouts < b.workouts }
            return a.name > b.name
        }
    }

    /// For each lift with a plate this year: the best its first record that
    /// year beat, against its best at the end of the year. Biggest share
    /// first, three at most.
    static func biggestJumps(plates: [RecordPlate], sets: [LoggedSet], lift resolve: (String) -> Lift?) -> [Improvement] {
        let groups = Dictionary(grouping: plates, by: { $0.lift.lowercased() })
        var out: [Improvement] = []
        for (key, list) in groups {
            guard let first = list.min(by: { $0.date < $1.date }), !first.previousBest.isEmpty else { continue }
            let lift = resolve(first.lift) ?? PlateWall.fallback(first.lift)
            let mine = sets.filter { $0.lift.lowercased() == key }
            let end = PlateWall.best(of: mine, lift: lift)
            if let i = improvement(lift: lift, from: first.previousBest, to: end) { out.append(i) }
        }
        return Array(out.sorted { a, b in a.share != b.share ? a.share > b.share : a.lift < b.lift }.prefix(3))
    }

    /// How a best moved, said the way the record rules compare it. Nil when
    /// it didn't move.
    static func improvement(lift: Lift, from a: LiftBest, to b: LiftBest) -> Improvement? {
        func text(_ x: LiftBest) -> String {
            switch lift.equipment {
            case .bodyweight: return "\(x.reps) reps"
            case .weighted: return x.reps > 0 ? "+\(Units.number(x.weight)) × \(x.reps)" : "+\(Units.number(x.weight))"
            case .assisted: return x.reps > 0 ? "\(Units.number(x.weight)) assist × \(x.reps)" : "\(Units.number(x.weight)) assist"
            default: return x.reps > 0 ? "\(Units.number(x.weight)) × \(x.reps)" : Units.number(x.weight)
            }
        }
        let gain: String
        let share: Double
        switch LiftHistory.rule(lift) {
        case .reps:
            let d = b.reps - a.reps
            guard d > 0 else { return nil }
            gain = d == 1 ? "+1 rep" : "+\(d) reps"
            share = Double(d) / Double(max(1, a.reps))
        case .assist:
            let d = a.weight - b.weight
            if d > 0 {
                gain = "−\(Units.gap(a.weight, b.weight)) \(Units.current.symbol) assist"
                share = Double(d) / Double(max(1, a.weight))
            } else {
                let r = b.reps - a.reps
                guard d == 0, r > 0 else { return nil }
                gain = r == 1 ? "+1 rep" : "+\(r) reps"
                share = Double(r) / Double(max(1, a.reps)) / 10
            }
        case .load:
            let dw = b.weight - a.weight
            let de = b.e1rm - a.e1rm
            // Ordered by estimated max where both have one, so a heavier
            // single and more reps at a weight weigh up fairly.
            if (a.e1rm > 0), (b.e1rm > 0) {
                share = Double(de) / Double(a.e1rm)
            } else {
                share = Double(dw) / Double(max(1, a.weight))
            }
            if dw > 0 {
                gain = "+\(Units.gap(b.weight, a.weight)) \(Units.current.symbol)"
            } else if de > 0 {
                gain = "+\(Units.gap(b.e1rm, a.e1rm)) \(Units.current.symbol) est. max"
            } else if dw == 0, b.reps > a.reps {
                let r = b.reps - a.reps
                gain = r == 1 ? "+1 rep" : "+\(r) reps"
            } else {
                return nil
            }
        }
        return Improvement(lift: lift.name, from: text(a), to: text(b), gain: gain, share: max(0, share))
    }

    /// The longest weekly streak reached in the year, by the app's own
    /// weeks (`TrainingLog.summary`): a week on target or covered by a
    /// snowflake adds one, a missed week starts again, and the week in
    /// progress counts once it's on target.
    static func longestRun(logs: [WorkoutLog], restDays: [Date], target: Int, range: Range<Date>, now: Date) -> Int {
        let end = min(now, range.upperBound.addingTimeInterval(-1))
        let summary = TrainingLog.summary(logs: logs.filter { $0.date <= end }, restDays: restDays, target: target,
                                          now: end, weeksBack: 10_000)
        var run = 0
        var longest = 0
        for week in summary.weeks {
            switch week.state {
            case .missed: run = 0
            case .current: if week.sessions >= week.target { run += 1 }
            case .hit, .frozen: run += 1
            }
            // A week that ends in the year counts.
            if (week.start < range.upperBound), (week.start.addingTimeInterval(7 * 86_400) > range.lowerBound) {
                longest = max(longest, run)
            }
        }
        return longest
    }

    /// The year as twelve rows, one a month, each holding its days in
    /// order. Days after today are `.future`.
    static func dayGrid(logs: [WorkoutLog], sets: [LoggedSet], range: Range<Date>, calendar: Calendar, today: Date) -> [[YearCell]] {
        let byDay = WorkoutHeatmap.workoutsByDay(logs: logs, sets: sets, calendar: calendar)
        var months: [[HeatmapDay]] = []
        var start = range.lowerBound
        while (start < range.upperBound), (months.count < 12) {
            let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
            var days: [HeatmapDay] = []
            for i in 0..<length {
                guard let raw = calendar.date(byAdding: .day, value: i, to: start) else { continue }
                days.append(WorkoutHeatmap.day(calendar.startOfDay(for: raw), today: today, byDay: byDay))
            }
            months.append(days)
            guard let next = calendar.date(byAdding: .month, value: 1, to: start) else { break }
            start = calendar.startOfDay(for: next)
        }
        let peak = months.flatMap { $0 }.map(\.volume).max() ?? 0
        return months.map { month in month.map { YearCell(level: $0.level, tier: $0.tier(peak: peak)) } }
    }

    // MARK: From the phone

    /// The recap for `year` from this phone's log and sets (the demo's
    /// under -uiTesting).
    static func current(year: Int, now: Date = .now) -> YearInIron? {
        let rest = (TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? [])
            .map { Date(timeIntervalSince1970: $0) }
        return make(year: year, logs: TrainingLog.logs, sets: PlateWall.currentSets(now: now), restDays: rest,
                    target: TrainingLog.target, calendar: TrainingLog.calendar, now: now, lift: PlateWall.resolve)
    }

    static func currentStatus(now: Date = .now) -> YearInIronStatus {
        status(logs: TrainingLog.logs, now: now, calendar: TrainingLog.calendar, uiTesting: Motion.uiTesting)
    }
}
