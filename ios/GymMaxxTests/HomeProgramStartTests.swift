#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30: days before a program began were never missed. The week row
/// and a tapped day read the run's start, or the day the program was picked
/// up again after a while on another.
@MainActor
@Suite("Home before the program's start", .serialized)
struct HomeProgramStartTests {
    private var cal: Calendar { TrainingLog.calendar }

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func program(_ id: String) throws -> TrainingProgram {
        try #require(TrainingProgram.all.first { $0.id == id })
    }

    /// Thursday, on a program that trains Monday, Tuesday, Thursday and
    /// Friday, with nothing logged.
    private func thursday(start: Date?) -> HomeContext {
        let now = at(10, 15)
        let plan: [Character] = Array("AB-AB--")
        let workout = TodayWorkout(source: .plan, name: "Full Body", program: nil, week: nil, day: nil, deload: false,
                                   items: [], readiness: .green, comeback: 0)
        return HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: 3,
                           logs: [], sets: [], plates: [],
                           week: HomeWeek.make(trained: [], plan: plan, today: 3, target: 4), plan: plan,
                           state: .plan(deload: false), quiet: false, done: nil, workout: workout, routine: nil, back: [],
                           trainDays: [], firstDone: true, planStart: start)
    }

    @Test func daysBeforeTheStartAreQuietInTheRow() {
        let session = WorkoutSession()
        let row = HomeBuild.row(thursday(start: at(10, 9)), session: session)
        let looks = row.prefix(3).map { $0.look }
        #expect(looks == [BruutWeekTile.Look.none, BruutWeekTile.Look.none, BruutWeekTile.Look.none])
        #expect(row.prefix(3).allSatisfy { $0.spoken.hasSuffix("no workout") })
    }

    @Test func theStartsOwnDayAndLaterStillCount() {
        let session = WorkoutSession()
        // Started late on Tuesday: Monday is before it, Tuesday isn't.
        let row = HomeBuild.row(thursday(start: at(8, 21)), session: session)
        let looks = row.prefix(3).map { $0.look }
        #expect(looks == [BruutWeekTile.Look.none, BruutWeekTile.Look.missed, BruutWeekTile.Look.rest])
        // No start kept: the week reads as before.
        let unknown = HomeBuild.row(thursday(start: nil), session: session)
        #expect(unknown[0].look == BruutWeekTile.Look.missed)
    }

    @Test func aTappedDayBeforeTheStartSaysNoWorkout() {
        let session = WorkoutSession()
        let before = HomeBuild.day(0, thursday(start: at(8, 21)), session: session)
        #expect(before.title == "No workout")
        #expect(before.opens == .nothing)
        let after = HomeBuild.day(1, thursday(start: at(8, 21)), session: session)
        #expect(after.title == "Not logged")
        #expect(after.opens == .calendar)
    }

    @Test func aNewProgramCountsFromItsStart() throws {
        try withProgramRun { defaults in
            let first = try program("novice")
            #expect(ProgramRun.activeSince(first.name) == nil)
            ProgramRun.choose(first, now: at(7))
            defaults.set(first.name, forKey: ProgramRun.selectionKey)
            #expect(ProgramRun.activeSince(first.name) == at(7))
            // Another program, midweek: its own start, and the first has none
            // while it's shelved.
            let second = try program("meso")
            ProgramRun.choose(second, now: at(10))
            defaults.set(second.name, forKey: ProgramRun.selectionKey)
            #expect(ProgramRun.activeSince(second.name) == at(10))
            #expect(ProgramRun.activeSince(first.name) == nil)
        }
    }

    @Test func aResumedProgramCountsFromTheDayItCameBack() throws {
        try withProgramRun { defaults in
            let first = try program("novice")
            let second = try program("meso")
            ProgramRun.choose(first, now: TestDay.one)
            defaults.set(first.name, forKey: ProgramRun.selectionKey)
            ProgramRun.choose(second, now: TestDay.two)
            defaults.set(second.name, forKey: ProgramRun.selectionKey)
            ProgramRun.choose(first, now: at(10))
            defaults.set(first.name, forKey: ProgramRun.selectionKey)
            #expect(ProgramRun.activeSince(first.name) == at(10))
            // The run itself is untouched: its evidence is dated from here.
            #expect(ProgramRun.saved?.started == TestDay.one)
            // Choosing the program you're on moves nothing.
            ProgramRun.choose(first, now: at(12))
            #expect(ProgramRun.activeSince(first.name) == at(10))
            // Back from your own plan, it counts from today again.
            defaults.set("", forKey: ProgramRun.selectionKey)
            ProgramRun.choose(first, now: at(13))
            #expect(ProgramRun.activeSince(first.name) == at(13))
        }
    }

    @Test func theWavesKeepNoStartDay() throws {
        let waves = try #require(TrainingProgram.all.first { $0.kind == .waves })
        withProgramRun { _ in
            #expect(ProgramRun.activeSince(waves.name) == nil)
            #expect(ProgramRun.activeSince("") == nil)
        }
    }
}
#endif
