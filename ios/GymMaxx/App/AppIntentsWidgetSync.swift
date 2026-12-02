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
        refresh()
        watchWorkouts(session)
        watchWater()
    }

    /// Takes in waiting glasses and rewrites both snapshots where they
    /// changed. For launch, coming back and going to the background.
    static func refresh() {
        drainWaterInbox()
        publishWater()
        publishHeatmap()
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
        let onWaves = TrainingProgram.named(UserDefaults.standard.string(forKey: "program") ?? "Training Max Waves")?.kind == .waves
        let lifts = session.lifts.prefix(TodaySnapshot.maxLifts).map { lift in
            TodaySnapshot.PlanLift(name: lift.name, sets: lift.sets, reps: lift.reps,
                                   top: topText(lift), glyph: LiftGlyph.symbol(for: lift.name))
        }
        let snapshot = TodaySnapshot(day: day, name: session.title,
                                     programWeek: onWaves ? ProgramState.week + 1 : 0,
                                     deload: onWaves && ProgramState.week == 3,
                                     lifts: Array(lifts), trained: trainedToday(day, calendar: cal),
                                     record: recordToday(day, calendar: cal),
                                     restDay: recommendedRest(day, calendar: cal))
        // WidgetKit rations reloads: only ask when something shown changed.
        guard snapshot != TodaySnapshot.load() else { return }
        snapshot.save()
        WidgetCenter.shared.reloadTimelines(ofKind: TodaySnapshot.todayKind)
        WidgetCenter.shared.reloadTimelines(ofKind: TodaySnapshot.stateKind)
    }

    /// "230", "BW" for a plain bodyweight lift, "+25" weighted; nothing
    /// before a weight is known.
    private static func topText(_ lift: Lift) -> String {
        switch lift.equipment {
        case .bodyweight: return "BW"
        case .weighted: return lift.today > 0 ? "+\(lift.today)" : "BW"
        default: return lift.today > 0 ? "\(lift.today)" : ""
        }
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
        let line = set.weight > 0 ? "\(set.weight) × \(set.reps)" : "\(set.reps) reps"
        return "\(set.lift) · \(line)"
    }

    private static func recommendedRest(_ day: Date, calendar: Calendar) -> Bool {
        let days = TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? []
        return days.contains { calendar.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: day) }
    }

    // MARK: Water

    /// Today's water as the widget shows it, glasses still waiting in the
    /// inbox included.
    static func publishWater() {
        let store = WaterStore.shared
        guard !store.isDemo, !Motion.uiTesting else { return }
        store.refreshDay()
        let waiting = WaterInbox.milliliters(on: .now, calendar: store.calendar, glass: store.quickAddMilliliters)
        let snapshot = WaterSnapshot(day: store.today, milliliters: store.todayMilliliters + waiting,
                                     goal: store.goalMilliliters, glass: store.quickAddMilliliters,
                                     ounces: store.unit == .ounces)
        guard snapshot != WaterSnapshot.load() else { return }
        snapshot.save()
        WidgetCenter.shared.reloadTimelines(ofKind: WaterSnapshot.widgetKind)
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
            store.add(entry.milliliters ?? store.quickAddMilliliters, unit: .milliliters, at: min(entry.date, Date.now))
        }
        WaterInbox.remove(Set(waiting.map(\.id)))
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

    /// Shows the waiting request on RootView's tab and Home stack.
    func apply(tab: inout AppTab, homePath: inout NavigationPath) {
        guard let screen = request else { return }
        request = nil
        switch screen {
        case .plan:
            tab = .start
        case .calendar:
            var path = NavigationPath()
            path.append(Route.profile)
            path.append(CalendarLink())
            tab = .home
            homePath = path
        case .water:
            var path = NavigationPath()
            path.append(Route.water)
            tab = .home
            homePath = path
        case .workout:
            // The session opens the logger itself (GymMaxxApp.route).
            break
        }
    }
}

/// The workout calendar, pushed from the heatmap widget's link.
struct CalendarLink: Hashable {}
