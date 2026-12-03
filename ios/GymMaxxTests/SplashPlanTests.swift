#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The launch splash's rules (SplashPlan): how long, when, and how bright.
@MainActor
@Suite("Splash timing")
struct SplashPlanTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Cold and warm

    @Test func coldLaunchTakesAtMostLongest() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.style == .full)
        #expect(plan.total > 0)
        #expect(plan.total <= SplashPlan.longest)
        #expect(SplashPlan.longest <= 1.2)
    }

    @Test func warmReturnShowsNothing() {
        let still = SplashPlan.plan(.warm, reduceMotion: false)
        let calm = SplashPlan.plan(.warm, reduceMotion: true)
        #expect(still == SplashPlan.skipped)
        #expect(calm == SplashPlan.skipped)
        #expect(still.total == 0)
        #expect(still.bloom == 0)
    }

    @Test func coldLaunchResolvesThenHoldsThenHandsOff() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        // Every letter is up before the hand-off starts: the last one
        // starts four staggers in and rises for about 0.28 s.
        let lastLetterUp: Double = 4 * Motion.stagger + 0.28
        #expect(plan.resolve + plan.hold >= lastLetterUp)
        #expect(plan.handoff >= 0.3)
        // Home is a touch small under the splash and grows into place.
        #expect(plan.homeFrom < 1)
        #expect(plan.homeFrom >= 0.9)
    }

    // MARK: The bloom

    @Test func bloomIsSoftAndOnlyOnAColdLaunch() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.bloom > 0)
        #expect(plan.bloom <= SplashPlan.brightest)
        #expect(SplashPlan.brightest <= 0.18)
    }

    // MARK: Reduce Motion

    @Test func reduceMotionIsAPlainCrossFade() {
        let plan = SplashPlan.plan(.cold, reduceMotion: true)
        let full = SplashPlan.plan(.cold, reduceMotion: false)
        #expect(plan.style == .fade)
        #expect(plan.bloom == 0)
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
