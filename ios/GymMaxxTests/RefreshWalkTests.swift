#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

private func about(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }

/// Pull to refresh, the pulley (RefreshWalk, build 27): the threshold and
/// its slack, the cable and wheel, the ready click, the slow reps, done,
/// the gap, and that nothing is ever drawn outside the gap the pull opens.
@Suite("Pull to refresh pulley")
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

    /// Was `heWalksAtTheProgressTip`: the cable pays out with the pull and
    /// the wheel's notches run with it, turning by exactly the cable's travel.
    @Test func theWheelTurnsByExactlyTheCablesTravel() {
        for gap: CGFloat in [0, 20, 50, 73.5, 100, 140] {
            let f = W.frame(.pulling(gap: gap, armedFor: nil), gap: gap, reduceMotion: false)
            #expect(about(f.page, gap))
            #expect(about(f.cable, gap))
            #expect(abs(f.wheel * Double(W.wheelRadius) - Double(f.cable)) < 0.000_1)
            // The grips rest on the page's edge, 1 pt under it.
            #expect(about(W.bottom(f), gap + W.overlap))
            #expect(f.swing == 0)
            #expect(f.tick == 0)
        }
        // Twelve rendered frames, one degree apart, over one notch.
        let notch = W.frame(.pulling(gap: 0, armedFor: nil), gap: 0, reduceMotion: false)
        #expect(notch.wheelFrame == 0)
        var f = notch
        f.wheel = 11.5 * .pi / 180
        #expect(f.wheelFrame == 11)
        f.wheel = 12.5 * .pi / 180
        #expect(f.wheelFrame == 0)
        f.wheel = -0.5 * .pi / 180
        #expect(f.wheelFrame == 11)
    }

    @Test func progressNeverRunsBackwardsAsThePullGrows() {
        var last = W.frame(.pulling(gap: 0, armedFor: nil), gap: 0, reduceMotion: false)
        var gap: CGFloat = 1
        while gap <= 140 {
            let f = W.frame(.pulling(gap: gap, armedFor: nil), gap: gap, reduceMotion: false)
            #expect(f.cable >= last.cable)
            #expect(f.wheel >= last.wheel)
            #expect(f.hang >= last.hang)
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

    /// Was `atTheThresholdHeHopsFiveAndStands`: at ready the wheel clicks
    /// half a notch, the bar jolts under 2 pt and swings, the cable flashes.
    @Test func atTheThresholdTheWheelClicksHalfANotchAndTheBarJolts() {
        let resting = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: false)
        // Half of a 12° notch.
        #expect(abs(W.click * 180 / .pi - 6) < 0.1)
        var highest: CGFloat = 0
        var swing = 0.0
        var t = 0.0
        while t <= 0.3 {
            let f = W.frame(.pulling(gap: 100, armedFor: t), gap: 100, reduceMotion: false)
            // The bar jolts up off the page's edge; the page stays put.
            highest = max(highest, resting.hang - f.hang)
            #expect(f.page == resting.page)
            swing = max(swing, abs(f.swing))
            t += 0.005
        }
        #expect(highest > 0.9)
        #expect(highest <= W.jolt)
        #expect(swing > 0.01)
        let first = W.frame(.pulling(gap: 100, armedFor: 0), gap: 100, reduceMotion: false)
        let later = W.frame(.pulling(gap: 100, armedFor: 1), gap: 100, reduceMotion: false)
        #expect(first.bright == 1)
        #expect(later.bright == 0)
        // Once it settles the click stays in the wheel and the bar is back.
        #expect(abs(later.wheel - resting.wheel - W.click) < 0.001)
        #expect(about(later.hang, resting.hang, 0.001))
        // Armed, eased back a little, the click holds.
        let eased = W.frame(.pulling(gap: 94, armedFor: 2), gap: 94, reduceMotion: false)
        #expect(abs(eased.wheel - Double(94 / W.wheelRadius) - W.click) < 0.001)
    }

    // MARK: Loading

    /// Was `loadingWalksBackToTheMiddleThenInPlace`: slow reps while
    /// loading, 0.7 s down, a beat, 0.8 s up, 9 pt of cable. Build 28: the
    /// wheel and cable do the rep; the page and the bar on it hold still.
    @Test func loadingDoesSlowRepsSevenTenthsDownEightTenthsUp() {
        #expect(W.repDown == 0.7)
        #expect(W.repUp == 0.8)
        #expect(W.bob(.loading(age: 0, armedFor: nil), reduceMotion: false) == 0)
        #expect(about(W.bob(.loading(age: 0.7, armedFor: nil), reduceMotion: false), W.repDepth))
        #expect(about(W.bob(.loading(age: 0.8, armedFor: nil), reduceMotion: false), W.repDepth))
        #expect(about(W.bob(.loading(age: W.repLength, armedFor: nil), reduceMotion: false), 0))
        #expect(abs(W.rep(0.35) - 0.5) < 0.000_1)
        #expect(abs(W.rep(W.repDown + W.repBeat + 0.4) - 0.5) < 0.000_1)
        // Down is the quicker half.
        #expect(W.rep(0.2) > 1 - W.rep(W.repDown + W.repBeat + 0.2))
        // The page holds at the gap and the grips stay on its edge; the
        // cable runs the rep's 9 pt.
        let deep = W.frame(.loading(age: 0.75, armedFor: nil), gap: W.hold, reduceMotion: false)
        #expect(deep.page == W.hold)
        #expect(about(W.bottom(deep), W.hold + W.overlap))
        #expect(about(deep.cable, W.hold + W.repDepth))
        // The wheel turns with the cable; the ready click stays in it.
        #expect(abs(deep.wheel - Double(deep.cable / W.wheelRadius) - W.click) < 0.000_1)
    }

    /// Was `heWalksAboutOneAndAHalfStridesASecondOnATreadmillAtHisSpeed`:
    /// the bar's swing is a damped pendulum, never past 2.3°, that settles.
    @Test func theBarSwingsUnderTwoAndAHalfDegreesAndSettles() {
        #expect(W.swingLimit * 180 / .pi < 2.5)
        var most = 0.0
        var t = 0.0
        while t < 6 {
            for phase: RefreshWalk.Phase in [.pulling(gap: 100, armedFor: t), .loading(age: t, armedFor: t + 0.2),
                                             .done(age: t, loaded: 3.5)] {
                let s = W.swing(phase, reduceMotion: false)
                #expect(abs(s) <= W.swingLimit)
                most = max(most, abs(s))
            }
            t += 0.01
        }
        #expect(most > 0.02)
        #expect(abs(W.swing(.pulling(gap: 100, armedFor: 5), reduceMotion: false)) < 0.003)
        #expect(W.swing(.pulling(gap: 100, armedFor: nil), reduceMotion: false) == 0)
    }

    @Test func twoLoadingFramesDiffer() {
        guard let a = W.staged("loading", age: 0.2), let b = W.staged("loading", age: 0.8) else {
            Issue.record("loading stages missing")
            return
        }
        let fa = W.frame(a.phase, gap: a.gap, reduceMotion: false)
        let fb = W.frame(b.phase, gap: b.gap, reduceMotion: false)
        #expect(a.gap == W.hold)
        #expect(fa.page == fb.page)
        #expect(fa.cable != fb.cable)
        #expect(fa.wheel != fb.wheel)
    }

    // MARK: Done

    /// Was `doneCheersAndTurnsGreen`: the emerald tick grows over the hub,
    /// the last rep eases out, and the bar gives one small swing.
    @Test func doneGrowsTheEmeraldTickOverTheHub() {
        let first = W.frame(.done(age: 0, loaded: 3.5), gap: W.hold, reduceMotion: false)
        let grown = W.frame(.done(age: 0.42, loaded: 3.5), gap: W.hold, reduceMotion: false)
        #expect(first.tick == 0)
        #expect(grown.tick == 1)
        #expect(abs(W.tickScale(1, reduceMotion: false) - 1) < 0.02)
        #expect(W.tickScale(0, reduceMotion: false) == 0.6)
        // The tick sits on the hub, inside the gap.
        #expect(W.axle - W.tickRadius >= 0)
        #expect(W.axle + W.tickRadius <= W.fadeFrom)
        // Mid-rep when it finished: the cable eases back; the page never moved.
        let mid = W.frame(.done(age: 0, loaded: 0.8), gap: W.hold, reduceMotion: false)
        let settled = W.frame(.done(age: 0.3, loaded: 0.8), gap: W.hold, reduceMotion: false)
        #expect(mid.cable > W.hold + 1)
        #expect(mid.page == W.hold)
        #expect(about(settled.cable, W.hold))
        #expect(abs(grown.wheel - Double(grown.cable / W.wheelRadius) - W.click) < 0.000_1)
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

    /// Was `reduceMotionStandsStillAndPulses`.
    @Test func reduceMotionHoldsStillAndPulses() {
        let pull = W.frame(.pulling(gap: 50, armedFor: nil), gap: 50, reduceMotion: true)
        #expect(pull.swing == 0)
        #expect(about(pull.page, 50))
        // No jolt, swing or flash at the threshold; the click is there, still.
        let armed = W.frame(.pulling(gap: 100, armedFor: 0.05), gap: 100, reduceMotion: true)
        let rest = W.frame(.pulling(gap: 100, armedFor: nil), gap: 100, reduceMotion: true)
        #expect(armed.page == rest.page)
        #expect(armed.swing == 0)
        #expect(armed.bright == 0)
        #expect(abs(armed.wheel - rest.wheel - W.click) < 0.000_1)
        // Loading: no reps, the opacity pulses.
        let a = W.frame(.loading(age: 0, armedFor: nil), gap: W.hold, reduceMotion: true)
        let b = W.frame(.loading(age: W.pulsePeriod / 2, armedFor: nil), gap: W.hold, reduceMotion: true)
        let c = W.frame(.loading(age: 0.75, armedFor: nil), gap: W.hold, reduceMotion: true)
        #expect(c.page == W.hold)
        #expect(c.swing == 0)
        #expect(a.opacity > b.opacity)
        #expect(b.opacity > 0.5)
        // Done: the tick fades in at full size, nothing moves.
        let done = W.frame(.done(age: 0.3, loaded: 0.8), gap: W.hold, reduceMotion: true)
        #expect(done.tick == 1)
        #expect(W.tickScale(0.2, reduceMotion: true) == 1)
        #expect(done.page == W.hold)
        #expect(done.swing == 0)
    }

    // MARK: Where it draws

    @Test func everyVisibleFrameStaysInsideTheGap() {
        var phases: [(RefreshWalk.Phase, CGFloat)] = []
        var gap = W.fadeFrom
        while gap <= 160 {
            phases.append((.pulling(gap: gap, armedFor: nil), gap))
            phases.append((.pulling(gap: gap, armedFor: gap >= 92 ? 0.07 : nil), gap))
            gap += 2
        }
        var t = 0.0
        while t < 2 {
            phases.append((.loading(age: t, armedFor: t < 0.3 ? 0.2 : nil), W.hold))
            phases.append((.done(age: t, loaded: 1.2), W.doneGap(age: t)))
            t += 0.02
        }
        for rm in [false, true] {
            for (phase, g) in phases {
                let f = W.frame(phase, gap: g, reduceMotion: rm)
                guard f.opacity > 0.001 else { continue }
                // The page is the gap's edge, whatever the phase: the art
                // never moves it (build 28). The grips rest on it, lifted
                // only by the ready jolt, and never drawn into the page.
                #expect(f.page == max(0, g), "\(phase) moves the page")
                #expect(W.bottom(f) <= f.page + W.overlap + 0.001, "\(phase) draws the grips into the page")
                #expect(W.bottom(f) >= f.page + W.overlap - W.jolt - 0.001, "\(phase) lifts the grips off the page")
                // The hub and its tick are always inside the gap.
                #expect(W.axle - W.tickRadius >= 0, "\(phase) draws the hub above the gap")
                #expect(W.axle + W.tickRadius <= f.page, "\(phase) draws the hub below the page")
            }
        }
    }

    /// Build 28: the owner's pull snapped back on a phone because build 27
    /// moved the page by the jolt and the reps. The page is where the
    /// scroll view puts it, at every moment of every phase.
    @Test func theArtNeverMovesThePage() {
        var t = 0.0
        while t < 4 {
            for rm in [false, true] {
                for gap: CGFloat in [0, 40, 99, 100, 104, 130] {
                    let armed = W.frame(.pulling(gap: gap, armedFor: t), gap: gap, reduceMotion: rm)
                    #expect(armed.page == gap)
                }
                #expect(W.frame(.loading(age: t, armedFor: 0.2), gap: W.hold, reduceMotion: rm).page == W.hold)
                let closing = W.doneGap(age: t)
                #expect(W.frame(.done(age: t, loaded: 0.8), gap: closing, reduceMotion: rm).page == closing)
            }
            #expect(W.bob(.pulling(gap: 100, armedFor: t), reduceMotion: false) == 0)
            t += 0.01
        }
    }

    @Test func onAPhoneWithTheIslandNothingIsAboveFiftyPoints() {
        // The gap starts at the content's rest, under the status bar: 59 to
        // 62 pt on a Pro. The wheel and its tick start under the island.
        let wheelTop = W.axle - (55 * 0.3)
        for top: CGFloat in [54, 59, 62] {
            #expect(top + wheelTop >= W.edge)
            #expect(top + W.axle - W.tickRadius >= W.edge)
        }
        #expect(W.edge >= 48)
    }

    /// Was `theWalkerIsThirtyPointsTallFacingRight`: the renders' measures.
    @Test func thePulleyHangsOnItsAxleAndTheBarIsRound3bsSize() {
        #expect(about(W.pulleySize.width, 22.8))
        #expect(about(W.pulleySize.height, 66.6))
        // The axle 150 mm under the frame's top at 0.3 pt per mm.
        #expect(about(W.axle - W.pulleyTop, 150 * 0.3))
        #expect(about(W.barSize.width, 365.4))
        #expect(about(W.barSize.height, 56.55))
        #expect(W.barHang + W.barDrop < W.barSize.height)
        #expect(about(W.cableTile, 10.909, 0.001))
        #expect(W.wheelFrames == 12)
    }

    @Test func theWalkStagesEveryPhase() {
        let rest = W.staged("rest")
        let pull = W.staged("pull")
        let threshold = W.staged("threshold")
        let loading = W.staged("loading")
        let done = W.staged("done")
        #expect(rest?.gap == 0)
        #expect(pull?.gap == 70)
        #expect(threshold?.gap == 104)
        #expect(loading?.gap == W.hold)
        #expect(done?.gap == W.hold)
        if let threshold {
            #expect(W.armed(pull: threshold.gap, was: false))
        }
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
