import Foundation
import Observation
import SwiftUI
import WidgetKit

/// Keeps the heatmap, water, Today's Workout and State widgets in step
/// with the app, takes in glasses logged from a widget or control, and
/// logs water for the Log Water intent. Watches the workout session and
/// WaterStore through Observation, so neither needs a hook of its own.
enum HomeWidgets {
    private static var connected = false
    /// The app's one workout session, for today's plan.
    private static weak var session: WorkoutSession?

    /// Once, when the app's views are up.
    static func connect(_ session: WorkoutSession) {
        guard !connected else { return }
        connected = true
        Self.session = session
        // From now on a "+ glass" run in the app goes straight into the store.
        WaterIntake.handler = {
            WaterStore.shared.addQuick()
            publishWater()
        }
        WaterIntake.removeHandler = {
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
    static func refresh() {
        drainWaterInbox()
        publishWater()
        publishHeatmap()
        publishProgress()
        publishSteps()
        if let session { publishToday(session) }
    }

    // MARK: Heatmap

    /// The workout log as the heatmap widget draws it.
    static func publishHeatmap(now: Date = .now) {
        // UI tests run on a demo log: never put it on a Home Screen.
        guard !Motion.uiTesting else { return }
        let list = TrainingLog.logs.map {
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
        } onChange: { [weak session] in
            Task { @MainActor in
                guard let session else { return }
                publishHeatmap()
                publishProgress()
                publishToday(session)
                watchWorkouts(session)
            }
        }
    }

    // MARK: Today

    /// Today's plan, and whether today was trained, set a record, is a
    /// recommended rest day or a deload week, for Today's Workout and State.
    static func publishToday(_ session: WorkoutSession, now: Date = .now) {
        guard !Motion.uiTesting else { return }
        let cal = TrainingLog.calendar
        let day = cal.startOfDay(for: now)
        // The app's one source for today's workout (what Home's board and
        // Start show); a workout under way shows its own lifts.
        let today = session.today
        let lifts: [TodaySnapshot.PlanLift] = session.isActive
            ? session.lifts.map { planLift($0) }
            : planLifts(today.items)
        let snapshot = TodaySnapshot(day: day, name: session.isActive ? session.title : today.title,
                                     programWeek: today.week.map { $0 + 1 } ?? 0,
                                     deload: today.deload,
                                     lifts: Array(lifts.prefix(TodaySnapshot.maxLifts)), trained: trainedToday(day, calendar: cal),
                                     record: recordToday(day, calendar: cal),
                                     restDay: recommendedRest(day, calendar: cal))
        // WidgetKit rations reloads: only ask when something shown changed.
        guard snapshot != TodaySnapshot.load() else { return }
        snapshot.save()
        // Today, State, and the widgets that show the plan when no workout is under way.
        for kind in [TodaySnapshot.todayKind, TodaySnapshot.stateKind, SessionSnapshot.widgetKind, "next-up", "week-lock"] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    /// Today's rows exactly as Home's board draws them: each item's lift
    /// with its planned sets (`shown`), sets × the last set's reps, and the
    /// board's top weight ("230", "BW", "+25", "–").
    static func planLifts(_ items: [TodayWorkout.Item]) -> [TodaySnapshot.PlanLift] {
        items.map { planLift($0.shown) }
    }

    static func planLift(_ lift: Lift) -> TodaySnapshot.PlanLift {
        TodaySnapshot.PlanLift(name: lift.name, sets: lift.sets, reps: lift.reps, top: LiftRow.top(lift),
                               glyph: LiftGlyph.key(kit: lift.kit, name: lift.name))
    }

    /// The last workout saved today: its name, time, sets, volume, records.
    private static func trainedToday(_ day: Date, calendar: Calendar) -> TodaySnapshot.Trained? {
        guard let log = TrainingLog.logs.filter({ calendar.isDate($0.date, inSameDayAs: day) }).max(by: { $0.date < $1.date })
        else { return nil }
        let sets = LiftHistory.all.filter { $0.date == log.date }.count
        let seconds = log.finished.map { max(0, Int($0.timeIntervalSince(log.date))) }
        return TodaySnapshot.Trained(name: log.name ?? "Workout", seconds: seconds, sets: sets,
                                     volume: log.volume, records: log.records.count)
    }

    /// Today's first record set: "Bench Press · 235 × 5".
    private static func recordToday(_ day: Date, calendar: Calendar) -> String? {
        guard let set = LiftHistory.all.filter({ $0.record && calendar.isDate($0.date, inSameDayAs: day) })
            .min(by: { ($0.date, $0.position) < ($1.date, $1.position) }) else { return nil }
        let line = set.weight > 0 ? "\(Units.number(set.weight)) × \(set.reps)" : "\(set.reps) reps"
        return "\(set.lift) · \(line)"
    }

    private static func recommendedRest(_ day: Date, calendar: Calendar) -> Bool {
        let days = TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? []
        return days.contains { calendar.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: day) }
    }

    // MARK: Progress

    /// The record board, battle, next record, week and month, from the
    /// set log and the workout log. Real sets only: nothing when there are none.
    static func publishProgress(now: Date = .now) {
        guard !Motion.uiTesting else { return }
        let cal = TrainingLog.calendar
        let today = cal.startOfDay(for: now)
        guard let month = cal.dateInterval(of: .month, for: today), let week = cal.dateInterval(of: .weekOfYear, for: today),
              let lastWeekStart = cal.date(byAdding: .day, value: -7, to: week.start) else { return }
        let all = LiftHistory.all
        let tops = all.map { ProgressSnapshot.LoggedTop(lift: $0.lift, date: $0.date, weight: $0.weight, reps: $0.reps) }
        let battle = ProgressSnapshot.battle(tops)
        let logs = TrainingLog.logs
        let thisWeek = logs.filter { week.contains($0.date) }
        let lastWeek = logs.filter { $0.date >= lastWeekStart && $0.date < week.start }
        let days: [ProgressSnapshot.WeekDay] = (0..<7).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: week.start) else { return nil }
            let log = thisWeek.filter { cal.isDate($0.date, inSameDayAs: d) }.max { $0.date < $1.date }
            let code = log.map { String(WidgetText.tag($0.name ?? "Workout").prefix(3)) }
            return ProgressSnapshot.WeekDay(day: cal.startOfDay(for: d), code: code, record: log.map { !$0.records.isEmpty } ?? false)
        }
        let target = TrainingLog.summary(now: now).current?.target ?? TrainingLog.target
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
                                                               goal: ProgressSnapshot.monthGoal(target: target, daysInMonth: daysInMonth)))
        guard snapshot != ProgressSnapshot.load() else { return }
        snapshot.save()
        for kind in ProgressSnapshot.widgetKinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }

    // MARK: Steps

    /// Today's steps and the last week, once the store has read Health this
    /// launch; never a sample.
    static func publishSteps(now: Date = .now) {
        let steps = StepsStore.shared
        guard !Motion.uiTesting, steps.loaded else { return }
        let cal = Calendar.autoupdatingCurrent
        let today = cal.startOfDay(for: now)
        var week = steps.history.suffix(7).map { StepsSnapshot.Day(day: cal.startOfDay(for: $0.date), steps: $0.steps, goal: $0.goal) }
        if let last = week.last, cal.isDate(last.day, inSameDayAs: today) {
            week[week.count - 1] = StepsSnapshot.Day(day: today, steps: steps.count, goal: steps.goal.goal)
        } else {
            week.append(StepsSnapshot.Day(day: today, steps: steps.count, goal: steps.goal.goal))
            week = Array(week.suffix(7))
        }
        let hours = steps.today.hours.count == 24 ? steps.today.hours : Array(repeating: 0, count: 24)
        let old = StepsSnapshot.load()
        // Hourly's ghost bars: your usual day from the four weeks of hours
        // StepHistory read (nil until it has, or without a week of history).
        let history = StepHistory.shared
        let usual = history.loaded ? HomeStepsTile.usualDay(history.recentHours, now: now, calendar: cal) : old?.usual
        var snapshot = StepsSnapshot(asOf: now, day: today, steps: steps.count, goal: steps.goal.goal, hours: hours, week: week,
                                     miles: steps.today.miles, usual: usual)
        // Same numbers: keep the old time, so a redraw isn't asked for each launch.
        if let old, old.day == snapshot.day, old.steps == snapshot.steps, old.hours == snapshot.hours, old.week == snapshot.week,
           old.goal == snapshot.goal, old.miles == snapshot.miles, old.usual == snapshot.usual,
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
                  configs.contains(where: { StepsSnapshot.widgetKinds.contains($0.kind) }) else { return }
            await StepHistory.shared.load()
            publishSteps()
        }
    }

    private static func watchSteps() {
        withObservationTracking {
            let store = StepsStore.shared
            _ = store.today
            _ = store.history
            _ = store.loaded
            _ = StepHistory.shared.version
        } onChange: {
            Task { @MainActor in
                publishSteps()
                watchSteps()
            }
        }
    }

    // MARK: Water

    /// Today's water as the widget shows it, glasses still waiting in the
    /// inbox included.
    static func publishWater() {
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
        withObservationTracking {
            let store = WaterStore.shared
            _ = store.todayMilliliters
            _ = store.goalMilliliters
            _ = store.quickAddMilliliters
            _ = store.unit
        } onChange: {
            Task { @MainActor in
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
        var train: NavigationPath
        var progress: NavigationPath
        var health: NavigationPath
    }

    /// Shows the waiting request on RootView's tabs. Everything is on a
    /// tab now (Profile holds only settings), so Profile steps aside.
    func apply(tab: inout AppTab, paths: inout Paths) {
        guard let screen = request else { return }
        request = nil
        ProfilePresenter.shared.close()
        switch screen {
        case .plan:
            // Today's plan: the workout preview, on Train.
            var path = NavigationPath()
            path.append(Route.workout)
            paths.train = path
            tab = .train
        case .calendar:
            // History lives on Progress.
            var path = NavigationPath()
            path.append(CalendarLink())
            paths.progress = path
            tab = .progress
        case .water:
            var path = NavigationPath()
            path.append(Route.water)
            paths.home = path
            tab = .home
        case .muscles:
            var path = NavigationPath()
            path.append(Route.muscles)
            paths.progress = path
            tab = .progress
        case .home:
            paths.home = NavigationPath()
            tab = .home
        case .progress:
            paths.progress = NavigationPath()
            tab = .progress
        case .health:
            paths.health = NavigationPath()
            tab = .health
        case .workout:
            // The session opens the logger itself (GymMaxxApp.route).
            break
        }
    }
}

/// The workout calendar, pushed from the heatmap widget's link.
struct CalendarLink: Hashable {}
