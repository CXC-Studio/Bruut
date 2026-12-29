#if DEBUG
import CoreGraphics
import Testing
@testable import GymMaxx

/// Build 28 (owner's TestFlight 27 notes): a day never lists its last lift
/// behind a "+1". Home's rows have their own rule for a long day
/// (`HomeLiftFold`, Build32HomeRowsTests).
@Suite("The lift pill never stands for one lift")
struct LiftFoldTests {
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
