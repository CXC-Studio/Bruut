#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

/// The launch splash's rules (SplashPlan), its landing rule (SplashLanding)
/// and its timeline (SplashScript): S-AE · Split, with S-A2 · Stamp where
/// there's nothing honest to land on. How long, when, where the plates go,
/// and that nothing teleports.
@MainActor
@Suite("Splash timing")
struct SplashPlanTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private typealias S = SplashScript

    /// A week like Home's card: `plan` a letter per day, "-" for rest.
    private func home(_ day: HomeDay, trained: Set<Int>, plan: String?, today: Int, rest: Bool = false) -> SplashHome {
        let week = HomeWeek.make(trained: trained, plan: plan.map { Array($0) }, today: today, target: 4)
        return SplashHome(day: day, week: week, rest: rest)
    }

    /// Home's wordmark (L4) on a 402 pt phone: its box in from the gutter
    /// by the shear's overhang, centred on the 44 pt row at 88.
    private var homeWordmark: CGRect {
        CGRect(x: Space.gutter + HomeLook.wordmarkFoot, y: 76,
               width: BrandWordmark.width(height: HomeLook.wordmarkHeight), height: HomeLook.wordmarkHeight)
    }

    private func landed(_ home: SplashHome) -> [Int] { SplashLanding.pick(home).days.map(\.index) }
    private func green(_ home: SplashHome) -> [Bool] { SplashLanding.pick(home).days.map(\.trained) }

    // MARK: Cold and warm

    @Test func coldLaunchTakesAtMostLongest() {
        let plan = SplashPlan.plan(.cold, reduceMotion: false)
        let split = SplashLanding.split(days: [], today: 0)
        #expect(plan.style == .full)
        #expect(plan.from == 0)
        #expect(plan.total(split) == 1.05)
        #expect(plan.total(.stamp) == 1.00)
        #expect(plan.length(split) <= SplashPlan.longest)
        #expect(SplashPlan.longest <= 1.05)
    }

    @Test func warmReturnShowsNothing() {
        let still = SplashPlan.plan(.warm, reduceMotion: false)
        let calm = SplashPlan.plan(.warm, reduceMotion: true)
        #expect(still == SplashPlan.skipped)
        #expect(calm == SplashPlan.skipped)
        #expect(still.length(.stamp) == 0)
    }

    // MARK: Where the plates land

    @Test func threeOfFourLandsGreenOnTheDaysTrained() {
        // Sunday, Mon, Wed and Fri trained, the 4th to do today.
        let h = home(.plan(deload: false), trained: [0, 2, 4], plan: "A-A-A-A", today: 6)
        #expect(landed(h) == [0, 2, 4])
        #expect(green(h) == [true, true, true])
    }

    @Test func noneOfFourOnAMondayLandsDarkOnTheNextPlannedDays() {
        let h = home(.plan(deload: false), trained: [], plan: "A-A-A-A", today: 0)
        #expect(landed(h) == [2, 4, 6])
        #expect(green(h) == [false, false, false])
    }

    @Test func oneOfFourMixesGreenAndDark() {
        // Wednesday on a Mon, Wed, Fri, Sat program, Monday trained.
        let h = home(.plan(deload: false), trained: [0], plan: "A-A-AA-", today: 2)
        #expect(landed(h) == [0, 4, 5])
        #expect(green(h) == [true, false, false])
    }

    @Test func aWeekAlreadyDoneLandsThreeGreenAndLeavesTodayAsHomeDrawsIt() {
        let h = home(.trained(record: false), trained: [0, 2, 4, 6], plan: "A-A-A-A", today: 6)
        #expect(landed(h) == [0, 2, 4])
        #expect(green(h) == [true, true, true])
        if case .split(_, let today) = SplashLanding.pick(h) { #expect(today == 6) } else { Issue.record("expected a split") }
        let record = home(.trained(record: true), trained: [0, 2, 4, 6], plan: "A-A-A-A", today: 6)
        #expect(landed(record) == [0, 2, 4])
    }

    @Test func aRestDayLandsOnTheWeekAroundIt() {
        // Readiness asked for rest on Saturday (the violet wash).
        let asked = home(.rest, trained: [0, 2, 4], plan: "A-A-A-A", today: 5, rest: true)
        #expect(landed(asked) == [0, 2, 4])
        // A rest day the program planned: Tuesday, Monday trained.
        let planned = home(.rest, trained: [0], plan: "A-A-AA-", today: 1)
        #expect(landed(planned) == [0, 2, 4])
        #expect(green(planned) == [true, false, false])
    }

    @Test func moreThanThreeTrainedTakesTheFirstThree() {
        let h = home(.plan(deload: false), trained: [0, 1, 2, 3], plan: "AAAA-A-", today: 5)
        #expect(landed(h) == [0, 1, 2])
        #expect(green(h) == [true, true, true])
    }

    @Test func fewerThanThreeDaysToLandOnPlaysTheStamp() {
        // Thursday: Monday and Wednesday missed (quiet), Fri and Sun still to come.
        let missed = home(.plan(deload: false), trained: [], plan: "A-A-A-A", today: 3)
        #expect(SplashLanding.pick(missed) == .stamp)
        // No program and one workout this week.
        let one = home(.plan(deload: false), trained: [0], plan: nil, today: 3)
        #expect(SplashLanding.pick(one) == .stamp)
        // No program, but three workouts: they are honest to land on.
        let three = home(.plan(deload: false), trained: [0, 1, 2], plan: nil, today: 4)
        #expect(landed(three) == [0, 1, 2])
    }

    @Test func cardsWithNoStandardWeekPlayTheStamp() {
        let week = "A-A-A-A"
        #expect(SplashLanding.pick(home(.dayOne, trained: [], plan: nil, today: 6)) == .stamp)
        #expect(SplashLanding.pick(home(.dayOne, trained: [], plan: week, today: 0)) == .stamp)
        #expect(SplashLanding.pick(home(.underWay, trained: [0, 2, 4], plan: week, today: 6)) == .stamp)
        #expect(SplashLanding.pick(home(.comeback, trained: [0, 2, 4], plan: week, today: 6)) == .stamp)
        #expect(SplashLanding.pick(nil) == .stamp)
    }

    @Test func todayIsNeverAPlateEvenWhenTrainedOrPlanned() {
        for today in 0..<7 {
            let h = home(.plan(deload: false), trained: [0, 1, 2, 3, 4, 5, 6], plan: "AAAAAAA", today: today)
            #expect(!landed(h).contains(today))
            #expect(landed(h).count == 3)
        }
    }

    @Test func withNothingMeasuredItNeverFliesBlind() {
        let h = home(.plan(deload: false), trained: [0, 2, 4], plan: "A-A-A-A", today: 6)
        // No wordmark: the mark cross-fades instead.
        let blind = SplashPlan.resolve(style: .full, home: h, wordmark: false, days: [0, 2, 4])
        #expect(blind.style == .fade)
        // A square not measured: the stamp.
        let partial = SplashPlan.resolve(style: .full, home: h, wordmark: true, days: [0, 2])
        #expect(partial.landing == .stamp)
        let ready = SplashPlan.resolve(style: .full, home: h, wordmark: true, days: [0, 1, 2, 3, 4, 5, 6])
        #expect(ready.style == .full)
        #expect(ready.landing.isSplit)
        // Reduce Motion is always the cross-fade.
        let calm = SplashPlan.resolve(style: .fade, home: h, wordmark: true, days: [0, 2, 4])
        #expect(calm.style == .fade)
    }

    // MARK: The timeline

    @Test func frameZeroIsTheIconsMarkWhereTheLaunchImageHasIt() {
        let screen = CGSize(width: 402, height: 874)
        let mark = S.markCentre(screen)
        #expect(mark.x == 201)
        #expect(mark.y == 411)
        #expect(S.markWidth == 180)
        let square = CGRect(x: 36, y: 455, width: 30, height: 34)
        for i in 0..<3 {
            let from = S.plate(i, mark: mark)
            let p = S.plate(i, t: 0, from: from, to: square)
            #expect(p.stage == .held)
            #expect(p.centre == CGPoint(x: from.midX, y: from.midY))
        }
        let w = S.word(t: 0, times: S.split, mark: mark, target: homeWordmark, screen: screen)
        #expect(w.bOpacity == 1)
        #expect(w.opacity == 0)
        #expect(w.bScale == S.k)
        #expect(w.bOrigin == S.point(S.bBox.origin, mark: mark))
        #expect(w.edge > screen.height)
    }

    @Test func everythingLandsBeforeTheEnd() {
        let split = S.split
        #expect(S.landing(2) + S.squash < S.swap)
        #expect(S.swap < split.total)
        #expect(split.flyTo < split.total)
        #expect(split.thinTo <= split.total)
        #expect(split.planeTo < split.thinFrom)
        #expect(S.stamp.flyTo < S.stamp.total)
        #expect(S.stamp.thinTo <= S.stamp.total)
        // The plates land 0.40 to 0.48 s, squashing in 0.13 s.
        #expect(abs(S.landing(0) - 0.40) < 0.000_1)
        #expect(abs(S.landing(2) - 0.48) < 0.000_1)
        #expect(S.squash == 0.13)
    }

    @Test func thePlatesFallWithoutTeleportingAndSquashIntoTheirSquares() {
        let mark = S.markCentre(CGSize(width: 402, height: 874))
        let square = CGRect(x: 118, y: 455, width: 30, height: 34)
        for i in 0..<3 {
            let from = S.plate(i, mark: mark)
            var last = S.plate(i, t: 0, from: from, to: square)
            var t = 0.001
            while t <= 1.0 {
                let p = S.plate(i, t: t, from: from, to: square)
                let moved = hypot(p.centre.x - last.centre.x, p.centre.y - last.centre.y)
                #expect(moved < 3, "plate \(i) jumps at \(t)")
                #expect(abs(p.size.height - last.size.height) < 3)
                #expect(abs(p.size.width - last.size.width) < 3)
                if p.stage == .falling { #expect(p.centre.y >= last.centre.y) }
                last = p
                t += 0.001
            }
            // It ends exactly as the square: upright, its colour, ticked.
            #expect(last.stage == .landed)
            #expect(last.centre == CGPoint(x: square.midX, y: square.midY))
            #expect(last.size == square.size)
            #expect(last.lean == 0)
            #expect(last.tint == 1)
            #expect(last.tick == 1)
            #expect(last.pulse == 1)
        }
    }

    @Test func theFallAcceleratesLikeADrop() {
        let mark = S.markCentre(CGSize(width: 402, height: 874))
        let square = CGRect(x: 36, y: 455, width: 30, height: 34)
        let from = S.plate(0, mark: mark)
        let start = S.fallStart
        let a = S.plate(0, t: start + 0.1, from: from, to: square).centre.y - S.plate(0, t: start, from: from, to: square).centre.y
        let b = S.plate(0, t: start + 0.3, from: from, to: square).centre.y - S.plate(0, t: start + 0.2, from: from, to: square).centre.y
        #expect(b > 2 * a)
    }

    @Test func theBRisesIntoTheWordAndTheWordTravelsToItsPlace() {
        let screen = CGSize(width: 402, height: 874)
        let mark = S.markCentre(screen)
        let target = homeWordmark
        var last = S.word(t: 0, times: S.split, mark: mark, target: target, screen: screen)
        var t = 0.001
        while t <= S.split.total {
            let w = S.word(t: t, times: S.split, mark: mark, target: target, screen: screen)
            #expect(hypot(w.origin.x - last.origin.x, w.origin.y - last.origin.y) < 3)
            #expect(hypot(w.bOrigin.x - last.bOrigin.x, w.bOrigin.y - last.bOrigin.y) < 3)
            #expect(w.scale <= last.scale)
            #expect(w.edge <= last.edge)
            #expect(w.shown >= last.shown)
            #expect(w.plane <= last.plane)
            last = w
            t += 0.001
        }
        // Landed exactly on Home's wordmark, full size, red thinned away.
        #expect(abs(last.origin.x - target.minX) < 0.001)
        #expect(abs(last.origin.y - target.minY) < 0.001)
        #expect(abs(last.scale - 1) < 0.000_1)
        #expect(abs(last.shown - 1) < 0.000_1)
        #expect(last.plane == 0)
        // The big word is centred over the mark (1.5 pt right of it, its
        // heavy B reads left of centre), above it, wherever Home's
        // wordmark is; then it travels up and left to the corner.
        let big = S.bigBox(target: target, mark: mark, times: S.split)
        #expect(abs(big.midX - (mark.x + S.bigNudge)) < 0.001)
        #expect(big.midY < mark.y)
        #expect(target.minX < big.minX)
        #expect(target.minY < big.minY)
    }

    @Test func theWordLandsOnHomesTopLeftWordmark() {
        for screen in [CGSize(width: 402, height: 874), CGSize(width: 375, height: 667)] {
            let mark = S.markCentre(screen)
            let target = homeWordmark
            for times in [S.split, S.stamp] {
                // The last frame: exactly Home's wordmark box, full size,
                // so the drawn word's B foot is on the gutter.
                let end = S.word(t: times.total, times: times, mark: mark, target: target, screen: screen)
                #expect(abs(end.origin.x - target.minX) < 0.001)
                #expect(abs(end.origin.y - target.minY) < 0.001)
                #expect(abs(end.scale - 1) < 0.000_1)
                let ink = WordmarkPath.path(height: target.height * end.scale).boundingRect
                    .offsetBy(dx: end.origin.x, dy: end.origin.y)
                #expect(abs(ink.minX - Space.gutter) < 0.001)
                #expect(abs(ink.width - (BrandWordmark.width(height: target.height) + HomeLook.wordmarkFoot * 2)) < 0.001)
                // In flight it only ever moves up and to the left.
                var last = S.word(t: times.flyFrom, times: times, mark: mark, target: target, screen: screen)
                var t = times.flyFrom
                while t <= times.flyTo {
                    let w = S.word(t: t, times: times, mark: mark, target: target, screen: screen)
                    #expect(w.origin.x <= last.origin.x + 0.000_1)
                    #expect(w.origin.y <= last.origin.y + 0.000_1)
                    last = w
                    t += 0.005
                }
            }
            // Before it flies the word is where it was with the centred
            // header: centred over the mark, so frame 0 to 0.56 is unchanged.
            let centred = CGRect(x: screen.width / 2 + S.bigNudge - target.width / 2, y: 74,
                                 width: target.width, height: target.height)
            #expect(S.bigBox(target: target, mark: mark, times: S.split) == S.bigBox(target: centred, mark: mark, times: S.split))
        }
    }

    @Test func homeArrivesAndTheLastFrameIsHome() {
        let split = SplashLanding.split(days: [SplashLanding.Day(index: 0, trained: true), SplashLanding.Day(index: 2, trained: true),
                                               SplashLanding.Day(index: 4, trained: true)], today: 6)
        let parts: [SplashPart] = [.wordmark, .avatar, .greeting, .card, .steps, .water, .slot, .nav]
            + (0..<7).map { SplashPart.day($0) }
        for landing in [split, SplashLanding.stamp] {
            let total = S.times(landing).total
            for part in parts {
                let start = S.look(part, t: 0, fading: false, landing: landing)
                let end = S.look(part, t: total, fading: false, landing: landing)
                #expect(end == SplashScript.Look.shown)
                if case .day = part, !landing.isSplit { continue }
                #expect(start.opacity == 0, "\(part) shows at 0")
            }
            // The wordmark is the splash's own word until the very end.
            #expect(S.look(.wordmark, t: total - 0.001, fading: false, landing: landing).opacity == 0)
        }
        // The card fades up without moving, so the squares stay where the plates land.
        #expect(S.look(.card, t: 0.85, fading: false, landing: split).lift == 0)
        // The landed days are Home's from the swap; today's square comes last.
        #expect(S.look(.day(2), t: S.swap - 0.001, fading: false, landing: split).opacity == 0)
        #expect(S.look(.day(2), t: S.swap, fading: false, landing: split).opacity == 1)
        let today = S.look(.day(6), t: 0.95, fading: false, landing: split).opacity
        let other = S.look(.day(1), t: 0.95, fading: false, landing: split).opacity
        #expect(today < other)
    }

    @Test func homeNeverMovesBackwards() {
        let parts: [SplashPart] = [.avatar, .greeting, .card, .steps, .water, .slot, .nav, .day(1), .day(6)]
        let split = SplashLanding.split(days: [SplashLanding.Day(index: 0, trained: true), SplashLanding.Day(index: 2, trained: true),
                                               SplashLanding.Day(index: 4, trained: true)], today: 6)
        for part in parts {
            var last = S.look(part, t: 0, fading: false, landing: split)
            var t = 0.005
            while t <= 1.05 {
                let l = S.look(part, t: t, fading: false, landing: split)
                #expect(l.opacity >= last.opacity)
                #expect(l.lift <= last.lift)
                last = l
                t += 0.005
            }
        }
    }

    // MARK: Tap and Reduce Motion

    @Test func aTapPlaysOutTheRestInAFifthOfASecond() {
        #expect(SplashPlan.tapFinish == 0.2)
        let at = 0.3, total = 1.05
        #expect(SplashPlan.skipping(from: at, elapsed: 0, total: total) == at)
        let half = SplashPlan.skipping(from: at, elapsed: 0.1, total: total)
        #expect(abs(half - (at + total) / 2) < 0.000_1)
        let done = SplashPlan.skipping(from: at, elapsed: 0.2, total: total)
        #expect(abs(done - total) < 0.000_1)
        #expect(SplashPlan.skipping(from: at, elapsed: 5, total: total) == total)
        // A tap on the last frame changes nothing.
        #expect(SplashPlan.skipping(from: total, elapsed: 0.1, total: total) == total)
    }

    @Test func reduceMotionHoldsTheMarkThenCrossFades() {
        let plan = SplashPlan.plan(.cold, reduceMotion: true)
        #expect(plan.style == .fade)
        #expect(plan.total(.stamp) == 0.55)
        #expect(S.fade(0) == 1)
        #expect(S.fade(0.25) == 1)
        #expect(S.fade(0.4) < 1)
        #expect(S.fade(0.4) > 0)
        #expect(S.fade(0.55) == 0)
        // Home is all there underneath: nothing waits to arrive.
        #expect(S.look(.card, t: 0, fading: true, landing: .stamp) == SplashScript.Look.shown)
        #expect(S.look(.wordmark, t: 0.1, fading: true, landing: .stamp) == SplashScript.Look.shown)
    }

    @Test func afterOnboardingItPlaysTheSameSplashFromTheMark() {
        #expect(SplashPlan.handoff(reduceMotion: false) == SplashPlan.plan(.cold, reduceMotion: false))
        #expect(SplashPlan.handoff(reduceMotion: true) == SplashPlan.plan(.cold, reduceMotion: true))
        // The first Home is day one: nothing to land on, so the Stamp.
        let first = home(.dayOne, trained: [], plan: "A-A-A-A", today: 2)
        #expect(SplashLanding.pick(first) == .stamp)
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

    // MARK: The word

    @Test func theSplashWordIsHomesWordmark() {
        let h: CGFloat = 24
        #expect(abs(WordmarkPath.width(height: h) - BrandWordmark.width(height: h)) < 0.000_1)
        let box = WordmarkPath.path(height: h).boundingRect
        // Sheared 11° about the top-left: the B's foot leans out left of the box.
        #expect(box.minY >= -0.01)
        #expect(box.maxY <= h + 0.01)
        #expect(box.minX < 0)
    }
}
#endif
