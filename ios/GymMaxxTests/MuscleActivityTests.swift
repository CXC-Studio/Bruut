#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The muscle map's numbers: hard sets per muscle from logged sets, the
/// window they count in, and the recovery estimate. Pure functions over a
/// list of sets, so nothing is saved or read.
@MainActor
@Suite("Muscle map: sets per muscle and recovery")
struct MuscleActivityTests {
    let now = TestDay.three

    private func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    private func sets(_ lift: String, _ count: Int, hoursAgo: Double) -> [LoggedSet] {
        (0..<count).map { logged(lift, ago(hoursAgo), $0, 100, 8) }
    }

    @Test func aSetCountsOneForItsMainMuscleAndHalfForHelpers() {
        // Bench press: chest, helped by front delts and triceps.
        #expect(MuscleTargets.of(lift: "Bench Press") == MuscleTargets(primary: [.chest], secondary: [.frontdelts, .triceps]))
        let per = MuscleActivity.setsPerMuscle(sets("Bench Press", 4, hoursAgo: 24), now: now, days: 7)
        #expect(per[.chest] == 4)
        #expect(per[.frontdelts] == 2)
        #expect(per[.triceps] == 2)
        #expect(per[.lats] == nil)
    }

    @Test func setsFromDifferentLiftsAddUp() {
        let log = sets("Bench Press", 3, hoursAgo: 30) + sets("Tricep Pushdown", 3, hoursAgo: 30)
        let per = MuscleActivity.setsPerMuscle(log, now: now, days: 7)
        #expect(per[.triceps] == 4.5)
        #expect(per[.chest] == 3)
    }

    @Test func theSevenDayWindowCountsOnlyTheLastSevenDays() {
        let day = 24.0
        let log = [
            logged("Bench Press", ago(7 * day - 0.01), 0, 225, 5),   // just inside
            logged("Bench Press", ago(7 * day), 0, 225, 5),          // exactly 7 days ago: out
            logged("Bench Press", ago(7 * day + 1), 0, 225, 5),      // older: out
            logged("Bench Press", now.addingTimeInterval(3600), 0, 225, 5), // after now: out
        ]
        #expect(MuscleActivity.setsPerMuscle(log, now: now, days: 7)[.chest] == 1)
        #expect(MuscleActivity.setsPerMuscle(log, now: now, days: 28)[.chest] == 3)
    }

    @Test func fourWeeksReadsAsAWeeklyAverage() {
        let log = sets("Bench Press", 8, hoursAgo: 24 * 10)
        let month = MuscleActivity.summary(of: log, now: now, window: .month)
        #expect(month.sets(.chest) == 2)
        let week = MuscleActivity.summary(of: log, now: now, window: .week)
        #expect(week.sets(.chest) == 0)
    }

    @Test func anUnknownLiftMapsToNothing() {
        #expect(MuscleTargets.of(lift: "Zercher Yoke Walk") == nil)
        let unknown = sets("Zercher Yoke Walk", 5, hoursAgo: 2)
        #expect(MuscleActivity.setsPerMuscle(unknown, now: now, days: 7).isEmpty)
        let summary = MuscleActivity.summary(of: unknown, now: now)
        #expect(!summary.hasHistory)
        #expect(summary.recovery.isEmpty)

        // Mixed in with a known lift, only the known one counts.
        let mixed = MuscleActivity.setsPerMuscle(unknown + sets("Lateral Raise", 2, hoursAgo: 2), now: now, days: 7)
        #expect(mixed == [.sidedelts: 2])
    }

    @Test func aProgramsVolumeSetsAreTheSameLift() {
        let per = MuscleActivity.setsPerMuscle(sets("Bench Press, volume", 2, hoursAgo: 5), now: now, days: 7)
        #expect(per[.chest] == 2)
    }

    @Test func setsWithNoRepsDontCount() {
        let log = [logged("Bench Press", ago(5), 0, 225, 0), logged("Bench Press", ago(5), 1, 225, 5)]
        #expect(MuscleActivity.setsPerMuscle(log, now: now, days: 7)[.chest] == 1)
    }

    @Test func recoveryTimeGrowsWithTheSetsTaken() {
        #expect(MuscleActivity.recoveryHours(load: 1) == 24)
        #expect(MuscleActivity.recoveryHours(load: 2.5) == 24)
        #expect(MuscleActivity.recoveryHours(load: 3) == 48)
        #expect(MuscleActivity.recoveryHours(load: 5.5) == 48)
        #expect(MuscleActivity.recoveryHours(load: 6) == 72)
        #expect(MuscleActivity.recoveryHours(load: 20) == 72)
    }

    @Test func recoveryStatesSplitAtHalfAndFullTime() {
        // A big session (72 h): recently worked to 36 h, recovering to 72 h.
        #expect(MuscleActivity.recoveryState(hoursSince: 35.9, load: 8) == .recent)
        #expect(MuscleActivity.recoveryState(hoursSince: 36, load: 8) == .recovering)
        #expect(MuscleActivity.recoveryState(hoursSince: 71.9, load: 8) == .recovering)
        #expect(MuscleActivity.recoveryState(hoursSince: 72, load: 8) == .fresh)
        // A moderate one (48 h).
        #expect(MuscleActivity.recoveryState(hoursSince: 23, load: 4) == .recent)
        #expect(MuscleActivity.recoveryState(hoursSince: 24, load: 4) == .recovering)
        #expect(MuscleActivity.recoveryState(hoursSince: 48, load: 4) == .fresh)
        // A light one (24 h).
        #expect(MuscleActivity.recoveryState(hoursSince: 11, load: 1) == .recent)
        #expect(MuscleActivity.recoveryState(hoursSince: 12, load: 1) == .recovering)
        #expect(MuscleActivity.recoveryState(hoursSince: 24, load: 1) == .fresh)
        // Never trained.
        #expect(MuscleActivity.recoveryState(hoursSince: 1, load: 0) == .fresh)
    }

    @Test func recoveryFromALog() {
        // Back squat works quads and glutes, helped by adductors and lower back.
        let summary = MuscleActivity.summary(of: sets("Back Squat", 8, hoursAgo: 30), now: now)
        #expect(summary.state(.quads) == .recent)        // 8 sets: 72 h, 30 < 36
        #expect(summary.state(.glutes) == .recent)
        #expect(summary.state(.adductors) == .recovering) // 4 sets: 48 h, 30 >= 24
        #expect(summary.state(.calves) == .fresh)
        #expect(summary.freshAt[.quads] == ago(30).addingTimeInterval(72 * 3600))
        #expect(summary.lastTrained[.quads] == ago(30))
    }

    @Test func twoWorkoutsInOneDayAddUpForRecovery() {
        // 2 sets, then 2 more 7 hours later: 4 sets, so 48 h, not 24.
        let summary = MuscleActivity.summary(of: sets("Cable Fly", 2, hoursAgo: 20) + sets("Cable Fly", 2, hoursAgo: 13), now: now)
        #expect(summary.state(.chest) == .recent)
        // Sets more than a day before the last session don't add.
        let apart = MuscleActivity.summary(of: sets("Cable Fly", 4, hoursAgo: 60) + sets("Cable Fly", 1, hoursAgo: 13), now: now)
        #expect(apart.state(.chest) == .recovering)
    }

    @Test func theUITestDemoWeekShowsEveryState() {
        let summary = MuscleActivity.summary(of: MuscleActivity.demo(now: now), now: now)
        #expect(summary.hasHistory)
        #expect(summary.sets(.quads) > MuscleShade.highVolume)
        #expect(summary.sets(.chest) == 13)
        #expect(summary.state(.chest) == .recent)
        #expect(summary.state(.quads) == .recovering)
        #expect(summary.state(.calves) == .fresh)
        #expect(MusclesTile.behind(summary) == [.hamstrings, .sidedelts])
    }

    @Test func headlineNumbersComeFromTheLog() {
        // 4 bench sets yesterday, 3 unknown sets, and 2 sets 9 days ago.
        let log = sets("Bench Press", 4, hoursAgo: 24) + sets("Zercher Yoke Walk", 3, hoursAgo: 24)
            + sets("Lateral Raise", 2, hoursAgo: 24 * 9)
        let week = MuscleActivity.summary(of: log, now: now, window: .week)
        #expect(week.hardSets == 4)
        let month = MuscleActivity.summary(of: log, now: now, window: .month)
        #expect(month.hardSets == 6)
        #expect(week.lastWorkout == ago(24))
        #expect(MuscleActivity.summary(of: [], now: now).lastWorkout == nil)
    }

    @Test func daysSinceCountsCalendarDays() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now).addingTimeInterval(12 * 3600)
        #expect(MuscleActivity.daysSince(today.addingTimeInterval(-3600), now: today) == 0)
        #expect(MuscleActivity.daysSince(today.addingTimeInterval(-24 * 3600), now: today) == 1)
        #expect(MuscleActivity.daysSince(today.addingTimeInterval(-3 * 24 * 3600), now: today) == 3)
        #expect(MuscleActivity.daysSince(today.addingTimeInterval(3600), now: today) == 0)
    }

    @Test func theTrainedRampStepsAndRingsOverTwenty() {
        #expect(MuscleShade.tone(sets: 0) == .untrained)
        #expect(MuscleShade.tone(sets: 0.5) == .light)
        #expect(MuscleShade.tone(sets: 5) == .moderate)
        #expect(MuscleShade.tone(sets: 10) == .high)
        #expect(MuscleShade.tone(sets: 25) == .high)
        let fills = MuscleWeek(sets: [.quads: 21, .chest: 20]).fills(.sets)
        #expect(fills.overTarget == [.quads])
    }
}
#endif
