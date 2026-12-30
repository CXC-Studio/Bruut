#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32, the "Colored title" rework of Home, part 2: the week's seven
/// cards side by side. Which day a swipe lands on, how tall the cards are on
/// the way, what the page under them does, what locks them, what a card says
/// to VoiceOver, and that a day chosen last week isn't one of this week's.
@MainActor
@Suite("Build 32 Home's pager", .serialized)
struct Build32HomePagerTests {
    private typealias Rules = HomePagerRules
    private var cal: Calendar { TrainingLog.calendar }

    /// Monday December 7 to Sunday December 13, 2026.
    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func workout(_ names: [String] = ["Bench Press", "Barbell Row"]) throws -> TodayWorkout {
        let items = try names.map { name in
            TodayWorkout.Item(lift: try #require(LiftKit.lift(named: name)),
                              sets: Array(repeating: .init(weight: 100, reps: 5), count: 3))
        }
        return TodayWorkout(source: .plan, name: "Push", program: nil, week: nil, day: nil, deload: false, items: items,
                            readiness: .green, comeback: 0)
    }

    /// A Thursday; the program trains Monday, Tuesday, Thursday and Friday.
    private func context(_ w: TodayWorkout, state: HomeDay = .plan(deload: false), sets: [LoggedSet] = [],
                         trained: Set<Int> = [], logs: [WorkoutLog] = []) -> HomeContext {
        let now = at(10, 15), plan: [Character] = Array("AB-AB--")
        return ownDays(HomeContext(now: now, cal: cal, weekStart: HomeGlance.weekStart(now, calendar: cal), today: 3, logs: logs,
                           sets: sets, plates: [], week: HomeWeek.make(trained: trained, plan: plan, today: 3, target: 4),
                           plan: plan, state: state, done: nil, workout: w, routine: nil, back: [],
                           trainDays: TrainDays.make(trained: trained, plan: plan, today: 3, state: TrainToday.from(state)),
                           firstDone: true))
    }

    // MARK: Where the pager is

    /// The board's measures: 353 wide on a 393 screen, 8 apart, the margins
    /// reported as insets or counted in the content.
    @Test func thePlaceIsCountedInCards() throws {
        let page: CGFloat = 361, content: CGFloat = 7 * 353 + 6 * 8
        for i in 0...6 {
            let inset = Rules.position(offset: CGFloat(i) * page - 20, leading: 20, trailing: 20, content: content, container: 393)
            #expect(abs(try #require(inset) - CGFloat(i)) < 0.001)
            let counted = Rules.position(offset: CGFloat(i) * page, leading: 0, trailing: 0, content: content + 40, container: 393)
            #expect(abs(try #require(counted) - CGFloat(i)) < 0.001)
        }
        let half = try #require(Rules.position(offset: 3.5 * page - 20, leading: 20, trailing: 20, content: content, container: 393))
        #expect(abs(half - 3.5) < 0.001)
        // Nothing laid out yet.
        #expect(Rules.position(offset: 0, leading: 0, trailing: 0, content: 0, container: 0) == nil)
    }

    @Test func theNeighboursShow12And8() {
        #expect(Rules.peek(gutter: BruutMetrics.pick(height: 852).gutter) == 12)
        #expect(Rules.peek(gutter: BruutMetrics.pick(height: 667).gutter) == 8)
        #expect(Rules.gap == 8)
    }

    @Test func aTurnIsBetweenTwoDays() {
        #expect(Rules.turn(at: 3) == Rules.Turn(from: 3, to: 3, t: 0))
        #expect(Rules.turn(at: 3.25) == Rules.Turn(from: 3, to: 4, t: 0.25))
        #expect(Rules.turn(at: 2.75) == Rules.Turn(from: 2, to: 3, t: 0.75))
        // A hair off a card is on it, from either side.
        #expect(Rules.turn(at: 2.9999).rests && Rules.turn(at: 2.9999).from == 3)
        // Pulled past an end of the week, the end's card holds.
        #expect(Rules.turn(at: -0.3) == Rules.Turn(from: 0, to: 0, t: 0))
        #expect(Rules.turn(at: 6.4) == Rules.Turn(from: 6, to: 6, t: 0))
    }

    @Test func everyDayIsAStop() {
        for day in 0...6 { #expect(Rules.landing(CGFloat(day) + 0.01) == day) }
        #expect(Rules.landing(-0.4) == 0)
        #expect(Rules.landing(6.4) == 6)
    }

    // MARK: One swipe, one day

    @Test func aSwipeNeverPassesTheNextCard() {
        let page: CGFloat = 361
        // Past half a card commits; less springs back.
        #expect(Rules.stop(from: 1083, target: 1083 + 190, page: page) == 1083 + page)
        #expect(Rules.stop(from: 1083, target: 1083 + 170, page: page) == 1083)
        #expect(Rules.stop(from: 1083, target: 1083 - 190, page: page) == 1083 - page)
        // However hard the flick.
        #expect(Rules.stop(from: 1083, target: 1083 + 2400, page: page) == 1083 + page)
        #expect(Rules.stop(from: 1083, target: -900, page: page) == 1083 - page)
        #expect(Rules.stop(from: 0, target: 50, page: 0) == 50)
    }

    @Test func aSwipeLandsOnceAndSpringingBackChangesNothing() {
        let pager = HomePager(day: 3)
        #expect(pager.rests(on: 3) && pager.fold == nil)
        // The scroll view's readings count only under a finger.
        pager.moved(to: 0)
        #expect(pager.position == 3)
        pager.swipe(true)
        pager.moved(to: 3.6)
        #expect(pager.position == 3.6 && !pager.rests(on: 3))
        // The day still counts as Thursday until the card settles.
        #expect(pager.target == 3)
        pager.swipe(false)
        pager.moved(to: 4.0002)
        #expect(pager.rested() == 4)
        #expect(pager.rests(on: 4))
        #expect(pager.rested() == nil)
        pager.swipe(true)
        pager.moved(to: 4.3)
        pager.swipe(false)
        pager.moved(to: 4)
        #expect(pager.rested() == 4)
    }

    /// A tap goes straight there, and the newest wins.
    @Test func theNewestTapWins() {
        let pager = HomePager(day: 3)
        pager.turn(to: 6)
        pager.turn(to: 0)
        #expect(pager.at == 0 && pager.target == 0 && pager.position == 0)
        // Readings on the way don't count, and coming to rest isn't a swipe.
        pager.moved(to: 2.5)
        #expect(pager.position == 0)
        pager.moved(to: 0.0001)
        #expect(pager.rested() == nil)
        // A tap while a swipe coasts wins too.
        pager.swipe(true)
        pager.moved(to: 0.8)
        pager.swipe(false)
        pager.turn(to: 5)
        pager.moved(to: 0.9)
        #expect(pager.position == 5 && pager.rested() == nil)
        // VoiceOver's own scroll lands as a swipe does.
        pager.moved(to: 4)
        #expect(pager.rested() == 4 && pager.target == 4)
    }

    /// Only the card in the middle can be off its place, and only by hand.
    @Test func aCardLeftBetweenTwoIsSeated() {
        let pager = HomePager(day: 3)
        pager.swipe(true)
        pager.moved(to: 3.4)
        #expect(pager.isOff)
        pager.moved(to: 3.99)
        #expect(!pager.isOff)
    }

    // MARK: Heights

    @Test func theHeightSlidesFromOneCardToTheNext() {
        let own: [CGFloat?] = [394, 298, nil, 430, 394, 298, 112]
        #expect(Rules.height(Rules.turn(at: 3), own) == 430)
        #expect(Rules.height(Rules.turn(at: 3.5), own) == 412)
        #expect(Rules.height(Rules.turn(at: 4), own) == 394)
        // Not until both are known.
        #expect(Rules.height(Rules.turn(at: 2.5), own) == nil)
    }

    private func measured(_ heights: [CGFloat], day: Int) -> HomePager {
        let pager = HomePager(day: day)
        for (i, h) in heights.enumerated() {
            pager.measured(i, upper: h - 70)
            pager.measured(i, foot: 70)
        }
        return pager
    }

    @Test func theCardAtRestHasItsOwnHeightAndItsNeighboursAreLevel() {
        let pager = measured([100, 200, 300, 400, 500, 600, 700], day: 3)
        #expect(pager.height(of: 3) == nil)
        for i in [0, 1, 2, 4, 5, 6] { #expect(pager.height(of: i) == 400) }
        // Under the finger both have one height, and nothing jumps when it
        // starts or stops.
        pager.swipe(true)
        pager.moved(to: 3.01)
        for i in 0...6 { #expect(abs((pager.height(of: i) ?? 0) - 401) < 0.01) }
        pager.moved(to: 3.99)
        #expect(abs((pager.height(of: 3) ?? 0) - 499) < 0.01)
        pager.moved(to: 4)
        #expect(pager.height(of: 4) == nil && pager.height(of: 3) == 500)
        // A tap across the week goes from the one height to the other.
        pager.turn(to: 0)
        #expect(pager.height(of: 0) == nil && pager.height(of: 4) == 100)
    }

    @Test func aCardNotMeasuredYetNeverMakesTheOthersTaller() {
        let pager = HomePager(day: 2)
        #expect(pager.height(of: 2) == nil)
        #expect(pager.height(of: 3) == 0)
    }

    /// What the page under the cards is told: how far each card's height is
    /// from the one on screen.
    @Test func theFoldKnowsBothHeights() throws {
        let pager = measured([100, 200, 300, 400, 500, 600, 700], day: 3)
        pager.swipe(true)
        pager.moved(to: 3.25)
        let fold = try #require(pager.fold)
        #expect(abs(fold.from + 25) < 0.01 && abs(fold.to - 75) < 0.01 && fold.t == 0.25)
        pager.moved(to: 6.2)
        #expect(pager.fold == nil)
    }

    /// The nav pushes Coming up wholly under it for one card and not for the
    /// other: on the way it is part way, and at both ends it is as at rest.
    @Test func aPartTheNavPushesDownGoesThereWithTheFinger() {
        let rests: [NavFoldRest?] = [nil, NavFoldRest(lead: 28, height: 78, clear: 8)]
        func top(_ card: CGFloat, _ turn: NavFoldTurn?) -> CGFloat {
            let places = turn.map { NavFold.places(heights: [card, 200], rests: rests, navTop: 700, solid: 26, part: 0, turn: $0) }
                ?? NavFold.places(heights: [card, 200], rests: rests, navTop: 700, solid: 26)
            return places.tops[1]
        }
        let a = top(500, nil), b = top(640, nil)
        #expect(a == 500 && b == 698)
        #expect(top(500, NavFoldTurn(from: 0, to: 140, t: 0)) == a)
        #expect(top(640, NavFoldTurn(from: -140, to: 0, t: 1)) == b)
        #expect(top(570, NavFoldTurn(from: -70, to: 70, t: 0.5)) == (a + b) / 2)
        // No such part: the page as it is.
        let plain = NavFold.places(heights: [500, 200], rests: rests, navTop: 700, solid: 26, part: 9, turn: NavFoldTurn(from: 1, to: 1, t: 0.5))
        #expect(plain.tops[1] == a)
    }

    @Test func theKeyStandsAtTheFootOfEveryCardAFingerMoves() throws {
        let w = try workout()
        for i in 0...6 {
            let card = withNoProgram { HomeBuild.day(i, context(w), session: WorkoutSession()) }
            #expect(HomeCardRules.keyAtFoot(card, large: false))
        }
        // At the largest text Start is over the lifts, and under way
        // Exercises is under Resume.
        #expect(!HomeCardRules.keyAtFoot(HomeBuild.day(3, context(w), session: WorkoutSession()), large: true))
        #expect(!HomeCardRules.keyAtFoot(HomeCardModel(eyebrow: "", title: "Push", key: .resume(rest: nil), titleID: "todayHero"), large: false))
    }

    // MARK: Colour

    @Test func aNeighbourTakesTheCardsColourAsItComesIn() {
        #expect(Rules.away(3, position: 3) == 0)
        #expect(Rules.away(4, position: 3) == 1 && Rules.away(2, position: 3) == 1)
        #expect(Rules.away(4, position: 3.75) == 0.25)
        #expect(Rules.away(3, position: 3.75) == 0.75)
        #expect(Rules.away(0, position: 5) == 1)
        // A step lighter than the card, both off the page's grey.
        #expect(BruutColor.heroKey == BruutColor.hex(0x2A2A2D) && BruutColor.homeCard == BruutColor.hex(0x202023))
    }

    // MARK: What locks it

    @Test func aWorkoutUnderWayLocksTheCards() {
        #expect(Rules.mode(active: false, reduceMotion: false) == .pages)
        #expect(Rules.mode(active: false, reduceMotion: true) == .still)
        #expect(Rules.mode(active: true, reduceMotion: false) == .locked)
        #expect(Rules.mode(active: true, reduceMotion: true) == .locked)
    }

    /// A finger that swipes the cards has pressed nothing on them.
    @Test func aSwipeThatBeganOnStartNeverPressesIt() {
        let now = at(10)
        #expect(Rules.pressCounts(swiping: false, since: nil, now: now))
        #expect(!Rules.pressCounts(swiping: true, since: nil, now: now))
        #expect(!Rules.pressCounts(swiping: false, since: now.addingTimeInterval(-0.02), now: now))
        #expect(Rules.pressCounts(swiping: false, since: now.addingTimeInterval(-0.3), now: now))
        for cards in [true, false] {
            let pager = HomePager(day: 3)
            var started = 0
            var keys = HomeCardActions()
            keys.start = { started += 1 }
            let card = keys.unless(swiping: { pager.takesPress(now: now) })
            pager.swipe(true, cards: cards, now: now)
            card.start()
            pager.swipe(false, now: now)
            card.start()
            #expect(started == 0)
            keys.unless(swiping: { pager.takesPress(now: now.addingTimeInterval(1)) }).start()
            #expect(started == 1)
        }
    }

    // MARK: VoiceOver

    @Test func aFlickOnTheTitleTurnsOneDay() {
        #expect(Rules.adjusted(3, on: true) == 4)
        #expect(Rules.adjusted(3, on: false) == 2)
        #expect(Rules.adjusted(6, on: true) == nil)
        #expect(Rules.adjusted(0, on: false) == nil)
        #expect(HomePagerWords.end(last: true) == "Last day of the week")
        #expect(HomePagerWords.end(last: false) == "First day of the week")
    }

    @Test func theNewDayIsSaidOnce() throws {
        let c = context(try workout(), sets: [logged("Bench Press", at(7, 18), 0, 95, 5)], trained: [0],
                        logs: [WorkoutLog(date: at(7, 18), volume: 100, records: [])])
        let row = HomeBuild.row(c, session: WorkoutSession())
        func said(_ i: Int) -> String {
            withNoProgram { HomePagerWords.turned(to: row[i], HomeBuild.day(i, c, session: WorkoutSession())) }
        }
        #expect(said(4) == "Friday 11, planned, Push, 2 lifts")
        #expect(said(3) == "Thursday 10, today, Push, 2 lifts")
        #expect(said(0).hasPrefix("Monday 7, trained, ") && said(0).hasSuffix(", 1 lift"))
        // A missed day and a rest day say it in the tile's words.
        #expect(said(1) == "Tuesday 8, not logged")
        #expect(said(6) == "Sunday 13, rest day")
    }

    /// "Thursday 10, today", not "today, today".
    @Test func todaysTileSaysTodayOnce() throws {
        let w = try workout()
        func spoken(_ state: HomeDay, trained: Set<Int> = []) -> String {
            HomeBuild.row(context(w, state: state, trained: trained), session: WorkoutSession())[3].spoken
        }
        #expect(spoken(.plan(deload: false)) == "Thursday 10, today")
        #expect(spoken(.rest) == "Thursday 10, today, rest day")
        #expect(spoken(.trained(record: false), trained: [3]) == "Thursday 10, today, trained")
    }

    // MARK: The date

    /// A Friday left on the card isn't next week's Friday.
    @Test func aDayChosenOnAnotherDateIsForgotten() {
        let thursday = at(10, 9)
        #expect(Rules.shown(picked: 4, on: thursday, now: at(10, 23), today: 3, calendar: cal) == 4)
        #expect(Rules.shown(picked: nil, on: thursday, now: thursday, today: 3, calendar: cal) == 3)
        // Past midnight, and a week later.
        #expect(Rules.shown(picked: 4, on: at(10, 23), now: at(11, 0), today: 4, calendar: cal) == 4)
        #expect(Rules.shown(picked: 1, on: at(10, 23), now: at(11, 0), today: 4, calendar: cal) == 4)
        #expect(Rules.shown(picked: 4, on: thursday, now: at(16, 9), today: 2, calendar: cal) == 2)
        #expect(!Rules.isNewDay(at(10, 0), at(10, 23), cal) && Rules.isNewDay(at(10, 23), at(11, 0), cal))
    }

    // MARK: One pass

    /// The log is read once for the week's cards, and says what it said when
    /// every card read it.
    @Test func theLogIsReadOnceForAllSevenCards() throws {
        let sets = [logged("Bench Press", at(7, 18), 0, 160, 5), logged("Bench Press", at(7, 18), 1, 160, 7),
                    logged("Bench Press", at(7, 18), 2, 150, 12), logged("Bench Press", at(2, 18), 0, 170, 3),
                    logged("bench press", at(10, 9), 0, 165, 5), logged("Barbell Row", at(2, 18), 0, 135, 8)]
        let c = context(try workout(), sets: sets)
        #expect(HomeBuild.lastTops(c, before: at(7)) == ["bench press": HomeTopSet(weight: 170, reps: 3),
                                                         "barbell row": HomeTopSet(weight: 135, reps: 8)])
        // The next days' cards ask the same pass.
        #expect(HomeBuild.lastTops(c, before: at(8))["bench press"] == HomeTopSet(weight: 160, reps: 7))
        #expect(HomeBuild.lastTops(c, before: at(11))["bench press"] == HomeTopSet(weight: 165, reps: 5))
        #expect(HomeBuild.lastTops(c, before: at(1)).isEmpty)
    }
}
#endif
