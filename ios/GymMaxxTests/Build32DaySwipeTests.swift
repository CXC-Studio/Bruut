#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32: under Reduce Motion a swipe across Home's card turns to the day
/// after or before when it ends (elsewhere the cards follow the finger,
/// `Build32HomePagerTests`), and the logger's record medal is gold again.
@MainActor
@Suite("Build 32 day swipe and the logger's medal")
struct Build32DaySwipeTests {

    @Test func aSwipeToTheLeftShowsTheDayAfter() {
        #expect(HomeDaySwipe.day(from: 3, across: -80, down: 4) == 4)
        #expect(HomeDaySwipe.day(from: 0, across: -48, down: 0) == 1)
    }

    @Test func aSwipeToTheRightShowsTheDayBefore() {
        #expect(HomeDaySwipe.day(from: 3, across: 80, down: -6) == 2)
        #expect(HomeDaySwipe.day(from: 6, across: 120, down: 10) == 5)
    }

    @Test func theWeekEndsOnMondayAndSunday() {
        #expect(HomeDaySwipe.day(from: 6, across: -90, down: 0) == nil)
        #expect(HomeDaySwipe.day(from: 0, across: 90, down: 0) == nil)
    }

    @Test func aShortDragDoesNothing() {
        #expect(HomeDaySwipe.day(from: 3, across: -47, down: 0) == nil)
        #expect(HomeDaySwipe.day(from: 3, across: 30, down: 0) == nil)
        // The gesture itself starts sooner than a turn counts.
        #expect(HomeDaySwipe.reach < HomeDaySwipe.turn)
    }

    @Test func aScrollIsNotASwipe() {
        // Along the page, or on a slant: the page scrolls and the day stays.
        #expect(HomeDaySwipe.day(from: 3, across: -60, down: 200) == nil)
        #expect(HomeDaySwipe.day(from: 3, across: -60, down: 30) == nil)
        #expect(HomeDaySwipe.day(from: 3, across: -60, down: -31) == nil)
        #expect(HomeDaySwipe.day(from: 3, across: -60, down: 29) == 4)
    }

    @Test func theRecordsMedalKeepsItsStar() {
        // The medal draws its star from 14 pt up, and fits the set column.
        #expect(SetGrid.medal == 14)
        #expect(BruutMedal.side(SetGrid.medal, ring: true) < SetGrid.badge)
    }
}
#endif
