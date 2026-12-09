import Foundation
import UserNotifications

/// Every notification Bruut sends, in both coach voices. Outside a workout
/// it sends at most two a day, never before 7 AM or after 9 PM. Raw only
/// reaches the Lock Screen when both Raw and "Raw in notifications" are on.
enum NotificationKind: String, CaseIterable, Identifiable {
    case rest, readiness, reminder, recap, comeback, stall, streak
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rest: "Rest timer"
        case .readiness: "Readiness"
        case .reminder: "Workout reminder"
        case .recap: "Monday recap"
        case .comeback: "Comeback nudge"
        case .stall: "Stall alerts"
        case .streak: "Streak at risk"
        }
    }

    var when: String {
        switch self {
        case .rest: "When rest ends, during a workout"
        case .readiness: "7 AM, only when it changes your plan"
        case .reminder: "30 min before your usual time"
        case .recap: "Monday 8 AM"
        case .comeback: "Once, after a week off"
        case .stall: "When a lift is stuck 3 weeks"
        case .streak: "Off by default"
        }
    }

    var key: String { "notify.\(rawValue)" }
    var onByDefault: Bool { self != .streak }
    var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? onByDefault }
}

struct NotificationText: Hashable {
    let title: String
    let plain: String
    let raw: String
    /// "now", "7:05 AM": when the preview shows it arriving.
    let time: String

    func body(raw useRaw: Bool) -> String { useRaw ? raw : plain }
}

enum NotificationPlanner {
    static let dailyCap = 2
    static let quietStart = 21   // 9 PM
    static let quietEnd = 7      // 7 AM
    static let rawKey = "coachVoiceNotifications"

    /// Raw shows on the Lock Screen only when the voice is Raw and the
    /// notification switch is on.
    static var usesRaw: Bool {
        CoachVoice.current == .raw && UserDefaults.standard.bool(forKey: rawKey)
    }

    /// The four from the mockups, for the preview in Settings.
    static let samples: [NotificationText] = [
        NotificationText(title: "Rest is up", plain: "Set 3: Bench 230 × 6.", raw: "Rest's over. The bar didn't get lighter while you scrolled.", time: "now"),
        NotificationText(title: "Readiness 58", plain: "Short night. Adapt picked 215 today.", raw: "Five hours of sleep. Lift like it. 215 today.", time: "7:05 AM"),
        NotificationText(title: "Push Day at 6", plain: "Your usual time. 6 lifts, about 60 min.", raw: "Push Day at 6. Your bench isn't going to press itself.", time: "5:30 PM"),
        NotificationText(title: "Your week", plain: "4 of 4, 2 records. Both came after 7+ hours of sleep.", raw: "4 of 4. 2 records. Sleep did half the work.", time: "Mon 8 AM"),
        NotificationText(title: "Busy week?", plain: "Here's a 25-minute session at 90% of your weights.", raw: "A week off. Your bench noticed. 25 minutes, lighter weights.", time: "6:30 PM"),
    ]

    static func rest(next: String) -> NotificationText {
        NotificationText(title: "Rest is up", plain: "\(next).", raw: "Rest's over. The bar didn't get lighter while you scrolled.", time: "now")
    }

    static func readiness(score: Int, sleepHours: Double, weight: Int) -> NotificationText {
        NotificationText(title: "Readiness \(score)",
                         plain: "Short night. Adapt picked \(weight) today.",
                         raw: "\(Int(sleepHours.rounded())) hours of sleep. Lift like it. \(weight) today.", time: "7:05 AM")
    }

    static func reminder(workout: String, lifts: Int, minutes: Int, at hour: Int) -> NotificationText {
        let h = hour > 12 ? hour - 12 : hour
        let plan = lifts > 0 ? " \(lifts) \(lifts == 1 ? "lift" : "lifts"), about \(minutes) min." : ""
        return NotificationText(title: "\(workout) at \(h)",
                                plain: "Your usual time.\(plan)",
                                raw: "\(workout) at \(h). Your bench isn't going to press itself.", time: "")
    }

    static func recap(workouts: Int, records: Int, weakSpot: String?) -> NotificationText {
        let rec = records == 1 ? "1 record" : "\(records) records"
        return NotificationText(title: "Your week",
                                plain: "\(workouts) workouts, \(rec), sets on target.",
                                raw: "\(workouts) workouts. \(rec.prefix(1).uppercased() + rec.dropFirst()). " + (weakSpot.map { "\($0), we need to talk." } ?? "No notes."), time: "")
    }

    static func comeback() -> NotificationText {
        NotificationText(title: "Busy week?",
                         plain: "Here's a 25-minute session at 90% of your weights.",
                         raw: "A week off. Your bench noticed. 25 minutes, lighter weights.", time: "")
    }

    static func stall(lift: String, swap: String) -> NotificationText {
        NotificationText(title: "\(lift) is stuck",
                         plain: "Three weeks at the same weight. Try \(swap) for a block.",
                         raw: "Three weeks, same weight. \(lift) needs a break from you. Try \(swap).", time: "")
    }

    // MARK: Rules

    /// Moves a time out of quiet hours: anything after 9 PM or before 7 AM
    /// goes to 7 AM. Rest alerts are exempt; they only fire mid-workout.
    static func allowedTime(_ date: Date, calendar: Calendar = .current) -> Date {
        let hour = calendar.component(.hour, from: date)
        guard hour >= quietStart || hour < quietEnd else { return date }
        var day = calendar.startOfDay(for: date)
        if hour >= quietStart { day = calendar.date(byAdding: .day, value: 1, to: day) ?? day }
        return calendar.date(bySettingHour: quietEnd, minute: 0, second: 0, of: day) ?? date
    }

    /// Picks what may go out on one day: rest alerts don't count toward the
    /// cap; of the rest, the most useful two win.
    static func pick(_ wanted: [(NotificationKind, Date)]) -> [(NotificationKind, Date)] {
        let priority: [NotificationKind] = [.comeback, .readiness, .reminder, .stall, .recap, .streak]
        let others = wanted.filter { $0.0 != .rest && $0.0.isOn }
            .sorted { (priority.firstIndex(of: $0.0) ?? 9) < (priority.firstIndex(of: $1.0) ?? 9) }
        return wanted.filter { $0.0 == .rest && $0.0.isOn } + others.prefix(dailyCap)
    }

    /// Schedules one notification if its kind is on, inside the rules.
    static func schedule(_ kind: NotificationKind, _ text: NotificationText, at date: Date, id: String) async {
        guard kind.isOn else { return }
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body(raw: usesRaw)
        content.sound = kind == .rest ? restSound : .default
        if kind == .rest { content.interruptionLevel = .timeSensitive }
        if kind == .comeback { content.userInfo = ["url": "bruut://comeback"] }
        let when = kind == .rest ? date : allowedTime(date)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, when.timeIntervalSinceNow), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Bruut's own rest sound, so the alert stands out even in Notification Summary.
    static var restSound: UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName(Feel.installNotificationSounds()))
    }

    /// One nudge, 8 days after the last workout, at your usual time. Each
    /// workout moves it, so it only ever fires once per lapse.
    static func scheduleComeback(lastWorkout: Date) async {
        await NotificationQueue.removePending(["comeback"])
        guard NotificationKind.comeback.isOn else { return }
        let usual = UserDefaults.standard.object(forKey: "usualHour") as? Int ?? 18
        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: 8, to: lastWorkout),
              let when = cal.date(bySettingHour: max(quietEnd, usual - 1), minute: 30, second: 0, of: day) else { return }
        await schedule(.comeback, comeback(), at: when, id: "comeback")
    }

    /// The weekly recap and the workout reminder, rebuilt whenever settings change.
    static func refreshRecurring() async {
        let center = UNUserNotificationCenter.current()
        await NotificationQueue.removePending(["recap", "reminder"])
        if NotificationKind.recap.isOn {
            let r = TrainingLog.recap()
            let t = recap(workouts: r.sessions, records: r.records.count, weakSpot: nil)
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = usesRaw ? t.raw : "\(r.sessions) of \(r.target), \(r.records.count == 1 ? "1 record" : "\(r.records.count) records"). How sleep lined up with your best sets."
            content.userInfo = ["url": "bruut://recap"]
            var when = DateComponents(); when.weekday = 2; when.hour = 8
            try? await center.add(UNNotificationRequest(identifier: "recap", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
        if NotificationKind.reminder.isOn {
            let usual = UserDefaults.standard.object(forKey: "usualHour") as? Int ?? 18
            // Today's plan as Start opens it: its name, lifts and about 2.5
            // min a set. No plan saved yet: just the time.
            let plan = TodayPlan.load()
            let planSets = plan?.lifts.reduce(0) { $0 + $1.sets } ?? 0
            let t = reminder(workout: plan?.name ?? TodayPlan.defaultName, lifts: plan?.lifts.count ?? 0,
                             minutes: Int((Double(planSets) * 2.5).rounded()), at: usual)
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = t.body(raw: usesRaw)
            var when = DateComponents(); when.hour = max(quietEnd, usual - 1); when.minute = 30
            try? await center.add(UNNotificationRequest(identifier: "reminder", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
    }
}

/// UNUserNotificationCenter's remove calls wait on the calling thread for
/// the notification daemon's reply. On the main thread a daemon that is slow
/// to answer freezes the app: the screenshot walk's Done never drew on an
/// iPhone SE because `finish()` sat in `removePendingNotificationRequests`
/// (RestAlerts' rest alert) waiting for a reply that never came (AUDIT.md,
/// finding 1). Every remove goes through this serial queue instead, in the
/// order asked, and so does the rest alert that follows one.
nonisolated enum NotificationQueue {
    private static let queue = DispatchQueue(label: "com.skyhuddle.bruut.notifications", qos: .utility)

    /// Removes pending requests off the main thread; returns at once.
    static func removePendingSoon(_ ids: [String]) {
        queue.async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
    }

    /// Removes pending requests off the main thread, and returns once they
    /// are gone, so a request added after it can't be removed by it.
    static func removePending(_ ids: [String]) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
                done.resume()
            }
        }
    }

    /// Clears delivered notifications off the main thread.
    static func removeAllDeliveredSoon() {
        queue.async { UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
    }

    /// The rest alert: the one pending "rest-end" request replaced, off the
    /// main thread and after any remove asked for before it.
    static func replaceRest(id: String, title: String, body: String, sound: String, after seconds: TimeInterval) {
        queue.async {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [id])
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = UNNotificationSound(named: UNNotificationSoundName(sound))
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}
