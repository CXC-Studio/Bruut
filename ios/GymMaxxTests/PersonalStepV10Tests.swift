#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Personal step choice and local midnight")
struct PersonalStepV10Tests {
    @Test func clockChanges() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        for (month, day, hours) in [(3,8,23), (11,1,25), (7,10,24)] {
            let start = try #require(cal.date(from: DateComponents(year: 2026, month: month, day: day)))
            let end = try #require(cal.date(byAdding: .day, value: 1, to: start))
            #expect(end.timeIntervalSince(start) == Double(hours * 3600))
            let sample = [6100] + Array(repeating: 0, count: 23)
            var snap = StepsSnapshot(asOf: start, day: start, steps: 0, goal: 8000,
                                     hours: [], week: [], floor: 8000, paused: false,
                                     legFinish: start, adjustAfterLegs: true)
            let old = try JSONEncoder().encode(snap)
            let decoded = try JSONDecoder().decode(StepsSnapshot.self, from: old)
            #expect(decoded.personalGoal == nil)
            @MainActor func refresh(_ now: Date, _ allow: Bool) -> StepsSnapshot? {
                let reading = TodaySteps.Reading(day: cal.startOfDay(for: now), hours: sample, miles: nil)
                return TodaySteps.merged(reading, into: snap, now: now, calendar: cal, adjustAfterLegs: allow)
            }
            #expect(refresh(start, false)?.goal == 8000)
            snap.personalGoal = 5500
            let last = try #require(refresh(end.addingTimeInterval(-1), false))
            #expect(last.steps == 6100)
            #expect(last.goal == 5500)
            #expect(last.week.last?.met == true)
            #expect(refresh(end, false)?.goal == 8000)
            #expect(refresh(end, false)?.personalGoal == nil)
            #expect(refresh(end, true)?.goal == 5500)
            #expect(refresh(start.addingTimeInterval(36 * 3600), true)?.goal == 8000)
            snap.paused = true
            #expect(refresh(start, true)?.goal == 0)
            #expect(TodaySteps.nextRefresh(after: end.addingTimeInterval(-1), calendar: cal) == end)
        }
    }

    @Test func consentAndUndo() throws {
        let suite = "bruut.step-test." + UUID().uuidString
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let cal = Calendar(identifier: .gregorian), now = Date(timeIntervalSince1970: 1_780_000_000)
        let key = StepLedger.dayKey(now, calendar: cal)
        #expect(!StepAdjustment.enabled(in: d))
        d.set(1, forKey: StepAdjustment.key)
        #expect(!StepAdjustment.enabled(in: d))
        StepAdjustment.setEnabled(true, in: d)
        #expect(StepAdjustment.enabled(in: d))
        let reopened = try #require(UserDefaults(suiteName: suite))
        #expect(StepAdjustment.enabled(in: reopened))
        StepAdjustment.setEnabled(false, in: reopened)
        #expect(!StepAdjustment.enabled(in: d))
        d.set("true", forKey: StepAdjustment.key)
        #expect(!StepAdjustment.enabled(in: d))
        StepAdjustment.setEnabled(true, in: d)
        #expect(StepAdjustment.enabled(in: d))
        #expect(StepGoal.goal(floor: 8000, kind: .legDay).goal == 8000)
        #expect(StepGoal.goal(floor: 8000, kind: .legDay, adjustAfterLegs: true).goal == 5500)
        for invalid in [3999, 4250, 8000, 8500] {
            #expect(StepAdjustment.personal(invalid, base: 8000) == nil)
        }
        #expect(StepAdjustment.personal(5500, base: 8000) == 5500)
        let lower = StepTarget(goal: 5500, kind: .normal, personalGoal: 5500)
        let selected = try #require(StepLedger.write(lower, date: now, calendar: cal, defaults: d))
        #expect(selected.days[key]?.personalGoal == 5500)
        #expect(selected.savesLeft(on: now, calendar: cal) == 2)
        let usual = StepTarget(goal: 8000, kind: .normal)
        let undo = try #require(StepLedger.write(usual, date: now, calendar: cal, defaults: d))
        #expect(undo.days[key] == usual)
        #expect(undo.savesLeft(on: now, calendar: cal) == 2)
    }
}
#endif
