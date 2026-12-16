import SwiftUI

// Home's week row and the day's card (mockups/app-v1 home.js), built from
// the log, the program and the workout under way. Nothing here prescribes:
// the rows show what Start opens (`WorkoutSession.today`), the coach line
// says what the engine says or the plain facts, and a day with no data
// says so.

/// One day of the week row.
struct HomeRowDay: Identifiable, Equatable {
    /// 0 for Monday.
    let index: Int
    let date: Date
    let look: BruutWeekTile.Look
    let icon: String
    let record: Bool
    let isToday: Bool
    /// A day the program trains, still to come: the workouts after the one
    /// Start opens next (0 is that one).
    var ahead: Int? = nil
    let spoken: String
    var id: Int { index }
}

/// A lift on the card.
struct HomeLiftLine: Identifiable {
    let id: Int
    let name: String
    let icon: String
    var detail: String
    /// The lift under way: its line in white.
    var bright = false
    var value: String
    var unit: String?
    /// "+5": heavier than last time.
    var up: String? = nil
    /// A record in this lift that day.
    var best = false
    /// "All sets", "2 of 3 full".
    var full: String? = nil
    var fullMet = false
    /// The live lift's sets, done or not.
    var dots: [Bool] = []
}

/// The record at the foot of a done card.
struct HomeCardRecord {
    let id: String
    let lift: String
    let set: String
    let before: String
    let more: Int
}

/// The rest card's next workout.
struct HomeCardNext {
    let eyebrow: String
    let name: String
    let detail: String
    let icon: String
    /// The day in this week's row, to select; nil next week.
    let index: Int?
}

/// One line of Why: what the lift asks today and the reason.
struct HomeWhyLine: Identifiable {
    let id: Int
    let lift: String
    let target: String
    let reason: String
}

/// The day's card.
struct HomeCardModel {
    enum Key {
        case none
        case start(label: String, id: String)
        case resume(rest: Date?)
        case anyway
    }

    var eyebrow: String
    var eyebrowColor: Color = BruutColor.grey2
    var meta = ""
    var title: String
    var check = false
    /// The coach's sentence: its words, an optional green "+5 lb" and the rest.
    var coachLead: String? = nil
    var coachUp: String? = nil
    var coachTail = ""
    var why: [HomeWhyLine] = []
    var rows: [HomeLiftLine] = []
    var record: HomeCardRecord? = nil
    var next: HomeCardNext? = nil
    var key: Key = .none
    /// The title's accessibility identifier (kept from the old Home's hero).
    var titleID: String
    /// What a tap on the title opens.
    var opens: HomeCardOpen = .nothing
    /// The rows show a day trained: the values are what was lifted.
    var done = false

    var hasCoach: Bool { coachLead != nil }
}

enum HomeCardOpen: Equatable {
    case nothing, workout, logger, calendar, visit(Date)
}

/// Everything Home reads once per pass.
struct HomeContext {
    let now: Date
    let cal: Calendar
    let weekStart: Date
    let today: Int
    let logs: [WorkoutLog]
    let sets: [LoggedSet]
    let plates: [RecordPlate]
    let week: HomeWeek
    let plan: [Character]?
    let state: HomeDay
    let quiet: Bool
    let done: HomeTrained?
    let workout: TodayWorkout
    let routine: SavedPlan?
    let back: [Lift]
    let trainDays: [TrainDay]
    let firstDone: Bool

    func date(_ index: Int) -> Date {
        cal.date(byAdding: .day, value: index, to: weekStart) ?? weekStart
    }

    /// "Thu, Dec 10".
    func dayText(_ index: Int) -> String {
        date(index).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    func planned(_ index: Int) -> Bool {
        guard let plan, index >= 0, index < plan.count else { return false }
        return plan[index] != "-"
    }

    /// The workout a day to come holds (Train's rule).
    func workout(ahead k: Int) -> TodayWorkout? {
        if k == 0 { return workout }
        if let w = TodayWorkout.ahead(k) { return w }
        return workout.isProgramDay ? nil : workout
    }

    func trained(_ index: Int) -> Bool {
        index < week.days.count && week.days[index].kind == .trained
    }
}

enum HomeBuild {
    // MARK: The week row

    static func row(_ c: HomeContext, session: WorkoutSession) -> [HomeRowDay] {
        let recordDays = Set(c.plates.map { c.cal.startOfDay(for: $0.date) })
        let full = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return (0..<7).map { i -> HomeRowDay in
            let date = c.date(i)
            let isToday = i == c.today
            var look: BruutWeekTile.Look
            var icon = "generic"
            var record = false
            var ahead: Int? = nil
            var state: String
            if isToday && c.quiet {
                look = .today
                icon = BruutIcons.key(workout: session.isActive ? session.title : c.workout.name)
                state = "today"
            } else if c.trained(i) {
                look = .done
                icon = BruutIcons.key(workout: name(onDay: date, c, today: isToday, session: session))
                record = recordDays.contains(c.cal.startOfDay(for: date)) || (isToday && !(c.done?.records.isEmpty ?? true))
                state = record ? "trained, a record" : "trained"
            } else if isToday {
                if c.state == .rest {
                    look = .rest
                    icon = "rest"
                    state = "today, rest day"
                } else {
                    look = .today
                    icon = BruutIcons.key(workout: session.isActive ? session.title : c.workout.name)
                    state = session.isActive ? "today, under way" : "today"
                }
            } else if i < c.today {
                if c.planned(i) {
                    look = .missed
                    state = "not logged"
                } else {
                    look = c.plan == nil ? .none : .rest
                    icon = "rest"
                    state = c.plan == nil ? "no workout" : "rest day"
                }
            } else if let k = c.trainDays.first(where: { $0.index == i })?.ahead {
                look = .planned
                ahead = k
                icon = BruutIcons.key(workout: c.workout(ahead: k)?.name ?? "")
                state = "planned"
            } else {
                look = c.plan == nil ? .none : .rest
                icon = "rest"
                state = c.plan == nil ? "nothing planned" : "rest day"
            }
            let number = c.cal.component(.day, from: date)
            return HomeRowDay(index: i, date: date, look: look, icon: icon, record: record, isToday: isToday,
                              ahead: ahead, spoken: "\(full[i]) \(number)\(isToday ? ", today" : ""), \(state)")
        }
    }

    /// The name of the workout saved that day.
    private static func name(onDay date: Date, _ c: HomeContext, today: Bool, session: WorkoutSession) -> String {
        if today, let done = c.done { return done.name }
        return c.logs.last { c.cal.isDate($0.date, inSameDayAs: date) }?.name ?? ""
    }

    // MARK: The card

    static func day(_ index: Int, _ c: HomeContext, session: WorkoutSession) -> HomeCardModel {
        if index == c.today { return today(c, session: session) }
        if c.trained(index) { return doneCard(index, c) }
        if index < c.today {
            let eyebrow = c.dayText(index)
            if c.planned(index) {
                return HomeCardModel(eyebrow: eyebrow, title: "Not logged", coachLead: "No workout saved this day.",
                                     titleID: "homeDay\(index)", opens: .calendar)
            }
            return HomeCardModel(eyebrow: c.plan == nil ? eyebrow : eyebrow + " · Rest",
                                 title: c.plan == nil ? "No workout" : "Rest day", titleID: "homeDay\(index)")
        }
        if let k = c.trainDays.first(where: { $0.index == index })?.ahead, let w = c.workout(ahead: k) {
            var m = planCard(w, c, eyebrow: c.dayText(index) + (w.deload ? " · Lighter week" : ""))
            m.titleID = "homeDay\(index)"
            m.key = .none
            m.opens = .nothing
            return m
        }
        return HomeCardModel(eyebrow: c.dayText(index) + (c.plan == nil ? "" : " · Rest"),
                             title: c.plan == nil ? "Nothing planned" : "Rest day", titleID: "homeDay\(index)")
    }

    private static func today(_ c: HomeContext, session: WorkoutSession) -> HomeCardModel {
        if c.quiet {
            let active = session.isActive
            return HomeCardModel(eyebrow: "Today · Workout", title: active ? "Review" : "Stopped",
                                 coachLead: active ? "Check your completed sets." : "View saved sets in Progress.",
                                 titleID: "homeStoppedWorkout", opens: active ? .logger : .calendar)
        }
        switch c.state {
        case .underWay:
            return live(c, session: session)
        case .trained:
            return doneCard(c.today, c)
        case .rest:
            return restCard(c)
        case .comeback:
            return comebackCard(c)
        case .dayOne:
            var m = planCard(c.workout, c, eyebrow: "Today · Workout 1")
            m.key = .start(label: "Start \(word(c.workout))", id: "dayOneStart")
            m.titleID = "todayHero"
            return m
        case .plan(let deload):
            var eyebrow: String
            if let routine = c.routine {
                eyebrow = TrainKit.last(routine.name, logs: c.logs).map { "Today · Last done " + TrainKit.date($0) } ?? "Today · Routine"
            } else {
                eyebrow = "Today · Workout \(c.logs.count + 1)"
            }
            if deload { eyebrow = "Today · Lighter week" }
            var m = planCard(c.workout, c, eyebrow: eyebrow)
            m.key = .start(label: "Start \(word(c.workout))", id: "startWorkout")
            m.titleID = deload ? "homeDeload" : "todayHero"
            return m
        }
    }

    /// "Pull" for "Pull · deadlift", Workout for the unnamed plan.
    static func word(_ w: TodayWorkout) -> String {
        w.name == TodayPlan.defaultName || w.name.isEmpty ? "Workout" : HomeName.short(w.name)
    }

    /// A workout to do: its lifts on the weights Start opens them on.
    private static func planCard(_ w: TodayWorkout, _ c: HomeContext, eyebrow: String) -> HomeCardModel {
        var meta = "\(w.items.count) \(w.items.count == 1 ? "lift" : "lifts")"
        if let m = TrainPace.estimate(w) { meta += " · about \(m) min" }
        if w.items.isEmpty { meta = "" }
        let last = lastTops(c)
        var rows: [HomeLiftLine] = []
        var why: [HomeWhyLine] = []
        var engine: String? = nil
        for (i, item) in w.items.enumerated() {
            let wt = TrainBoardState.weight(item.lift, top: item.top)
            let each = wt.unit == "EACH"
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            var row = HomeLiftLine(id: i, name: item.lift.name, icon: BruutIcons.key(lift: item.lift.name),
                                  detail: item.scheme + (each ? " · each hand" : ""), value: wt.value, unit: unit)
            let before = last[item.lift.name.lowercased()]
            let plain = item.lift.equipment != .assisted && item.lift.equipment != .bodyweight
            if plain, let before, before > 0, item.top > before {
                row.up = Units.gap(item.top, before)
            }
            rows.append(row)
            let prescribed = w.open?.slots.first { $0.slot == ProgramEngine.slotIndex(item.lift.id) }
            let line = prescribed.flatMap { ProgramEngine.coachingLine($0) }
            if engine == nil, let line { engine = line }
            let target = item.scheme + (wt.value == "–" ? "" : " · " + wt.value + (unit.map { " " + $0 } ?? ""))
            let reason: String
            if let line {
                reason = line
            } else if let before, before > 0, item.top > 0, plain {
                if item.top > before { reason = "Up \(Units.gap(item.top, before)) \(Units.current.symbol) from last time." }
                else if item.top == before { reason = "Same weight as last time." }
                else { reason = "Lighter than last time." }
            } else {
                reason = "No earlier sets of this lift."
            }
            why.append(HomeWhyLine(id: i, lift: item.lift.name, target: target, reason: reason))
        }
        var m = HomeCardModel(eyebrow: eyebrow, meta: meta, title: word(w), why: why, rows: rows,
                              titleID: "todayHero", opens: .workout)
        if let engine {
            m.coachLead = engine
        } else if let first = rows.first(where: { $0.up != nil }), let up = first.up {
            m.coachLead = first.name
            m.coachUp = "+\(up) \(Units.current.symbol)"
            m.coachTail = " today."
        } else if !rows.isEmpty, rows.allSatisfy({ last[$0.name.lowercased()] != nil }) {
            m.coachLead = "Same weights as last time."
        }
        if w.items.isEmpty { m.coachLead = "No lifts planned. Add them as you go." }
        return m
    }

    /// Each lift's heaviest set in the last workout before today, by name.
    private static func lastTops(_ c: HomeContext) -> [String: Int] {
        let start = c.cal.startOfDay(for: c.now)
        var latest: [String: (date: Date, top: Int)] = [:]
        for s in c.sets where s.date < start && s.dropOf == nil {
            let key = s.lift.lowercased()
            if let seen = latest[key] {
                if s.date > seen.date { latest[key] = (s.date, s.weight) }
                else if s.date == seen.date, s.weight > seen.top { latest[key] = (s.date, s.weight) }
            } else {
                latest[key] = (s.date, s.weight)
            }
        }
        return latest.mapValues { $0.top }
    }

    private static func live(_ c: HomeContext, session: WorkoutSession) -> HomeCardModel {
        let started = session.startedAt
        var eyebrow = "Live"
        if let started { eyebrow += " · started " + started.formatted(date: .omitted, time: .shortened) }
        var meta = "\(session.lifts.count) \(session.lifts.count == 1 ? "lift" : "lifts")"
        if let started {
            let minutes = max(0, Int(c.now.timeIntervalSince(started) / 60))
            meta += " · \(minutes) min in"
        }
        let current = session.lift.id
        let rows: [HomeLiftLine] = session.lifts.enumerated().map { i, lift in
            let entries = session.sets[lift.id] ?? []
            let doneCount = entries.filter(\.done).count
            let top = entries.map(\.weight).max() ?? lift.today
            let wt = TrainBoardState.weight(lift, top: top)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            var row = HomeLiftLine(id: i, name: lift.name, icon: BruutIcons.key(lift: lift.name),
                                  detail: lift.target, value: wt.value, unit: unit)
            if lift.id == current, !entries.isEmpty {
                let next = min((entries.firstIndex { !$0.done } ?? entries.count - 1) + 1, entries.count)
                row.detail = "Set \(next) of \(entries.count) · \(doneCount) done"
                row.bright = true
                row.dots = entries.map(\.done)
            } else if !entries.isEmpty, doneCount == entries.count {
                row.detail = "\(doneCount) of \(entries.count) sets done"
                row.full = "Done"
                row.fullMet = true
            } else if !entries.isEmpty {
                row.detail = "\(entries.count) × \(entries.first?.reps ?? lift.reps)" + (doneCount > 0 ? " · \(doneCount) done" : "")
            }
            return row
        }
        let title = session.title == TodayPlan.defaultName ? "Workout" : HomeName.short(session.title)
        let end = session.restEndsAt.flatMap { $0 > c.now ? $0 : nil }
        return HomeCardModel(eyebrow: eyebrow, eyebrowColor: BruutColor.redText, meta: meta, title: title,
                             rows: rows, key: .resume(rest: end), titleID: "todayHero", opens: .logger)
    }

    private static func doneCard(_ index: Int, _ c: HomeContext) -> HomeCardModel {
        let date = c.date(index)
        let isToday = index == c.today
        let t: HomeTrained? = isToday ? c.done : HomeTrained.today(logs: c.logs, sets: c.sets, now: c.now, calendar: c.cal, day: date)
        let ago = c.today - index
        let when = isToday ? "today" : ago == 1 ? "yesterday" : c.dayText(index)
        var metaParts: [String] = []
        if let minutes = t?.minutes, minutes > 0 { metaParts.append("\(minutes) min") }
        if let sets = t?.sets, sets > 0 { metaParts.append("\(sets) \(sets == 1 ? "set" : "sets")") }
        let starts = Set(c.logs.filter { c.cal.isDate($0.date, inSameDayAs: date) }.map(\.date))
        let daySets = c.sets.filter { starts.contains($0.date) }
        var lifts = TrainDoneLift.lifts(daySets)
        if lifts.isEmpty, isToday, Motion.uiTesting { lifts = HomeDemo.doneLifts(c.workout) }
        let rows: [HomeLiftLine] = lifts.enumerated().map { i, l in
            let special = l.equipment == Equipment.assisted.rawValue || l.equipment == Equipment.weighted.rawValue
            let value = special ? l.labeledValue() : l.value
            let unit: String? = special ? nil : (l.weight > 0 ? Units.current.symbol : (l.reps == 1 ? "rep" : "reps"))
            let mine = daySets.filter { $0.lift.lowercased() == l.name.lowercased() && $0.dropOf == nil }
            let judged = mine.compactMap(\.matchedTarget)
            var row = HomeLiftLine(id: i, name: l.name, icon: BruutIcons.key(lift: l.name), detail: l.scheme,
                                  value: value, unit: unit, best: l.record)
            if !l.record, !judged.isEmpty {
                let met = judged.filter { $0 }.count
                row.full = met == judged.count ? "All sets" : "\(met) of \(judged.count) full"
                row.fullMet = met == judged.count
            }
            return row
        }
        let plates = c.plates.filter { c.cal.isDate($0.date, inSameDayAs: date) }
        let best = plates.max {
            let left = HomeGlance.isMainLift($0.lift)
            let right = HomeGlance.isMainLift($1.lift)
            return left == right ? $0.weight < $1.weight : right
        }
        var record: HomeCardRecord? = best.map {
            HomeCardRecord(id: $0.id, lift: $0.lift, set: $0.setText, before: $0.before, more: plates.count - 1)
        }
        if record == nil, let b = t?.best {
            // The record names a lift in the card's own list: the day's best
            // when it is there, else the lift the list marks as a record.
            let listed = lifts.isEmpty || lifts.contains { $0.name.lowercased() == b.lift.lowercased() }
            let marked = lifts.first(where: \.record).map { HomeRecordSet(lift: $0.name, weight: $0.weight, reps: $0.reps) }
            if let s = listed ? b : marked {
                record = HomeCardRecord(id: "demo-\(s.lift)", lift: s.lift, set: "\(s.weightText) \(s.repsText)", before: "", more: 0)
            }
        }
        let count = max(plates.count, t?.records.count ?? 0)
        var m = HomeCardModel(eyebrow: "Done · " + when, eyebrowColor: BruutColor.green, meta: metaParts.joined(separator: " · "),
                              title: (t?.name).flatMap { $0.isEmpty ? nil : HomeName.short($0) } ?? "Workout",
                              check: true, rows: rows, record: record, titleID: isToday ? "trainedBand" : "homeDay\(index)",
                              opens: .visit(date), done: true)
        if count == 1 { m.coachLead = "A record today." }
        if count > 1 { m.coachLead = "\(count) records today." }
        if !isToday, m.coachLead != nil { m.coachLead = count == 1 ? "A record this day." : "\(count) records this day." }
        return m
    }

    private static func restCard(_ c: HomeContext) -> HomeCardModel {
        var next: HomeCardNext? = nil
        var nextWords: (name: String, when: String)? = nil
        if let d = TrainDays.next(in: c.trainDays), let k = d.ahead, let w = c.workout(ahead: k) {
            let date = c.date(d.index)
            let eyebrow = "Next · " + date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            let first = w.items.first.map { item -> String in
                let wt = TrainBoardState.weight(item.lift, top: item.top)
                return item.lift.name + (wt.value == "–" || wt.value == "BW" ? "" : " " + wt.value)
            }
            next = HomeCardNext(eyebrow: eyebrow, name: word(w), detail: first ?? "", icon: BruutIcons.key(workout: w.name),
                                index: d.index < 7 ? d.index : nil)
            nextWords = (word(w), TrainTileRules.when(dayIndex: d.index, today: c.today))
        }
        let line = TrainTileRules.restLine(done: c.week.done, target: c.week.target, next: nextWords).string
        return HomeCardModel(eyebrow: c.dayText(c.today) + " · Rest", meta: "Today", title: "Rest day",
                             coachLead: line, next: next, key: .anyway, titleID: "restDayCard", opens: .nothing)
    }

    private static func comebackCard(_ c: HomeContext) -> HomeCardModel {
        let rows: [HomeLiftLine] = c.back.enumerated().map { i, lift in
            let wt = TrainBoardState.weight(lift, top: lift.today)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            return HomeLiftLine(id: i, name: lift.name, icon: BruutIcons.key(lift: lift.name),
                               detail: lift.target + (wt.unit == "EACH" ? " · each hand" : ""), value: wt.value, unit: unit)
        }
        let days = TrainingLog.daysSinceLast(now: c.now)
        return HomeCardModel(eyebrow: days.map { "Welcome back · \($0) days off" } ?? "Welcome back",
                             meta: "\(c.back.count) \(c.back.count == 1 ? "lift" : "lifts")", title: "Comeback",
                             coachLead: "Temporary targets. No progression today.", rows: rows,
                             key: .start(label: "Start Comeback", id: "startComeback"), titleID: "comebackCard")
    }
}
