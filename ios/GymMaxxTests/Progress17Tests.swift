#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

struct Progress17Tests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        cal.firstWeekday = 2
        return cal
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @Test func calendarStartsOnMondayAcrossDST() {
        let log = TrainingCalendar(visits: [], now: date(11, 14), calendar: calendar)
        let days = log.grid(log.today)
        #expect(days.count == 42)
        #expect(days.first == date(10, 26, 0))
        #expect(days.last == date(12, 6, 0))
        #expect(Set(days).count == 42)
        #expect(days.allSatisfy { calendar.component(.hour, from: $0) == 0 })
        #expect(log.weekStarts(8).last == date(11, 9, 0))
        #expect(log.streak == 0)
    }

    @Test func streakCountsDistinctWeeksAndIgnoresFuture() {
        let dates = [date(10, 28), date(11, 2), date(11, 2, 19), date(11, 9, 20)]
        let before = TrainingCalendar(visits: dates, now: date(11, 9), calendar: calendar)
        #expect(before.visits.count == 3)
        #expect(before.days.count == 2)
        #expect(before.streak == 2)
        #expect(!before.trainedThisWeek)
        let after = TrainingCalendar(visits: dates, now: date(11, 10), calendar: calendar)
        #expect(after.streak == 3)
        #expect(after.trainedThisWeek)
        let gap = TrainingCalendar(visits: dates, now: date(11, 24), calendar: calendar)
        #expect(gap.streak == 0)
    }

    @Test func shortCountsDistinctLifts() {
        #expect(TrainingCalendar.short(lifts: ["Press", "press", "Row", "Curl"]))
        #expect(!TrainingCalendar.short(lifts: ["Press", "Row", "Curl", "Squat"]))
    }

    @Test func goalClampsAndRejectsInvalidData() throws {
        let goal = LiftGoal(name: "Bench Press", start: 160, target: 200, date: date(10, 1))
        let data = try JSONEncoder().encode(goal)
        #expect(LiftGoal.read(data) == goal)
        #expect(goal.fraction(140) == 0)
        #expect(goal.fraction(180) == 0.5)
        #expect(goal.fraction(210) == 1)
        #expect(goal.next(199) == 200)
        #expect(LiftGoal.read(Data()) == nil)
        let invalid = LiftGoal(name: "Bench Press", start: 200, target: 190, date: date(10, 1))
        let invalidData = try JSONEncoder().encode(invalid)
        #expect(LiftGoal.read(invalidData) == nil)
    }
}

#if canImport(SwiftUI)
@MainActor
struct Progress17VisitTests {
    @Test func visitsExcludePendingConflictsAndKeepDistinctStarts() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let session = UUID()
        let first = WorkoutLog(date: start, volume: 100, records: [], note: "first")
        let second = WorkoutLog(date: start.addingTimeInterval(0.1), volume: 200, records: [], note: "second")
        let pending = WorkoutLog(date: start.addingTimeInterval(2), volume: 300, records: [],
                                 finished: start.addingTimeInterval(60), note: "pending")
        let conflict = WorkoutLog(date: start.addingTimeInterval(3), volume: 400, records: [], sessionID: session)
        let duplicate = WorkoutLog(date: start.addingTimeInterval(80), volume: 500, records: [], sessionID: session)
        let visits = TrainingLog.verifiedVisits([first, second, pending, conflict, duplicate], now: start.addingTimeInterval(30))
        #expect(visits.compactMap(\.note) == ["first", "second"])
        let row = LoggedSet(lift: "Bench Press", date: start, position: 0, weight: 100, reps: 1, record: false)
        let sessions = Dashboard.visits(visits, sets: [row], calendar: TrainingLog.calendar)
        #expect(sessions.values.first?.map(\.sets) == [1, 0])
    }

    @Test func savedEntryRetainsSourceLoadAndSideCounts() {
        var row = LoggedSet(lift: "Cable curl", date: Date(timeIntervalSince1970: 1_800_000_000), position: 2,
                            weight: 50, reps: 9, repsRight: 8, record: false, enteredLoad: EnteredLoad("22.50", unit: .kg))
        #expect(AllLifts.savedLine(row, style: .load) == "22.50 kg × 9/8")
        #expect(AllLifts.savedLine(row, style: .assisted) == "22.50 kg assist × 9/8")
        row.repsRight = nil
        row.unilateral = true
        #expect(AllLifts.savedReps(row) == "9/–")
    }

    @Test func newHeaviestUsesEnteredLoadAndLeadPrefersNewestMainLift() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func plate(_ name: String, _ load: String, day: Date) -> RecordPlate {
            let best = LiftBest(weight: 100, reps: 4, e1rm: 113, when: "")
            return RecordPlate(lift: name, date: day, weight: 100, recordLoad: EnteredLoad(load, unit: .lb)!.scaledKilograms,
                               reps: 5, repsRight: nil, setText: "", fullText: "", kindTitle: "", gain: "", gainLabel: "",
                               line: "", before: "", previousBest: best, previousDate: nil)
        }
        let moreReps = plate("Bench Press", "100", day: start)
        let fractional = plate("Barbell Row", "100.1", day: start)
        let other = plate("Calf Raise", "100.2", day: start)
        let old = plate("Back Squat", "100.3", day: start.addingTimeInterval(-172800))
        #expect(!moreReps.newHeaviest)
        #expect(fractional.newHeaviest)
        #expect(!other.newHeaviest)
        let lead = RecordPlate.lead([moreReps, fractional, other, old], calendar: TrainingLog.calendar)
        #expect(lead == fractional)
    }
}
#endif
#endif
