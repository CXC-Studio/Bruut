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

/// The set that stands for a lift on one day: its heaviest, and the most
/// reps done at that weight (or asked, on a day to do).
nonisolated struct HomeTopSet: Equatable, Sendable {
    var weight: Int
    var reps: Int
    /// The other side of a one-side lift.
    var right: Int? = nil

    /// The reps that count: the weaker side's.
    var score: Int { min(reps, right ?? reps) }
    /// "5", or "10/9" for two sides that differ.
    var repsText: String { right.map { $0 == reps ? "\(reps)" : "\(reps)/\($0)" } ?? "\(reps)" }

    /// Heavier, or more reps at the same weight.
    func beats(_ other: HomeTopSet) -> Bool {
        weight == other.weight ? score > other.score : weight > other.weight
    }

    /// The best of a lift's sets, whichever order they were done in.
    static func best(_ sets: [HomeTopSet]) -> HomeTopSet? {
        sets.reduce(nil) { held, set in held.map { set.beats($0) ? set : $0 } ?? set }
    }
}

/// Today's top set against the last time the lift was done.
enum HomeLiftChange: Equatable {
    /// Nothing to compare: an assisted, band or bodyweight lift, or no
    /// weight on one of the two days.
    case none
    /// No earlier sets of this lift.
    case first
    case up
    /// More reps at the same weight.
    case reps
    case same
    /// The same weight for fewer reps (or a hold, whose reps are seconds):
    /// it held, and there is no gain to claim.
    case sameWeight
    case down

    /// `before` is last time's top set, nil with no earlier sets. `plain`
    /// is false for the lifts whose numbers don't read as heavier or
    /// lighter (`isPlain`); they have no first time either. `timed` is a
    /// hold.
    static func of(today: HomeTopSet, before: HomeTopSet?, plain: Bool, timed: Bool = false) -> HomeLiftChange {
        guard plain, today.weight > 0 else { return .none }
        guard let before else { return .first }
        guard before.weight > 0 else { return .none }
        if today.weight != before.weight { return today.weight > before.weight ? .up : .down }
        if today.score == before.score { return .same }
        return today.score > before.score && !timed ? .reps : .sameWeight
    }

    /// A lift whose weight is a weight: not body weight, a band's level or a
    /// machine's help.
    static func isPlain(_ kit: Equipment?) -> Bool {
        switch kit {
        case .assisted, .bodyweight, .band: false
        default: true
        }
    }

    /// Better than last time: the green chip.
    var wentUp: Bool { self == .up || self == .reps }
    /// The weight stayed: quieter than one that moved.
    var held: Bool { self == .same || self == .sameWeight }
    /// There was a last time, and the two can be set side by side.
    var compares: Bool { wentUp || held || self == .down }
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
    /// How much better than last time: "5", or "1 rep".
    var up: String? = nil
    /// How today's top set stands against last time.
    var change: HomeLiftChange = .none
    /// Last time's top weight as shown ("160") and its reps ("5"), when the
    /// two compare.
    var last: String? = nil
    var lastReps: String? = nil
    /// A record in this lift that day.
    var best = false
    /// The live lift's sets, done or not.
    var dots: [Bool] = []

    // Build 32, Home's rows.

    /// Every set of it done: the tick.
    var done = false
    /// The best a record beat: "225 × 5". Empty when unknown.
    var beat = ""
    /// A rest day's look at the next workout, in grey.
    var quiet = false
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

/// The day's Why, open in its sheet.
struct HomeWhy: Identifiable {
    let id = UUID()
    let lines: [HomeWhyLine]
}

/// The day's card.
struct HomeCardModel {
    enum Key {
        case none
        case start(label: String, id: String)
        case resume(rest: Date?)
        case anyway
        /// A day trained: "See workout" in grey, opening what the title opens.
        case see
        /// No program: "Start empty workout" in red.
        case empty
        /// Build 32, another day's card: the next program day, once today is
        /// settled, and a later one.
        case trainNow
        case program
    }

    var eyebrow: String
    var meta = ""
    var title: String
    var check = false
    /// The coach's sentence.
    var coachLead: String? = nil
    /// It asks for care (`ProgramEngine.warning`): it may take two lines.
    var coachWarns = false
    var why: [HomeWhyLine] = []
    var record: HomeCardRecord? = nil
    var next: HomeCardNext? = nil
    var key: Key = .none
    /// The title's accessibility identifier (kept from the old Home's hero).
    var titleID: String
    /// What a tap on the title opens.
    var opens: HomeCardOpen = .nothing
    /// The rows show a day trained: the values are what was lifted.
    var done = false

    // Build 27, Home's "First lift" card (round 3).

    /// The first lift, big; nil draws the coach's line and the rows.
    var first: HomeFirstLift? = nil
    /// The lifts after it, as icons.
    var then: [HomeThenLift] = []
    /// "Then", or "Next" while a workout runs.
    var thenLabel = "Then"
    /// No program: Pick a program, Your routines and Quick log.
    var free = false
    /// A workout under way since: the eyebrow's clock.
    var liveSince: Date? = nil
    var frozenTime: String? = nil
    var workingSet: HomeWorkingSet? = nil
    /// The card's own words where they differ from the title and the
    /// eyebrow: "Rest" for "Rest day".
    var homeEyebrow: String? = nil
    var homeTitle: String? = nil
    var homeMeta: String? = nil
    /// Today is a lighter week's.
    var lighterWeek = false

    /// Build 32: the day's lifts as the card lists them. Empty draws the
    /// older layout.
    var lifts: [HomeLiftLine] = []
    /// How many of them have their tick.
    var liftsDone: Int { lifts.filter(\.done).count }

    var hasCoach: Bool { coachLead != nil }
    /// "Train now": this day's workout can start today.
    var trainsNow: Bool { if case .trainNow = key { true } else { false } }
}

enum HomeCardOpen: Equatable {
    case nothing, workout, logger, calendar, visit(Date)
}

/// What the week's cards share within a pass, worked out the first time one
/// of them asks: seven cards stand side by side, and each would read the
/// whole log and run the program again.
final class HomePassMemo {
    /// Every lift's best set in each workout it was in, oldest first.
    fileprivate var visits: [String: [(date: Date, top: HomeTopSet)]]?
    fileprivate var ahead: [Int: TodayWorkout?] = [:]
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
    let done: HomeTrained?
    let workout: TodayWorkout
    let routine: SavedPlan?
    let back: [Lift]
    let trainDays: [TrainDay]
    let firstDone: Bool
    /// When the program you're on began, or was picked up again. Nil with
    /// no program, or one that keeps no start.
    var planStart: Date? = nil
    var memo = HomePassMemo()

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

    /// A day before the program's first day: the plan asked nothing of it,
    /// so it's never "not logged" and never the plan's rest day.
    func beforeStart(_ index: Int) -> Bool {
        guard let planStart else { return false }
        return HomeBuild.isBefore(date(index), start: planStart, calendar: cal)
    }

    /// The workout a day to come holds.
    func workout(ahead k: Int) -> TodayWorkout? {
        if k == 0 { return workout }
        if let known = memo.ahead[k] { return known }
        let next = TodayWorkout.ahead(k) ?? (workout.isProgramDay ? nil : workout)
        memo.ahead[k] = .some(next)
        return next
    }

    func trained(_ index: Int) -> Bool {
        index < week.days.count && week.days[index].kind == .trained
    }
}

enum HomeBuild {
    /// Whole days: the start's own day counts as the program's.
    nonisolated static func isBefore(_ day: Date, start: Date, calendar: Calendar) -> Bool {
        calendar.startOfDay(for: day) < calendar.startOfDay(for: start)
    }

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
            if c.trained(i) {
                look = .done
                icon = BruutIcons.key(workout: name(onDay: date, c, today: isToday, session: session))
                record = recordDays.contains(c.cal.startOfDay(for: date)) || (isToday && !(c.done?.records.isEmpty ?? true))
                state = record ? "trained, a record" : "trained"
            } else if isToday {
                // "today" is said once, before what it is.
                if c.state == .rest {
                    look = .rest
                    icon = "rest"
                    state = "rest day"
                } else {
                    look = .today
                    icon = BruutIcons.key(workout: session.isActive ? session.title : c.workout.name)
                    state = session.isActive ? "under way" : ""
                }
            } else if i < c.today {
                if c.beforeStart(i) {
                    look = .none
                    icon = "rest"
                    state = "no workout"
                } else if c.planned(i) {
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
                              ahead: ahead, spoken: ["\(full[i]) \(number)", isToday ? "today" : "", state]
                                  .filter { !$0.isEmpty }.joined(separator: ", "))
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
            if c.beforeStart(index) {
                return HomeCardModel(eyebrow: eyebrow, title: "No workout", titleID: "homeDay\(index)")
            }
            if c.planned(index) {
                // No date beside it: the week strip says which day it is.
                return HomeCardModel(eyebrow: "", title: "Not logged", coachLead: "No workout saved this day.",
                                     titleID: "homeDay\(index)", opens: .calendar)
            }
            return c.plan == nil ? HomeCardModel(eyebrow: eyebrow, title: "No workout", titleID: "homeDay\(index)")
                : restCard(on: index, c)
        }
        if let k = c.trainDays.first(where: { $0.index == index })?.ahead, let w = c.workout(ahead: k) {
            // The quiet line has the lifts and the minutes, no date: the
            // week strip says which day it is.
            var m = planCard(w, c, on: index, eyebrow: c.dayText(index) + (w.deload ? " · Lighter week" : ""))
            m.titleID = "homeDay\(index)"
            m.key = .none
            m.opens = .nothing
            return m
        }
        return c.plan == nil ? HomeCardModel(eyebrow: c.dayText(index), title: "Nothing planned", titleID: "homeDay\(index)")
            : restCard(on: index, c)
    }

    private static func today(_ c: HomeContext, session: WorkoutSession) -> HomeCardModel {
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
            var m = planCard(c.workout, c, on: c.today, eyebrow: "Today · Workout 1")
            m.key = .start(label: "Start \(word(c.workout))", id: "dayOneStart")
            m.titleID = "todayHero"
            // No last time yet: start light, and how to pick the weight.
            m.homeEyebrow = "Your first workout"
            if var first = m.first {
                first.note = .startLight
                first.detail += " · pick a weight you could lift 15 times"
                first.value = ""
                first.unit = nil
                m.first = first
            }
            // No weights yet, and every lift is a first, so no row says it.
            m.lifts = m.lifts.map { l in
                var l = l
                l.value = ""
                l.unit = nil
                l.up = nil
                l.change = .none
                l.last = nil
                l.lastReps = nil
                return l
            }
            // The coach's line says to start light, the first row how.
            if !m.lifts.isEmpty {
                m.lifts[0].detail = HomeCoachWords.firstPick
                m.coachLead = HomeCoachWords.firstWorkout
                m.coachWarns = false
            }
            m.why = []
            return m
        case .plan(let deload):
            var eyebrow: String
            if let routine = c.routine {
                eyebrow = TrainKit.last(routine.name, logs: c.logs).map { "Today · Last done " + TrainKit.date($0) } ?? "Today · Routine"
            } else {
                eyebrow = "Today · Workout \(c.logs.count + 1)"
            }
            if deload { eyebrow = "Today · Lighter week" }
            var m = planCard(c.workout, c, on: c.today, eyebrow: eyebrow)
            m.lighterWeek = deload
            m.key = .start(label: "Start \(word(c.workout))", id: "startWorkout")
            m.titleID = deload ? "homeDeload" : "todayHero"
            return m
        }
    }

    /// "Pull" for "Pull · deadlift", Workout for the unnamed plan.
    static func word(_ w: TodayWorkout) -> String {
        w.name == TodayPlan.defaultName || w.name.isEmpty ? "Workout" : HomeName.short(w.name)
    }

    /// A workout to do: its lifts on the weights Start opens them on, each
    /// against the last time before the day it is `on`.
    private static func planCard(_ w: TodayWorkout, _ c: HomeContext, on index: Int, eyebrow: String) -> HomeCardModel {
        var meta = "\(w.items.count) \(w.items.count == 1 ? "lift" : "lifts")"
        if let m = TrainPace.estimate(w) { meta += " · about \(m) min" }
        if w.items.isEmpty { meta = "" }
        let last = lastTops(c, before: c.date(index))
        var rows: [HomeLiftLine] = []
        var lifts: [HomeLiftLine] = []
        var why: [HomeWhyLine] = []
        var warning: String? = nil
        for (i, item) in w.items.enumerated() {
            let wt = TrainBoardState.weight(item.lift, top: item.top)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            var row = HomeLiftLine(id: i, name: item.lift.name, icon: BruutIcons.key(lift: item.lift.name),
                                  detail: item.lift.eachHand(item.scheme, top: item.top), value: wt.value, unit: unit)
            let before = last[item.lift.name.lowercased()]
            row = compared(row, today: asked(item), before: before, kit: item.lift.equipment, name: item.lift.name,
                           fresh: last.isEmpty) { TrainBoardState.weight(item.lift, top: $0).value }
            rows.append(row)
            let shown = homeLine(row, lift: item.lift, top: item.top,
                                 hold: (sets: item.sets.count, seconds: item.topRow?.reps ?? item.lift.reps))
            lifts.append(shown)
            let prescribed = w.open?.slots.first { $0.slot == ProgramEngine.slotIndex(item.lift.id) }
            let line = prescribed.flatMap { ProgramEngine.coachingLine($0) }
            if warning == nil, let prescribed { warning = ProgramEngine.warning(prescribed, lighterWeek: w.deload) }
            let target = shown.detail + (shown.value.isEmpty || shown.value == "–" ? ""
                : " · " + shown.value + (shown.unit.map { " " + $0 } ?? ""))
            let reason = line ?? whyWords(shown.change, up: shown.up, known: before != nil)
            why.append(HomeWhyLine(id: i, lift: item.lift.name, target: target, reason: reason))
        }
        var m = HomeCardModel(eyebrow: eyebrow, meta: meta, title: word(w), why: why,
                              titleID: "todayHero", opens: .workout)
        if let line = HomeCoachWords.line(lifts, warning: warning, lighterWeek: w.deload) {
            m.coachLead = line.words
            m.coachWarns = line.warns
        }
        if w.items.isEmpty { m.coachLead = "No lifts planned. Add them as you go." }
        (m.first, m.then) = firstLift(w, rows: rows, label: "First up")
        m.lifts = lifts
        m.homeMeta = HomeLineupWords.planMeta(lifts: w.items.count, minutes: TrainPace.estimate(w))
        return m
    }

    /// A row as Home draws it: a band by its level, which is no weight to
    /// compare, and a planned hold in seconds.
    static func homeLine(_ row: HomeLiftLine, lift: Lift, top: Int, hold: (sets: Int, seconds: Int)? = nil) -> HomeLiftLine {
        var out = row
        if lift.equipment == .band {
            out.detail += " · " + BandLevel.text(top)
            out.value = ""
            out.unit = nil
            out.up = nil
            out.change = .none
            out.last = nil
            out.lastReps = nil
        } else if lift.isTimedHold, let hold {
            out.detail = HomeLineupWords.holdScheme(sets: hold.sets, seconds: max(hold.seconds, 1))
        }
        return out
    }

    /// What a workout asks of a lift: its heaviest weight, and the most reps
    /// at it. Sets tied at the top (8, 8, 7) stand for their best, as last
    /// time's do; an all-out set ("5+") counts the reps it asks for.
    static func asked(_ item: TodayWorkout.Item) -> HomeTopSet {
        HomeTopSet.best(item.sets.map { HomeTopSet(weight: $0.weight, reps: $0.reps) })
            ?? HomeTopSet(weight: 0, reps: item.lift.reps)
    }

    /// A row with how its top set stands against `before`, the last time's.
    /// `fresh` is a log with nothing earlier in it: every lift is a first,
    /// so no row says "first time". `shown` writes last time's weight.
    static func compared(_ row: HomeLiftLine, today: HomeTopSet, before: HomeTopSet?, kit: Equipment?, name: String,
                         fresh: Bool = false, shown: (Int) -> String) -> HomeLiftLine {
        var out = row
        out.change = HomeLiftChange.of(today: today, before: before, plain: HomeLiftChange.isPlain(kit),
                                       timed: FullBodyRules.timedLifts.contains(name))
        if fresh, out.change == .first { out.change = .none }
        guard let before, out.change.compares else { return out }
        out.last = shown(before.weight)
        out.lastReps = before.repsText
        switch out.change {
        case .up: out.up = Units.gap(today.weight, before.weight)
        case .reps:
            // The app's own words for a rep gain, without their plus.
            let now = LiftSeries.SetLine(weight: today.weight, reps: today.score)
            let then = LiftSeries.SetLine(weight: before.weight, reps: before.score)
            if case .up(let words) = LiftSeries.compare(now, to: then, rule: .load, unit: Units.current.symbol) {
                out.up = String(words.drop { $0 == "+" })
            }
        default: break
        }
        return out
    }

    /// Why, for a lift the engine says nothing about: how its top set stands
    /// against the last time. `known` is a lift with earlier sets.
    static func whyWords(_ change: HomeLiftChange, up: String?, known: Bool) -> String {
        switch change {
        case .up: return "Up \(up ?? "") \(Units.current.symbol) from last time."
        case .reps: return "Up \(up ?? "") from last time, at the same weight."
        case .same, .sameWeight: return "Same weight as last time."
        case .down: return "Lighter than last time."
        case .first: return "No earlier sets of this lift."
        // Body weight, a band, help from a machine.
        case .none: return known ? "No weight to compare with last time." : "No earlier sets of this lift."
        }
    }

    /// The first lift's block and the "Then" icons from a workout's items
    /// and the rows built from them.
    static func firstLift(_ w: TodayWorkout, rows: [HomeLiftLine], label: String) -> (HomeFirstLift?, [HomeThenLift]) {
        guard let item = w.items.first, let row = rows.first else { return (nil, []) }
        let kit = HomeLiftKit.of(equipment: item.lift.equipment, pounds: item.top, bar: LiftBars.bar(for: item.lift), icon: row.icon)
        let first = HomeFirstLift(label: label, note: (row.change == .up ? row.up : nil).map { HomeFirstLift.Note.up(HomeUpWords.line($0, unit: Units.current.symbol)) } ?? HomeFirstLift.Note.none,
                                  kit: kit, name: row.name, detail: row.detail,
                                  value: row.value == "–" ? "" : row.value, unit: row.value == "–" ? nil : row.unit)
        return (first, rows.dropFirst().map { HomeThenLift(id: $0.id, name: $0.name, icon: $0.icon) })
    }

    /// Each lift's best set (the most reps at its heaviest weight) in the
    /// last workout before `day`, by name. A day to come reads today's
    /// workout too, once it is saved.
    static func lastTops(_ c: HomeContext, before day: Date) -> [String: HomeTopSet] {
        let start = c.cal.startOfDay(for: day)
        return visits(c).compactMapValues { $0.last { $0.date < start }?.top }
    }

    /// Every lift's best set in each of its workouts, read from the log once
    /// a pass.
    private static func visits(_ c: HomeContext) -> [String: [(date: Date, top: HomeTopSet)]] {
        if let known = c.memo.visits { return known }
        var best: [String: [Date: HomeTopSet]] = [:]
        for s in c.sets where s.dropOf == nil {
            let set = HomeTopSet(weight: s.weight, reps: s.reps, right: s.repsRight)
            let key = s.lift.lowercased()
            if let seen = best[key]?[s.date], !set.beats(seen) { continue }
            best[key, default: [:]][s.date] = set
        }
        let out = best.mapValues { days in days.map { (date: $0.key, top: $0.value) }.sorted { $0.date < $1.date } }
        c.memo.visits = out
        return out
    }

    private static func live(_ c: HomeContext, session: WorkoutSession) -> HomeCardModel {
        let started = session.startedAt
        var eyebrow = "Live"
        if let started { eyebrow += " · started " + started.formatted(date: .omitted, time: .shortened) }
        var meta = "\(session.lifts.count) \(session.lifts.count == 1 ? "lift" : "lifts")"
        if started != nil {
            let minutes = Int(session.elapsed(at: c.now) / 60)
            meta += " · \(minutes) min in"
        }
        let upcoming = session.upNext
        let current = upcoming?.lift.id
        var lifts: [HomeLiftLine] = []
        let rows: [HomeLiftLine] = session.lifts.enumerated().map { i, lift in
            let entries = session.sets[lift.id] ?? []
            let doneCount = entries.filter(\.done).count
            let top = upcoming?.liftIndex == i ? (upcoming?.row.weight ?? lift.today)
                : entries.first(where: { !$0.done })?.weight ?? entries.map(\.weight).max() ?? lift.today
            let wt = TrainBoardState.weight(lift, top: top)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            var row = HomeLiftLine(id: i, name: lift.name, icon: BruutIcons.key(lift: lift.name),
                                  detail: lift.target, value: wt.value, unit: unit)
            if lift.id == current, !entries.isEmpty {
                let next = (upcoming?.set ?? 0) + 1
                row.detail = "Set \(next) of \(entries.count) · \(doneCount) done"
                row.bright = true
                row.dots = entries.map(\.done)
            } else if !entries.isEmpty, doneCount == entries.count {
                row.detail = "\(doneCount) of \(entries.count) sets done"
            } else if !entries.isEmpty {
                row.detail = "\(entries.count) × \(entries.first?.reps ?? lift.reps)" + (doneCount > 0 ? " · \(doneCount) done" : "")
            }
            row.detail = lift.eachHand(row.detail, top: top)
            // Home's rows: a tick on the lifts done, dots on the one under way.
            var shown = homeLine(row, lift: lift, top: top)
            shown.done = !entries.isEmpty && doneCount == entries.count
            lifts.append(shown)
            return row
        }
        let title = session.title == TodayPlan.defaultName ? "Workout" : HomeName.short(session.title)
        // Build 29: the rest pill beside the nav keeps the time; Resume
        // stays one word.
        var m = HomeCardModel(eyebrow: eyebrow, meta: meta, title: title,
                              key: .resume(rest: nil), titleID: "todayHero", opens: .logger)
        // Home: the lift you're on, big, then the lifts still to do.
        m.liveSince = session.clockStart
        m.frozenTime = session.isPaused ? session.elapsed().clock : nil
        m.homeEyebrow = "Live"
        m.homeMeta = "\(session.setsDone) of \(session.setsTotal) sets · \(Units.total(session.volume)) \(Units.current.symbol) lifted"
        m.thenLabel = "Next"
        if let upcoming {
            let at = upcoming.liftIndex
            let lift = upcoming.lift
            let entries = session.sets[lift.id] ?? []
            let open = upcoming.set
            let reps = upcoming.row.reps
            let shownWeight = upcoming.row.weight
            m.workingSet = HomeWorkingSet(lift: lift, weight: shownWeight, reps: reps,
                                          ordinal: open + 1, count: entries.count)
            let wt = TrainBoardState.weight(lift, top: shownWeight)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            m.first = HomeFirstLift(label: "Now", note: entries.isEmpty ? .none : .plain("Set \(min(open + 1, entries.count)) of \(entries.count)"),
                                    kit: HomeLiftKit.of(equipment: lift.equipment, pounds: shownWeight, bar: LiftBars.bar(for: lift),
                                                    icon: BruutIcons.key(lift: lift.name)),
                                    name: lift.name, detail: lift.isTimedHold ? "\(reps) sec" : lift.eachHand("\(reps) reps", top: shownWeight),
                                    value: wt.value == "–" ? "" : wt.value, unit: wt.value == "–" ? nil : unit)
            m.then = rows.enumerated().compactMap { (i: Int, row: HomeLiftLine) -> HomeThenLift? in
                guard i != at, !session.skipped.contains(session.lifts[i].id) else { return nil }
                let e = session.sets[session.lifts[i].id] ?? []
                if !e.isEmpty, e.allSatisfy(\.done) { return nil }
                return HomeThenLift(id: row.id, name: row.name, icon: row.icon)
            }
        }
        m.lifts = lifts
        // End workout, not saved yet: nothing left to resume. The card stays,
        // and its key opens the page that saves or discards the sets. A
        // workout with one exercise ended goes on, so it keeps Resume.
        if session.pausedForSafety {
            m.key = .see
            m.liveSince = nil
        }
        return m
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
            return HomeLiftLine(id: i, name: l.name, icon: BruutIcons.key(lift: l.name),
                                  // "each hand" as on the day before it was done.
                                  detail: LiftKit.lift(named: l.name)?.eachHand(l.scheme, top: l.weight) ?? l.scheme,
                                  value: value, unit: unit, best: l.record)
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
        var m = HomeCardModel(eyebrow: "Done · " + when, meta: metaParts.joined(separator: " · "),
                              title: (t?.name).flatMap { $0.isEmpty ? nil : HomeName.short($0) } ?? "Workout",
                              check: true, record: record, titleID: isToday ? "trainedBand" : "homeDay\(index)",
                              opens: .visit(date), done: true)
        m.key = .see
        // Home: the best set, big; the gold medal only for a record.
        let recordLift = record?.lift.lowercased()
        if let best = lifts.first(where: { $0.name.lowercased() == recordLift }) ?? lifts.first(where: \.record)
            ?? lifts.max(by: { $0.weight < $1.weight }) {
            let kit = Equipment(kit: best.equipment ?? "")
            let special = best.equipment == Equipment.assisted.rawValue || best.equipment == Equipment.weighted.rawValue
            let value = special ? best.labeledValue() : best.value
            let unit: String? = special ? nil : (best.weight > 0 ? Units.current.symbol : (best.reps == 1 ? "rep" : "reps"))
            let isRecord = best.record || best.name.lowercased() == recordLift
            m.first = HomeFirstLift(label: "Best set", note: isRecord ? .record : .none,
                                    kit: HomeLiftKit.of(equipment: kit, pounds: best.weight, bar: LiftBars.usual(id: ""),
                                                    icon: BruutIcons.key(lift: best.name)),
                                    name: best.name,
                                    detail: (best.weight > 0 ? "\(best.reps) \(best.reps == 1 ? "rep" : "reps")" : best.scheme)
                                        + (kit == .dumbbell ? " · each hand" : ""),
                                    value: best.weight > 0 ? value : "", unit: best.weight > 0 ? unit : nil)
        }
        // Home's rows: a tick on every lift, its weight against the workout
        // before, and on a record what it beat.
        let earlier = lastTops(c, before: date)
        m.lifts = zip(rows, lifts).map { row, l in
            var line = doneLine(row, l, before: earlier[l.name.lowercased()], fresh: earlier.isEmpty)
            let plate = plates.first { $0.lift.lowercased() == l.name.lowercased() }
            line.best = l.record || plate != nil || l.name.lowercased() == recordLift
            line.beat = plate?.before ?? ""
            return line
        }
        m.homeMeta = (t?.minutes).flatMap { $0 > 0 ? "\($0) min" : nil } ?? (isToday ? "" : c.dayText(index))
        if count == 1 { m.coachLead = "A record today." }
        if count > 1 { m.coachLead = "\(count) records today." }
        if !isToday, m.coachLead != nil { m.coachLead = count == 1 ? "A record this day." : "\(count) records this day." }
        return m
    }

    /// A lift done, as Home's row says it: ticked, its weight and unit apart
    /// ("40" and "assist"), and how it stands against `before`, the best set
    /// of the workout before. `fresh`: there was none.
    static func doneLine(_ row: HomeLiftLine, _ l: TrainDoneLift, before: HomeTopSet?, fresh: Bool = false) -> HomeLiftLine {
        let kit = l.equipment.flatMap(Equipment.init(rawValue:)) ?? LiftKit.lift(named: l.name)?.equipment
        var out = row
        out.done = true
        guard l.weight > 0 else {
            if FullBodyRules.timedLifts.contains(l.name) { out.unit = "sec" }
            out.change = .none
            return out
        }
        let plus = kit == .weighted ? "+" : ""
        out.value = plus + Units.number(l.weight)
        out.unit = kit == .assisted ? "assist" : Units.current.symbol
        if kit == .band {
            out.detail += " · " + BandLevel.text(l.weight)
            out.value = ""
            out.unit = nil
        }
        return compared(out, today: HomeTopSet(weight: l.weight, reps: l.reps, right: l.repsRight), before: before,
                        kit: kit, name: l.name, fresh: fresh) { plus + Units.number($0) }
    }

    /// What is next after a rest day in the week: today's own workout while
    /// it is still to do and the day is behind it, else the program's next
    /// day after both.
    static func next(after index: Int, _ c: HomeContext) -> (index: Int, workout: TodayWorkout)? {
        if index < c.today, case .plan = c.state { return (c.today, c.workout) }
        guard let d = c.trainDays.first(where: { $0.isPlanned && $0.index > index }), let k = d.ahead,
              let w = c.workout(ahead: k) else { return nil }
        return (d.index, w)
    }

    /// "tomorrow", "today", or the day's name, for the quiet line.
    private static func whenWords(_ index: Int, _ c: HomeContext) -> String {
        if index == c.today { return "today" }
        return index - c.today == 1 ? "tomorrow" : c.date(index).formatted(.dateTime.weekday(.wide))
    }

    /// The next workout on a rest day's card: its first lifts, in grey, and
    /// "Pull tomorrow · 29 min" beside the title. Returns that workout's own
    /// card.
    @discardableResult
    private static func showNext(_ w: TodayWorkout, on index: Int, _ c: HomeContext, in m: inout HomeCardModel) -> HomeCardModel {
        let plan = planCard(w, c, on: index, eyebrow: "")
        m.lifts = plan.lifts.prefix(HomeLiftFold.restRows).map {
            var l = $0
            l.quiet = true
            return l
        }
        m.homeMeta = HomeLineupWords.restMeta(name: word(w), when: whenWords(index, c), minutes: TrainPace.estimate(w))
        return plan
    }

    /// A rest day of the week that isn't today: what is next, and nothing to
    /// press.
    private static func restCard(on index: Int, _ c: HomeContext) -> HomeCardModel {
        var m = HomeCardModel(eyebrow: c.dayText(index) + " · Rest", title: "Rest day", titleID: "homeDay\(index)")
        m.homeTitle = "Rest"
        m.homeMeta = c.dayText(index)
        if let next = next(after: index, c) { showNext(next.workout, on: next.index, c, in: &m) }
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
        var m = HomeCardModel(eyebrow: c.dayText(c.today) + " · Rest", meta: "Today", title: "Rest day",
                              coachLead: line, next: next, key: .anyway, titleID: "restDayCard", opens: .nothing)
        // Home: "Rest", and the next workout's first lift.
        m.homeEyebrow = "Rest day"
        m.homeTitle = "Rest"
        // Each fact once: what is next is on the card, and the week's count
        // is in This week under it.
        if let d = TrainDays.next(in: c.trainDays), let k = d.ahead, let w = c.workout(ahead: k) {
            if var first = showNext(w, on: d.index, c, in: &m).first {
                let day = c.date(d.index).formatted(.dateTime.weekday(.wide))
                first.label = d.index - c.today == 1 ? "Next up · Tomorrow" : "Next up · " + day
                first.note = TrainPace.estimate(w).map { HomeFirstLift.Note.plain("\($0) min") } ?? HomeFirstLift.Note.none
                first.detail = word(w) + " · " + first.detail
                m.first = first
            }
        }
        return m
    }

    /// Home's today with no program and no routine to suggest: a free day.
    static func isFreeDay(_ c: HomeContext) -> Bool {
        guard case .plan(let deload) = c.state, !deload else { return false }
        return c.routine == nil && c.plan == nil && !c.workout.isProgramDay && c.workout.program == nil
    }

    /// No program picked: a free day, with the ways in and an empty workout.
    static func freeCard() -> HomeCardModel {
        var m = HomeCardModel(eyebrow: "Today", meta: "No program", title: "Free day", key: .empty,
                              titleID: "todayHero", opens: .nothing)
        m.free = true
        return m
    }

    private static func comebackCard(_ c: HomeContext) -> HomeCardModel {
        let rows: [HomeLiftLine] = c.back.enumerated().map { i, lift in
            let wt = TrainBoardState.weight(lift, top: lift.today)
            let unit: String? = wt.unit == nil ? nil : (wt.unit == "ASSIST" ? "assist" : Units.current.symbol)
            return HomeLiftLine(id: i, name: lift.name, icon: BruutIcons.key(lift: lift.name),
                               detail: lift.eachHand(lift.target, top: lift.today), value: wt.value, unit: unit)
        }
        let days = TrainingLog.daysSinceLast(now: c.now)
        var m = HomeCardModel(eyebrow: days.map { "Welcome back · \($0) days off" } ?? "Welcome back",
                              meta: "\(c.back.count) \(c.back.count == 1 ? "lift" : "lifts")", title: "Comeback",
                              coachLead: "Temporary targets. No progression today.",
                              key: .start(label: "Start Comeback", id: "startComeback"), titleID: "comebackCard")
        m.coachWarns = true
        if let lift = c.back.first, let row = rows.first {
            m.first = HomeFirstLift(label: "First up", note: .plain("Temporary targets"),
                                    kit: HomeLiftKit.of(equipment: lift.equipment, pounds: lift.today, bar: LiftBars.bar(for: lift), icon: row.icon),
                                    name: row.name, detail: row.detail, value: row.value == "–" ? "" : row.value,
                                    unit: row.value == "–" ? nil : row.unit)
            m.then = rows.dropFirst().map { HomeThenLift(id: $0.id, name: $0.name, icon: $0.icon) }
        }
        // The comeback's lifts on their temporary targets, against the last
        // time as on any day.
        let last = lastTops(c, before: c.date(c.today))
        m.lifts = zip(rows, c.back).map { row, lift in
            let against = compared(row, today: HomeTopSet(weight: lift.today, reps: lift.reps),
                                   before: last[lift.name.lowercased()], kit: lift.equipment, name: lift.name,
                                   fresh: last.isEmpty) { TrainBoardState.weight(lift, top: $0).value }
            return homeLine(against, lift: lift, top: lift.today, hold: (sets: lift.sets, seconds: lift.reps))
        }
        m.homeMeta = days.map { "\($0) days off" } ?? "Temporary targets"
        return m
    }
}
