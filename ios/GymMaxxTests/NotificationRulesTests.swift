#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The notifications Bruut sends: only the ones it really sends are
/// listed, the usual hour is learned from the log, and the reminder stays
/// inside quiet hours.
@MainActor
@Suite("Notifications")
struct NotificationRulesTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return c
    }

    private func at(_ day: Int, _ hour: Int) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: 10)) ?? .now
    }

    /// Readiness, stall and streak alerts were switches with nothing behind
    /// them. Settings lists only what Bruut sends.
    @Test func onlyWhatIsSentIsListed() {
        #expect(NotificationKind.allCases == [.rest, .reminder, .recap, .comeback])
        #expect(NotificationKind.allCases.allSatisfy { $0.onByDefault })
        #expect(NotificationPlanner.samples.count == 4)
        #expect(!NotificationPlanner.samples.contains { $0.title.hasPrefix("Readiness") })
    }

    @Test func theUsualHourIsTheMiddleOfYourLastTenStarts() {
        // Fewer than three workouts: nothing learned yet.
        #expect(NotificationPlanner.usualHour(starts: [at(1, 18), at(2, 18)], calendar: utc) == nil)
        // Mostly evenings, one early morning: the evening.
        let starts = [at(1, 18), at(3, 19), at(5, 6), at(7, 18), at(9, 17)]
        #expect(NotificationPlanner.usualHour(starts: starts, calendar: utc) == 18)
        // Only the last ten count: an old run of mornings has gone.
        let old = (1...12).map { at($0, 7) }
        let recent = (13...22).map { at($0, 19) }
        #expect(NotificationPlanner.usualHour(starts: old + recent, calendar: utc) == 19)
    }

    @Test func theReminderStaysInsideQuietHours() {
        // Half an hour before: 6 PM is a 5:30 reminder.
        #expect(NotificationPlanner.reminderHour(usual: 18) == 17)
        // An early lifter: never before 7:30 AM.
        #expect(NotificationPlanner.reminderHour(usual: 6) == 7)
        // A late one: never after 8:30 PM.
        #expect(NotificationPlanner.reminderHour(usual: 23) == 20)
    }
}
#endif
