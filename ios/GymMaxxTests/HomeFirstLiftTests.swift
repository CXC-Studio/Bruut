#if DEBUG
import CoreGraphics
import Foundation
import Testing
@testable import GymMaxx

/// Build 27, Home's "First lift" card (round 3): the "Then" row's "+N"
/// rule, the kit each lift draws, the green line, the bar's plates, and the
/// tiles under the card.
@MainActor
@Suite("Home first lift")
struct HomeFirstLiftTests {
    /// The icons' room beside "Then": a 17 Pro's card (330 pt inside) and
    /// an SE's (315 pt), less the label and its gap.
    private let pro: CGFloat = 288
    private let se: CGFloat = 273

    private func fit(_ count: Int, _ width: CGFloat) -> [Int] {
        let f = HomeThenFit.fit(count: count, width: width)
        return [f.shown, f.more]
    }

    @Test func aSevenLiftDayShowsEveryIcon() {
        #expect(fit(6, pro) == [6, 0])
        #expect(fit(6, se) == [6, 0])
    }

    @Test func anElevenLiftDayShowsPlusFourOnTheProAndPlusFiveOnTheSE() {
        #expect(fit(10, pro) == [6, 4])
        #expect(fit(10, se) == [5, 5])
    }

    @Test func thePillAlwaysHidesAtLeastOneAndNothingIsLost() {
        for n in 0...16 {
            for width in stride(from: CGFloat(0), through: 420, by: 7) {
                let fit = HomeThenFit.fit(count: n, width: width)
                #expect(fit.shown + fit.more == n)
                #expect(fit.shown >= 0)
                if fit.more > 0 {
                    // The icons and the pill fit the room.
                    let used = CGFloat(fit.shown) * (HomeThenFit.icon + HomeThenFit.gap) + HomeThenFit.pill
                    #expect(used <= max(width, HomeThenFit.pill) + 0.001)
                } else if n > 0 {
                    #expect(CGFloat(n) * HomeThenFit.icon + CGFloat(n - 1) * HomeThenFit.gap <= width)
                }
            }
        }
        #expect(fit(0, pro) == [0, 0])
    }

    @Test func eachLiftDrawsItsOwnKit() {
        let bar = LiftBars.usual(id: "")
        #expect(HomeLiftKit.of(equipment: .dumbbell, pounds: 65, bar: bar, icon: "db_bench") == .dumbbell(pounds: 65))
        #expect(HomeLiftKit.of(equipment: .barbell, pounds: 225, bar: bar, icon: "squat_back") == .barbell(pounds: 225, bar: bar))
        #expect(HomeLiftKit.of(equipment: .machine, pounds: 120, bar: bar, icon: "pulldown") == .machine)
        #expect(HomeLiftKit.of(equipment: .cable, pounds: 50, bar: bar, icon: "row_cable") == .machine)
        // Nothing to draw: the lift's own figure.
        #expect(HomeLiftKit.of(equipment: .bodyweight, pounds: 0, bar: bar, icon: "pullup") == .figure("pullup"))
        #expect(HomeLiftKit.of(equipment: .barbell, pounds: 0, bar: bar, icon: "deadlift") == .figure("deadlift"))
    }

    @Test func aBackSquatOf225IsTwo45sASide() {
        let load = PlateLoad(target: 225, bar: 45, plates: [45, 35, 25, 10, 5, 2.5])
        #expect(load.perSide == [45, 45])
        #expect(load.made == 225)
        let front = PlateLoad(target: 185, bar: 45, plates: [45, 35, 25, 10, 5, 2.5])
        #expect(front.perSide == [45, 25])
    }

    @Test func theGreenLineSaysHowMuchMoreThanLastTime() {
        #expect(HomeUpWords.line("5", unit: "lb") == "↑ +5 lb from last time")
        #expect(HomeUpWords.line("2.5", unit: "kg") == "↑ +2.5 kg from last time")
    }

    @Test func theBlockReadsAsOneLine() {
        var first = HomeFirstLift(label: "First up", note: .up("↑ +5 lb from last time"), kit: .dumbbell(pounds: 65),
                                  name: "DB Bench Press", detail: "4 × 8 · each hand", value: "65", unit: "lb")
        #expect(first.spoken == "4 × 8 · each hand, 65 lb, ↑ +5 lb from last time")
        first.note = .startLight
        first.value = ""
        first.unit = nil
        #expect(first.spoken == "4 × 8 · each hand, Start light")
        first.note = .record
        #expect(first.spoken.hasSuffix("New record"))
    }

    @Test func noProgramIsAFreeDayWithAnEmptyWorkout() {
        let card = HomeBuild.freeCard()
        #expect(card.free)
        #expect(card.title == "Free day")
        #expect(card.meta == "No program")
        #expect(card.first == nil)
        if case .empty = card.key {} else { Issue.record("The free day's key isn't Start empty workout") }
        // Build 32: lifts are picked first, on the page Empty workout opens.
        #expect(HomeSections.picksLiftsFirst(card))
    }

    @Test func supplementsAndBodyWeightSitUnderTheCard() {
        let daily = HomeLayout.standard.shown.filter(\.daily)
        #expect(daily == [.steps, .water, .supplements, .bodyweight])
        #expect(HomeTileKind.supplements.title == "Supplements")
        // A layout saved before build 27 gains Supplements, under the card.
        let json = #"{"order":["steps","water","volume","week","bench","bodyweight","last5"],"hidden":[]}"#
        let old = HomeLayout.decode(Data(json.utf8))
        #expect(old.shown.filter(\.daily) == [.steps, .water, .bodyweight, .supplements])
    }
}
#endif
