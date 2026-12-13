#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

private let day: TimeInterval = 86_400

private func at(_ n: Int) -> Date { TestDay.one.addingTimeInterval(Double(n) * day) }

private func set(_ lift: String, _ n: Int, _ weight: Int, _ reps: Int, position: Int = 0) -> LoggedSet {
    LoggedSet(lift: lift, date: at(n), position: position, weight: weight, reps: reps, repsRight: nil, rpe: nil, record: false)
}

/// The rules' input with the real exercise library and nothing else.
@MainActor
private func input(sets: [LoggedSet] = [], logs: [WorkoutLog] = [], records: [Date] = [],
                   weeks: [TrainingWeek] = [], streak: Int = 0,
                   body: @escaping (Date) -> Double? = { _ in nil }) -> LiftBadgeRules.Input {
    LiftBadgeRules.Input(
        logs: logs, sets: sets,
        kind: { name in
            ExerciseLibrary.named(name).map { LiftBadgeRules.Kind(equipment: $0.equipment, pattern: $0.pattern, unilateral: $0.unilateral) }
        },
        bodyWeight: body, weeks: weeks, streak: streak, records: records)
}

private func find(_ list: [LiftBadge], _ id: String) -> LiftBadge? { list.first { $0.id == id } }

/// The lift badges' rules, the metals, the step awards' rules and the
/// inbox that queues earn moments. Pure: every input is made here.
@MainActor
@Suite("Badges", .serialized)
struct BadgeRulesTests {
    // MARK: Metals

    @Test func platinumTopsEveryLadderAndGoldIsRecords() {
        #expect(MedalMetal.ladder(1, of: 4) == .steel)
        #expect(MedalMetal.ladder(2, of: 4) == .bronze)
        #expect(MedalMetal.ladder(3, of: 4) == .silver)
        #expect(MedalMetal.ladder(4, of: 4) == .platinum)
        #expect(MedalMetal.ladder(1, of: 2) == .silver)
        #expect(MedalMetal.ladder(1, of: 3) == .bronze)
        #expect(MedalMetal.ladder(2, of: 3) == .silver)
        #expect(MedalMetal.ladder(1, of: 7) == .steel)
        #expect(MedalMetal.ladder(6, of: 7) == .silver)
        #expect(MedalMetal.ladder(7, of: 7) == .platinum)
        let all = LiftBadgeRules.evaluate(input())
        for b in all where b.family != .record {
            #expect((b.metal == .platinum) == (b.rung == b.rungs), "\(b.id)")
            #expect(b.metal != .gold, "\(b.id)")
        }
        #expect(all.filter { $0.family == .record }.allSatisfy { $0.metal == .gold })
    }

    // MARK: Nothing until it happens

    @Test func anEmptyLogEarnsNothing() {
        let all = LiftBadgeRules.evaluate(input())
        #expect(all.count == 34)
        #expect(Set(all.map(\.id)).count == all.count)
        let allLocked = all.allSatisfy { $0.locked }
        #expect(allLocked)
        #expect(all.allSatisfy { $0.progress == 0 })
        // The ids Home and the screenshot walk use are still there.
        for id in ["first", "hundred", "one-plate", "two-plates", "three-plates", "four-plates", "bw-bench", "bw-squat",
                   "weeks-4", "weeks-12", "weeks-26", "weeks-52"] {
            #expect(find(all, id) != nil, "\(id)")
        }
    }

    // MARK: Plates

    @Test func platesCountBigBarbellLiftsOnly() throws {
        let all = LiftBadgeRules.evaluate(input(sets: [
            set("Barbell Curl", 1, 315, 5),        // a curl never counts
            set("Bench Press", 2, 225, 1),
            set("Back Squat", 3, 2250, 5),         // a typo is ignored
        ]))
        #expect(find(all, "one-plate")?.locked == false)
        let two = try #require(find(all, "two-plates"))
        #expect(two.earned == "Bench Press 225 × 1, \(LiftBadgeRules.day(at(2)))")
        #expect(two.earnedOn == at(2))
        let three = try #require(find(all, "three-plates"))
        #expect(three.locked)
        #expect(three.progress == 225.0 / 315.0)
        #expect(three.toGo == "Bench Press 225 now. 90 lb to go.")
        let four = try #require(find(all, "four-plates"))
        #expect(three.next == "Four plates: \(four.rule)")
    }

    // MARK: Dumbbells

    @Test func dumbbellMilestonesCountPressesAndRowsByOneBell() {
        let all = LiftBadgeRules.evaluate(input(sets: [
            set("DB Fly", 1, 80, 10),               // a fly never counts
            set("Incline DB Press", 2, 50, 8),
            set("Single-Arm DB Row", 3, 70, 10),
        ]))
        #expect(find(all, "db-25")?.locked == false)
        #expect(find(all, "db-50")?.earnedOn == at(2))
        #expect(find(all, "db-75")?.locked == true)
        #expect(find(all, "db-75")?.progress == 70.0 / 75.0)
    }

    // MARK: Body weight

    @Test func bodyWeightIsTheWeightOnTheDay() {
        // 180 lb when the 185 bench happened; 220 lb later never takes it back.
        let all = LiftBadgeRules.evaluate(input(sets: [set("Bench Press", 2, 185, 1), set("Bench Press", 9, 190, 1)],
                                                body: { d in d < at(5) ? 180 : 220 }))
        #expect(find(all, "bw-bench")?.earnedOn == at(2))
        #expect(find(all, "bw-bench-15")?.locked == true)
    }

    @Test func noBodyWeightSaysWhatItNeeds() {
        let all = LiftBadgeRules.evaluate(input(sets: [set("Back Squat", 1, 315, 3)]))
        #expect(find(all, "bw-squat")?.locked == true)
        #expect(find(all, "bw-squat")?.toGo == "Needs your body weight. Log it in Progress › Body.")
    }

    // MARK: Workouts, volume, records, weeks

    @Test func workoutCountsAndVolumeWithACap() {
        var logs = (0..<10).map { WorkoutLog(date: at($0), volume: 12_000, records: []) }
        logs.append(WorkoutLog(date: at(20), volume: 9_000_000, records: []))  // a typo'd workout
        let all = LiftBadgeRules.evaluate(input(logs: logs))
        #expect(find(all, "first")?.earnedOn == at(0))
        #expect(find(all, "workouts-10")?.earnedOn == at(9))
        #expect(find(all, "workouts-25")?.toGo == "11 of 25.")
        // 120,000 + at most 150,000 for the typo: 270,000.
        #expect(find(all, "volume-100k")?.earnedOn == at(8))
        #expect(find(all, "volume-500k")?.locked == true)
        #expect(find(all, "volume-500k")?.progress == 270_000.0 / 500_000.0)
    }

    @Test func recordsFollowThePlateWall() {
        let dates = (0..<10).map { at($0 * 2) }.shuffled()
        let all = LiftBadgeRules.evaluate(input(records: dates))
        #expect(find(all, "rec-1")?.earnedOn == at(0))
        #expect(find(all, "rec-10")?.earnedOn == at(18))
        #expect(find(all, "rec-25")?.toGo == "10 of 25 records.")
    }

    @Test func weeksOnTargetFromTheWeeks() {
        let weeks = (0..<5).map { i in
            TrainingWeek(start: at(i * 7), sessions: i == 2 ? 0 : 4, target: 4, state: i == 2 ? .frozen : .hit)
        }
        let all = LiftBadgeRules.evaluate(input(weeks: weeks, streak: 5))
        #expect(find(all, "weeks-4")?.earnedOn == at(21))
        #expect(find(all, "weeks-12")?.progress == 5.0 / 12.0)
        let broken = [TrainingWeek(start: at(0), sessions: 4, target: 4, state: .hit),
                      TrainingWeek(start: at(7), sessions: 0, target: 4, state: .missed),
                      TrainingWeek(start: at(14), sessions: 4, target: 4, state: .hit)]
        #expect(find(LiftBadgeRules.evaluate(input(weeks: broken, streak: 1)), "weeks-4")?.locked == true)
    }

    // MARK: The row

    @Test func theRowShowsNewestEarnedThenNextRungs() {
        let all = LiftBadgeRules.evaluate(input(
            sets: [set("Deadlift", 1, 135, 5), set("Deadlift", 3, 225, 3), set("Deadlift", 5, 315, 1)],
            logs: [WorkoutLog(date: at(2), volume: 5_000, records: [])]))
        let row = LiftBadge.featured(all)
        #expect(row.prefix(3).map(\.id) == ["three-plates", "two-plates", "first"])
        #expect(row[3].id == "four-plates")
        #expect(row.count == 8)
        // One per ladder among the next ones.
        let ladders = row.dropFirst(3).map(\.ladder)
        #expect(Set(ladders).count == ladders.count)
    }

    @Test func theDemoKeepsTheScreenshotWalksBadges() {
        let demo = LiftBadgeRules.demo(now: at(60))
        #expect(demo.count == 34)
        #expect(find(demo, "three-plates")?.locked == false)
        #expect(find(demo, "four-plates")?.locked == true)
        let row = LiftBadge.featured(demo)
        #expect(row.contains { $0.id == "three-plates" })
        #expect(row.contains { $0.id == "four-plates" })
    }

    // MARK: Steps

    @Test func stepDaysThatCantBeRealAreLeftOut() {
        let cal = Calendar.current
        let start = cal.startOfDay(for: at(0))
        var steps: [Date: Int] = [:]
        steps[start] = 12_000
        steps[cal.date(byAdding: .day, value: 1, to: start)!] = 250_000   // a stuck sensor
        steps[cal.date(byAdding: .day, value: 2, to: start)!] = 21_000
        let days = StepAwards.timeline(steps: steps, miles: [:], through: cal.date(byAdding: .day, value: 3, to: start)!, calendar: cal)
        #expect(days.count == 4)
        #expect(days[1].steps == 0)
        #expect(!days[1].hasReading && !days[3].hasReading)
        #expect(days[0].hasReading && days[2].hasReading)
        let best = StepAwards.best(days)
        #expect(best.mark == "21K")
        #expect(best.metal == .gold)
        #expect(StepAwards.bigDay(days, goal: 20_000, rung: 2).earnedOn == days[2].date)
        #expect(StepAwards.bigDay(days, goal: 30_000, rung: 3).progress == 21_000.0 / 30_000.0)
    }

    @Test func distanceAndLifetimeLadders() {
        let cal = Calendar.current
        let start = cal.startOfDay(for: at(0))
        var steps: [Date: Int] = [:]
        var miles: [Date: Double] = [:]
        for i in 0..<10 {
            let d = cal.date(byAdding: .day, value: i, to: start)!
            steps[d] = 9_000
            miles[d] = 4.0
        }
        let days = StepAwards.timeline(steps: steps, miles: miles, through: cal.date(byAdding: .day, value: 9, to: start)!, calendar: cal)
        let marathon = StepAwards.window(days, id: "steps-marathon", name: "Marathon week", miles: 26.2, rung: 1)
        // 4 miles a day passes 26.2 on the seventh day.
        #expect(marathon.earnedOn == days[6].date)
        let ultra = StepAwards.window(days, id: "steps-ultra", name: "Ultra week", miles: 50, rung: 3)
        #expect(ultra.locked)
        #expect(ultra.progress == 28.0 / 50.0)
        let million = StepAwards.lifetime(days, goal: 1_000_000, rung: 1)
        #expect(million.progress == 90_000.0 / 1_000_000.0)
        #expect(million.id == "steps-million")
    }

    @Test func aPerfectWeekNeedsEveryDayOnGoal() {
        let cal = TrainingLog.calendar
        // Thursday 3 Dec 2026; the week before ran Mon 23 to Sun 29 Nov.
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12))!
        let monday = cal.date(from: DateComponents(year: 2026, month: 11, day: 23))!
        var byDay: [Date: StepDay] = [:]
        for i in 0..<10 {
            let d = Calendar.current.startOfDay(for: cal.date(byAdding: .day, value: i, to: monday)!)
            byDay[d] = StepDay(date: d, steps: 11_000, goal: 10_000)
        }
        let earned = StepAwards.perfectWeek(byDay, now: now)
        #expect(earned.earnedOn == Calendar.current.startOfDay(for: monday))
        let wednesday = Calendar.current.startOfDay(for: cal.date(byAdding: .day, value: 2, to: monday)!)
        byDay[wednesday] = StepDay(date: wednesday, steps: 4_000, goal: 10_000)
        #expect(StepAwards.perfectWeek(byDay, now: now).locked)
        byDay.removeValue(forKey: wednesday)
        #expect(StepAwards.perfectWeek(byDay, now: now).locked)
        #expect(!StepAwards.perfectWeek(byDay, now: now, exempt: [wednesday]).locked)
        #expect(StepAwards.perfectWeek(byDay, now: now, exempt: [monday]).locked)
    }

    @Test func missingDistancesNeverBecomeFakeMilesOrMeasuredZeros() {
        let cal = Calendar.current
        let start = cal.startOfDay(for: at(0))
        let end = cal.date(byAdding: .day, value: 7, to: start)!
        let days = StepAwards.timeline(steps: [start: 0], miles: [end: 50], through: end, calendar: cal)
        #expect(days[0].hasReading && days[0].steps == 0)
        #expect(!days[7].hasReading)
        let award = StepAwards.window(days, id: "steps-ultra", name: "Ultra week", miles: 50, rung: 3)
        #expect(award.locked && award.toGo.contains("No readings"))
        #expect(StepAwards.lifetime([], goal: 1_000_000, rung: 1).toGo.contains("No step readings"))
    }

    // MARK: The inbox

    @Test func theInboxNeverFloodsAnOldLogAndShowsEachOnce() {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let inbox = BadgeInbox()
        inbox.defaults = scratch.defaults
        let now = at(100)
        var old = LiftBadgeRules.evaluate(input())
        old[0].earned = "First record, long ago"
        old[0].earnedOn = at(1)
        inbox.sync(old.map(\.info), now: now)
        // Earned long before the inbox first looked: marked seen, no moment.
        #expect(inbox.next(among: old.map(\.info)) == nil)

        var fresh = old
        fresh[1].earned = "Record number 10"
        fresh[1].earnedOn = at(101)
        inbox.sync(fresh.map(\.info), now: at(101))
        #expect(inbox.next(among: fresh.map(\.info))?.id == fresh[1].id)
        inbox.markSeen([fresh[1].id])
        inbox.sync(fresh.map(\.info), now: at(102))
        #expect(inbox.next(among: fresh.map(\.info)) == nil)

        // Seen is saved: a new inbox on the same store doesn't show it again.
        let again = BadgeInbox()
        again.defaults = scratch.defaults
        again.sync(fresh.map(\.info), now: at(103))
        #expect(again.next(among: fresh.map(\.info)) == nil)
    }
}
#endif
