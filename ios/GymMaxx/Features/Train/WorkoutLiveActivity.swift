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
        guard !Motion.uiTesting else { return }
        saveSession(state, workoutName: workoutName, workoutStart: workoutStart, codes: codes)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: WorkoutActivityTiming.staleDate(for: state, now: .now))
        if let id = activityID, Activity<WorkoutActivityAttributes>.activities.contains(where: { $0.id == id }) {
            guard renew || state != last else { return }
            // Rest ran out by itself: GO, and the screen wakes for it.
            let alert: AlertConfiguration? = WorkoutActivityTiming.restRanOut(from: last, to: state, now: .now)
                ? AlertConfiguration(title: "Rest over", body: "Log set \(state.set) · \(state.load)", sound: .default)
                : nil
            last = state
            Task {
                for a in Activity<WorkoutActivityAttributes>.activities where a.id == id {
                    await a.update(content, alertConfiguration: alert)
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
        clearSession()
        let id = activityID
        activityID = nil
        last = nil
        Task {
            for a in Activity<WorkoutActivityAttributes>.activities where id == nil || a.id == id {
                if let state {
                    let policy = ActivityUIDismissalPolicy.after(Date.now.addingTimeInterval(WorkoutActivityTiming.finishedLingers))
                    await a.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: policy)
                } else {
                    await a.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    /// Erase all data: every workout and rest activity goes.
    func endAll() {
        clearSession()
        activityID = nil
        last = nil
        Task {
            for a in Activity<WorkoutActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
            for a in Activity<RestActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: Home Screen and StandBy

    /// The same state for the workout track, plate load and rest widgets.
    /// WidgetKit rations reloads: only when what they show changed, which
    /// is at most once a set or a rest.
    private func saveSession(_ state: State, workoutName: String, workoutStart: Date, codes: [String]?) {
        let old = SessionSnapshot.load()
        let snap = SessionSnapshot(name: workoutName, start: workoutStart, state: state, updated: .now, codes: codes)
        guard old?.state != state || old?.name != workoutName || old?.start != workoutStart || old?.codes != codes
        else { return }
        snap.save()
        // Today's under-way look follows the session too.
        for kind in [SessionSnapshot.widgetKind, SessionSnapshot.smallKind, TodaySnapshot.todayKind, TodaySnapshot.stateKind] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    private func clearSession() {
        guard SessionSnapshot.load() != nil else { return }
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
        guard !Motion.uiTesting else { return }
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
        Task {
            for a in Activity<WorkoutActivityAttributes>.activities where a.id != keep {
                await a.end(nil, dismissalPolicy: .immediate)
            }
            for a in Activity<RestActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
