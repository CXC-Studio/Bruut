#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 30, the last pass over the small iPhone: a switch's columns, a
/// recent workout's second line, and what the logger's list rests on.
@MainActor
@Suite("Build 30: the small iPhone")
struct Build30SweepTests {
    private func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

    // MARK: A switch's columns

    @Test func aSwitchKeepsEqualColumnsWhileItsWordsFit() {
        let columns = SwitchFit.columns([30, 50, 40], width: 300)
        #expect(columns == [100, 100, 100])
    }

    @Test func aWideWordTakesItsRoomAndTheOthersShareTheRest() {
        // Routine · Session · Body weight · All, on 375 pt.
        let columns = SwitchFit.columns([52, 50, 78, 20], width: 343)
        #expect(near(columns[2], 78 + SwitchFit.pad * 2))
        #expect(near(columns[0], columns[1]) && near(columns[1], columns[3]))
        #expect(near(columns.reduce(0, +), 343))
        for (column, word) in zip(columns, [52, 50, 78, 20] as [CGFloat]) { #expect(column >= word + SwitchFit.pad * 2) }
    }

    @Test func wordsTooWideForASwitchAllShrinkAlike() {
        let words: [CGFloat] = [100, 200, 60]
        let columns = SwitchFit.columns(words, width: 216)
        #expect(near(columns.reduce(0, +), 216))
        let shrink = zip(columns, words).map { ($0 - SwitchFit.pad * 2) / $1 }
        #expect(shrink.allSatisfy { near($0, shrink[0]) && $0 < 1 })
    }

    @Test func aSwitchWithNoRoomHasNoColumns() {
        #expect(SwitchFit.columns([], width: 100).isEmpty)
        #expect(SwitchFit.columns([10, 20], width: 0) == [0, 0])
    }

    // MARK: A recent workout's line

    @Test func aRecentWorkoutDropsItsMinutesBeforeItCutsANumber() {
        let words = TrnWords.recent(day: "Mon, Nov 30", minutes: 56, amount: "25,520 lb")
        #expect(words.full == "Mon, Nov 30 · 56 min · 25,520 lb")
        #expect(words.short == "Mon, Nov 30 · 25,520 lb")
    }

    @Test func aRecentWorkoutWithoutABelievableTimeSaysNone() {
        for minutes in [nil, 0, 301] as [Int?] {
            let words = TrnWords.recent(day: "Mon, Nov 30", minutes: minutes, amount: "12 sets")
            #expect(words.full == "Mon, Nov 30 · 12 sets")
            #expect(words.full == words.short)
        }
    }

    // MARK: The logger's list

    @Test func noSliverOfTheChipsShowsOverTheList() {
        // The chips' line ends 2 pt under the resting place, and the foot
        // can't be tidied: the list goes on those 2 pt, not back over them.
        let target = CGRect(x: 0, y: 160, width: 375, height: 60)
        let chips = CGRect(x: 0, y: 58, width: 200, height: 44)
        let rows = (0..<40).map { CGRect(x: 0, y: 290 + CGFloat($0) * 4, width: 200, height: 40) }
        let y = LoggerScroll.offset(viewport: 300, total: 900, target: target, starts: [112],
                                    lines: [chips] + rows, bands: [], clearance: 10)
        #expect(y == 102)
    }
}
#endif
