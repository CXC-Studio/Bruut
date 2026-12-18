#if DEBUG
import CoreGraphics
import Testing
@testable import GymMaxx

/// Build 28 (owner's TestFlight 27 notes): Train's day listed its last lift
/// with "+1 more" and then a "1 more lift" row that opened one lift. Now no
/// row says "+N", six or fewer hidden lifts are simply listed, and only a
/// longer day folds behind one row; Home's "+N" icon pill never stands for
/// a single lift that would have fitted.
@Suite("Train's lift list folds once")
struct LiftFoldTests {
    @Test @MainActor func sixOrFewerHiddenAreSimplyListed() {
        for count in 0...11 {
            let shut = TrnDayLifts.fold(count: count, expanded: false)
            #expect(shut.listed == count, "\(count) lifts should all be listed")
            #expect(shut.hidden == 0)
            #expect(!TrnDayLifts.folds(count: count))
        }
    }

    @Test @MainActor func moreThanSixHiddenFoldBehindOneRowThatOpensAndCloses() {
        for count in 12...20 {
            #expect(TrnDayLifts.folds(count: count))
            let shut = TrnDayLifts.fold(count: count, expanded: false)
            #expect(shut.listed == TrnDayLifts.shownRows)
            #expect(shut.hidden == count - TrnDayLifts.shownRows)
            #expect(shut.hidden > TrnDayLifts.foldOver)
            #expect(shut.listed + shut.hidden == count)
            let open = TrnDayLifts.fold(count: count, expanded: true)
            #expect(open.listed == count)
            #expect(open.hidden == 0)
        }
    }

    @Test func homesPillNeverStandsForOneLift() {
        for count in 1...12 {
            var width: CGFloat = 40
            while width <= 400 {
                let fit = HomeThenFit.fit(count: count, width: width)
                #expect(fit.shown + fit.more == count)
                // "+1" would hide a lift where the pill itself takes as much room.
                #expect(fit.more != 1, "\(count) lifts in \(width) pt show +1")
                width += 1
            }
        }
    }
}
#endif
