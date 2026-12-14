#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@Suite("Train 17 layout and routine selection")
@MainActor
struct TrainLayoutTests {
    @Test func foldReservesOneRowAndNeverHidesJustOne() {
        #expect(TrainLayout.visible(total: 6, available: 276, pitch: 46) == 6)
        #expect(TrainLayout.visible(total: 9, available: 276, pitch: 46) == 5)
        #expect(TrainLayout.visible(total: 6, available: 138, pitch: 46) == 2)
        #expect(TrainLayout.visible(total: 11, available: 441, pitch: 63) == 6)
        for total in 0...25 {
            for room in stride(from: -100, to: 1000, by: 3) {
                let shown = TrainLayout.visible(total: total, available: CGFloat(room), pitch: 46)
                #expect(shown >= min(1, total) && shown <= total && total - shown != 1)
            }
        }
    }

    @Test func foldingNamesUseWholePhrases() {
        let names = ["Bench", "Press", "Row", "Curl"]
        #expect(TrainLayout.summary(names) { $0.count <= 18 } == "Bench and 3 more")
        #expect(TrainLayout.summary(names) { _ in true } == "Bench · Press · Row · Curl")
        #expect(TrainLayout.summary(names) { _ in false } == "Show all")
        #expect(TrainLayout.summary([]) { _ in false } == "")
    }

    @Test func recentRoutineRotationIncludesBoundary() {
        let epoch = Date(timeIntervalSinceReferenceDate: 100)
        let older = epoch.addingTimeInterval(-1)
        let newer = epoch.addingTimeInterval(1)
        #expect(TrainLayout.suggestion(lastDates: [nil, older, newer, epoch], since: epoch) == 3)
        #expect(TrainLayout.suggestion(lastDates: [older, nil, nil], since: epoch) == 1)
        #expect(TrainLayout.suggestion(lastDates: [older, older], since: epoch) == 0)
        #expect(TrainLayout.suggestion(lastDates: [], since: epoch) == nil)
    }

    @Test func normalizeAndWrap() {
        #expect(TrainLayout.normalized("  Gym  \n Day 🏋🏽‍♀️  ") == "Gym Day 🏋🏽‍♀️")
        #expect(TrainLayout.fits("A B C") { $0.count < 2 })
        #expect(!TrainLayout.fits("A B C D") { $0.count < 2 })
        #expect(!TrainLayout.fits("TooLong") { $0.count < 5 })
    }
}

extension TrainLayoutTests {
    @Test func routineJumpsAreAchievableByTheExistingEngine() {
        #expect(TrainLayout.jumpSteps(low: 8, high: 12) == [4, 2, 1])
        #expect(TrainLayout.jumpSteps(low: 8, high: 10) == [2, 1])
        #expect(TrainLayout.jumpSteps(low: 9, high: 8).isEmpty)
        for high in 2...100 {
            let steps = TrainLayout.jumpSteps(low: 1, high: high)
            let counts = steps.map { Array(stride(from: 1, to: high, by: $0)).count + 1 }
            #expect(counts == Set(counts).sorted())
            #expect(counts.first == 2 && counts.last == high)
        }
    }
}

extension TrainLayoutTests {
    @Test func routineActionsNeverRetargetAReusedName() {
        let id = UUID()
        let opened = RoutineReference(id: id, name: "Upper")
        let replacement = RoutineReference(id: UUID(), name: "Upper")
        let renamed = RoutineReference(id: id, name: "Lower")
        #expect(opened.uniqueIndex(in: []) == nil)
        #expect(opened.uniqueIndex(in: [replacement]) == nil)
        #expect(opened.uniqueIndex(in: [replacement, renamed]) == 1)
        #expect(opened.uniqueIndex(in: [opened, renamed]) == nil)
        #expect(opened.uniqueIndex(in: [replacement], fixtures: true) == 0)
    }

    @Test func legacyIdentityRequiresAnExactUniqueLegacyName() {
        let legacy = RoutineReference(id: nil, name: "Upper")
        let other = RoutineReference(id: nil, name: "upper")
        let replacement = RoutineReference(id: UUID(), name: "Upper")
        #expect(legacy.uniqueIndex(in: [other, legacy]) == 1)
        #expect(legacy.uniqueIndex(in: [other, replacement]) == nil)
        #expect(legacy.uniqueIndex(in: [legacy, legacy]) == nil)
    }
}

extension TrainLayoutTests {
    @Test func generatedNamesAndExplicitNamesUseTheSameCollisionRule() {
        let name = RoutineReference.title("  \n ", generated: "Bench  Press")
        #expect(name == "Bench Press")
        #expect(RoutineReference.conflicts(name, with: " BENCH    Press "))
        #expect(!RoutineReference.conflicts(name, with: "Bench Press 2"))
        #expect(RoutineReference.title(" Upper \n Body ", generated: "Other") == "Upper Body")
    }

    @Test func movingRoutineSlotsKeepsScopedIdentities() {
        let scope = UUID()
        let legacy = RoutineReference.slotIDs(scope: scope, stored: ["old", "old"])
        #expect(legacy == ["routine-\(scope.uuidString)-0", "routine-\(scope.uuidString)-1"])
        let changed = [legacy[1], "routine-\(scope.uuidString)-\(UUID().uuidString)", legacy[0]]
        #expect(RoutineReference.slotIDs(scope: scope, stored: changed) == changed)
        #expect(RoutineReference.slotIDs(scope: UUID(), stored: changed) != changed)
        #expect(RoutineReference.slotIDs(scope: scope, stored: [legacy[0], legacy[0]]) == legacy)
    }

    @Test func trainingStreakCountsWeeksAndIgnoresFutureSessions() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10))!
        let monday = calendar.date(byAdding: .day, value: -3, to: now)!
        let earlier = calendar.date(byAdding: .day, value: -7, to: monday)!
        let future = now.addingTimeInterval(3600)
        let before = TrainingCalendar(visits: [earlier, future], now: now, calendar: calendar)
        #expect(!before.trainedThisWeek && before.streak == 1)
        let after = TrainingCalendar(visits: [earlier, monday, monday.addingTimeInterval(3600)], now: now, calendar: calendar)
        #expect(after.trainedThisWeek && after.streak == 2)
        #expect(after.days.count == 2 && after.visits.count == 3)
    }
}
#endif
