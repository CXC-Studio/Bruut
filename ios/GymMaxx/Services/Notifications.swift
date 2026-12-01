import Foundation
import UserNotifications

/// Every notification Bruut sends, in both coach voices. Outside a workout
/// it sends at most two a day, never before 7 AM or after 9 PM. Raw only
/// reaches the Lock Screen when both Raw and "Raw in notifications" are on.
enum NotificationKind: String, CaseIterable, Identifiable {
    case rest, readiness, reminder, recap, stall, streak
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rest: "Rest timer"
        case .readiness: "Readiness"
        case .reminder: "Workout reminder"
        case .recap: "Weekly recap"
        case .stall: "Stall alerts"
        case .streak: "Streak at risk"
        }
    }

    var when: String {
        switch self {
        case .rest: "When rest ends, during a workout"
        case .readiness: "7 AM, only when it changes your plan"
        case .reminder: "30 min before your usual time"
        case .recap: "Sunday 8 PM"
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
        NotificationText(title: "Your week", plain: "4 workouts, 1 record, sets on target.", raw: "4 workouts. 1 record. Legs, we need to talk.", time: "Sun 8 PM"),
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
        return NotificationText(title: "\(workout) at \(h)",
                                plain: "Your usual time. \(lifts) lifts, about \(minutes) min.",
                                raw: "\(workout) at \(h). Your bench isn't going to press itself.", time: "")
    }

    static func recap(workouts: Int, records: Int, weakSpot: String?) -> NotificationText {
        let rec = records == 1 ? "1 record" : "\(records) records"
        return NotificationText(title: "Your week",
                                plain: "\(workouts) workouts, \(rec), sets on target.",
                                raw: "\(workouts) workouts. \(rec.prefix(1).uppercased() + rec.dropFirst()). " + (weakSpot.map { "\($0), we need to talk." } ?? "No notes."), time: "")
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
        let priority: [NotificationKind] = [.readiness, .reminder, .stall, .recap, .streak]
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
        content.sound = .default
        if kind == .rest { content.interruptionLevel = .timeSensitive }
        let when = kind == .rest ? date : allowedTime(date)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, when.timeIntervalSinceNow), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// The weekly recap and the workout reminder, rebuilt whenever settings change.
    static func refreshRecurring() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["recap", "reminder"])
        if NotificationKind.recap.isOn {
            let t = recap(workouts: 4, records: 1, weakSpot: "Legs")
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = t.body(raw: usesRaw)
            var when = DateComponents(); when.weekday = 1; when.hour = 20
            try? await center.add(UNNotificationRequest(identifier: "recap", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
        if NotificationKind.reminder.isOn {
            let usual = UserDefaults.standard.object(forKey: "usualHour") as? Int ?? 18
            let t = reminder(workout: Mock.workoutName, lifts: Mock.lifts.count, minutes: 60, at: usual)
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = t.body(raw: usesRaw)
            var when = DateComponents(); when.hour = max(quietEnd, usual - 1); when.minute = 30
            try? await center.add(UNNotificationRequest(identifier: "reminder", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
        }
    }
}
