#if DEBUG
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 30: one set of motion tokens, with the older names forwarding to
/// it, and the Reduce Motion rule every animation goes through.
@MainActor
@Suite("Build 30: motion")
struct Build30MotionTests {
    @Test func olderMotionNamesForward() {
        #expect(Motion.snap == Motion.change)
        #expect(Motion.settle == Motion.change)
        #expect(Motion.glide == Motion.travel)
        #expect(Motion.reveal == Motion.draw)
        #expect(BruutSpring.settle == Motion.change)
        #expect(BruutSpring.sheet == Motion.travel)
        #expect(BruutSpring.seat == Motion.land)
        #expect(EquipmentMotion.select == Motion.change)
        #expect(EquipmentMotion.fade == Motion.fade)
    }

    @Test func reduceMotionSwapsEveryTokenForTheFade() {
        guard !Motion.uiTesting else { return }
        for token in [Motion.change, Motion.travel, Motion.land, Motion.celebrate] {
            #expect(Motion.animation(token, reduceMotion: true) == Motion.fade)
            #expect(Motion.animation(token, reduceMotion: false) == token)
            #expect(BruutSpring.pick(token, reduceMotion: true) == Motion.fade)
        }
    }

    @Test func runDoesTheWorkAndHandsBackItsResult() {
        var count = 0
        let result: Int = Motion.run(Motion.change) {
            count += 1
            return count
        }
        #expect(result == 1)
        #expect(count == 1)
    }

    @Test func theSwitchTrackGrowsOnlyAtTheAccessibilitySizes() {
        #expect(SwitchTrack.height(.large) == 32)
        #expect(SwitchTrack.height(.xxxLarge) == 32)
        #expect(SwitchTrack.height(.accessibility5) > 32)
    }
}
#endif
