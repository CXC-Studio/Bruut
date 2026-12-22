#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 30: when the logger moves its own list, how big the next set
/// stands, the rest's clock and words, the record's haptic, and the share
/// card's size.
@MainActor
@Suite("Build 30: the logger")
struct Build30LoggerTests {
    // MARK: The list

    @Test func aCutLineNeverPushesTheNameOffTheTop() {
        // A line at the foot can't be cleared within 24 pt: the page stays
        // on the lift's name.
        let target = CGRect(x: 0, y: 160, width: 375, height: 60)
        let lines = (0..<40).map { CGRect(x: 0, y: 290 + CGFloat($0) * 4, width: 200, height: 40) }
        let y = LoggerScroll.offset(viewport: 300, total: 900, target: target, starts: [112],
                                    lines: lines, bands: [], clearance: 10)
        #expect(y == 100)
    }

    @Test func theRowBeingTypedInClearsThePad() {
        // A 60 pt next row low on the page, the pad up: 12 pt under it.
        let target = CGRect(x: 0, y: 700, width: 375, height: LgrLook.nextRow)
        for viewport in [200.0, 260.0, 420.0] as [CGFloat] {
            let y = LoggerScroll.offset(viewport: viewport, total: 1600, target: target, starts: [500, 560, 640],
                                        lines: [], bands: [], clearance: 12)
            #expect(y + viewport - target.maxY >= 12)
            #expect(y <= target.minY - 4)
        }
    }

    @Test func aGrowingRowIsNotChased() {
        let was = CGRect(x: 0, y: 200, width: 375, height: LgrLook.nextRow)
        // Still growing, or the row above giving up its 12 pt.
        #expect(!LoggerScroll.strays(from: was, to: CGRect(x: 0, y: 200, width: 375, height: LgrLook.row)))
        #expect(!LoggerScroll.strays(from: was, to: CGRect(x: 0, y: 188, width: 375, height: LgrLook.nextRow)))
        // Pushed down, however little, or carried away: followed.
        #expect(LoggerScroll.strays(from: was, to: CGRect(x: 0, y: 203, width: 375, height: LgrLook.nextRow)))
        #expect(LoggerScroll.strays(from: was, to: CGRect(x: 0, y: 150, width: 375, height: LgrLook.nextRow)))
    }

    @Test func aHeightAloneSettlesTheListOnlyWhileItArrives() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        var f = LoggerFollow()
        f.moved(now: now)
        #expect(f.follows(padUp: false, now: now.addingTimeInterval(0.1)))
        f.rested()
        // The dock or a banner landing just after the tick.
        #expect(f.follows(padUp: false, now: now.addingTimeInterval(0.5)))
        // A banner leaving later moves nothing.
        #expect(!f.follows(padUp: false, now: now.addingTimeInterval(LoggerFollow.window + 1)))
        // With the pad up the row being typed in stays in sight.
        #expect(f.follows(padUp: true, now: now.addingTimeInterval(LoggerFollow.window + 1)))
    }

    @Test func aScrollIsKeptUntilTheNextTap() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        var f = LoggerFollow()
        f.moved(now: now)
        f.dragged()
        #expect(!f.follows(padUp: false, now: now))
        #expect(!f.follows(padUp: true, now: now))
        f.moved(now: now)
        #expect(f.follows(padUp: false, now: now))
    }

    // MARK: The next set

    @Test func theNextSetIsTheBiggestThing() {
        #expect(LgrLook.numberSize(next: true, weight: "230", oneSide: false) == LgrLook.nextNumber)
        #expect(LgrLook.numberSize(next: false, weight: "230", oneSide: false) == LgrLook.number)
        // Four figures, a half kilo, or two narrow boxes take the smaller size.
        #expect(LgrLook.numberSize(next: true, weight: "1,000", oneSide: false) == LgrLook.nextNumberTight)
        #expect(LgrLook.numberSize(next: true, weight: "102.5", oneSide: false) == LgrLook.nextNumberTight)
        #expect(LgrLook.numberSize(next: true, weight: "40", oneSide: true) == LgrLook.nextNumberTight)
        // Bodyweight has only its reps.
        #expect(LgrLook.numberSize(next: true, weight: "", oneSide: false) == LgrLook.nextNumber)
    }

    @Test func theNextSetsTickFitsItsColumn() {
        #expect(LgrLook.nextTick <= SetGrid.tick - 4)
        #expect(LgrLook.nextTick >= 44)
        #expect(LgrLook.nextBox <= LgrLook.nextRow - 8)
        // The narrowest phone still gives a one-side lift 44 pt columns.
        let c = SetGrid.centres(width: 375, hasWeight: true, oneSide: true)
        #expect(c[3] - c[2] >= 44)
    }

    // MARK: Rest

    @Test func theRestCountsWholeSecondsFromItsEnd() {
        let end = Date(timeIntervalSinceReferenceDate: 1000)
        #expect(RestFaces.seconds(end: end, at: end.addingTimeInterval(-90)) == 90)
        // A tick a hair early or late says its own second.
        #expect(RestFaces.seconds(end: end, at: end.addingTimeInterval(-3.02)) == 3)
        #expect(RestFaces.seconds(end: end, at: end.addingTimeInterval(-2.98)) == 3)
        #expect(RestFaces.seconds(end: end, at: end) == 0)
        #expect(RestFaces.seconds(end: end, at: end.addingTimeInterval(5)) == 0)
    }

    @Test func theLineDrainsTowardsTheNextSecond() {
        let end = Date(timeIntervalSinceReferenceDate: 1000)
        let at = end.addingTimeInterval(-50)
        #expect(abs(RestFaces.drain(end: end, total: 100, at: at, gliding: false) - 0.50) < 0.0001)
        #expect(abs(RestFaces.drain(end: end, total: 100, at: at, gliding: true) - 0.49) < 0.0001)
        #expect(RestFaces.drain(end: end, total: 100, at: end, gliding: true) == 0)
    }

    @Test func theRestBarSaysWhatIsNext() {
        #expect(RestFaces.next(numbers: "230 × 6", lift: nil) == "Next: 230 × 6")
        #expect(RestFaces.next(numbers: "80 × 10", lift: "Incline DB Press") == "Next: 80 × 10 · Incline DB Press")
    }

    // MARK: A record's haptic

    @Test func theMedalIsFeltWhenItLands() {
        let medal = Feel.Haptic.medal.events
        let full = Feel.recordEvents(gym: false, lowPower: false, reduceMotion: false)
        #expect(full.count == Feel.Haptic.set.events.count + medal.count)
        #expect(full.first?.ms == 0)
        #expect(full.filter { $0.ms >= Feel.medalFall }.count == medal.count)
        // Reduce Motion: nothing falls, so the medal answers the tap.
        let still = Feel.recordEvents(gym: false, lowPower: false, reduceMotion: true)
        #expect(still.count == medal.count)
        #expect(still.first?.ms == medal.first?.ms)
        // Low Power: one beat, at once.
        let low = Feel.recordEvents(gym: false, lowPower: true, reduceMotion: false)
        #expect(low.count == 1 && low[0].ms == 0)
    }

    // MARK: Share

    @Test func theShareCardFitsItsPane() {
        #expect(ShareCardView.storyWidth(pane: 900) == 276)
        // A short pane shrinks the card to its height, 9 by 16.
        #expect(abs(ShareCardView.storyWidth(pane: 328) - 180) < 0.001)
        #expect(ShareCardView.storyWidth(pane: 0) >= 1)
    }

    // MARK: Words

    @Test func bodyWeightIsTwoWordsAndTheSavedKitIsNot() {
        #expect(Equipment.bodyweight.label == "Body weight")
        #expect(Equipment.bodyweight.rawValue == "Bodyweight")
        #expect(Equipment(kit: "Bodyweight") == .bodyweight)
    }
}
#endif
