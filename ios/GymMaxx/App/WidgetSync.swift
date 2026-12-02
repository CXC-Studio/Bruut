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
        // Readiness from the app's one source: today's score and band word,
        // or nil (the widget shows "–") when there's no recent Health data.
        let today = Recovery.shared.today
        let readiness = today?.score
        let verdict = today?.band.word ?? ""
        // Today's plan as the session holds it: its name, first lift and
        // size. No time estimate, and a lift with no weight yet shows reps only.
        let first = session.lifts.first
        let firstText = first.map { $0.today > 0 ? "\($0.name) \($0.today) × \($0.reps)" : "\($0.name) × \($0.reps)" }
        let setCount = session.lifts.reduce(0) { $0 + $1.sets }
        let detail = [firstText, "\(session.lifts.count) lifts", "\(setCount) sets"].compactMap { $0 }.joined(separator: " · ")
        // Only the waves count weeks; other programs show no week.
        let onWaves = TrainingProgram.named(UserDefaults.standard.string(forKey: "program") ?? "Training Max Waves")?.kind == .waves
        let programWeek = onWaves ? ProgramState.week + 1 : 0
        let streak = TrainingLog.summary()
        let current = streak.current
        let week = (0..<(current?.target ?? TrainingLog.target)).map { $0 < (current?.sessions ?? 0) }
        let old = WidgetSnapshot.load()
        // Steps straight from the store once it has read Health this launch;
        // before that, the last real count saved, never a sample.
        let steps = StepsStore.shared
        let stepCount = steps.loaded ? Optional(steps.count) : old.steps
        let stepGoal = steps.loaded ? Optional(steps.goal.goal) : old.stepGoal
        let stepHours = steps.loaded ? Optional(steps.today.hours) : old.stepHours
        let fresh = WidgetSnapshot(readiness: readiness, verdict: verdict, streak: streak.streak, week: week,
                                   workoutName: session.title, workoutDetail: detail, programWeek: programWeek,
                                   steps: stepCount, stepGoal: stepGoal, stepHours: stepHours)
        // WidgetKit rations reloads, and each one wakes the extension: only
        // ask when something the widgets show has changed.
        guard fresh != old || !WidgetSnapshot.isStored else { return }
        fresh.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
