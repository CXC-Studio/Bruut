#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// The visual pass over build 30's first screenshots: Train's fold, the
/// record said once, the lineup's weights at large text and the plain words.
@MainActor
@Suite
struct Build30VisualTrainTests {

    // MARK: Train at rest

    /// Where a head rests, with the page's top at 0: `cardEnd` plus the
    /// section's gap plus what the fold adds.
    private func rests(cardEnd: CGFloat, gap: CGFloat, page: CGFloat) -> CGFloat {
        let top = cardEnd + gap
        return top + TrnFold.extra(top: top, factor: 1, navTop: page - BottomNav.floating(workout: false),
                                   solid: NavEdgeFade.solid)
    }

    /// The first row can be read, or none of the section shows.
    private func reads(_ head: CGFloat, page: CGFloat) -> Bool {
        let navTop = page - BottomNav.floating(workout: false)
        let rowEnd = head + TrnFold.head + TrnFold.rowsTop + TrnFold.row
        return rowEnd <= navTop - TrnFold.clear || head >= navTop + NavEdgeFade.solid
    }

    /// A 402 × 874 iPhone shows 778 pt of page; the day card ends here with
    /// 2 to 7 lifts (measured on build 30's `train`, 50.5 pt a lift; 21 lower
    /// since the week strip took the refined Home's sizes, and 8 more since
    /// the card took Home's 24 inside).
    @Test func comingUpReadsOrWaitsBelowTheFoldOnAPhone() {
        var heads: [CGFloat] = []
        for end in [494, 545, 595, 646, 696, 747] as [CGFloat] {
            let head = rests(cardEnd: end, gap: 28, page: 778)
            #expect(reads(head, page: 778), "a card ending at \(end) leaves the head at \(head)")
            heads.append(head)
        }
        // Two to four lifts keep the gap; five and six go to the fold.
        #expect(heads == [522, 573, 623, 742, 742, 775])
    }

    /// The small iPhone (375 × 667) shows 647 pt, 45 pt a lift; its card ends
    /// 10 higher with Home's 16 inside and the strip 2 up.
    @Test func comingUpReadsOrWaitsBelowTheFoldOnASmallPhone() {
        var heads: [CGFloat] = []
        for end in [426, 471, 516, 561, 606] as [CGFloat] {
            let head = rests(cardEnd: end, gap: 24, page: 647)
            #expect(reads(head, page: 647), "a card ending at \(end) leaves the head at \(head)")
            heads.append(head)
        }
        #expect(heads == [450, 495, 611, 611, 630])
    }

    /// Your routines after a two-lift day and its three rows.
    @Test func routinesFollowTheSameRule() {
        #expect(rests(cardEnd: 698, gap: 28, page: 778) == 742)
        #expect(rests(cardEnd: 749, gap: 28, page: 778) == 777)
    }

    /// Bigger type makes the head and the row taller, so they move sooner.
    @Test func theFoldAllowsForLargerType() {
        #expect(TrnFold.extra(top: 620, factor: 1, navTop: 716, solid: 26) == 0)
        #expect(TrnFold.extra(top: 620, factor: 1.35, navTop: 716, solid: 26) == 122)
        // Not measured yet.
        #expect(TrnFold.extra(top: 620, factor: 1, navTop: 0, solid: 26) == 0)
    }

    // MARK: One record, one place

    @Test func theDockSpeaksOnlyForARowOffScreen() {
        let row = CGRect(x: 0, y: 200, width: 402, height: 72)
        // On screen, its words included.
        #expect(!RecordSeen.hidden(row: row, top: 0, height: 500))
        #expect(!RecordSeen.hidden(row: row, top: 240, height: 500))
        // Scrolled off the top, and under the foot.
        #expect(RecordSeen.hidden(row: row, top: 260, height: 500))
        #expect(RecordSeen.hidden(row: row, top: 0, height: 260))
        // Not measured: nothing flashes up.
        #expect(!RecordSeen.hidden(row: nil, top: 0, height: 500))
        #expect(!RecordSeen.hidden(row: row, top: 900, height: 0))
    }

    // MARK: The lineup's weights

    @Test func sixWeightsStopGrowingBeforeTheyTouch() {
        #expect(HomeLineupFit.valueSize(count: 6, .large) == 15)
        #expect(HomeLineupFit.valueSize(count: 4, .accessibility3) == 15)
        // Drawn 19.5 pt at every accessibility size, with five or six.
        for type in [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5] {
            for count in [5, 6] {
                let drawn = BruutFont.wideSize(HomeLineupFit.valueSize(count: count, type), type)
                #expect(abs(drawn - 19.5) < 0.01, "\(count) lifts at \(type) draw \(drawn)")
            }
        }
    }

    // MARK: Words

    @Test func bodyWeightReadsTheSameOnEveryPage() {
        let pull = ExerciseLibrary.named("Pull-Up").map { Lift.planned($0, scheme: "3 × 8", weight: nil) }
        #expect(pull.flatMap { TrnWords.weight($0, top: 0) }?.value == "BW")
    }
}
#endif
