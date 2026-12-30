import Foundation
import UserNotifications

/// Every notification Bruut sends, in both coach voices: the rest timer,
/// the workout reminder, the Monday recap and the comeback nudge. Outside
/// a workout nothing comes before 7 AM or after 9 PM. Raw only reaches
/// the Lock Screen when both Raw and "Raw in notifications" are on.
enum NotificationKind: String, CaseIterable, Identifiable {
    case rest, reminder, recap, comeback
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rest: "Rest timer"
        case .reminder: "Workout reminder"
        case .recap: "Monday recap"
        case .comeback: "Comeback nudge"
        }
    }

    var when: String {
        switch self {
        case .rest: "When rest ends, during a workout"
        case .reminder: "Daily, near your usual time within notification hours"
        case .recap: "Monday 8 AM"
        case .comeback: "Once, after two weeks off"
        }
    }

    var key: String { "notify.\(rawValue)" }
    var onByDefault: Bool { true }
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

/// One local opt-out after a stop, independent of per-kind preferences.
/// It silences alerts and the Lock Screen's activity until the next Start,
/// and nothing else: Home, the widgets and every Start go on as usual.
/// A generation also invalidates tasks suspended before a stop/resume.
struct TrainingCueGate {
    static let key = "trainingPromptsPausedV1"
    let defaults: UserDefaults
    private(set) var generation = UUID()
    var paused: Bool { defaults.bool(forKey: Self.key) }

    mutating func pause() {
        generation = UUID()
        defaults.set(true, forKey: Self.key)
    }

    mutating func resume() {
        guard paused else { return }
        generation = UUID()
        defaults.removeObject(forKey: Self.key)
    }

    func permits(_ ticket: UUID) -> Bool { !paused && ticket == generation }
}

enum NotificationPlanner {
    private static var gate = TrainingCueGate(defaults: .standard)
    private static var recurringChange: Task<Void, Never>?
    private static var comebackChange: Task<Void, Never>?
    static var isSuppressed: Bool { gate.paused }
    static var generation: UUID { gate.generation }

    /// Mode changes invalidate suspended work even if adult mode is
    /// selected again before the system add request completes.
    static func disconnect() {
        gate = TrainingCueGate(defaults: .standard)
        NotificationQueue.removePendingSoon(["rest-end", "comeback", "reminder", "recap"])
    }

    static func suppressAfterStop() {
        gate.pause()
        NotificationQueue.removePendingSoon(["rest-end", "comeback", "reminder", "recap"])
    }

    static func resumeAfterStop() { gate.resume() }

    /// A timer started by the user is separate from recurring coaching.
    static func permitsRest(_ ticket: UUID) -> Bool {
        TrainingMode.canTrain && gate.permits(ticket)
    }

    static func permits(_ ticket: UUID) -> Bool {
        ExternalAccess.featuresOn && gate.permits(ticket)
    }

    static let quietStart = 21   // 9 PM
    static let quietEnd = 7      // 7 AM
    static let rawKey = "coachVoiceNotifications"
    /// The hour you usually start, learned from your log (`learnUsualHour`).
    static let usualHourKey = "usualHour"
    /// Until the log says otherwise: 6 PM.
    static let defaultHour = 18

    /// Raw shows on the Lock Screen only when the voice is Raw and the
    /// notification switch is on.
    static var usesRaw: Bool {
        CoachVoice.current == .raw && UserDefaults.standard.bool(forKey: rawKey)
    }

    /// The ones Bruut sends, from the mockups, for the preview in Settings.
    static let samples: [NotificationText] = [
        rest(next: ""),
        workoutReminder(time: "5:30 PM"),
        NotificationText(title: "Your week", plain: "4 of 4 training days, 2 records.", raw: "4 training days. 2 records.", time: "Mon 8 AM"),
        NotificationText(title: "Planning a return?", plain: "Review your workout before starting again.", raw: "Ready to return? Check your plan first.", time: "6:30 PM"),
    ]

    // A mirrored alert may already be in flight when the lifter stops.
    // Keep it factual, without a load, set target or instruction to continue.
    static func rest(next _: String) -> NotificationText {
        NotificationText(title: "Rest timer", plain: "Timer ended.", raw: "Time’s up.", time: "now")
    }

    /// A daily notification may outlive the plan or a change of program.
    /// Keep user-entered names and stale training details off this surface.
    static func workoutReminder(time: String = "") -> NotificationText {
        NotificationText(title: "Workout reminder",
                         plain: "Planning to train? Review your workout in Bruut.",
                         raw: "Gym day? Check your plan first.", time: time)
    }

    static func recap(workouts: Int, records: Int, weakSpot: String?) -> NotificationText {
        let rec = records == 1 ? "1 record" : "\(records) records"
        return NotificationText(title: "Your week",
                                plain: "\(workouts) training days, \(rec).",
                                raw: "\(workouts) training days. \(rec.prefix(1).uppercased() + rec.dropFirst()). " + (weakSpot.map { "\($0), we need to talk." } ?? "No notes."), time: "")
    }

    static func comeback() -> NotificationText {
        NotificationText(title: "Planning a return?",
                         plain: "Review your workout before starting again.",
                         raw: "Ready to return? Check your plan first.", time: "")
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

    /// The hour you usually start: the middle start hour of your last ten
    /// workouts, once there are three. Nil before that.
    static func usualHour(starts: [Date], calendar: Calendar = .current) -> Int? {
        let recent = starts.sorted().suffix(10)
        guard recent.count >= 3 else { return nil }
        let hours = recent.map { calendar.component(.hour, from: $0) }.sorted()
        return hours[hours.count / 2]
    }

    /// The reminder's hour: half an hour before your usual time, inside
    /// 7 AM to 9 PM (7:30 at the earliest, 8:30 PM at the latest).
    static func reminderHour(usual: Int) -> Int {
        min(quietStart - 1, max(quietEnd, usual - 1))
    }

    /// Learns your usual hour from the log and keeps it, so the reminder
    /// and the comeback nudge come when you train. Called after a workout.
    static func learnUsualHour() {
        guard let hour = usualHour(starts: TrainingLog.logs.map(\.date)) else { return }
        UserDefaults.standard.set(hour, forKey: usualHourKey)
    }

    /// Your usual hour, or 6 PM until the log has one.
    static var usual: Int { UserDefaults.standard.object(forKey: usualHourKey) as? Int ?? defaultHour }

    /// Schedules one notification if its kind is on, inside the rules.
    static func schedule(_ kind: NotificationKind, _ text: NotificationText, at date: Date, id: String) async {
        let ticket = generation
        guard permits(ticket), kind.isOn else { return }
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body(raw: usesRaw)
        content.sound = kind == .rest ? restSound : .default
        if kind == .rest { content.interruptionLevel = .timeSensitive }
        if kind == .comeback { content.userInfo = ["url": "bruut://comeback"] }
        let when = kind == .rest ? date : allowedTime(date)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, when.timeIntervalSinceNow), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        if !permits(ticket) || !kind.isOn { NotificationQueue.removePendingSoon([id]) }
    }

    /// Bruut's own rest sound, so the alert stands out even in Notification Summary.
    static var restSound: UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName(Feel.installNotificationSounds()))
    }

    /// One nudge, two weeks after the last workout, at your usual time. Each
    /// workout moves it, so it only ever fires once per lapse.
    static func scheduleComeback(lastWorkout: Date) async {
        let ticket = generation
        let previous = comebackChange
        let task = Task { @MainActor in
            await previous?.value
            await replaceComeback(lastWorkout: lastWorkout, ticket: ticket)
        }
        comebackChange = task
        await task.value
    }

    private static func replaceComeback(lastWorkout: Date, ticket: UUID) async {
        guard permits(ticket) else { return }
        await NotificationQueue.removePending(["comeback"])
        guard permits(ticket), NotificationKind.comeback.isOn else { return }
        let cal = Calendar.current
        guard let day = cal.date(byAdding: .day, value: TrainingLog.returnDays, to: lastWorkout),
              let when = cal.date(bySettingHour: reminderHour(usual: usual), minute: 30, second: 0, of: day) else { return }
        await schedule(.comeback, comeback(), at: when, id: "comeback")
    }

    /// The weekly recap and the workout reminder, rebuilt when onboarding
    /// ends, when notifications are allowed, at launch, after a workout
    /// and whenever their settings change.
    static func refreshRecurring() async {
        let ticket = generation
        let previous = recurringChange
        let task = Task { @MainActor in
            await previous?.value
            await replaceRecurring(ticket: ticket)
        }
        recurringChange = task
        await task.value
    }

    private static func replaceRecurring(ticket: UUID) async {
        guard permits(ticket) else {
            if isSuppressed { NotificationQueue.removePendingSoon(["comeback", "reminder", "recap"]) }
            return
        }
        let center = UNUserNotificationCenter.current()
        var ids = ["recap", "reminder"]
        if !NotificationKind.comeback.isOn { ids.append("comeback") }
        await NotificationQueue.removePending(ids)
        guard permits(ticket) else { return }
        if NotificationKind.recap.isOn {
            // Next Monday at 8, about the week it closes, so far: each
            // workout and each launch writes it again. Once, not every
            // Monday, so an old week's numbers never come round again.
            let cal = TrainingLog.calendar
            var monday = DateComponents(); monday.weekday = 2; monday.hour = 8; monday.minute = 0
            let next = cal.nextDate(after: .now, matching: monday, matchingPolicy: .nextTime) ?? .now
            let r = TrainingLog.recap(now: next)
            let t = recap(workouts: r.sessions, records: r.records.count, weakSpot: nil)
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = usesRaw ? t.raw : "\(r.sessions) of \(r.target) training days, \(r.records.count == 1 ? "1 record" : "\(r.records.count) records")."
            content.userInfo = ["url": "bruut://recap"]
            let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: next)
            try? await center.add(UNNotificationRequest(identifier: "recap", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            if !permits(ticket) || !NotificationKind.recap.isOn { NotificationQueue.removePendingSoon(["recap"]) }
        }
        guard permits(ticket) else { return }
        if NotificationKind.reminder.isOn {
            let usual = self.usual
            let t = workoutReminder()
            let content = UNMutableNotificationContent()
            content.title = t.title
            content.body = t.body(raw: usesRaw)
            var when = DateComponents(); when.hour = reminderHour(usual: usual); when.minute = 30
            try? await center.add(UNNotificationRequest(identifier: "reminder", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
            if !permits(ticket) || !NotificationKind.reminder.isOn { NotificationQueue.removePendingSoon(["reminder"]) }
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

    @MainActor private static var restGeneration = UUID()
    @MainActor private static var restChange: Task<Void, Never>?

    /// A delivered alert may still be in Notification Center.
    @MainActor static func removePendingSoon(_ ids: [String]) {
        if ids.contains("rest-end") { restGeneration = UUID() }
        clearPendingAndDelivered(ids)
    }

    private static func clearPendingAndDelivered(_ ids: [String]) {
        queue.async {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: ids)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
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
    @MainActor static func replaceRest(id: String, title: String, body: String, sound: String, after seconds: TimeInterval) {
        let generation = NotificationPlanner.generation
        let ticket = UUID()
        restGeneration = ticket
        let deadline = Date.now.addingTimeInterval(seconds)
        let previous = restChange
        restChange = Task { @MainActor in
            // A delayed response for an old request must finish before
            // another request with the same system identifier is added.
            await previous?.value
            guard restGeneration == ticket else { return }
            await removePending([id])
            guard restGeneration == ticket, NotificationKind.rest.isOn,
                  NotificationPlanner.permitsRest(generation), deadline > .now else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if !sound.isEmpty { content.sound = UNNotificationSound(named: UNNotificationSoundName(sound)) }
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false)
            let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            try? await UNUserNotificationCenter.current().add(request)
            if !NotificationPlanner.permitsRest(generation) || !NotificationKind.rest.isOn || restGeneration != ticket {
                clearPendingAndDelivered([id])
            }
        }
    }
}
