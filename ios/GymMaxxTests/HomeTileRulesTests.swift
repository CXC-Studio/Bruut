#if DEBUG
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

private func nearPoint(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= 0.01 }
private func near(_ a: Double, _ b: Double, _ tolerance: Double = 0.000_1) -> Bool { abs(a - b) <= tolerance }

/// The Steps and Water tile styles' rules (steps-final.jpg,
/// water-styles-2.jpg): the words in every state the mockups draw, Stride's
/// short number, the lanes and laps, Hourly's bars, the horizon and the
/// glasses your drink makes.
@Suite("Home tile rules")
struct HomeTileRulesTests {
    // MARK: Steps words

    @Test func trackSaysWhatTheMockupSays() {
        let words: [(Int, String)] = [
            (312, "9,688 to go."), (7_412, "2,588 to go."), (10_140, "Goal met."),
            (11_206, "1,206 past goal."), (21_000, "2 laps + 1,000"), (100_000, "10 laps"),
        ]
        for (steps, said) in words {
            #expect(StepsTileWords.track(steps: steps, goal: 10_000).string == said)
        }
        // "Goal met." is emerald; the count to go is bold white.
        #expect(StepsTileWords.track(steps: 10_140, goal: 10_000).runs.first?.weight == .met)
        #expect(StepsTileWords.track(steps: 7_412, goal: 10_000).runs.first?.weight == .bold)
    }

    @Test func hourlyAndStrideCarryTheMiles() {
        #expect(StepsTileWords.hourly(steps: 7_412, goal: 10_000, miles: "3.4 mi", metAt: nil).string == "2,588 to go · 3.4 mi")
        #expect(StepsTileWords.hourly(steps: 11_206, goal: 10_000, miles: "5.1 mi", metAt: "7:44 PM").string
            == "Goal met at 7:44 PM · 5.1 mi")
        #expect(StepsTileWords.stride(steps: 7_412, goal: 10_000, miles: "3.4 mi").string == "7,412 · 3.4 mi")
        #expect(StepsTileWords.stride(steps: 11_206, goal: 10_000, miles: "5.1 mi").runs.first?.weight == .met)
        #expect(StepsTileWords.miles(3.4, .lb) == "3.4 mi")
    }

    @Test func strideRoundsDownAndNeverShowsTheGoalEarly() {
        func short(_ steps: Int) -> String {
            let s = StepsTileWords.short(steps)
            return s.number + s.suffix
        }
        #expect(short(7_412) == "7.4K")
        #expect(short(9_960) == "9.9K")
        #expect(short(999) == "999")
        #expect(short(28_888) == "28.8K")
        #expect(short(100_000) == "100K")
    }

    // MARK: Water words

    @Test func waterSaysToGoGoalMetOverAndLaps() {
        #expect(WaterTileWords.sentence(amount: 58, goal: 100, unit: "oz").string == "42 oz to go.")
        #expect(WaterTileWords.sentence(amount: 0, goal: 100, unit: "oz").string == "100 oz to go.")
        #expect(WaterTileWords.sentence(amount: 100, goal: 100, unit: "oz").string == "Goal met.")
        #expect(WaterTileWords.sentence(amount: 104, goal: 100, unit: "oz").string == "Goal met.")
        #expect(WaterTileWords.sentence(amount: 128, goal: 100, unit: "oz").string == "28 oz over.")
        #expect(WaterTileWords.sentence(amount: 256, goal: 100, unit: "oz").string == "156 oz over.")
        #expect(WaterTileWords.sentence(amount: 256, goal: 100, unit: "oz", laps: true).string == "2 laps + 56 oz")
        #expect(WaterTileWords.sentence(amount: 7_570, goal: 3_000, unit: "ml", laps: true).string == "2 laps + 1,570 ml")
        #expect(WaterTileWords.sentence(amount: 200, goal: 100, unit: "oz", laps: true).string == "2 laps")
    }

    // MARK: Glasses

    @Test func oneGlassIsOneDrinkAndTheLastHoldsWhatIsLeft() {
        // 100 oz at 12 oz: eight glasses and a 4 oz one.
        let p = GlassPlan(goal: 100, drink: 12)
        #expect(p.count == 9)
        #expect(near(p.last, 4))
        #expect(p.rows == 1)
        #expect(near(p.lastScale, 0.577_35, 0.001))
        // 58 oz: four full, the fifth is next.
        #expect(p.next(amount: 58, goal: 100) == 4)
        #expect(near(p.fill(4, amount: 58), 10.0 / 12))
        #expect(p.next(amount: 100, goal: 100) == nil)
        // The count follows the size: 100 at 20 is 5; 64 at 8 is 8.
        #expect(GlassPlan(goal: 100, drink: 20).count == 5)
        #expect(GlassPlan(goal: 64, drink: 8).count == 8)
        // Ten to sixteen wrap to two rows; over sixteen a glass holds two.
        let ten = GlassPlan(goal: 100, drink: 10)
        #expect(ten.count == 10)
        #expect(ten.rows == 2)
        #expect(ten.columns == 5)
        let small = GlassPlan(goal: 100, drink: 4)
        #expect(small.count == 13)
        #expect(near(small.each, 8))
        #expect(near(small.last, 4))
        #expect(small.rows == 2)
    }

    // MARK: Track

    @Test func theLapStartsAtTopCentreAndRunsClockwise() {
        let loop = TrackLoop(size: CGSize(width: 150, height: 132), inset: 7, radius: 19)
        let start = loop.point(at: 0)
        #expect(nearPoint(start.point.x, 75))
        #expect(nearPoint(start.point.y, 7))
        #expect(nearPoint(start.angle, 0))
        // Halfway round is bottom centre, heading left.
        let half = loop.point(at: 0.5)
        #expect(nearPoint(half.point.x, 75))
        #expect(nearPoint(half.point.y, 125))
        let pi: CGFloat = .pi
        #expect(nearPoint(abs(half.angle), pi))
        // A quarter is on the right side, heading down.
        let quarter = loop.point(at: 0.25)
        #expect(nearPoint(quarter.point.x, 143))
        #expect(nearPoint(quarter.angle, pi / 2))
        let lap: CGFloat = 196 + 160 + 38 * pi
        #expect(nearPoint(loop.length, lap))
    }

    @Test func theWidgetsLanesKeepOneGapUsedTwice() {
        // W2: rim to lap 1 and lap 1 to lap 2 are the same 4.5 pt.
        let m = TrackMetrics.widget
        #expect(nearPoint(m.inset - m.stroke / 2, 4.5))
        #expect(nearPoint((m.inset + m.lane - m.laneStroke / 2) - (m.inset + m.stroke / 2), 4.5))
        // The words keep the box they had before the lanes moved.
        let safe = m.safeInsets()
        #expect(nearPoint(safe.y, 33.1))
        // The widget's lanes follow its corner; the tile's stay round.
        #expect(m.corners == .container)
        #expect(TrackMetrics.tile.corners == .circular)
    }

    @Test func theContinuousLaneStartsAtTopCentreAndRunsClockwise() {
        let size = CGSize(width: 158, height: 158)
        let loop = TrackLoop(size: size, inset: 7, continuousRadius: 15)
        let start = loop.point(at: 0)
        #expect(nearPoint(start.point.x, 79))
        #expect(nearPoint(start.point.y, 7))
        #expect(nearPoint(start.angle, 0))
        let half = loop.point(at: 0.5)
        #expect(nearPoint(half.point.x, 79))
        #expect(nearPoint(half.point.y, 151))
        let quarter = loop.point(at: 0.25)
        #expect(nearPoint(quarter.point.x, 151))
        // The first straight ends where the continuous corner begins,
        // 1.53 radii before the edge.
        #expect(abs(loop.lead - (72 - 1.52866483 * 15)) < 0.01)
        // Shorter than the square it rounds.
        #expect(loop.length < 4 * 144)
        let perimeter: CGFloat = 4 * 144
        let cornerAllowance: CGFloat = 8 * 1.52866483 * 15
        let minimumLength = perimeter - cornerAllowance
        #expect(loop.length > minimumLength)
        // Every point stays on the lane's box.
        for i in 0...40 {
            let p = loop.point(at: Double(i) / 40).point
            #expect(p.x >= 7 - 0.01 && p.x <= 151 + 0.01 && p.y >= 7 - 0.01 && p.y <= 151 + 0.01)
        }
        // The walked lane closes into the whole lap.
        #expect(abs(loop.path(to: 1).boundingRect.width - 144) < 0.05)
    }

    @Test func lapTwoRunsInTheInnerLane() {
        let mid = TrackProgress(value: 0.7412)
        #expect(mid.lane == .outer)
        #expect(!mid.atGoal)
        #expect(near(mid.tip, 0.7412))
        let goal = TrackProgress(value: 1.014)
        #expect(goal.atGoal)
        #expect(goal.lane == .outer)
        let past = TrackProgress(value: 1.1206)
        #expect(past.lane == .inner)
        #expect(!past.innerDone)
        #expect(near(past.tip, 0.1206))
        let two = TrackProgress(value: 2.1)
        #expect(two.lane == .inner)
        #expect(two.innerDone)
        #expect(near(two.tip, 0.1))
    }

    /// Walker A as the tile and the small widget draw him for `steps` of
    /// 10,000: where he stands, and his bones and head on the screen.
    private func walker(steps: Int, metrics m: TrackMetrics, size: CGSize)
        -> (tip: CGPoint, centre: CGPoint, head: CGPoint, bones: [CGPoint], scale: CGFloat) {
        let progress = TrackProgress(value: Double(steps) / 10_000)
        let loop = m.loop(size: size, inner: progress.lane == .inner)
        let tip = loop.point(at: progress.tip)
        let t = WalkerFigure.onTrack(point: m.riding(tip.point, heading: tip.angle), angle: tip.angle, height: m.figure)
        // The screenshot walk's still: mid-stride.
        let figure = WalkerFigure.points(phase: .pi / 2, pose: .walk)
        let bones = figure.limbs.flatMap { $0 }.map { $0.applying(t) }
        return (tip.point, WalkerFigure.centre.applying(t), figure.head.applying(t), bones, m.figure / WalkerFigure.height)
    }

    private let sizes: [(TrackMetrics, CGSize)] = [
        (TrackMetrics.tile, CGSize(width: 150, height: 132)), (TrackMetrics.widget, CGSize(width: 158, height: 158)),
    ]

    @Test func atNoStepsTheWalkerStandsUprightOnTheStart() {
        for (m, size) in sizes {
            let w = walker(steps: 0, metrics: m, size: size)
            // Centred on the lane at top centre, over the start tick (on
            // the widget `rider` in from the lane's centreline, so his head
            // stays inside its edge).
            #expect(nearPoint(w.centre.x, size.width / 2))
            #expect(nearPoint(w.centre.y, m.inset + m.rider))
            // Head up, facing the way he walks (right), all of him inside.
            #expect(w.head.y < w.centre.y)
            #expect(w.head.x > w.centre.x)
            let headTop = w.head.y - WalkerFigure.headRadius * w.scale
            #expect(headTop > 0)
            let lowest = w.bones.map(\.y).max() ?? 0
            #expect(lowest < size.height)
        }
    }

    @Test func at312StepsTheWalkerIsUprightAndClearOfTheStartTick() {
        for (m, size) in sizes {
            let w = walker(steps: 312, metrics: m, size: size)
            // On the top lane, right of top centre.
            #expect(nearPoint(w.tip.y, m.inset))
            #expect(w.tip.x > size.width / 2)
            // Upright and facing right, not hung upside down under the lane.
            #expect(w.head.y < w.tip.y)
            #expect(w.head.x > w.tip.x)
            let headTop = w.head.y - WalkerFigure.headRadius * w.scale
            #expect(headTop > 0)
            // Every bone, stroke and all, right of the start tick (2.2 wide,
            // centred on top centre).
            let stroke = WalkerFigure.smallStroke * w.scale
            let left = (w.bones.map(\.x).min() ?? 0) - stroke / 2
            let tickRight = size.width / 2 + 1.1
            #expect(left > tickRight)
        }
    }

    /// The walked lane and how much of it fades in, for `steps` of 10,000.
    private func trail(steps: Int, metrics m: TrackMetrics, size: CGSize) -> (walked: CGFloat, fade: CGFloat, lead: CGFloat) {
        let loop = m.loop(size: size)
        let walked = CGFloat(Double(steps) / 10_000) * loop.length
        return (walked, TrackTrail.fade(walked: walked, figure: m.figure, lead: loop.lead), loop.lead)
    }

    @Test func atLowCountsTheWalkedLaneIsAFadingTrail() {
        for (m, size) in sizes {
            #expect(trail(steps: 0, metrics: m, size: size).fade == 0)
            for steps in [150, 312] {
                let t = trail(steps: steps, metrics: m, size: size)
                // Most of it fades in from the tick; the solid end that
                // reaches him is shorter than half his height, so it sits
                // inside his keyline and never reads as a bar.
                #expect(t.fade >= t.walked * 0.8, "\(steps)")
                #expect(t.walked - t.fade < m.figure * 0.5, "\(steps)")
            }
            // 1,000: still a fading start, with a solid end behind him.
            let k = trail(steps: 1_000, metrics: m, size: size)
            #expect(k.fade > 0)
            #expect(k.fade < k.walked)
            #expect(k.fade <= k.lead)
            // A long walk is the solid lane the mockups draw.
            #expect(trail(steps: 2_500, metrics: m, size: size).fade == 0)
            #expect(trail(steps: 7_412, metrics: m, size: size).fade == 0)
        }
    }

    @Test func theTrailStaysSlimUntilTheSolidLaneComesOutFromBehindHim() {
        let hidden = TrackTrail.end(solid: 0, figure: 12)
        #expect(nearPoint(hidden.width, 0.6))
        #expect(abs(hidden.opacity - 0.75) < 0.001)
        let out = TrackTrail.end(solid: 12, figure: 12)
        #expect(nearPoint(out.width, 1))
        #expect(abs(out.opacity - 1) < 0.001)
        // At 312 steps on the tile the solid end is a sliver: still slim.
        let t = trail(steps: 312, metrics: TrackMetrics.tile, size: CGSize(width: 150, height: 132))
        #expect(TrackTrail.end(solid: t.walked - t.fade, figure: TrackMetrics.tile.figure).width < 0.75)
    }

    @Test func theTrailOnlyFadesOnTheFirstStraight() {
        let loop = TrackLoop(size: CGSize(width: 150, height: 132), inset: 7, radius: 19)
        // From top centre to the first corner: 75 - 7 - 19.
        #expect(nearPoint(loop.lead, 49))
        #expect(TrackTrail.fade(walked: 500, figure: 1, lead: loop.lead) == 0)
        #expect(TrackTrail.fade(walked: 40, figure: 30, lead: loop.lead) <= loop.lead)
    }

    @Test func theWalkerStaysUprightAllTheWayRound() {
        // Head always up; facing in toward the number on both sides: right
        // along the top, left down the right side and along the bottom,
        // right up the left side. Facing right puts his head ahead of his
        // middle.
        let m = TrackMetrics.tile
        let size = CGSize(width: 150, height: 132)
        let top = walker(steps: 1_000, metrics: m, size: size)
        #expect(top.head.y < top.centre.y)
        #expect(top.head.x > top.centre.x)
        let down = walker(steps: 2_500, metrics: m, size: size)
        #expect(down.head.y < down.centre.y)
        #expect(down.head.x < down.centre.x)
        let bottom = walker(steps: 5_000, metrics: m, size: size)
        #expect(bottom.head.y < bottom.centre.y)
        #expect(bottom.head.x < bottom.centre.x)
        let up = walker(steps: 7_500, metrics: m, size: size)
        #expect(up.head.y < up.centre.y)
        #expect(up.head.x > up.centre.x)
        // Lap 2 runs the same rule.
        let secondDown = walker(steps: 12_500, metrics: m, size: size)
        #expect(secondDown.head.x < secondDown.centre.x)
        let secondUp = walker(steps: 17_500, metrics: m, size: size)
        #expect(secondUp.head.x > secondUp.centre.x)
    }

    @Test func theWalkerTurnsAtTheMiddleOfTwoCorners() {
        // Headings clockwise in screen points: 0 along the top, pi/2 down
        // the right side, pi along the bottom, 3pi/2 up the left side.
        #expect(WalkerFigure.facesRight(heading: 0))
        #expect(!WalkerFigure.facesRight(heading: .pi / 2))
        #expect(!WalkerFigure.facesRight(heading: .pi))
        #expect(WalkerFigure.facesRight(heading: 3 * .pi / 2))
        // Either side of the top-right corner's middle, and the bottom-left's.
        #expect(WalkerFigure.facesRight(heading: .pi / 4 - 0.02))
        #expect(!WalkerFigure.facesRight(heading: .pi / 4 + 0.02))
        #expect(!WalkerFigure.facesRight(heading: 5 * .pi / 4 - 0.02))
        #expect(WalkerFigure.facesRight(heading: 5 * .pi / 4 + 0.02))
        // The other two corners keep his facing.
        #expect(!WalkerFigure.facesRight(heading: 3 * .pi / 4))
        #expect(WalkerFigure.facesRight(heading: 7 * .pi / 4))
    }

    @Test func walkingTheCornerHeNarrowsAndNeverVanishes() {
        #expect(WalkerFigure.turnWidth(heading: 0) == 1)
        #expect(WalkerFigure.turnWidth(heading: .pi / 2) == -1)
        let middle = WalkerFigure.turnWidth(heading: .pi / 4 + 0.0001)
        #expect(abs(middle) < 0.21)
        #expect(abs(middle) >= 0.2)
        // The corner's outer thirds are whole.
        #expect(WalkerFigure.turnWidth(heading: .pi / 6 - 0.01) == 1)
        #expect(WalkerFigure.turnWidth(heading: .pi / 3 + 0.01) == -1)
    }

    @Test func theWalkerWalksCheersAndStands() {
        let start = WalkerAnimation.frame(target: 1.2, elapsed: 0)
        #expect(start.pose == .walk)
        #expect(near(start.value, 0))
        let cheering = WalkerAnimation.frame(target: 1.2, elapsed: 2.7)
        #expect(cheering.pose == .cheer)
        #expect(near(cheering.value, 1))
        let end = WalkerAnimation.duration(target: 1.2) + 0.1
        let done = WalkerAnimation.frame(target: 1.2, elapsed: end)
        #expect(done.pose == .stand)
        #expect(done.finished)
        #expect(near(done.value, 1.2))
    }

    // MARK: Hourly

    @Test func hourlyFoldsTheNightIntoTheFirstBar() {
        var hours = Array(repeating: 0, count: 24)
        for h in 0..<5 { hours[h] = 10 }
        hours[5] = 5
        hours[8] = 6_000
        hours[12] = 5_000
        let bars = HourlyBars(hours: hours, usual: nil, hourNow: 14, goal: 10_000)
        #expect(bars.values.count == 19)
        #expect(bars.values[0] == 55)
        #expect(bars.now == 9)
        // The goal is crossed in the noon bar.
        #expect(bars.hit == 7)
        #expect(bars.scale == 6_000)
    }

    @Test func goalMetIsWorkedOutInsideTheHour() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let day = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 21)))
        var hours = Array(repeating: 0, count: 24)
        hours[18] = 9_000
        hours[19] = 1_500
        let at = try #require(HourlyBars.metAt(hours: hours, goal: 10_000, calendar: cal, day: day))
        let parts = cal.dateComponents([.hour, .minute], from: at)
        #expect(parts.hour == 19)
        #expect(parts.minute == 40)
    }

    // MARK: Stride

    @Test func pastTheGoalTheLineRescalesAndTheFlagMovesLeft() {
        let mid = StrideHorizon(value: 0.7412, width: 118)
        #expect(!mid.met)
        #expect(nearPoint(mid.flagX, 118))
        let walked: CGFloat = 0.7412 * 118
        #expect(nearPoint(mid.walkedX, walked))
        let past = StrideHorizon(value: 1.1206, width: 118)
        #expect(past.met)
        #expect(!past.cheers)
        let flag: CGFloat = 118 / 1.35
        #expect(nearPoint(past.flagX, flag))
        #expect(past.walkedX > past.flagX)
        let goal = StrideHorizon(value: 1.01, width: 118)
        #expect(goal.cheers)
    }
}
#endif
