import ActivityKit
import Foundation
import WidgetKit

/// Runs the whole-workout Live Activity from the app: starts it with the
/// workout, updates it whenever what it shows changes (only then: an
/// identical state isn't sent again), ends it on finish or discard, and
/// after a relaunch picks the running one back up instead of starting a
/// second. Every leftover, including the old rest-only activities, is
/// ended. `WorkoutSession` decides what it shows; this only talks to
/// ActivityKit.
@MainActor
final class WorkoutLiveActivity {
    static let shared = WorkoutLiveActivity()

    typealias State = WorkoutActivityAttributes.ContentState

    private var activityID: String?
    private var last: State?

    /// Starts the activity, or updates the one running. `renew` sends an
    /// unchanged state again, for its new stale date ("Keep going").
    func publish(_ state: State, workoutName: String, workoutStart: Date, renew: Bool = false, codes: [String]? = nil) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        guard !NotificationPlanner.isSuppressed else { endAll(); return }
        if state.total > 0 && state.controlToken == nil && state.resumeOnly != true {
            if SessionSnapshot.load() != nil { clearSession() }
        } else {
            var display = state
            display.controlToken = nil
            display.controlExpiry = nil
            saveSession(display, workoutName: workoutName, workoutStart: workoutStart, codes: codes, renew: renew)
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: WorkoutActivityTiming.staleDate(for: state, now: .now))
        if let id = activityID, Activity<WorkoutActivityAttributes>.activities.contains(where: { $0.id == id }) {
            guard renew || state != last else { return }
            // Audio belongs to the foreground rest player or the background
            // notification/alarm, never to both and never to another alert.
            last = state
            Task {
                guard ExternalAccess.featuresOn, !NotificationPlanner.isSuppressed, self.activityID == id, self.last == state else { return }
                for a in Activity<WorkoutActivityAttributes>.activities where a.id == id {
                    await a.update(content, alertConfiguration: nil)
                }
            }
            return
        }
        // None yet, or the person swiped it away: a new one. This only works
        // with the app in front, which is where a workout starts.
        let attributes = WorkoutActivityAttributes(workoutName: workoutName, workoutStart: workoutStart)
        guard let made = try? Activity.request(attributes: attributes, content: content, pushType: nil) else { return }
        activityID = made.id
        last = state
    }

    /// The workout is over. Finished: the last state stays a couple of
    /// minutes, then goes. Thrown away (nil): it goes now.
    func end(final state: State?) {
        WorkoutControl.invalidate()
        clearSession()
        let id = activityID
        activityID = nil
        last = nil
        let ending = Set(Activity<WorkoutActivityAttributes>.activities.map(\.id).filter { id == nil || $0 == id })
        Self.dismiss(workouts: ending, rests: [], final: ExternalAccess.featuresOn && id != nil && !NotificationPlanner.isSuppressed ? state : nil)
    }

    /// Transfer identifiers and the value snapshot only. Reacquire ActivityKit
    /// references in the task that ends them. A newer activity created between
    /// capture and dismissal must never be removed by an older request.
    private static func dismiss(workouts: Set<String>, rests: Set<String>, final: State?) {
        guard !workouts.isEmpty || !rests.isEmpty else { return }
        Task.detached {
            for activity in Activity<WorkoutActivityAttributes>.activities where workouts.contains(activity.id) {
                if let final {
                    let until = Date.now.addingTimeInterval(WorkoutActivityTiming.finishedLingers)
                    await activity.end(ActivityContent(state: final, staleDate: nil),
                                       dismissalPolicy: .after(until))
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            for activity in Activity<RestActivityAttributes>.activities where rests.contains(activity.id) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// Prevent new lock-screen actions synchronously, before asynchronous
    /// dismissal. For a draft that can't be trusted: the widgets' plan goes too.
    func stop() {
        endAll()
        WidgetSync.clearTrainingSummary()
    }

    func endAll() {
        WorkoutControl.invalidate()
        clearSession()
        activityID = nil
        last = nil
        Self.dismiss(workouts: Set(Activity<WorkoutActivityAttributes>.activities.map(\.id)),
                     rests: Set(Activity<RestActivityAttributes>.activities.map(\.id)), final: nil)
    }

    // MARK: Home Screen and StandBy

    /// The same state for the workout track, plate load and rest widgets.
    /// WidgetKit rations reloads: only when what they show changed, which
    /// is at most once a set or a rest.
    private func saveSession(_ state: State, workoutName: String, workoutStart: Date, codes: [String]?, renew: Bool) {
        let old = SessionSnapshot.load()
        let snap = SessionSnapshot(name: workoutName, start: workoutStart, state: state, updated: .now, codes: codes)
        guard renew || old?.state != state || old?.name != workoutName || old?.start != workoutStart || old?.codes != codes
        else { return }
        snap.save()
        // Today's under-way look follows the session too.
        for kind in [SessionSnapshot.widgetKind, SessionSnapshot.smallKind, TodaySnapshot.todayKind, TodaySnapshot.stateKind] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    private func clearSession() {
        // Cleanup must work even when mode-gated reads return nil.
        SessionSnapshot.clear()
        // Today's under-way look follows the session too.
        for kind in [SessionSnapshot.widgetKind, SessionSnapshot.smallKind, TodaySnapshot.todayKind, TodaySnapshot.stateKind] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    /// After a launch: keeps the activity that belongs to the workout being
    /// picked back up (same start), so updates go to it, and ends the rest,
    /// along with any rest-only activity an older build left.
    func reattach(workoutStart: Date?) {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return }
        guard !NotificationPlanner.isSuppressed else { endAll(); return }
        WorkoutControl.invalidate()
        // A crash after draft removal can leave a valid-looking live preview.
        // Only an exact restored session owns its data.
        if workoutStart == nil || SessionSnapshot.load()?.start != workoutStart { clearSession() }
        let all = Activity<WorkoutActivityAttributes>.activities
        let mine = workoutStart.flatMap { start in
            all.first { a in
                a.activityState != .ended && a.activityState != .dismissed
                    && abs(a.attributes.workoutStart.timeIntervalSince(start)) < 1
            }
        }
        activityID = mine?.id
        last = nil
        let keep = mine?.id
        Self.dismiss(workouts: Set(all.map(\.id).filter { $0 != keep }),
                     rests: Set(Activity<RestActivityAttributes>.activities.map(\.id)), final: nil)
    }
}
