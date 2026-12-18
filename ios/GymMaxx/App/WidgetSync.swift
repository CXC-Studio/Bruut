import Foundation
import WidgetKit

/// Keeps the Home Screen widgets in step with the app.
enum WidgetSync {
    /// A preview of the first set, preserving the pairing of load and reps.
    private static func firstLine(_ lift: Lift, weight: Int, reps: Int, right: Int? = nil, allOut: Bool = false,
                                  entered: EnteredLoad? = nil) -> String {
        let count = (right.map { "\(reps)/\($0)" } ?? "\(reps)") + (allOut ? "+" : "")
        let kit = Equipment(kit: lift.kit)
        guard kit.hasWeight else { return "\(lift.name) × \(count)" }
        let label = kit == .assisted ? " assist" : kit == .weighted ? " added" : ""
        let amount = entered.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(weight)
        return "\(lift.name) \(amount)\(label) × \(count)"
    }

    private static func summary(_ first: String?, lifts: Int, sets: Int) -> String {
        [first, lifts == 1 ? "1 lift" : "\(lifts) lifts", sets == 1 ? "1 set" : "\(sets) sets"]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// Writes what the widgets show, then asks WidgetKit to redraw them.
    static func publish(_ session: WorkoutSession) {
        HomeWidgets.publishTraining(session)
    }

    /// Build 28: a finished workout was edited or deleted. Every snapshot
    /// the widgets and the Lock Screen read is rewritten from the log, then
    /// every timeline reloads.
    static func historyEdited(_ session: WorkoutSession) {
        HomeWidgets.publishTraining(session)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Revoke all actionable previews together, even if publication only partly
    /// completed. Independent facts such as step history stay in their own store.
    static func clearTrainingSummary() {
        guard let store = AppGroupStore.defaults else { return }
        let keys = [WidgetSnapshot.key, TodaySnapshot.key, ProgressSnapshot.key, SessionSnapshot.key]
        let present = keys.contains { store.object(forKey: $0) != nil }
        for key in keys { store.removeObject(forKey: key) }
        if present { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// The same immutable plan and day as the detailed widget.
    static func publishSummary(_ session: WorkoutSession, plan: TodayWorkout, streak: TrainingLog.Summary, now: Date) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        guard !session.hasStoppedWork, !NotificationPlanner.isSuppressed else { clearTrainingSummary(); return }
        let detail: String
        let name: String
        if session.isActive {
            let firstText = session.lifts.first?.name
            let setCount = session.lifts.reduce(0) { $0 + (session.sets[$1.id]?.count ?? 0) }
            detail = summary(firstText, lifts: session.lifts.count, sets: setCount)
            name = session.title
        } else {
            let firstText = plan.items.first.flatMap { item in
                item.sets.first.map { item.lift.equipment.hasWeight ? item.lift.name + " · Check in Bruut" : firstLine(item.lift, weight: $0.weight, reps: $0.reps, allOut: $0.allOut) }
            }
            detail = summary(firstText, lifts: plan.items.count, sets: plan.setCount)
            name = plan.title
        }
        let programWeek = plan.week.map { $0 + 1 } ?? 0
        let current = streak.current
        let week = (0..<(current?.target ?? TrainingLog.target)).map { $0 < (current?.sessions ?? 0) }
        let old = WidgetSnapshot.load()
        // Health data has a separate, permission-gated StepsSnapshot.
        let fresh = WidgetSnapshot(day: TrainingLog.calendar.startOfDay(for: now),
                                   activeStart: session.isActive ? session.startedAt : nil,
                                   streak: streak.streak, week: week,
                                   workoutName: name, workoutDetail: detail, programWeek: programWeek)
        // WidgetKit rations reloads, and each one wakes the extension: only
        // ask when something the widgets show has changed.
        guard fresh != old || !WidgetSnapshot.isStored else { return }
        fresh.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
