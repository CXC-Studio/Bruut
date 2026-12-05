#if DEBUG
import Foundation
import Testing
import UIKit
@testable import GymMaxx

private func workout(_ records: [String] = [], on date: Date = TestDay.one) -> WorkoutLog {
    WorkoutLog(date: date, volume: 10_000, records: records)
}

private let day: TimeInterval = 86_400

private func at(_ n: Double) -> Date { TestDay.one.addingTimeInterval(n * day) }

@MainActor
private func week(_ n: Int, _ state: TrainingWeek.State, sessions: Int = 4) -> TrainingWeek {
    TrainingWeek(start: at(Double(n * 7)), sessions: sessions, target: 4, state: state)
}

/// Library lifts that between them work all 18 groups on the map.
private let fullBody = ["Bench Press", "Lateral Raise", "Face Pull", "DB Curl", "Pull-Up",
                        "Deadlift", "Back Squat", "Cable Crunch", "Machine Calf Raise"]

private func sets(_ lifts: [String], on date: Date) -> [LoggedSet] {
    lifts.enumerated().map { logged($0.element, date, $0.offset, 100, 8) }
}

/// The lift badges from the real rules, with only these inputs.
@MainActor
private func badges(sets: [LoggedSet] = [], records: [Date] = []) -> [LiftBadge] {
    LiftBadgeRules.evaluate(LiftBadgeRules.Input(
        logs: [], sets: sets,
        kind: { name in
            ExerciseLibrary.named(name).map { LiftBadgeRules.Kind(equipment: $0.equipment, pattern: $0.pattern, unilateral: $0.unilateral) }
        },
        bodyWeight: { _ in nil }, weeks: [], streak: 0, records: records))
}

/// The earned app icons: the unlock rules (pure), the counts they read, and
/// that the built app actually carries every alternate icon and preview.
@MainActor
@Suite("App icons")
struct AppIconTests {
    // MARK: Rules

    @Test func mainAndBlackoutAreAlwaysAvailable() {
        let none = IconProgress(workouts: 0, records: 0)
        #expect(AppIconChoice.bruut.unlock.isMet(by: none))
        #expect(AppIconChoice.blackout.unlock.isMet(by: none))
        #expect(AppIconChoice.bruut.unlock.status(none) == nil)
    }

    @Test func goldUnlocksAtTenRecords() {
        let rule = AppIconChoice.gold.unlock
        #expect(!rule.isMet(by: IconProgress(workouts: 500, records: 9)))
        #expect(rule.isMet(by: IconProgress(workouts: 1, records: 10)))
        #expect(rule.status(IconProgress(workouts: 3, records: 4)) == "4 of 10 so far")
        #expect(rule.status(IconProgress(workouts: 3, records: 12)) == nil)
    }

    @Test func ironAndChalkUnlockOnWorkouts() {
        #expect(!AppIconChoice.iron.unlock.isMet(by: IconProgress(workouts: 49, records: 99)))
        #expect(AppIconChoice.iron.unlock.isMet(by: IconProgress(workouts: 50, records: 0)))
        #expect(!AppIconChoice.chalk.unlock.isMet(by: IconProgress(workouts: 99, records: 0)))
        #expect(AppIconChoice.chalk.unlock.isMet(by: IconProgress(workouts: 100, records: 0)))
    }

    @Test func inverseUnlocksAtTenWorkouts() {
        let rule = AppIconChoice.inverse.unlock
        #expect(rule == .workouts(10))
        #expect(!rule.isMet(by: IconProgress(workouts: 9, records: 40)))
        #expect(rule.isMet(by: IconProgress(workouts: 10, records: 0)))
        #expect(rule.status(IconProgress(workouts: 7, records: 0)) == "7 of 10 so far")
    }

    // MARK: Emerald: 12 weeks running

    @Test func emeraldNeedsTwelveWeeksRunning() {
        let rule = AppIconChoice.emerald.unlock
        #expect(rule == .weekRun(12))
        #expect(!rule.isMet(by: IconProgress(workouts: 500, records: 500, weekStreak: 11, bestWeekRun: 11)))
        #expect(rule.isMet(by: IconProgress(workouts: 0, records: 0, weekStreak: 12, bestWeekRun: 12)))
        let status = rule.status(IconProgress(workouts: 20, records: 0, weekStreak: 5, bestWeekRun: 8))
        #expect(status == "5 of 12 weeks so far")
        let ring = rule.ringValue(IconProgress(workouts: 20, records: 0, weekStreak: 5))
        #expect(ring == "5")
        #expect(rule.fraction(IconProgress(workouts: 0, records: 0, weekStreak: 6)) == 0.5)
        #expect(rule.howTo == "Hit 12 weeks running")
        #expect(rule.earned == "Earned with 12 weeks running")
    }

    @Test func emeraldStaysEarnedAfterTheRunBreaks() {
        let rule = IconUnlock.weekRun(12)
        let broken = IconProgress(workouts: 60, records: 0, weekStreak: 1, bestWeekRun: 12)
        #expect(rule.isMet(by: broken))
        #expect(rule.status(broken) == nil)
        #expect(rule.fraction(broken) == 1)
    }

    @Test func theLongestRunIsCountedLikeTheWeekBadges() {
        // 12 weeks on target with a snowflake week in the middle, then a miss.
        var weeks = (0..<12).map { week($0, $0 == 5 ? .frozen : .hit, sessions: $0 == 5 ? 0 : 4) }
        weeks.append(week(12, .missed, sessions: 1))
        weeks.append(week(13, .current, sessions: 4))
        let longest = LiftBadgeRules.longestRun(weeks)
        #expect(longest == 12)
        // The same run the "12 weeks" badge reads.
        let reached = LiftBadgeRules.runsReached(weeks)
        let badge = LiftBadgeRules.weeks(weeks, streak: 1).first { $0.id == "weeks-12" }
        #expect(badge?.earnedOn == reached[12])
        #expect(badge?.locked == false)

        let p = IconProgress(logs: [], weeks: weeks, streak: 1, sets: [], badges: [], now: at(95))
        #expect(p.bestWeekRun == 12)
        #expect(p.weekStreak == 1)
        #expect(AppIconChoice.emerald.unlock.isMet(by: p))

        // A miss in week 6 cuts it to two runs of 6 and 5.
        let cut = (0..<12).map { week($0, $0 == 6 ? .missed : .hit, sessions: $0 == 6 ? 0 : 4) }
        let cutRun = LiftBadgeRules.longestRun(cut)
        #expect(cutRun == 6)
        let none = LiftBadgeRules.longestRun([])
        #expect(none == 0)
    }

    // MARK: Halftone: every muscle in a week

    @Test func halftoneNeedsAllEighteenMuscles() {
        let rule = AppIconChoice.halftone.unlock
        #expect(rule == .everyMuscle)
        #expect(IconUnlock.muscleCount == 18)
        #expect(rule.goal == 18)
        #expect(!rule.isMet(by: IconProgress(workouts: 100, records: 0, musclesNow: 17, bestMuscleWeek: 17)))
        #expect(rule.isMet(by: IconProgress(workouts: 3, records: 0, musclesNow: 4, bestMuscleWeek: 18)))
        let status = rule.status(IconProgress(workouts: 3, records: 0, musclesNow: 11, bestMuscleWeek: 15))
        #expect(status == "11 of 18 in the last 7 days")
        #expect(rule.howTo == "Every muscle in a week")
        #expect(rule.earned == "Earned with all 18 muscles in a week")
    }

    @Test func everyMuscleInSevenDaysUsesTheMapsCrediting() {
        let all = sets(fullBody, on: at(0))
        // What the map would light after that workout: all 18.
        let lit = MuscleActivity.trained(MuscleActivity.setsPerMuscle(all, now: at(0), days: MuscleWindow.week.days))
        #expect(lit.count == 18)
        let best = MuscleActivity.mostTrainedInAWeek(all)
        #expect(best == 18)
        let p = IconProgress(logs: [], weeks: [], streak: 0, sets: all, badges: [], now: at(2))
        #expect(p.musclesNow == 18)
        #expect(AppIconChoice.halftone.unlock.isMet(by: p))
    }

    @Test func aSecondaryHalfSetLightsAMuscle() {
        // Back Squat works adductors only as a helper: half a set still counts.
        let squat = [logged("Back Squat", at(0), 0, 225, 5)]
        let lit = MuscleActivity.trained(squat, now: at(1))
        #expect(lit.contains(.adductors))
        #expect(lit.contains(.quads))
        #expect(!lit.contains(.calves))
    }

    @Test func aRollingSevenDayWindowCountsAcrossTheCalendarWeek() {
        // Calves five days after everything else: one 7-day window holds both.
        let rest = sets(fullBody.filter { $0 != "Machine Calf Raise" }, on: at(0))
        let calves = sets(["Machine Calf Raise"], on: at(5))
        let both = MuscleActivity.mostTrainedInAWeek(rest + calves)
        #expect(both == 18)
        // Eight days apart, no window holds both: the best is the 17.
        let late = sets(["Machine Calf Raise"], on: at(8))
        let apart = MuscleActivity.mostTrainedInAWeek(rest + late)
        #expect(apart == 17)
        let p = IconProgress(logs: [], weeks: [], streak: 0, sets: rest + late, badges: [], now: at(9))
        #expect(p.musclesNow == 1)
        #expect(p.bestMuscleWeek == 17)
        #expect(!AppIconChoice.halftone.unlock.isMet(by: p))
        // Earned weeks ago, still earned once the window has moved on.
        let earned = IconProgress(logs: [], weeks: [], streak: 0, sets: rest + calves, badges: [], now: at(40))
        #expect(earned.musclesNow == 0)
        #expect(AppIconChoice.halftone.unlock.isMet(by: earned))
        let empty = MuscleActivity.mostTrainedInAWeek([])
        #expect(empty == 0)
    }

    // MARK: Platinum: the top rung of a lift badge

    @Test func platinumNeedsATopRung() {
        let rule = AppIconChoice.platinum.unlock
        #expect(rule == .topRung)
        #expect(!rule.isMet(by: IconProgress(workouts: 400, records: 90)))
        #expect(rule.isMet(by: IconProgress(workouts: 0, records: 0, topRungs: 1)))
        #expect(rule.ringValue(IconProgress(workouts: 0, records: 0)) == nil)
        #expect(rule.status(IconProgress(workouts: 0, records: 0)) == "No badge at its top rung yet")
        #expect(rule.howTo == "Top rung of a badge")
    }

    @Test func aLowerRungDoesNotCountButTheTopDoes() {
        // Three plates is rung 3 of 4: not the top.
        let three = badges(sets: [logged("Deadlift", at(0), 0, 315, 1)])
        let p = IconProgress(logs: [], weeks: [], streak: 0, sets: [], badges: three, now: at(1))
        #expect(p.topRungs == 0)
        #expect(!AppIconChoice.platinum.unlock.isMet(by: p))
        // Four plates is the top of the plates ladder.
        let four = badges(sets: [logged("Deadlift", at(0), 0, 405, 1)])
        let q = IconProgress(logs: [], weeks: [], streak: 0, sets: [], badges: four, now: at(1))
        #expect(q.topRungs == 1)
        #expect(AppIconChoice.platinum.unlock.isMet(by: q))
        // So is a hundred records.
        let hundred = badges(records: (0..<100).map { at(Double($0)) })
        let r = IconProgress(logs: [], weeks: [], streak: 0, sets: [], badges: hundred, now: at(101))
        #expect(r.topRungs == 1)
    }

    @Test func platinumShowsTheClosestTopRung() {
        let list = badges(sets: [logged("Deadlift", at(0), 0, 375, 3)], records: (0..<14).map { at(Double($0)) })
        let p = IconProgress(logs: [], weeks: [], streak: 0, sets: [], badges: list, now: at(20))
        #expect(p.closestTop?.name == "Four plates")
        let status = AppIconChoice.platinum.unlock.status(p)
        #expect(status == "Closest: Four plates. Deadlift 375 now. 30 lb to go.")
        let fraction = AppIconChoice.platinum.unlock.fraction(p)
        #expect(abs(fraction - 375.0 / 405.0) < 0.0001)
    }

    @Test func fractionIsClamped() {
        let rule = IconUnlock.workouts(50)
        #expect(rule.fraction(IconProgress(workouts: 0, records: 0)) == 0)
        #expect(rule.fraction(IconProgress(workouts: 25, records: 0)) == 0.5)
        #expect(rule.fraction(IconProgress(workouts: 80, records: 0)) == 1)
        #expect(IconUnlock.always.fraction(IconProgress(workouts: 0, records: 0)) == 1)
        #expect(IconUnlock.records(0).isMet(by: IconProgress(workouts: 0, records: 0)))
    }

    @Test func howToReadsPlainly() {
        #expect(IconUnlock.records(10).howTo == "Set 10 records")
        #expect(IconUnlock.records(1).howTo == "Set your first record")
        #expect(IconUnlock.workouts(50).howTo == "Finish 50 workouts")
    }

    // MARK: Words (the picker's carousel)

    @Test func everyIconHasOneDryLine() {
        for c in AppIconChoice.allCases {
            let line = c.line
            #expect(!line.isEmpty)
            #expect(line.count <= 48, "\(c.title)'s line is too long for one line")
            #expect(!line.contains("!"), "\(c.title)'s line shouts")
            #expect(!line.contains("\n"))
        }
        let lines = AppIconChoice.allCases.map(\.line)
        #expect(Set(lines).count == lines.count)
        #expect(lines == [
            "Red on black. The house colours.",
            "Grey on black. Says nothing, lifts anyway.",
            "Black on red. Same mark, louder.",
            "Gold is for records. You know the rule.",
            "Bare metal, nothing polished.",
            "Green means done. Twelve weeks of it.",
            "Black on chalk. A hundred sessions of dust.",
            "Every muscle, one dot at a time.",
            "The top rung. Not silver. Look again.",
        ])
    }

    @Test func pickerOrderRunsEasiestFirst() {
        let order = AppIconChoice.allCases
        #expect(order == [.bruut, .blackout, .inverse, .gold, .iron, .emerald, .chalk, .halftone, .platinum])
        let titles = order.map(\.title)
        #expect(titles == ["Bruut", "Blackout", "Inverse", "Gold", "Iron", "Emerald", "Chalk", "Halftone", "Platinum"])
    }

    @Test func earnedReadsPlainly() {
        #expect(IconUnlock.always.earned == "Yours from day one")
        #expect(IconUnlock.records(10).earned == "Earned with 10 records")
        #expect(IconUnlock.workouts(50).earned == "Earned with 50 workouts")
        #expect(IconUnlock.workouts(1).earned == "Earned with your first workout")
    }

    // MARK: Counts

    @Test func progressCountsWorkoutsAndEveryRecord() {
        let p = IconProgress(logs: [workout(["Bench", "Squat"], on: TestDay.one), workout(on: TestDay.two),
                                     workout(["Deadlift"], on: TestDay.three)])
        #expect(p.workouts == 3)
        #expect(p.records == 3)
        #expect(IconProgress(logs: []) == IconProgress(workouts: 0, records: 0))
    }

    @Test func progressReadsTheSavedLog() {
        withTrainingLog { _ in
            TrainingLog.save([workout(["Bench"], on: TestDay.one), workout(["Squat", "Row"], on: TestDay.two)])
            let p = IconProgress(logs: TrainingLog.logs)
            #expect(p.workouts == TrainingLog.sessionCount)
            #expect(p.records == 3)
        }
    }

    // MARK: Names

    @Test func iconNamesAreUniqueAndRoundTrip() {
        let names = AppIconChoice.allCases.compactMap(\.iconName)
        #expect(Set(names).count == names.count)
        #expect(AppIconChoice.bruut.iconName == nil)
        for c in AppIconChoice.allCases {
            #expect(AppIconChoice.from(iconName: c.iconName) == c)
        }
        #expect(AppIconChoice.from(iconName: "Nope") == .bruut)
    }

    /// Earlier builds stored these; they must keep reading the same icon.
    @Test func existingRawValuesAndNamesAreUnchanged() {
        let kept: [(String, String?)] = [("bruut", nil), ("blackout", "AppIconBlackout"), ("gold", "AppIconGold"),
                                         ("iron", "AppIconIron"), ("chalk", "AppIconChalk")]
        for (raw, name) in kept {
            let choice = AppIconChoice(rawValue: raw)
            #expect(choice != nil, "\(raw) is gone")
            #expect(choice?.iconName == name)
        }
    }

    /// An icon iOS still has set that this build no longer ships (an old
    /// one like Coral or Lilac) reads as the main icon, and an unknown raw
    /// value reads as nothing, never a crash.
    @Test func aRetiredIconFallsBackToTheMainOne() {
        #expect(AppIconChoice.from(iconName: "AppIconCoral") == .bruut)
        #expect(AppIconChoice.from(iconName: "AppIconLilac") == .bruut)
        #expect(AppIconChoice(rawValue: "lilac") == nil)
    }

    /// The asset catalog's alternate icons reach the app's Info.plist only
    /// when project.yml lists them; a missing one would make iOS refuse it.
    @Test func builtAppListsEveryAlternateIcon() {
        let info = Bundle.main.infoDictionary ?? [:]
        let icons = (info["CFBundleIcons"] ?? info["CFBundleIcons~ipad"]) as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any] ?? [:]
        let names = AppIconChoice.allCases.compactMap(\.iconName)
        #expect(names.count == 8)
        for name in names {
            #expect(alternates[name] != nil, "\(name) is missing from CFBundleAlternateIcons")
        }
        // And nothing the picker can't reach (a retired icon left behind).
        let shipped = Set(alternates.keys)
        #expect(shipped == Set(names))
    }

    @Test func everyPreviewImageShips() {
        let previews = AppIconChoice.allCases.map(\.preview)
        #expect(Set(previews).count == 9)
        for name in previews {
            let image = UIImage(named: name)
            #expect(image != nil, "\(name) is missing")
            // The picker draws it at the Home Screen's 60 pt.
            let size = image?.size ?? .zero
            #expect(size == CGSize(width: 60, height: 60), "\(name) is \(size), not 60 pt")
        }
    }
}
#endif
