import Foundation
import Observation
import SwiftUI
import WidgetKit

/// Keeps the heatmap and water widgets in step with the app, takes in
/// glasses logged from a widget or control, and logs water for the Log
/// Water intent. Watches the workout session and WaterStore through
/// Observation, so neither needs a hook of its own.
enum HomeWidgets {
    private static var connected = false

    /// Once, when the app's views are up.
    static func connect(_ session: WorkoutSession) {
        guard !connected else { return }
        connected = true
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
                watchWorkouts(session)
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
