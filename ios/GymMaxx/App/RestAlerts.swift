import ActivityKit
import AVFoundation
import UIKit
import UserNotifications

/// Everything that tells you rest is over.
/// - Lock screen and Dynamic Island: the whole-workout Live Activity
///   (`WorkoutLiveActivity`, driven by WorkoutSession) shows the countdown;
///   this class only ends and re-attaches it on the session's behalf.
/// - App open: three sharp taps and the rest sound you picked, mixed with
///   your music. It follows the Silent switch unless the Alarm-style rest
///   timer is on.
/// - App away or phone locked: a Time Sensitive notification with Bruut's
///   own sound. With the Alarm-style timer on, an AlarmKit alarm instead,
///   which rings through Silent and Focus.
@MainActor
final class RestAlerts {
    static let shared = RestAlerts()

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
        if inBackground { armBackgroundAlert() }
    }

    func restCancelled(workoutStart: Date, lift: String, workoutName: String) {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
    }

    /// The app is open when rest ends: beep and buzz here.
    func restEndedInForeground() {
        guard !testing else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        Feel.restEnd()
    }

    /// The workout ended: no rest alert is left set. The session ends
    /// the Live Activity itself, with its finished state.
    func endActivity() {
        pendingEnd = nil
        disarmBackgroundAlert()
    }

    /// Erase all data: ends every workout Live Activity, including any
    /// left from an earlier launch, and the pending alarm and alert.
    func endAllActivities() {
        pendingEnd = nil
        disarmBackgroundAlert()
        WorkoutLiveActivity.shared.endAll()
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
        WorkoutLiveActivity.shared.reattach(workoutStart: workoutStart)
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
