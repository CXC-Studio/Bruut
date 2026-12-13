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
    private var alertGeneration = UUID()
    private var inBackground = false
    private var testing: Bool { Motion.uiTesting }

    /// Ask for alarms and notifications once, ready the sound. Once
    /// notifications are allowed, the reminder and the recap are set (asked
    /// before, at onboarding's end, they had nowhere to go).
    func prepare() {
        guard !testing, TrainingMode.canTrain else { return }
        if NotificationKind.rest.isOn && Feel.alarmStyle { RestAlarm.shared.prepare() }
        guard NotificationKind.rest.isOn || (ExternalAccess.adultConfirmed && NotificationKind.allCases.contains(where: { $0.isOn })) else { return }
        Task {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            if allowed && ExternalAccess.adultConfirmed { await NotificationPlanner.refreshRecurring() }
        }
        Feel.installNotificationSounds()
    }

    // MARK: Rest

    func restStarted(lift: String, next: String, ends: Date, total: Int, workoutStart: Date, workoutName: String) {
        guard !testing else { return }
        if pendingEnd != nil, inBackground { disarmBackgroundAlert() }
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
        guard !testing, !inBackground, UIApplication.shared.applicationState == .active,
              !NotificationPlanner.isSuppressed else { return }
        pendingEnd = nil
        disarmBackgroundAlert()
        Feel.restEnd()
    }

    /// The workout ended: no rest alert is left set. The session ends
    /// the Live Activity itself, with its finished state.
    func endActivity() {
        pendingNext = ""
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
        guard TrainingMode.canTrain, NotificationKind.rest.isOn, !NotificationPlanner.isSuppressed, !testing, let end = pendingEnd, end > .now else { return }
        let next = pendingNext
        let generation = UUID()
        alertGeneration = generation
        Task {
            guard generation == alertGeneration, inBackground, TrainingMode.canTrain, NotificationKind.rest.isOn, pendingEnd == end else { return }
            let alarmSet = Feel.alarmStyle ? await RestAlarm.shared.schedule(at: end, next: next) : false
            guard generation == alertGeneration, inBackground, TrainingMode.canTrain, NotificationKind.rest.isOn, pendingEnd == end else { return }
            if !alarmSet { scheduleNotification(at: end, next: next) }
        }
    }

    func disableBackgroundAlerts() {
        guard !testing else { return }
        disarmBackgroundAlert()
    }

    private func disarmBackgroundAlert() {
        alertGeneration = UUID()
        RestAlarm.shared.cancel()
        // Off the main thread: the remove waits for the notification
        // daemon, and finishing a workout runs through here.
        NotificationQueue.removePendingSoon([notificationID])
    }

    // MARK: Notification fallback

    private func scheduleNotification(at date: Date, next: String) {
        guard NotificationKind.rest.isOn else { return }
        let text = NotificationPlanner.rest(next: next)
        NotificationQueue.replaceRest(id: notificationID, title: text.title, body: text.body(raw: NotificationPlanner.usesRaw),
                                      sound: Feel.soundsOn && Feel.restSound != .vibrate ? Feel.installNotificationSounds() : "", after: date.timeIntervalSinceNow)
    }
}
