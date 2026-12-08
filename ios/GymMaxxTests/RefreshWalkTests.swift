#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

private func about(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }

/// Pull to refresh, W1 · Walker (RefreshWalk): progress, the threshold and
/// its slack, the loading stride, done, the gap, and that nothing is ever
/// drawn outside the gap the pull opens.
@Suite("Pull to refresh walker")
struct RefreshWalkTests {
    private typealias W = RefreshWalk

    // MARK: The pull

    @Test func theThresholdIsAHundredPointsOfContent() {
        #expect(W.threshold == 100)
        #expect(W.hold == 76)
        // Through iOS's rubber band that is about 206 pt of finger.
        let short = W.rubberBand(finger: 200)
        let enough = W.rubberBand(finger: 207)
        #expect(short < 100)
        #expect(enough >= 100)
        #expect(W.rubberBand(finger: 0) == 0)
    }

    @Test func armsAtTheThresholdAndDisarmsEightBack() {
        #expect(!W.armed(pull: 99.9, was: false))
        #expect(W.armed(pull: 100, was: false))
        // Once armed it holds down to 92.
        #expect(W.armed(pull: 95, was: true))
        #expect(W.armed(pull: 92, was: true))
        #expect(!W.armed(pull: 91.9, was: true))
        // Not armed, 95 is not enough.
        #expect(!W.armed(pull: 95, was: false))
    }

    @Test func heWalksAtTheProgressTip() {
        let none = W.frame(.pulling(gap: 0, armedFor: nil), gap: 0, reduceMotion: false)
        let half = W.frame(.pulling(gap: 50, armedFor: nil), gap: 50, reduceMotion: false)
        let full = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: false)
        #expect(none.fill == 0)
        #expect(about(half.fill, 0.5))
        #expect(full.fill == 1)
        // 8 pt inside the lane's start to 8 pt inside its end: 96 pt of walk.
        #expect(about(none.walkerX, -48))
        #expect(about(half.walkerX, 0))
        #expect(about(full.walkerX, 48))
        // Feet planted: one radian of stride per 3.8 pt of ground.
        #expect(abs(half.stride - Double(48 / W.strideGround)) < 0.000_1)
        #expect(half.pose == .walk)
        // The tick lights only at the finish.
        #expect(!half.tickLit)
        #expect(full.tickLit)
    }

    @Test func progressNeverRunsBackwardsAsThePullGrows() {
        var last = W.frame(.pulling(gap: 0, armedFor: nil), gap: 0, reduceMotion: false)
        var gap: CGFloat = 1
        while gap <= 140 {
            let f = W.frame(.pulling(gap: gap, armedFor: nil), gap: gap, reduceMotion: false)
            #expect(f.fill >= last.fill)
            #expect(f.walkerX >= last.walkerX)
            #expect(f.opacity >= last.opacity)
            last = f
            gap += 1
        }
    }

    @Test func itFadesInOnlyOnceItFitsTheGap() {
        #expect(W.fade(30) == 0)
        #expect(W.fade(W.fadeFrom) == 0)
        #expect(W.fade(W.fadeTo) == 1)
        #expect(W.fade(50) == 1)
    }

    @Test func atTheThresholdHeHopsFiveAndStands() {
        let resting = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: false)
        var highest: CGFloat = 0
        var t = 0.0
        while t <= W.hopTime {
            let f = W.frame(.pulling(gap: 100, armedFor: t), gap: 100, reduceMotion: false)
            highest = max(highest, resting.feetY - f.feetY)
            t += 0.005
        }
        // A 5 pt kick (the mockup's), which peaks at about 3.5 pt of air.
        #expect(highest > 3)
        #expect(highest <= W.hop)
        let early = W.frame(.pulling(gap: 100, armedFor: 0.06), gap: 100, reduceMotion: false)
        let later = W.frame(.pulling(gap: 100, armedFor: 0.4), gap: 100, reduceMotion: false)
        // The lane thickens with the hop, and he stands once it's over.
        #expect(early.laneStroke > W.laneWidth)
        #expect(early.pose == .walk)
        #expect(later.pose == .stand)
        #expect(later.laneStroke == W.laneWidth)
        #expect(about(later.feetY, resting.feetY))
        // Armed, the lane is full even if the pull eases back a little.
        let eased = W.frame(.pulling(gap: 94, armedFor: 1), gap: 94, reduceMotion: false)
        #expect(eased.fill == 1)
        #expect(eased.tickLit)
    }

    // MARK: Loading

    @Test func loadingWalksBackToTheMiddleThenInPlace() {
        let start = W.frame(.loading(age: 0, armedFor: nil), gap: W.hold, reduceMotion: false)
        let half = W.frame(.loading(age: W.backToCentre / 2, armedFor: nil), gap: W.hold, reduceMotion: false)
        let there = W.frame(.loading(age: W.backToCentre, armedFor: nil), gap: W.hold, reduceMotion: false)
        let later = W.frame(.loading(age: 2, armedFor: nil), gap: W.hold, reduceMotion: false)
        #expect(about(start.walkerX, 48))
        #expect(about(half.walkerX, 24))
        #expect(about(there.walkerX, 0))
        #expect(about(later.walkerX, 0))
        #expect(later.pose == .walk)
        // He starts loading in the stride he finished the pull in.
        let finished = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: false)
        #expect(abs(start.stride - finished.stride) < 0.000_1)
    }

    @Test func heWalksAboutOneAndAHalfStridesASecondOnATreadmillAtHisSpeed() {
        let a = W.frame(.loading(age: 1, armedFor: nil), gap: W.hold, reduceMotion: false)
        let b = W.frame(.loading(age: 2, armedFor: nil), gap: W.hold, reduceMotion: false)
        let strides = (b.stride - a.stride) / (2 * Double.pi)
        #expect(abs(strides - 1.4) < 0.000_1)
        // The dashes move exactly as far as his feet would walk.
        let dashes = (b.dashPhase ?? 0) - (a.dashPhase ?? 0)
        let ground = CGFloat(b.stride - a.stride) * W.strideGround
        #expect(about(dashes, ground))
        #expect(b.dashPhase != nil)
    }

    @Test func twoStridePhasesWhileLoadingDiffer() {
        guard let a = W.staged("loading", age: 0.7), let b = W.staged("loading", age: 1.06) else {
            Issue.record("loading stages missing")
            return
        }
        let fa = W.frame(a.phase, gap: a.gap, reduceMotion: false)
        let fb = W.frame(b.phase, gap: b.gap, reduceMotion: false)
        #expect(a.gap == W.hold)
        #expect(fa.stride != fb.stride)
        #expect(about(fa.walkerX, fb.walkerX))
    }

    // MARK: Done

    @Test func doneCheersAndTurnsGreen() {
        let first = W.frame(.done(age: 0), gap: W.hold, reduceMotion: false)
        let cheer = W.frame(.done(age: 0.33), gap: W.hold, reduceMotion: false)
        #expect(first.pose == .stand)
        #expect(first.green == 0)
        #expect(cheer.pose == .cheer)
        #expect(cheer.green == 1)
        #expect(cheer.dashPhase == nil)
        #expect(cheer.fill == 1)
        #expect(about(cheer.walkerX, 0))
        // A small hop, no more than 3 pt.
        let still = W.frame(.loading(age: 5, armedFor: nil), gap: W.hold, reduceMotion: false)
        var highest: CGFloat = 0
        var t = 0.0
        while t < 1 {
            let f = W.frame(.done(age: t), gap: W.hold, reduceMotion: false)
            highest = max(highest, still.feetY - f.feetY)
            t += 0.005
        }
        #expect(highest > 1)
        #expect(highest <= W.cheerHop)
    }

    @Test func theGapHoldsForTheConfirmationThenClosesWithoutOvershoot() {
        #expect(W.doneGap(age: 0) == W.hold)
        #expect(W.doneGap(age: W.confirm) == W.hold)
        var last = W.hold
        var t = W.confirm
        while t < W.confirm + 1 {
            let g = W.doneGap(age: t)
            #expect(g <= last)
            #expect(g >= 0)
            last = g
            t += 0.01
        }
        #expect(last < 1)
    }

    @Test func theReleaseSpringSettlesOnTheHold() {
        let settled = W.spring(1.5, response: W.settleResponse, damping: W.settleDamping)
        #expect(abs(settled - 1) < 0.001)
        let critical = W.spring(1.5, response: W.closeResponse, damping: 1)
        #expect(abs(critical - 1) < 0.001)
        #expect(W.spring(0, response: 0.38, damping: 1) == 0)
    }

    // MARK: Reduce Motion

    @Test func reduceMotionStandsStillAndPulses() {
        let pull = W.frame(.pulling(gap: 50, armedFor: nil), gap: 50, reduceMotion: true)
        #expect(pull.pose == .stand)
        #expect(about(pull.fill, 0.5))
        #expect(about(pull.walkerX, 0))
        // No hop and no flash at the threshold.
        let armed = W.frame(.pulling(gap: 100, armedFor: 0.1), gap: 100, reduceMotion: true)
        let rest = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: true)
        #expect(armed.feetY == rest.feetY)
        #expect(armed.laneStroke == W.laneWidth)
        #expect(armed.tickLit)
        // Loading: still in the middle, no treadmill, the opacity pulses.
        let a = W.frame(.loading(age: 0, armedFor: nil), gap: W.hold, reduceMotion: true)
        let b = W.frame(.loading(age: W.pulsePeriod / 2, armedFor: nil), gap: W.hold, reduceMotion: true)
        #expect(a.dashPhase == nil)
        #expect(about(a.walkerX, 0))
        #expect(a.opacity > b.opacity)
        #expect(b.opacity > 0.5)
        // Done: the cheer without the hop.
        let done = W.frame(.done(age: 0.3), gap: W.hold, reduceMotion: true)
        #expect(done.pose == .cheer)
        #expect(done.feetY == a.feetY)
    }

    // MARK: Where it draws

    @Test func everyVisibleFrameStaysInsideTheGap() {
        var phases: [(RefreshWalk.Phase, CGFloat)] = []
        var gap = W.fadeTo
        while gap <= 160 {
            phases.append((.pulling(gap: gap, armedFor: nil), gap))
            phases.append((.pulling(gap: gap, armedFor: gap >= 92 ? 0.07 : nil), gap))
            gap += 2
        }
        var t = 0.0
        while t < 2 {
            phases.append((.loading(age: t, armedFor: t < 0.3 ? 0.2 : nil), W.hold))
            phases.append((.done(age: t), W.hold))
            t += 0.02
        }
        for rm in [false, true] {
            for (phase, g) in phases {
                let f = W.frame(phase, gap: g, reduceMotion: rm)
                let top = f.feetY - W.headroom
                let bottom = f.laneY + max(W.footroom, f.laneStroke / 2)
                #expect(top >= 0, "\(phase) draws above the gap")
                #expect(bottom <= g, "\(phase) draws below the gap")
            }
        }
    }

    @Test func onAPhoneWithTheIslandNothingIsAboveFiftyPoints() {
        // The gap starts at the content's rest, under the status bar: 59 to
        // 62 pt on a Pro. Every visible frame starts at or under the gap.
        for top: CGFloat in [54, 59, 62] {
            let held = W.frame(.loading(age: 0.7, armedFor: nil), gap: W.hold, reduceMotion: false)
            #expect(top + held.feetY - W.headroom >= W.edge)
        }
        #expect(W.edge >= 48)
    }

    @Test func theWalkerIsThirtyPointsTallFacingRight() {
        let t = W.walkerTransform(x: 100, feet: 200)
        let feet = W.gridFeet.applying(t)
        #expect(about(feet.x, 100))
        #expect(about(feet.y, 200))
        #expect(t.a > 0)
        #expect(about(t.d * W.gridHeight, W.walkerHeight))
    }

    @Test func theWalkStagesEveryPhase() {
        let rest = W.staged("rest")
        let pull = W.staged("pull")
        let threshold = W.staged("threshold")
        let done = W.staged("done")
        #expect(rest?.gap == 0)
        #expect(pull?.gap == 50)
        #expect(threshold?.gap == 107)
        #expect(done?.gap == W.hold)
        #expect(W.staged("pull", pull: 58)?.gap == 58)
        #expect(W.staged("nonsense") == nil)
    }

    /// Finding 24: the page's Start slot is all there at rest, gone by 24
    /// pt of gap (before it reaches the nav) and while loading holds the
    /// gap, and back once the gap has closed.
    @Test func theStartSlotFadesWithTheGap() {
        #expect(W.slotOpacity(gap: 0, holding: false) == 1)
        #expect(W.slotOpacity(gap: 12, holding: false) == 0.5)
        #expect(W.slotOpacity(gap: 24, holding: false) == 0)
        #expect(W.slotOpacity(gap: 107, holding: false) == 0)
        #expect(W.slotOpacity(gap: 0, holding: true) == 0)
        #expect(W.slotOpacity(gap: W.hold, holding: true) == 0)
        // Closing after done: as the gap shrinks the slot comes back.
        #expect(W.slotOpacity(gap: W.doneGap(age: 0.33), holding: false) == 0)
        #expect(W.slotOpacity(gap: W.doneGap(age: 5), holding: false) > 0.99)
        // It only starts back once the closing gap is under its 24 pt.
        let back = W.confirm + Double(W.slotBackAfter) / 1000
        #expect(W.doneGap(age: back) < W.slotFade)
        #expect(W.doneGap(age: back - 0.05) > 0)
    }
}
#endif
