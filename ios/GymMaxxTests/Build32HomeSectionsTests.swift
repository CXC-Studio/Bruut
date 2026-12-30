#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32: the sections under Home's card. Which parts a day has and
/// in what order, the shape of the day's numbers, what each card offers, and
/// where every part rests against the nav.
@MainActor
@Suite("Build 32 Home's sections", .serialized)
struct Build32HomeSectionsTests {
    private var cal: Calendar { TrainingLog.calendar }

    // MARK: A Thursday

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func workout(_ names: [String] = ["Bench Press", "Lat Pulldown", "Barbell Row", "Hammer Curl"]) throws -> TodayWorkout {
        let items = try names.map { name in
            TodayWorkout.Item(lift: try #require(LiftKit.lift(named: name)),
                              sets: Array(repeating: .init(weight: 100, reps: 5), count: 3))
        }
        return TodayWorkout(source: .plan, name: "Push", program: nil, week: nil, day: nil, deload: false, items: items,
                            readiness: .green, comeback: 0)
    }

    /// A program that trains Monday, Tuesday, Thursday, Friday and Saturday.
    private func context(_ w: TodayWorkout, state: HomeDay, plan: [Character]? = Array("AB-ABA-"), trained: Set<Int> = []) -> HomeContext {
        let now = at(10, 15)
        let done: HomeTrained?
        if case .trained = state {
            done = HomeTrained(name: "Push", workouts: 1, minutes: 50, sets: 12, volume: 9000, records: [], finished: now, best: nil)
        } else {
            done = nil
        }
        return ownDays(HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: 3, logs: [],
                           sets: [], plates: [], week: HomeWeek.make(trained: trained, plan: plan, today: 3, target: 4),
                           plan: plan, state: state, done: done, workout: w, routine: nil, back: [],
                           trainDays: TrainDays.make(trained: trained, plan: plan, today: 3, state: TrainToday.from(state)),
                           firstDone: true))
    }

    private func today(_ c: HomeContext) -> HomeCardModel { HomeBuild.day(3, c, session: WorkoutSession()) }

    /// The card of a day picked on the strip, with its key.
    private func picked(_ i: Int, _ c: HomeContext, active: Bool = false) -> HomeCardModel {
        let s = WorkoutSession()
        return withNoProgram {
            HomeCardRules.keyed(HomeBuild.day(i, c, session: s), day: HomeBuild.row(c, session: s)[i], active: active)
        }
    }

    private func isTrainNow(_ card: HomeCardModel) -> Bool { if case .trainNow = card.key { true } else { false } }
    private func isProgram(_ card: HomeCardModel) -> Bool { if case .program = card.key { true } else { false } }

    // MARK: The order

    @Test func homeRunsFromTheCardToTheLibrary() {
        #expect(HomeSections.parts(active: false, coming: true, notice: false, free: false)
            == [.header, .strip, .card, .numbers, .comingUp, .thisWeek, .routines, .library])
        #expect(HomeSections.parts(active: false, coming: true, notice: true, free: false)
            == [.header, .strip, .card, .numbers, .comingUp, .notice, .thisWeek, .routines, .library])
        #expect(!HomeSections.parts(active: false, coming: false, notice: false, free: false).contains(.comingUp))
    }

    @Test func aWorkoutUnderWayKeepsResumeOverTheCalendar() {
        let parts = HomeSections.parts(active: true, coming: true, notice: false, free: false)
        #expect(parts == [.header, .card, .strip, .numbers, .comingUp, .thisWeek, .routines, .library])
    }

    // MARK: The day's numbers

    @Test func theNumbersAreOneLineUnderADaysLifts() throws {
        let w = try workout()
        for state in [.plan(deload: false), .dayOne] as [HomeDay] {
            #expect(HomeSections.oneLine(today(context(w, state: state)), state: state))
        }
        // The finished day's rows come from its log.
        var done = HomeCardModel(eyebrow: "Done · today", title: "Push", titleID: "trainedBand", done: true)
        done.lifts = [HomeLiftLine(id: 0, name: "Bench Press", icon: "bench", detail: "3 × 5", value: "165", unit: "lb")]
        #expect(HomeSections.oneLine(done, state: .trained(record: false)))
    }

    @Test func aDayWithNoLiftsKeepsTheThreeColumns() throws {
        let w = try workout()
        // A rest day lists the next workout's lifts, and has the room.
        let rest = today(context(w, state: .rest))
        #expect(rest.lifts.count == HomeLiftFold.restRows)
        #expect(!HomeSections.oneLine(rest, state: .rest))
        #expect(!HomeSections.oneLine(HomeBuild.freeCard(), state: .plan(deload: false)))
        // A plan with nothing on it.
        #expect(!HomeSections.oneLine(today(context(try workout([]), state: .plan(deload: false))), state: .plan(deload: false)))
    }

    private func reading(steps: Int?, taken: Int = 3, of total: Int = 5) -> HomeQuietLine.Reading {
        HomeQuietLine.Reading(hasSteps: steps != nil, steps: steps ?? 0, stepGoal: 8000, water: 24, waterUnit: "oz",
                              waterFilled: 2, waterMet: false, taken: taken, supplementTotal: total)
    }

    @Test func theLineSaysTheThreeNumbers() {
        #expect(reading(steps: 2310).words.map { $0.shown + " " + $0.word }
            == [2310.formatted() + " steps", "24 oz water", "3 of 5 supplements"])
        #expect(reading(steps: 0).words.first?.shown == "0")
        #expect(reading(steps: nil, taken: 0, of: 0).words.map(\.shown) == ["–", "24", "–"])
    }

    @Test func theLineTakesAWholeTouch() {
        #expect(HomeQuietLine.line + 2 * HomeQuietLine.reach(factor: 1, stacked: false) == 44)
        #expect(HomeQuietLine.reach(factor: 3, stacked: false) == 0)
        #expect(HomeQuietLine.reach(factor: 2, stacked: true) == 0)
        // It never reaches the key at the card's foot.
        for phone in HomeStart.phones {
            let g = HomeGrid.pick(height: phone.screen)
            #expect(HomeQuietLine.reach(factor: 1, stacked: false) <= g.section + g.pad)
        }
    }

    // MARK: Coming up

    @Test func aRestDaysComingUpStartsADayLater() throws {
        let c = context(try workout(), state: .rest)
        // The card has Friday's.
        #expect(today(c).homeMeta?.contains("tomorrow") == true)
        let home = c.comingUp(skipping: HomeSections.comingSkips(.rest))
        #expect(home.map(\.index) == [5, 7, 8])
        // The list on its own keeps it.
        #expect(c.comingUp().map(\.index) == [4, 5, 7])
    }

    @Test func anyOtherDaysComingUpStartsWithTheNextWorkout() throws {
        for state in [.plan(deload: false), .underWay, .comeback, .dayOne, .trained(record: true)] as [HomeDay] {
            #expect(HomeSections.comingSkips(state) == 0)
        }
        let c = context(try workout(), state: .plan(deload: false))
        #expect(c.comingUp().map(\.index) == [4, 5, 7])
        #expect(c.comingUp().first?.day == 11)
        #expect(context(try workout(), state: .plan(deload: false), plan: nil).comingUp().isEmpty)
    }

    // MARK: No program

    @Test func theFreeCardOffersEachWayInOnce() {
        #expect(HomeFreeRow.allCases.map(\.title) == ["Pick a program", "Your routines", "Quick log"])
        let card = HomeBuild.freeCard()
        #expect(card.free)
        // Nothing it offers stands again under it.
        let parts = HomeSections.parts(active: false, coming: false, notice: false, free: true)
        #expect(parts == [.header, .strip, .card, .numbers, .thisWeek, .library])
        #expect(TrnLibraryRow.shown(ready: true, offered: true) == [.exercises])
    }

    @Test func anyOtherDayHasTheWholeLibrary() {
        #expect(TrnLibraryRow.shown(ready: true) == [.programs, .exercises, .empty, .quickLog])
        // An empty workout and Quick log step aside under way.
        #expect(TrnLibraryRow.shown(ready: false) == [.programs, .exercises])
    }

    @Test func yourRoutinesSaysWhatItsPageDoes() {
        #expect(HomeFreeRow.routines([], hasLogs: true) == "Make one, or repeat a recent workout")
        #expect(HomeFreeRow.routines([], hasLogs: false) == "Make one")
        #expect(HomeFreeRow.routines(["Upper Day", "Leg Day", "Arms"], hasLogs: true) == "Upper Day, Leg Day")
    }

    @Test func startEmptyPicksTheLiftsFirst() throws {
        #expect(HomeSections.picksLiftsFirst(HomeBuild.freeCard()))
        #expect(!HomeSections.picksLiftsFirst(today(context(try workout(), state: .plan(deload: false)))))
        #expect(!HomeSections.picksLiftsFirst(today(context(try workout(), state: .rest))))
    }

    // MARK: Another day's keys

    @Test func trainNowIsTheNextDaysOnceTodayIsSettled() throws {
        let w = try workout()
        for state in [.rest, .trained(record: false)] as [HomeDay] {
            let trained: Set<Int> = state == .rest ? [] : [3]
            let c = context(w, state: state, trained: trained)
            #expect(isTrainNow(picked(4, c)))
            #expect(isProgram(picked(5, c)))
        }
        // Today still to do: it comes first, so tomorrow is only to look at.
        let pending = context(w, state: .plan(deload: false))
        #expect(isProgram(picked(4, pending)))
        #expect(isProgram(picked(5, pending)))
    }

    @Test func aWorkoutUnderWayHidesBoth() throws {
        let c = context(try workout(), state: .rest)
        for i in [4, 5] {
            if case .none = picked(i, c, active: true).key {} else { Issue.record("A key while a workout runs") }
        }
    }

    @Test func todayAndTheOtherDaysKeepTheirOwnKey() throws {
        let c = context(try workout(), state: .rest, trained: [0])
        if case .anyway = picked(3, c).key {} else { Issue.record("Today's key changed") }
        if case .see = picked(0, c).key {} else { Issue.record("A trained day's key changed") }
        // Tuesday was missed, Sunday rests.
        for i in [1, 6] {
            if case .none = picked(i, c).key {} else { Issue.record("A day with no workout has a key") }
        }
    }

    // MARK: The week complete

    @Test func theWeekFillsOnceTheProgramsDaysAreDone() {
        let week = at(7, 0)
        let stamp = week.timeIntervalSince1970
        #expect(TrnWeekFill.due(planned: 5, done: 5, todayDone: true, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 5, done: 4, todayDone: true, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 5, done: 5, todayDone: false, weekStart: week, played: 0))
        #expect(!TrnWeekFill.due(planned: 5, done: 5, todayDone: true, weekStart: week, played: stamp))
        // No program, no week to complete.
        #expect(!TrnWeekFill.due(planned: 0, done: 5, todayDone: true, weekStart: week, played: 0))
    }

    @Test func itWaitsUntilHomeIsSeen() {
        #expect(TrnWeekFill.Stage(tabShown: true, covered: false).seen)
        #expect(!TrnWeekFill.Stage(tabShown: false, covered: false).seen)
        #expect(!TrnWeekFill.Stage(tabShown: true, covered: true).seen)
        // Done going away is a new stage, so Home looks again.
        #expect(TrnWeekFill.Stage(tabShown: true, covered: true) != TrnWeekFill.Stage(tabShown: true, covered: false))
        #expect(TrnWeekFill.Stage(tabShown: true, covered: false, revision: 1) != TrnWeekFill.Stage(tabShown: true, covered: false))
    }

    // MARK: At rest

    /// Every part of every kind of day is read above the nav or is wholly
    /// under it.
    @Test func noPartRestsHalfBehindTheNav() {
        for phone in HomeStart.phones {
            var days: [(String, [HomeStart.Resting])] = []
            for lifts in 1...12 {
                for coach in 1...3 {
                    let end = HomeStart.cardEnd(screen: phone.screen, lifts: lifts, coach: coach)
                    days.append(("\(lifts) lifts", HomeStart.resting(phone: phone, card: end)))
                    days.append(("\(lifts) lifts, a notice", HomeStart.resting(phone: phone, card: end, notice: true)))
                }
            }
            days.append(("rest", HomeStart.resting(phone: phone, card: HomeStart.restCardEnd(screen: phone.screen), oneLine: false)))
            days.append(("free", HomeStart.resting(phone: phone, card: HomeStart.freeCardEnd(screen: phone.screen), oneLine: false,
                                                   coming: 0, free: true)))
            for (day, parts) in days {
                for r in parts {
                    #expect(HomeStart.rests(r, page: phone.page), "\(phone.screen), \(day): \(r.part) rests from \(r.top) to \(r.foot)")
                }
                // And they stay in order, none over another.
                for (a, b) in zip(parts, parts.dropFirst()) { #expect(a.foot < b.top) }
            }
        }
    }

    /// Between a short card and a six-lift one the page under them moves with
    /// the finger: every part starts between its two places, in order, and no
    /// step of the way jumps, though Coming up goes from over the nav to
    /// under it.
    @Test func thePageUnderASwipeNeverJumps() throws {
        for phone in HomeStart.phones {
            let short = HomeStart.restCardEnd(screen: phone.screen), long = HomeStart.cardEnd(screen: phone.screen, lifts: 6)
            let a = HomeStart.resting(phone: phone, card: short), b = HomeStart.resting(phone: phone, card: long)
            var last = a.map(\.top)
            for step in 0...100 {
                let t = CGFloat(step) / 100
                let now = HomeStart.resting(phone: phone, card: short + (long - short) * t,
                                            turn: NavFoldTurn(from: (short - long) * t, to: (long - short) * (1 - t), t: t))
                for (i, r) in now.enumerated() {
                    #expect(r.top >= a[i].top - 0.01 && r.top <= b[i].top + 0.01)
                    #expect(abs(r.top - last[i]) <= (b[i].top - a[i].top) / 100 + 0.01, "\(phone.screen): \(r.part) jumps at \(t)")
                }
                for (x, y) in zip(now, now.dropFirst()) { #expect(x.foot < y.top) }
                last = now.map(\.top)
            }
            // At each end the page is as it rests there.
            #expect(zip(last, b).allSatisfy { abs($0 - $1.top) < 0.01 })
        }
    }

    /// Six lifts, the most the card lists, leave the day's numbers in the
    /// clear on every iPhone; Coming up waits under the nav.
    @Test func theLineIsReadUnderSixLifts() throws {
        for phone in HomeStart.phones {
            let nav = HomeStart.navTop(page: phone.page)
            let parts = HomeStart.resting(phone: phone, card: HomeStart.cardEnd(screen: phone.screen, lifts: 6))
            let numbers = try #require(parts.first { $0.part == .numbers })
            #expect(numbers.foot <= nav - TrnFold.clear, "\(phone.screen): the numbers end at \(numbers.foot) of \(nav)")
            let coming = try #require(parts.first { $0.part == .comingUp })
            #expect(coming.top >= nav + NavEdgeFade.solid)
        }
    }

    /// The columns under a rest day's shorter card are read, bars and all.
    @Test func theColumnsAreReadOnARestDay() throws {
        for phone in HomeStart.phones {
            let parts = HomeStart.resting(phone: phone, card: HomeStart.restCardEnd(screen: phone.screen), oneLine: false)
            let numbers = try #require(parts.first)
            #expect(numbers.part == .numbers)
            #expect(numbers.foot <= HomeStart.navTop(page: phone.page) - TrnFold.clear)
        }
    }

    @Test func thePartsAreMeasuredFromTheSizesTheyAreDrawnIn() {
        let g = HomeGrid.tall
        let line = HomeRests.numbers(g, oneLine: true, factor: 1, large: false)
        #expect(line.lead == g.section)
        #expect(line.height == HomeQuietLine.line)
        let columns = HomeRests.numbers(g, oneLine: false, factor: 1, large: false)
        #expect(columns.height == 16 + g.label + 16 + g.bar + 4)
        #expect(HomeRests.thisWeek(g, lead: 28, factor: 1).height == 24 + g.week + 24)
        #expect(HomeRests.bareLibrary(g, row: 48, factor: 1).height == 49)
        // Larger type asks for more room, and the accessibility sizes stand
        // the three numbers one under another.
        let factor = HomeType.factor(.accessibility3)
        #expect(HomeRests.numbers(g, oneLine: true, factor: factor, large: true).height > 3 * line.height * factor)
        #expect(HomeRests.thisWeek(g, lead: 28, factor: factor).height > HomeRests.thisWeek(g, lead: 28, factor: 1).height)
        #expect(HomeRests.notice(factor: factor).height > HomeRests.notice(factor: 1).height)
    }

    // MARK: Notices

    private final class Log {
        var days: Int?
        var visit: Date?
    }

    private func withBoard(_ body: (TrainNoticeBoard, Log, UserDefaults) throws -> Void) rethrows {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let log = Log()
        try body(TrainNoticeBoard(defaults: scratch.defaults, daysOff: { log.days }, lastVisit: { log.visit }, staged: false),
                 log, scratch.defaults)
    }

    @Test func aNoticeIsReadAgainWhenHomeShows() {
        withBoard { board, log, defaults in
            #expect(board.current(active: false, waves: true) == nil)
            // A wave ends under the logger: nothing until the next reading.
            defaults.set(true, forKey: TrainNoticeBoard.waveKey)
            #expect(board.current(active: false, waves: true) == nil)
            board.read()
            #expect(board.current(active: false, waves: true) == .waveDone)
            // Two weeks off is the more urgent.
            log.days = 16
            log.visit = at(1)
            board.read()
            #expect(board.current(active: false, waves: true) == .welcomeBack(16))
            // Not under way, nor off the waves.
            #expect(board.current(active: true, waves: true) == .waveDone)
            #expect(board.current(active: false, waves: false) == .waveDone)
            // Trained since: it goes with the next reading.
            log.days = 0
            log.visit = at(10)
            board.read()
            #expect(board.current(active: false, waves: true) == .waveDone)
        }
    }

    @Test func anAnsweredNoticeStaysGone() {
        withBoard { board, log, defaults in
            log.days = 20
            log.visit = at(1)
            defaults.set(true, forKey: TrainNoticeBoard.waveKey)
            board.read()
            board.answerWelcome()
            #expect(board.current(active: false, waves: true) == .waveDone)
            board.answerWave()
            #expect(!defaults.bool(forKey: TrainNoticeBoard.waveKey))
            board.read()
            #expect(board.current(active: false, waves: true) == nil)
            // The next break asks again.
            log.visit = at(9)
            log.days = 14
            board.read()
            #expect(board.current(active: false, waves: true) == .welcomeBack(14))
        }
    }

    @Test func aShortBreakIsNoWelcomeBack() {
        #expect(TrainNoticeBoard.welcome(days: nil, answered: false) == nil)
        #expect(TrainNoticeBoard.welcome(days: TrainingLog.returnDays - 1, answered: false) == nil)
        #expect(TrainNoticeBoard.welcome(days: TrainingLog.returnDays, answered: false) == TrainingLog.returnDays)
        #expect(TrainNoticeBoard.welcome(days: TrainingLog.returnDays, answered: true) == nil)
    }
}
#endif
