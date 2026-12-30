#if DEBUG
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 33, Home's day cards as the owner asked for them: "make it so you
/// can't see the other page at all until you swipe", and none of them gets
/// smaller on the way. At rest one card is on the screen; under a finger each
/// of the two keeps its own height, and the page under them goes from the one
/// card's foot to the other's.
@MainActor
@Suite("Build 33 Home's pager")
struct Build33HomePagerTests {
    private typealias Rules = HomePagerRules

    /// The iPhones' screens: the margin goes by the height.
    private static let screens: [CGSize] = [
        CGSize(width: 375, height: 667), CGSize(width: 375, height: 812), CGSize(width: 390, height: 844),
        CGSize(width: 393, height: 852), CGSize(width: 402, height: 874), CGSize(width: 420, height: 912),
        CGSize(width: 430, height: 932), CGSize(width: 440, height: 956),
    ]

    /// Where a day's card begins and ends across the screen with the pager at
    /// `position`: the cards fill the scroll view but for its margins, one
    /// `gap` between two.
    private func edges(_ day: Int, at position: CGFloat, width: CGFloat, gutter: CGFloat) -> ClosedRange<CGFloat> {
        let card = width - 2 * gutter
        let left = gutter + (CGFloat(day) - position) * (card + Rules.gap(gutter: gutter))
        return left...(left + card)
    }

    private func pager(_ heights: [CGFloat], day: Int) -> HomePager {
        let pager = HomePager(day: day)
        for (i, h) in heights.enumerated() { pager.measured(i, height: h) }
        return pager
    }

    /// Monday to Sunday: six lifts, six, rest, five, six, a rest day to come,
    /// a missed day.
    private static let week: [CGFloat] = [478, 478, 330, 430, 478, 268, 112]

    /// The row of cards as the pager lays it out: the tallest of what each
    /// card's place says.
    private func row(_ pager: HomePager) -> CGFloat {
        Rules.days.map { day in
            HomeCardPlace.height(own: Self.week[day], counts: pager.shows(day), offered: nil)
        }.max() ?? 0
    }

    // MARK: At rest

    @Test func nothingOfAnotherDayShowsAtRest() {
        var gutters: Set<CGFloat> = []
        for screen in Self.screens {
            let gutter = BruutMetrics.pick(height: screen.height).gutter
            gutters.insert(gutter)
            for day in Rules.days {
                let own = edges(day, at: CGFloat(day), width: screen.width, gutter: gutter)
                // The card is on the page's margins, as it was.
                #expect(own.lowerBound == gutter && own.upperBound == screen.width - gutter)
                for other in Rules.days where other != day {
                    let there = edges(other, at: CGFloat(day), width: screen.width, gutter: gutter)
                    #expect(there.lowerBound >= screen.width || there.upperBound <= 0,
                            "Day \(other) shows beside day \(day) on \(screen.width) x \(screen.height)")
                }
                // With room to spare: a card that rests a point off its place
                // brings nothing in either.
                #expect(edges(day + 1, at: CGFloat(day), width: screen.width, gutter: gutter).lowerBound - screen.width == gutter)
                #expect(edges(day - 1, at: CGFloat(day), width: screen.width, gutter: gutter).upperBound == -gutter)
            }
        }
        #expect(gutters == [16, 20])
    }

    /// The next day comes in with the finger, and is alone once it is there.
    @Test func theNextDayComesInWithTheFinger() {
        for (width, gutter) in [(CGFloat(393), CGFloat(20)), (375, 16)] {
            #expect(edges(4, at: 3.25, width: width, gutter: gutter).lowerBound < width)
            #expect(edges(3, at: 3.25, width: width, gutter: gutter).upperBound > 0)
            #expect(edges(3, at: 4, width: width, gutter: gutter).upperBound < 0)
        }
    }

    // MARK: No card changes size

    /// What a place says of its height is the card's own or nothing of the
    /// card's: no card is ever given another's.
    @Test func aCardOnTheScreenHasItsOwnHeight() {
        for offered: CGFloat? in [nil, 0, 200, 900, .infinity] {
            #expect(HomeCardPlace.height(own: 430, counts: true, offered: offered) == 430)
        }
        // Off the screen it takes the row's, and adds nothing to it; the
        // scroll view still finds it.
        #expect(HomeCardPlace.height(own: 430, counts: false, offered: 300) == 300)
        #expect(HomeCardPlace.height(own: 430, counts: false, offered: nil) == 1)
        #expect(HomeCardPlace.height(own: 430, counts: false, offered: .infinity) == 1)
        #expect(HomeCardPlace.height(own: 430, counts: false, offered: 0) == 1)
    }

    @Test func bothCardsUnderAFingerCountAndNoOther() {
        let pager = pager(Self.week, day: 3)
        #expect(Rules.days.filter { pager.shows($0) } == [3])
        pager.swipe(true)
        for step in 1...99 {
            pager.moved(to: 3 + CGFloat(step) / 100)
            #expect(Rules.days.filter { pager.shows($0) } == [3, 4])
            // What was measured stays what it was.
            #expect(pager.heights == Self.week.map { Optional($0) })
        }
        pager.moved(to: 4)
        pager.swipe(false)
        #expect(pager.rested() == 4)
        #expect(Rules.days.filter { pager.shows($0) } == [4])
        // Pulled past Sunday, Sunday is alone.
        let last = self.pager(Self.week, day: 6)
        last.swipe(true)
        last.moved(to: 6.2)
        #expect(Rules.days.filter { last.shows($0) } == [6])
    }

    /// The row is the resting card's height, whatever the week's others are,
    /// and holds the whole of the taller of two while a finger is between
    /// them: neither is cut, and each takes its own presses to its foot.
    @Test func theRowHoldsEveryCardOnTheScreenWhole() {
        for day in Rules.days { #expect(row(pager(Self.week, day: day)) == Self.week[day]) }
        for day in 0...5 {
            let pager = pager(Self.week, day: day)
            pager.swipe(true)
            for t: CGFloat in [0.01, 0.4, 0.5, 0.6, 0.99] {
                pager.moved(to: CGFloat(day) + t)
                #expect(row(pager) == max(Self.week[day], Self.week[day + 1]))
            }
        }
        // Before anything is measured it is right too.
        #expect(row(HomePager(day: 5)) == Self.week[5])
    }

    // MARK: The page under the cards

    /// The page starts at the one card's foot and ends at the other's, in
    /// even steps, and is where it was when the row changes height under it.
    @Test func thePageUnderTheCardsGoesFromFootToFoot() throws {
        for day in 0...5 {
            let a = Self.week[day], b = Self.week[day + 1]
            let pager = pager(Self.week, day: day)
            pager.swipe(true)
            var last = a
            for step in 1...99 {
                let t = CGFloat(step) / 100
                pager.moved(to: CGFloat(day) + t)
                let fold = try #require(pager.fold)
                let foot = NavFold.places(heights: [row(pager), 200], rests: [nil, nil], navTop: nil, solid: 26,
                                          part: 0, turn: fold).tops[1]
                #expect(abs(foot - (a + (b - a) * t)) < 0.01)
                #expect(abs(foot - last) <= abs(b - a) / 100 + 0.01)
                // Never over the shorter card, whichever it is.
                #expect(foot >= min(a, b) - 0.01)
                last = foot
            }
            #expect(abs(last - b) <= abs(b - a) / 100 + 0.01)
            pager.moved(to: CGFloat(day + 1))
            #expect(pager.fold == nil)
            #expect(row(pager) == b)
        }
    }

    /// Backwards it is the same way back.
    @Test func thePageGoesBackTheWayItCame() throws {
        let pager = pager(Self.week, day: 3)
        pager.swipe(true)
        pager.moved(to: 2.75)
        // Wednesday's 330 and Thursday's 430: a quarter of the way over.
        #expect(try #require(pager.fold) == NavFoldTurn(from: -100, to: 0, t: 0.75))
        pager.moved(to: 3.25)
        #expect(try #require(pager.fold) == NavFoldTurn(from: -48, to: 0, t: 0.25))
        // One of the two not measured yet: nothing to go by.
        #expect(Rules.fold(Rules.turn(at: 0.5), [nil, 300]) == nil)
    }

    /// A tap goes straight to its day: one card counts from the start, and
    /// the page under it has nowhere to stop on the way.
    @Test func aTapGoesStraightToItsDaysHeight() {
        let pager = pager(Self.week, day: 0)
        pager.turn(to: 6)
        #expect(Rules.days.filter { pager.shows($0) } == [6])
        #expect(pager.fold == nil && row(pager) == Self.week[6])
        // Readings on the way don't bring the days between into it.
        pager.moved(to: 3.5)
        #expect(Rules.days.filter { pager.shows($0) } == [6])
    }
}
#endif
