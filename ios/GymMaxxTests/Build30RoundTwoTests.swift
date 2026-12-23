#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// The second screenshot review of build 30, on the small iPhone: the swap
/// list, "each hand", the receipt's week and the spaces that moved.
@MainActor
@Suite
struct Build30RoundTwoTests {

    // MARK: The swap list

    @Test func aSwapNeverOffersALiftAlreadyThere() {
        let all = ExerciseLibrary.all
        let left = ExerciseLibrary.offered(all, without: ["Bench Press", "back squat"])
        #expect(left.count == all.count - 2)
        #expect(!left.contains { $0.name == "Bench Press" || $0.name == "Back Squat" })
        // Close names stay, in the list's order.
        #expect(left.contains { $0.name == "Incline Bench Press" })
        #expect(left.map(\.name) == all.map(\.name).filter { $0 != "Bench Press" && $0 != "Back Squat" })
        // Adding a lift takes nothing out.
        #expect(ExerciseLibrary.offered(all, without: []).count == all.count)
    }

    @Test func aSwapToALiftAlreadyThereIsRefused() throws {
        let before = WorkoutSession.persists
        WorkoutSession.persists = false
        defer { WorkoutSession.persists = before }
        let s = WorkoutSession()
        let here = s.lifts
        try #require(here.count > 1)
        let second = try #require(ExerciseLibrary.named(here[1].name))
        #expect(!s.swapLift(here[0].id, for: second))
        #expect(s.lifts.map(\.id) == here.map(\.id))
    }

    // MARK: Each hand

    @Test func onlyAPairSaysEachHand() throws {
        func words(_ name: String, top: Int?) throws -> String {
            let e = try #require(ExerciseLibrary.named(name))
            return Lift.planned(e, scheme: "3 × 8", weight: 20).eachHand("3 × 8", top: top)
        }
        #expect(try words("Hammer Curl", top: 20) == "3 × 8 · each hand")
        #expect(try words("Hammer Curl", top: nil) == "3 × 8 · each hand")
        // One dumbbell, a bar, and a pair with no weight yet.
        #expect(try words("Single-Arm DB Row", top: 20) == "3 × 8")
        #expect(try words("Bench Press", top: 20) == "3 × 8")
        #expect(try words("Hammer Curl", top: 0) == "3 × 8")
    }

    // MARK: The receipt's week

    @Test func theReceiptsWeekIsHomesStrip() {
        let cal = TrainingLog.calendar
        let monday = cal.date(from: DateComponents(year: 2026, month: 11, day: 30)) ?? .distantPast
        let days = DoneWeekDay.week(trained: [0: "Push Day", 6: "Pull Day"], today: 6, start: monday, calendar: cal)
        let row = days.map { $0.row(medal: true) }
        #expect(row.map { cal.component(.day, from: $0.date) } == [30, 1, 2, 3, 4, 5, 6])
        #expect(TrnDayStrip.look(row[0]) == .done)
        #expect(TrnDayStrip.look(row[6]) == .done)
        // The medal is today's alone, and only once it has landed.
        #expect(row.map(\.record) == [false, false, false, false, false, false, true])
        #expect(!days[6].row(medal: false).record)
        #expect(row[6].spoken == "Sunday, today, trained, a record")
        #expect(row[1].spoken == "Tuesday, nothing logged")
    }

    // MARK: Spaces

    /// On both sizes of iPhone the set pad and the day's card use the page's
    /// own numbers, so what is on them lines up with Home.
    @Test func theSmallPhoneGivesUpSpaceRoundTheNumbersOnly() {
        #expect(HomeGrid.small.pad == 16)
        #expect(HomeGrid.tall.pad == 24)
        #expect(HomeGrid.small.week < HomeGrid.short.week)
        #expect(BruutMetrics.compact.gutter == 16)
        #expect(BruutMetrics.phone.gutter == 20)
    }

    /// A head that waits under the nav rests where the fade is solid, so
    /// none of its letters show beside the pill.
    @Test func aWaitingHeadIsWhollyHidden() {
        let navTop = 647 - BottomNav.floating(workout: false)
        let top: CGFloat = 561 + 24
        let head = top + TrnFold.extra(top: top, factor: 1, navTop: navTop, solid: NavEdgeFade.solid)
        #expect(head - navTop >= NavEdgeFade.solid)
        #expect(NavEdgeFade.stop(head - navTop) >= NavEdgeFade.stop(NavEdgeFade.solid))
    }
}
#endif
