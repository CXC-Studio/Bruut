#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Profile history and lessons")
struct ProfileInsightsTests {
    @Test func trainingDaysAreLocalUniqueAndNotFuture() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 2)))
        let sunday = try #require(calendar.date(byAdding: .day, value: 6, to: start))
        let now = sunday.addingTimeInterval(12 * 3600)
        let snapshot = TrainingCalendar(visits: [start, start.addingTimeInterval(3600), sunday, now.addingTimeInterval(86400)], now: now, calendar: calendar)
        #expect(snapshot.days == Set([start, sunday]))
        #expect(snapshot.profileWeeks.first?.dates.count == 7)
        #expect(snapshot.profileWeeks.first?.dates.last == sunday)
        #expect(snapshot.today == sunday)
        #expect(snapshot.profileWeeks.first?.sessions == 2)
        #expect(snapshot.streak == 1)
    }

    @Test func openingOneLessonDoesNotMarkAnyOther() {
        let lessons = ProfileLessons.all
        #expect(lessons.count == 14)
        #expect(Set(lessons.map(\.id)).count == lessons.count)
        for lesson in lessons {
            #expect(!lesson.read(in: 0))
            let mask = 1 << lesson.id
            #expect(lessons.filter { $0.read(in: mask) }.map(\.id) == [lesson.id])
        }
    }
}
#endif
