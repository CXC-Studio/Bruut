#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The launch splash's rules (SplashPlan) and its timeline (ThroughTheB):
/// how long, when, and how the B opens into Home.
@MainActor
@Suite("Splash timing")
struct SplashPlanTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Cold and warm

    @Test func coldLaunchTakesAtMostLongest() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.style == .full)
        #expect(plan.length > 0)
        #expect(plan.total <= SplashPlan.longest)
        #expect(SplashPlan.longest <= 1.2)
    }

    @Test func warmReturnShowsNothing() {
        let still = SplashPlan.plan(.warm, reduceMotion: false)
        let calm = SplashPlan.plan(.warm, reduceMotion: true)
        #expect(still == SplashPlan.skipped)
        #expect(calm == SplashPlan.skipped)
        #expect(still.length == 0)
    }

    // MARK: Through the B

    @Test func platesClackOnBeforeTheBOpens() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.clacks == [0.12, 0.23, 0.34])
        let last = plan.clacks.last ?? 1
        #expect(last < SplashPlan.zoomStart)
        // Home settles from 112% behind the window.
        #expect(plan.homeFrom == 1.12)
    }

    @Test func platesStartApartAndLandOnTheB() {
        let start = ThroughTheB.offsets(0, clacks: true)
        let loaded = ThroughTheB.offsets(0.9, clacks: true)
        #expect(start.count == 4)
        #expect(start[0] < start[1])
        #expect(start[1] < start[2])
        #expect(start[2] < 0)
        let drift = loaded.map { abs($0) }.max() ?? 1
        #expect(drift < 0.01)
    }

    @Test func theMarkZoomsSixtyTimes() {
        let rest = ThroughTheB.zoom(0.2)
        let wound = ThroughTheB.zoom(0.44)
        let through = ThroughTheB.zoom(0.98)
        #expect(rest == 1)
        #expect(wound < 1)
        #expect(wound > 0.93)
        #expect(abs(through - 60) < 0.001)
    }

    @Test func homeLandsAtFullSize() {
        let before = ThroughTheB.homeScale(0.3, from: 1.12)
        let landed = ThroughTheB.homeScale(1.2, from: 1.12)
        #expect(abs(before - 1.12) < 0.0001)
        #expect(abs(landed - 1) < 0.0001)
    }

    @Test func afterOnboardingItZoomsFromTheLoadedMark() {
        let plan = SplashPlan.handoff(reduceMotion: false)
        #expect(plan.style == .full)
        #expect(plan.clacks.isEmpty)
        #expect(plan.from >= 0.34)
        #expect(plan.total == SplashPlan.longest)
        let nudge = ThroughTheB.offsets(0.4, clacks: false)
        #expect(nudge == [0, 0, 0, 0])
    }

    // MARK: Reduce Motion

    @Test func reduceMotionIsAPlainCrossFade() {
        let plan = SplashPlan.plan(.cold, reduceMotion: true)
        let full = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.style == .fade)
        #expect(plan.clacks.isEmpty)
        #expect(plan.homeFrom == 1)
        #expect(plan.total <= SplashPlan.longest)
        #expect(plan.total <= full.total)
    }

    // MARK: Which launch

    @Test func neverLeftIsCold() {
        #expect(SplashPlan.launch(lastLeft: nil, now: now) == .cold)
    }

    @Test func backSoonIsWarm() {
        let twoMinutes = now.addingTimeInterval(-120)
        let justUnder = now.addingTimeInterval(-(SplashPlan.warmWindow - 1))
        #expect(SplashPlan.launch(lastLeft: twoMinutes, now: now) == .warm)
        #expect(SplashPlan.launch(lastLeft: justUnder, now: now) == .warm)
    }

    @Test func backLaterIsCold() {
        let atWindow = now.addingTimeInterval(-SplashPlan.warmWindow)
        let hourAgo = now.addingTimeInterval(-3600)
        #expect(SplashPlan.launch(lastLeft: atWindow, now: now) == .cold)
        #expect(SplashPlan.launch(lastLeft: hourAgo, now: now) == .cold)
    }

    @Test func aClockSetBackIsCold() {
        let future = now.addingTimeInterval(300)
        #expect(SplashPlan.launch(lastLeft: future, now: now) == .cold)
    }

    // MARK: Whether it shows

    @Test func showsOnlyOnAColdLaunchAfterOnboarding() {
        #expect(SplashPlan.shows(.cold, onboarded: true, uiTesting: false, held: false))
        #expect(!SplashPlan.shows(.warm, onboarded: true, uiTesting: false, held: false))
        #expect(!SplashPlan.shows(.cold, onboarded: false, uiTesting: false, held: false))
    }

    @Test func uiTestsSkipItUnlessAScreenshotHoldsIt() {
        #expect(!SplashPlan.shows(.cold, onboarded: true, uiTesting: true, held: false))
        #expect(SplashPlan.shows(.cold, onboarded: true, uiTesting: true, held: true))
        #expect(SplashPlan.shows(.warm, onboarded: false, uiTesting: true, held: true))
    }
}
#endif
