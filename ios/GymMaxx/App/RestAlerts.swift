import ActivityKit
import AVFoundation
import UIKit
import UserNotifications

/// Everything that tells you rest is over.
/// - Lock screen and Dynamic Island: a Live Activity for the whole workout,
///   showing the rest countdown and the next set.
/// - App open: three sharp taps and the rest sound you picked, mixed with
///   your music. It follows the Silent switch unless the Alarm-style rest
///   timer is on.
/// - App away or phone locked: a Time Sensitive notification with Bruut's
///   own sound. With the Alarm-style timer on, an AlarmKit alarm instead,
///   which rings through Silent and Focus.
@MainActor
final class RestAlerts {
    static let shared = RestAlerts()

    private var activity: Activity<RestActivityAttributes>?
    private let notificationID = "rest-end"
    private var pendingEnd: Date?
    private var pendingNext = ""
    private var inBackground = false
    private var testing: Bool { Motion.uiTesting }

    /// Ask for alarms and notifications once, ready the sound.
    func prepare() {
        guard !testing else { return }
        if Feel.alarmStyle { RestAlarm.shared.prepare() }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        Feel.installNotificationSounds()
    }

    // MARK: Rest

    func restStarted(lift: String, next: String, ends: Date, total: Int, workoutStart: Date, workoutName: String) {
        guard !testing else { return }
        pendingEnd = ends
        pendingNext = next
        let state = RestActivityAttributes.ContentState(
            lift: lift, next: next,
            restStarts: ends.addingTimeInterval(-TimeInterval(total)), restEnds: ends, resting: true)
        update(state, workoutStart: workoutStart, workoutName: workoutName)
        if inBackground { armBackgroundAlert() }
    }

    func restCancelled(workoutStart: Date, lift: String, workoutName: String) {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        let state = RestActivityAttributes.ContentState(
            lift: lift, next: "", restStarts: .now, restEnds: .now, resting: false)
        update(state, workoutStart: workoutStart, workoutName: workoutName)
    }

    /// The app is open when rest ends: beep and buzz here.
    func restEndedInForeground() {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        Feel.restEnd()
    }

    func endActivity() {
        pendingEnd = nil
        disarmBackgroundAlert()
        guard let activity else { return }
        self.activity = nil
        let id = activity.id
        Task {
            for a in Activity<RestActivityAttributes>.activities where a.id == id {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// Erase all data: ends every rest Live Activity, including
    /// any left from an earlier launch, and the pending alarm and alert.
    func endAllActivities() {
        pendingEnd = nil
        disarmBackgroundAlert()
        activity = nil
        Task {
            for a in Activity<RestActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// After a relaunch. With a workout to pick back up, keeps the Live
    /// Activity that belongs to it, so the next rest updates that one
    /// instead of starting a second. Every other rest activity is ended.
    func reattach(workoutStart: Date?) {
        guard !testing else { return }
        // The process iOS ended may have left an alarm or a rest notification
        // set. Its alarm id was saved, so it can be cancelled here before
        // anything is armed again; otherwise it would ring as well.
        disarmBackgroundAlert()
        // Woken in the background (a Lock Screen button): rest re-armed
        // from here still needs its alarm.
        inBackground = UIApplication.shared.applicationState == .background
        let all = Activity<RestActivityAttributes>.activities
        let mine = workoutStart.flatMap { start in
            all.first { $0.activityState == .active && abs($0.attributes.workoutStart.timeIntervalSince(start)) < 1 }
        }
        activity = mine
        let keep = mine?.id
        let extras = all.map { $0.id }.filter { $0 != keep }
        guard !extras.isEmpty else { return }
        Task {
            for a in Activity<RestActivityAttributes>.activities where extras.contains(a.id) {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: App moving away and back

    func appMovedToBackground() {
        inBackground = true
        armBackgroundAlert()
    }

    func appCameBack() {
        inBackground = false
        disarmBackgroundAlert()
    }

    private func armBackgroundAlert() {
        guard !testing, let end = pendingEnd, end > .now else { return }
        let next = pendingNext
        Task {
            let alarmSet = Feel.alarmStyle ? await RestAlarm.shared.schedule(at: end, next: next) : false
            if !alarmSet { scheduleNotification(at: end, next: next) }
        }
    }

    private func disarmBackgroundAlert() {
        RestAlarm.shared.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
    }

    // MARK: Live Activity

    private func update(_ state: RestActivityAttributes.ContentState, workoutStart: Date, workoutName: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            let id = activity.id
            Task {
                for a in Activity<RestActivityAttributes>.activities where a.id == id {
                    await a.update(content)
                }
            }
        } else {
            let attributes = RestActivityAttributes(workoutName: workoutName, workoutStart: workoutStart)
            activity = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    // MARK: Notification fallback

    private func scheduleNotification(at date: Date, next: String) {
        guard NotificationKind.rest.isOn else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        let content = UNMutableNotificationContent()
        let text = NotificationPlanner.rest(next: next)
        content.title = text.title
        content.body = text.body(raw: NotificationPlanner.usesRaw)
        content.sound = NotificationPlanner.restSound
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
    }
}
