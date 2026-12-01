import Foundation
import WidgetKit

/// Keeps the Home Screen widgets and the Live Activity buttons in step with the app.
enum WidgetSync {
    static func connect(_ session: WorkoutSession) {
        RestControl.handler = { [weak session] action in
            guard let session else { return }
            switch action {
            case .add30: session.adjustRest(30)
            case .skip: session.skipRest()
            }
        }
    }

    /// Writes what the widgets show, then asks WidgetKit to redraw them.
    static func publish(_ session: WorkoutSession) {
        let defaults = UserDefaults.standard
        let healthOff = defaults.bool(forKey: Recovery.offKey)
        let score = defaults.object(forKey: "readinessToday") as? Int
        let readiness = healthOff ? nil : (score ?? 84)
        let verdict = (readiness ?? 0) >= 75 ? "Ready to push" : (readiness ?? 0) >= 60 ? "Ready to train" : "Take it lighter"
        let first = session.lifts.first
        let detail = [first.map { "\($0.name) \($0.today) × \($0.reps)" }, "\(session.lifts.count) lifts", "60 min"].compactMap { $0 }.joined(separator: " · ")
        let streak = TrainingLog.summary()
        let current = streak.current
        let week = (0..<(current?.target ?? TrainingLog.target)).map { $0 < (current?.sessions ?? 0) }
        let old = WidgetSnapshot.load()
        let fresh = WidgetSnapshot(readiness: readiness, verdict: verdict, streak: streak.streak, week: week,
                                   workoutName: Mock.workoutName, workoutDetail: detail, programWeek: 4,
                                   steps: old.steps, stepGoal: old.stepGoal, stepHours: old.stepHours)
        // WidgetKit rations reloads, and each one wakes the extension: only
        // ask when something the widgets show has changed.
        guard fresh != old || !WidgetSnapshot.isStored else { return }
        fresh.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
