import Foundation
import Observation
import SwiftUI
import WidgetKit

/// Keeps the heatmap, water, Today's Workout and State widgets in step
/// with the app, takes in glasses logged from a widget or control, and
/// logs water for the Log Water intent. Watches the workout session and
/// WaterStore through Observation, so neither needs a hook of its own.
enum HomeWidgets {
    private static var generation = UUID()
    static func disconnect() {
        generation = UUID()
        session = nil
        WaterIntake.handler = nil
        WaterIntake.removeHandler = nil
    }
    /// The app's one workout session, for today's plan.
    private static weak var session: WorkoutSession?

    /// Once, when the app's views are up.
    static func connect(_ session: WorkoutSession) {
        guard ExternalAccess.featuresOn, Self.session !== session else { return }
        generation = UUID()
        Self.session = session
        // From now on a "+ glass" run in the app goes straight into the store.
        WaterIntake.handler = {
            guard TrainingMode.featuresOn else { return }
            WaterStore.shared.addQuick()
            publishWater()
        }
        WaterIntake.removeHandler = {
            guard TrainingMode.featuresOn else { return }
            _ = WaterStore.shared.removeQuick()
            publishWater()
        }
        refresh()
        watchWorkouts(session)
        watchWater()
        watchSteps()
        loadUsualDayForWidgets()
    }

    /// Takes in waiting glasses and rewrites both snapshots where they
    /// changed. For launch, coming back and going to the background.
    static func refresh(session: WorkoutSession? = nil) {
        guard ExternalAccess.featuresOn else { return }
        drainWaterInbox()
        publishWater()
        publishSteps()
        if let current = session ?? Self.session { publishTraining(current) }
    }

    // Every export uses the same read of the two stores. Do not publish
    // inside the retry closure. Another writer can invalidate its result.
    private struct Training {
        let plan: TodayWorkout
        let logs: [WorkoutLog]
        let sets: [LoggedSet]
        let summary: TrainingLog.Summary
    }

    static func publishTraining(_ session: WorkoutSession, now: Date = .now) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        let captured: [Training] = LiftHistory.withSnapshot {
            let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
            let allowed = Set(logs.map(\.date))
            let sets = LiftHistory.committedSets(now: now).filter { allowed.contains($0.date) }
            return [Training(plan: session.today, logs: logs, sets: sets,
                             summary: TrainingLog.summary(verifiedLogs: logs, now: now))]
        }
        guard ExternalAccess.featuresOn else { return }
        guard let read = captured.first, !session.isActive || session.startedAt != nil else {
            // A torn read or an incomplete session. Keep the history, withdraw only untrustworthy previews.
            for key in [WidgetSnapshot.key, TodaySnapshot.key, ProgressSnapshot.key, HeatmapSnapshot.key] {
                AppGroupStore.defaults?.removeObject(forKey: key)
            }
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        publishHeatmap(read.logs, now: now)
        publishProgress(read, now: now)
        publishToday(session, read: read, now: now)
        let weeks = weeksAhead(now: now) { TrainingLog.summary(verifiedLogs: read.logs, now: $0) }
        WidgetSync.publishSummary(session, plan: read.plan, streak: read.summary, weeks: weeks, now: now)
    }

    /// The streak and the target of each week after this one if nothing more
    /// is logged, by the log's own rule (its freezes included), up to the
    /// week the streak has ended.
    static func weeksAhead(now: Date, summary: (Date) -> TrainingLog.Summary) -> [WidgetSnapshot.WeekAhead] {
        let cal = TrainingLog.calendar
        guard let this = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        var out: [WidgetSnapshot.WeekAhead] = []
        // The freezes run out well before this.
        for n in 1...(TrainingLog.maxFreezes + 4) {
            guard let start = cal.date(byAdding: .day, value: 7 * n, to: this) else { break }
            let then = summary(start)
            out.append(.init(start: start, streak: then.streak,
                             week: Array(repeating: false, count: max(1, then.current?.target ?? TrainingLog.target))))
            if then.streak == 0 { break }
        }
        return out
    }

    /// Today and the six days after it, a rest day where Home will say Rest
    /// if nothing more is logged: the program plans no workout, the week
    /// reaches its days without one, and you haven't been away long enough
    /// for Comeback. With no program, or before the first workout, no day is.
    static func planDays(now: Date, trained: [Date], plan: [Character]?, calendar cal: Calendar = TrainingLog.calendar)
        -> [TodaySnapshot.PlanDay] {
        let today = cal.startOfDay(for: now)
        let last = trained.filter { $0 <= now }.max()
        return (0..<TodaySnapshot.daysSaved).compactMap { i in
            guard let next = cal.date(byAdding: .day, value: i, to: today) else { return nil }
            let day = cal.startOfDay(for: next)
            guard let plan, let last, let start = cal.dateInterval(of: .weekOfYear, for: day)?.start else {
                return .init(day: day, rest: false)
            }
            let done = Set(trained.filter { $0 >= start && $0 <= now }.map { HomeWeek.dayIndex($0, calendar: cal) })
            let week = HomeWeek.make(trained: done, plan: plan, today: HomeWeek.dayIndex(day, calendar: cal),
                                     target: ProgramRun.trainingDays(in: plan))
            let away = cal.dateComponents([.day], from: cal.startOfDay(for: last), to: day).day ?? 0
            return .init(day: day, rest: week.restsToday && away < TrainingLog.returnDays)
        }
    }

    // MARK: Heatmap

    /// The workout log as the heatmap widget draws it.
    private static func publishHeatmap(_ logs: [WorkoutLog], now: Date) {
        // UI tests run on a demo log: never put it on a Home Screen.
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        let list = logs.map {
            HeatmapSnapshot.Workout(date: $0.date, volume: $0.volume, hasRecord: !$0.records.isEmpty)
        }
        let snapshot = HeatmapSnapshot.make(list, calendar: TrainingLog.calendar, now: now)
        // WidgetKit rations reloads: only ask when the grid changed.
        guard snapshot != HeatmapSnapshot.load() else { return }
        snapshot.save()
        WidgetCenter.shared.reloadTimelines(ofKind: HeatmapSnapshot.widgetKind)
    }

    /// A finished workout lands in the log before the Done screen shows,
    /// so the heatmap is rewritten whenever that screen opens or closes.
    private static func watchWorkouts(_ session: WorkoutSession) {
        withObservationTracking {
            _ = session.showsDone
            _ = session.isActive
            _ = session.hasStoppedWork
            _ = session.pausedForSafety
        } onChange: { [weak session] in
            Task { @MainActor in
                guard let session, Self.session === session, ExternalAccess.featuresOn else { return }
                publishTraining(session)
                watchWorkouts(session)
            }
        }
    }

    // MARK: Today

    /// Today's plan, and whether today was trained, set a record, is a
    /// recommended rest day or a deload week, for Today's Workout and State.
    private static func publishToday(_ session: WorkoutSession, read: Training, now: Date) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        let cal = TrainingLog.calendar
        let day = cal.startOfDay(for: now)
        // The app's one source for today's workout (what Home's board and
        // Start show); a workout under way shows its own lifts.
        let today = read.plan
        let lifts: [TodaySnapshot.PlanLift] = session.isActive
            ? session.lifts.map { activeLift($0, entries: session.sets[$0.id] ?? []) }
            : compactPlan(today.items)
        let snapshot = TodaySnapshot(activeStart: session.isActive ? session.startedAt : nil,
                                     day: day, name: session.isActive ? session.title : today.title,
                                     programWeek: today.week.map { $0 + 1 } ?? 0,
                                     deload: today.deload,
                                     lifts: lifts, trained: trainedToday(day, calendar: cal, read: read),
                                     record: recordToday(day, calendar: cal, read: read),
                                     restDay: false,
                                     days: planDays(now: now, trained: read.logs.map(\.date),
                                                    plan: ProgramRun.activeWeek(TodayWorkout.chosenProgram?.name ?? "")))
        // WidgetKit rations reloads: only ask when something shown changed.
        guard snapshot != TodaySnapshot.stored() else { return }
        snapshot.save()
        // Today, State, and the widgets that show the plan when no workout is under way.
        for kind in [TodaySnapshot.todayKind, TodaySnapshot.stateKind, SessionSnapshot.widgetKind, "next-up", "week-lock"] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    /// Show a repeated load only for a uniform request. A compact row
    /// cannot describe a top set plus back-offs or a left/right split.
    static func compactPlan(_ items: [TodayWorkout.Item]) -> [TodaySnapshot.PlanLift] {
        // Compact previews do not carry decision history. Keep names, roles and
        // set counts, with the actual load and review reason together in Bruut.
        zip(planLifts(items), items).map { preview, item in
            var brief = preview
            if item.lift.equipment.hasWeight {
                brief.top = "Check"
                brief.reviewInApp = true
            }
            return brief
        }
    }

    static func planLifts(_ items: [TodayWorkout.Item]) -> [TodaySnapshot.PlanLift] {
        items.map { item in
            let rows = item.sets
            let uniform = rows.first.map { first in
                !first.allOut && rows.allSatisfy { $0.weight == first.weight && $0.reps == first.reps && !$0.allOut }
            } ?? false
            var result = planLift(item.lift, count: rows.count, reps: rows.first?.reps ?? 0,
                                  weight: rows.first?.weight ?? 0, uniform: uniform)
            // A short widget cannot confirm the original machine or a reviewed load.
            if StationBook.requires(item.lift.kit) {
                result.top = "Check"
                result.reviewInApp = true
            }
            return result
        }
    }

    static func activeLift(_ lift: Lift, entries: [SetEntry]) -> TodaySnapshot.PlanLift {
        let first = entries.first
        let uniform = first.map { base in
            entries.allSatisfy {
                $0.weight == base.weight && $0.reps == base.reps &&
                ($0.repsRight ?? $0.reps) == base.reps && $0.enteredLoad == base.enteredLoad
            }
        } ?? false
        var result = planLift(lift, count: entries.count, reps: first?.reps ?? 0,
                              weight: first?.weight ?? 0, uniform: uniform, entered: first?.enteredLoad)
        if uniform { result.top = "Entry" }
        result.reviewInApp = true
        return result
    }

    private static func planLift(_ lift: Lift, count: Int, reps: Int, weight: Int, uniform: Bool,
                                 entered: EnteredLoad? = nil) -> TodaySnapshot.PlanLift {
        let top: String
        if !uniform { top = count == 0 ? "–" : "Varies" }
        else if !lift.equipment.hasWeight { top = "BW" }
        else if weight <= 0 && entered == nil { top = lift.equipment == .weighted ? "BW" : "–" }
        else {
            let prefix = lift.equipment == .weighted ? "+" : lift.equipment == .assisted ? "−" : ""
            let amount = entered.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(weight)
            top = prefix + amount
        }
        return TodaySnapshot.PlanLift(name: lift.name, sets: count, reps: reps, top: top,
                                      glyph: LiftGlyph.key(kit: lift.kit, name: lift.name), varies: !uniform)
    }

    /// The last workout saved today: its name, time, sets, volume, records.
    private static func trainedToday(_ day: Date, calendar: Calendar, read: Training) -> TodaySnapshot.Trained? {
        guard let log = read.logs.filter({ calendar.isDate($0.date, inSameDayAs: day) }).max(by: { $0.date < $1.date })
        else { return nil }
        let sets = read.sets.filter { $0.date == log.date }.count
        let seconds = log.trainingDuration.map { Int($0.rounded()) }
        return TodaySnapshot.Trained(name: log.name ?? "Workout", seconds: seconds, sets: sets,
                                     volume: log.volume, records: log.records.count)
    }

    /// Today's first record set: "Bench Press · 235 × 5".
    private static func recordToday(_ day: Date, calendar: Calendar, read: Training) -> String? {
        guard let set = read.sets.filter({ $0.record && calendar.isDate($0.date, inSameDayAs: day) })
            .min(by: { ($0.date, $0.position) < ($1.date, $1.position) }) else { return nil }
        let weight = set.enteredLoad.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(set.weight)
        let line = set.weight > 0 || set.enteredLoad != nil ? "\(weight) × \(set.reps)" : "\(set.reps) reps"
        return "\(set.lift) · \(line)"
    }

    // MARK: Progress

    /// The record board, battle, next record, week and month, from the
    /// set log and the workout log. Real sets only: nothing when there are none.
    private static func publishProgress(_ read: Training, now: Date) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        let cal = TrainingLog.calendar
        let today = cal.startOfDay(for: now)
        guard let month = cal.dateInterval(of: .month, for: today), let week = cal.dateInterval(of: .weekOfYear, for: today),
              let lastWeekStart = cal.date(byAdding: .day, value: -7, to: week.start) else { return }
        let all = read.sets
        // The record widget groups by name only. Keep ambiguous histories
        // in totals, but never turn distinct stations into one comparison.
        let comparable = comparableSets(all)
        let tops = comparable.map { ProgressSnapshot.LoggedTop(lift: $0.lift, date: $0.date, weight: $0.weight, reps: $0.reps) }
        let battle = ProgressSnapshot.battle(tops)
        let logs = read.logs
        let thisWeek = logs.filter { week.contains($0.date) }
        let lastWeek = logs.filter { $0.date >= lastWeekStart && $0.date < week.start }
        let days: [ProgressSnapshot.WeekDay] = (0..<7).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: week.start) else { return nil }
            let log = thisWeek.filter { cal.isDate($0.date, inSameDayAs: d) }.max { $0.date < $1.date }
            let code = log.map { String(WidgetText.tag($0.name ?? "Workout").prefix(3)) }
            return ProgressSnapshot.WeekDay(day: cal.startOfDay(for: d), code: code, record: log.map { !$0.records.isEmpty } ?? false)
        }
        let target = read.summary.current?.target ?? TrainingLog.target
        let setsIn = { (from: Date, to: Date) in all.filter { $0.date >= from && $0.date < to }.count }
        let weekSnap = ProgressSnapshot.Week(
            start: week.start, number: cal.component(.weekOfYear, from: today), days: days,
            done: Set(thisWeek.map { cal.startOfDay(for: $0.date) }).count, target: target,
            volume: thisWeek.reduce(0) { $0 + $1.volume }, lastVolume: lastWeek.reduce(0) { $0 + $1.volume },
            sets: setsIn(week.start, week.end), lastSets: setsIn(lastWeekStart, week.start),
            records: thisWeek.reduce(0) { $0 + $1.records.count })
        let monthLogs = logs.filter { month.contains($0.date) }.sorted { $0.date < $1.date }
        var seen = Set<Date>()
        var marks = ""
        for log in monthLogs {
            let d = cal.startOfDay(for: log.date)
            guard !seen.contains(d) else { continue }
            seen.insert(d)
            marks.append(monthLogs.contains { cal.isDate($0.date, inSameDayAs: d) && !$0.records.isEmpty } ? "r" : "d")
        }
        let daysInMonth = cal.range(of: .day, in: .month, for: today)?.count ?? 30
        let lastMonth = cal.date(byAdding: .month, value: -1, to: month.start) ?? month.start
        let snapshot = ProgressSnapshot(
            day: today, against: lastMonth.formatted(.dateTime.month(.abbreviated)),
            board: ProgressSnapshot.board(tops, monthStart: month.start), battle: battle,
            next: ProgressSnapshot.nextRecord(tops, lift: battle?.lift ?? tops.max(by: { $0.date < $1.date })?.lift),
            week: logs.isEmpty ? nil : weekSnap,
            month: logs.isEmpty ? nil : ProgressSnapshot.Month(start: month.start, marks: marks,
                                                               goal: ProgressSnapshot.monthGoal(target: target, daysInMonth: daysInMonth)),
            weeklyTarget: TrainingLog.target)
        guard snapshot != ProgressSnapshot.stored() else { return }
        snapshot.save()
        for kind in ProgressSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }

    static func comparableSets(_ rows: [LoggedSet]) -> [LoggedSet] {
        let groups = Dictionary(grouping: rows, by: \.lift)
        let safe = Set(groups.compactMap { name, list -> String? in
            guard let first = list.first, let kit = first.equipment, let exercise = first.exerciseID,
                  !exercise.isEmpty, Equipment(kit: kit) != .assisted,
                  !StationBook.requires(kit) || (first.stationID != nil && first.gymKind != nil),
                  list.allSatisfy({ row in
                    row.exerciseID == exercise && row.stationID == first.stationID &&
                        row.equipment == kit && row.gymKind == first.gymKind &&
                        row.hands == first.hands && row.unilateral == first.unilateral &&
                        (row.repsRight ?? row.reps) == row.reps &&
                        (row.enteredLoad?.matchesTarget(pounds: row.weight, displayUnit: Units.current.rawValue) ?? true)
                  }) else { return nil }
            return name
        })
        return rows.filter { safe.contains($0.lift) }
    }

    // MARK: Steps

    /// Today's steps and the last week, once the store has read Health this
    /// launch; never a sample.
    static func publishSteps(now: Date = .now) {
        let steps = StepsStore.shared
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        guard steps.loaded, steps.hasTodayReading else {
            if AppGroupStore.defaults?.object(forKey: StepsSnapshot.key) != nil {
                AppGroupStore.defaults?.removeObject(forKey: StepsSnapshot.key)
                for kind in StepsSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
            }
            return
        }
        let cal = Calendar.autoupdatingCurrent
        let today = cal.startOfDay(for: now)
        let start = cal.date(byAdding: .day, value: -6, to: today) ?? today
        var week = steps.history.filter { $0.date >= start && $0.date <= now }.suffix(7).map {
            StepsSnapshot.Day(day: cal.startOfDay(for: $0.date), steps: $0.steps, goal: $0.goal,
                              excused: $0.kind == .sick || $0.kind == .save)
        }
        let current = StepsSnapshot.Day(day: today, steps: steps.count, goal: steps.goal.goal,
                                        excused: steps.kind == .sick || steps.kind == .save)
        if let last = week.last, cal.isDate(last.day, inSameDayAs: today) {
            week[week.count - 1] = current
        } else {
            week.append(current)
            week = Array(week.suffix(7))
        }
        let hours = steps.today.hours.count == 24 ? steps.today.hours : Array(repeating: 0, count: 24)
        let old = StepsSnapshot.load()
        // Hourly's ghost bars: your usual day from the four weeks of hours
        // StepHistory read (nil until it has, or without a week of history).
        let history = StepHistory.shared
        let usual = history.loaded ? HomeStepsTile.usualDay(history.recentHours, now: now, calendar: cal) : nil
        var snapshot = StepsSnapshot(asOf: now, day: today, steps: steps.count, goal: steps.goal.goal, hours: hours, week: week,
                                     miles: steps.today.miles, usual: usual, floor: steps.floor,
                                     paused: steps.sick, legFinish: steps.legFinish,
                                     adjustAfterLegs: steps.adjustAfterLegs, personalGoal: steps.personalGoal)
        // Same numbers: keep the old time, so a redraw isn't asked for each launch.
        if let old, old.asOf <= now, old.day == snapshot.day, old.steps == snapshot.steps, old.hours == snapshot.hours, old.week == snapshot.week,
           old.goal == snapshot.goal, old.miles == snapshot.miles, old.usual == snapshot.usual,
           old.floor == snapshot.floor, old.paused == snapshot.paused, old.legFinish == snapshot.legFinish,
           old.adjustAfterLegs == snapshot.adjustAfterLegs, old.personalGoal == snapshot.personalGoal,
           now.timeIntervalSince(old.asOf) < StepsSnapshot.freshFor / 2 {
            snapshot.asOf = old.asOf
        }
        guard snapshot != old else { return }
        snapshot.save()
        for kind in StepsSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }

    /// Hourly's ghost bars need four weeks of hours from Health. StepHistory
    /// reads them for the Steps page and the Hourly tile; with a Steps
    /// widget on a Home Screen it reads them once a launch here too.
    private static func loadUsualDayForWidgets() {
        Task { @MainActor in
            guard !Motion.uiTesting, let configs = try? await WidgetCenter.shared.currentConfigurations(),
                  ExternalAccess.featuresOn, configs.contains(where: { StepsSnapshot.widgetKinds.contains($0.kind) }) else { return }
            await StepHistory.shared.load()
            publishSteps()
        }
    }

    private static func watchSteps() {
        let current = generation
        withObservationTracking {
            let store = StepsStore.shared
            _ = store.today
            _ = store.goal
            _ = store.floor
            _ = store.sick
            _ = store.adjustAfterLegs
            _ = store.legFinish
            _ = store.history
            _ = store.loaded
            _ = store.hasTodayReading
            _ = StepHistory.shared.version
        } onChange: {
            Task { @MainActor in
                guard current == generation, ExternalAccess.featuresOn else { return }
                publishSteps()
                watchSteps()
            }
        }
    }

    // MARK: Water

    /// Today's water as the widget shows it, glasses still waiting in the
    /// inbox included.
    static func publishWater() {
        guard TrainingMode.featuresOn else { return }
        let store = WaterStore.shared
        guard !store.isDemo, !Motion.uiTesting else { return }
        store.refreshDay()
        let waiting = WaterInbox.milliliters(on: .now, calendar: store.calendar, glass: store.quickAddMilliliters)
        var hours = WaterDaySummary.hourly(store.todayEntries, calendar: store.calendar)
        var week = store.days(7).map(\.milliliters)
        if waiting != 0, !week.isEmpty {
            week[week.count - 1] = max(0, week[week.count - 1] + waiting)
            let hour = store.calendar.component(.hour, from: .now)
            hours[hour] = max(0, hours[hour] + waiting)
        }
        let snapshot = WaterSnapshot(day: store.today, milliliters: max(0, store.todayMilliliters + waiting),
                                     goal: store.goalMilliliters, glass: store.quickAddMilliliters,
                                     ounces: store.unit == .ounces, hours: hours, week: week)
        let old = WaterSnapshot.load()
        guard snapshot != old else { return }
        snapshot.save()
        for kind in WaterSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        // Your drink changed: the controls say "Add 20 oz" now.
        if old?.glass != snapshot.glass || old?.ounces != snapshot.ounces {
            ControlCenter.shared.reloadControls(ofKind: WaterSnapshot.addControlKind)
            ControlCenter.shared.reloadControls(ofKind: WaterSnapshot.removeControlKind)
        }
    }

    /// Logs the glasses tapped in a widget or control while the app wasn't
    /// running, each dated when it was tapped. One the store won't take
    /// (older than the history it keeps) is dropped, not retried forever.
    static func drainWaterInbox() {
        guard TrainingMode.featuresOn else { return }
        let waiting = WaterInbox.load()
        guard !waiting.isEmpty else { return }
        let store = WaterStore.shared
        guard !store.isDemo else { return }
        for entry in waiting.sorted(by: { $0.date < $1.date }) {
            let ml = entry.milliliters ?? store.quickAddMilliliters
            if entry.remove == true {
                // Only a removal tapped today still applies: the store takes off today's water.
                if store.isToday(entry.date) { _ = store.removeAmount(ml, unit: .milliliters) }
            } else {
                store.add(ml, unit: .milliliters, at: min(entry.date, Date.now))
            }
        }
        WaterInbox.remove(Set(waiting.map(\.id)))
    }

    /// For Remove Water: the usual glass off today. Returns what Siri says.
    static func removeWater() -> String {
        guard TrainingMode.featuresOn else { return "Open Bruut and finish setup first." }
        drainWaterInbox()
        let store = WaterStore.shared
        let removed = store.removeQuick()
        publishWater()
        guard removed > 0 else { return "There's no water logged today to take off." }
        return "Took off \(store.format(removed)). \(store.format(store.todayMilliliters)) today."
    }

    /// For Log Water: `amount` in the display unit, or the usual glass.
    /// Returns what Siri says.
    static func logWater(_ amount: Double?) throws -> String {
        guard TrainingMode.featuresOn else { return "Open Bruut and finish setup first." }
        drainWaterInbox()
        let store = WaterStore.shared
        let entry = if let amount { store.add(amount) } else { store.addQuick() }
        guard let entry else { throw LogWaterError.invalidAmount }
        publishWater()
        let added = "Added \(store.format(entry.milliliters))."
        return store.reachedGoal
            ? "\(added) That's your \(store.goalText) for today."
            : "\(added) \(store.remainingText) to go today."
    }

    private static func watchWater() {
        let current = generation
        withObservationTracking {
            let store = WaterStore.shared
            _ = store.todayMilliliters
            _ = store.goalMilliliters
            _ = store.quickAddMilliliters
            _ = store.unit
        } onChange: {
            Task { @MainActor in
                guard current == generation, ExternalAccess.featuresOn else { return }
                publishWater()
                watchWater()
            }
        }
    }
}

/// Screens an intent or a widget link asks RootView to show. RootView
/// watches `request`, shows it and clears it.
@Observable
final class AppNavigator {
    static let shared = AppNavigator()
    var request: BruutScreen?

    /// Each tab's navigation stack, as RootView holds them.
    struct Paths {
        var home: NavigationPath
        var progress: NavigationPath
        var health = NavigationPath()
    }

    /// A page a request opens on its tab's stack.
    enum Page: Equatable {
        case route(Route)
        case calendar
    }

    /// Where a screen is: its tab, and the page to open there (nil is the
    /// tab's own). Everything is on a tab (Profile holds only settings).
    /// Nil for the workout, which is over them all.
    static func landing(_ screen: BruutScreen) -> (tab: AppTab, page: Page?)? {
        switch screen {
        case .home: (.home, nil)
        // Today's plan: the workout's page, which the title of Home's card
        // opens too.
        case .plan: (.home, .route(.workout))
        case .water: (.home, .route(.water))
        case .progress: (.progress, nil)
        case .calendar: (.progress, .calendar)
        case .muscles: (.progress, .route(.muscles))
        case .healthHub: (.health, nil)
        case .steps: (.health, .route(.steps))
        // The session opens the logger itself (GymMaxxApp.route).
        case .workout: nil
        }
    }

    /// Shows the waiting request on RootView's tabs; Profile steps aside.
    func apply(tab: inout AppTab, paths: inout Paths) {
        guard let screen = request else { return }
        request = nil
        ProfilePresenter.shared.close()
        guard let to = Self.landing(screen) else { return }
        var path = NavigationPath()
        switch to.page {
        case .route(let route): path.append(route)
        case .calendar: path.append(CalendarLink())
        case nil: break
        }
        switch to.tab {
        case .home: paths.home = path
        case .progress: paths.progress = path
        case .health: paths.health = path
        }
        tab = to.tab
    }
}

/// The workout calendar, pushed from the heatmap widget's link.
struct CalendarLink: Hashable {}
