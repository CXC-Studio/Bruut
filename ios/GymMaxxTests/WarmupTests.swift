#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Warm-ups are off unless asked for: none by default, the suggestion with
/// Suggest warm-up sets on, and per lift for one workout from its menu or
/// Add warm-up set. However they got there, warm-ups never count toward
/// volume, records or set numbers, and they come back after a restore.
@MainActor
@Suite("Warm-ups", .serialized)
struct WarmupTests {
    /// Runs `body` with the setting as given (nil: never set), then puts
    /// back what was there.
    private func withSetting<T>(_ on: Bool?, _ body: () throws -> T) rethrows -> T {
        let d = UserDefaults.standard
        let key = WorkoutSession.warmupsKey
        let before = d.object(forKey: key)
        if let on { d.set(on, forKey: key) } else { d.removeObject(forKey: key) }
        defer {
            if let before { d.set(before, forKey: key) } else { d.removeObject(forKey: key) }
        }
        return try body()
    }

    /// The bench at 230 × 6, nothing logged, saving nothing.
    private func session() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        s.lifts = [Mock.lifts[0]]
        s.reset()
        s.isActive = true
        return s
    }

    @Test func offByDefault() {
        withLiftHistory { _ in
            withSetting(nil) {
                let s = session()
                let lift = s.lifts[0]
                #expect(!s.warmupsSuggested)
                #expect(s.warmups(for: lift).isEmpty)
                #expect(s.warmupRows(for: lift).rows.isEmpty)
                WorkoutSession.persists = true
            }
        }
    }

    @Test func theSettingBringsBackTheSuggestion() {
        withLiftHistory { _ in
            withSetting(true) {
                let s = session()
                let lift = s.lifts[0]
                let warm = s.warmupRows(for: lift)
                #expect(warm.suggested)
                #expect(!warm.rows.isEmpty)
                #expect(warm.rows.count == s.suggestedWarmups(for: lift).count)
                // Hidden for this workout from the menu or the ✕.
                s.removeWarmups(from: lift.id)
                #expect(s.warmupRows(for: lift).rows.isEmpty)
                WorkoutSession.persists = true
            }
        }
    }

    @Test func addAndRemoveForOneLift() {
        withLiftHistory { _ in
            withSetting(false) {
                let s = session()
                let lift = s.lifts[0]
                s.addWarmups(to: lift.id)
                let added = s.warmupRows(for: lift)
                #expect(!added.suggested)
                #expect(added.rows.count == s.suggestedWarmups(for: lift).count)
                #expect(added.rows.allSatisfy { !$0.done && $0.weight < 230 })
                s.removeWarmups(from: lift.id)
                #expect(s.warmupRows(for: lift).rows.isEmpty)
                // One of your own, then swiped away.
                s.addWarmup(to: lift.id)
                #expect(s.warmupSets[lift.id]?.count == 1)
                #expect(s.warmupSets[lift.id]?.first?.weight == 45)
                s.removeWarmup(0, from: lift.id)
                #expect(s.warmupRows(for: lift).rows.isEmpty)
                WorkoutSession.persists = true
            }
        }
    }

    /// A warm-up typed up to 500 and ticked: still no volume, no set done,
    /// no record, and the sets keep their numbers ("set 1 of 4").
    @Test func anAddedWarmupNeverCounts() {
        withLiftHistory { _ in
            withSetting(false) {
                let s = session()
                let lift = s.lifts[0]
                let total = s.setsTotal
                s.addWarmup(to: lift.id)
                s.focusWarmup(0, .weight, lift: lift.id)
                s.key("5"); s.key("0"); s.key("0")
                #expect(s.warmupSets[lift.id]?.first?.weight == 500)
                s.focusWarmup(0, .reps, lift: lift.id)
                s.key("3")
                s.toggleWarmup(0, lift: lift.id)
                #expect(s.warmupSets[lift.id]?.first?.done == true)
                #expect(s.volume == 0)
                #expect(s.setsDone == 0)
                #expect(s.setsTotal == total)
                #expect(s.recordsWaiting.isEmpty)
                #expect(s.openSet == 0)
                #expect(s.currentSets.allSatisfy { !$0.done })
                WorkoutSession.persists = true
            }
        }
    }

    /// Typing into a warm-up never touches the set the dock logs.
    @Test func typingIntoAWarmupLeavesTheSetsAlone() {
        withLiftHistory { _ in
            withSetting(false) {
                let s = session()
                let lift = s.lifts[0]
                let before = s.currentSets.map(\.weight)
                s.addWarmup(to: lift.id)
                s.focusWarmup(0, .weight, lift: lift.id)
                s.key("9"); s.key("5")
                #expect(s.currentSets.map(\.weight) == before)
                #expect(s.activeWeight == 95)
                // Back on a set: the pad types into the set again.
                s.focus(0, .weight)
                #expect(s.warmupFocus == nil)
                WorkoutSession.persists = true
            }
        }
    }

    @Test func addedWarmupsSaveAndReadBack() throws {
        let lift = Mock.lifts[0]
        let rows = [WarmupEntry(weight: 45, reps: 10, done: true), WarmupEntry(weight: 135, reps: 5, plates: "45")]
        let snapshot = WorkoutSnapshot(lifts: [lift.saved], sets: [:], liftIndex: 0, activeSet: 0,
                                       startedAt: TestDay.one, liftStarts: [:], pausedAt: nil, pausedTotal: 0,
                                       restEndsAt: nil, restTotal: 150, restLabel: "", restPending: false,
                                       newRecords: [], bests: [:], picks: [:], warmupsDone: [:], warmupsHidden: [],
                                       pairs: [:], pairRest: [:], fromProgram: false, title: nil,
                                       targetNotes: nil, programLifts: nil, rampedLifts: nil,
                                       pendingRecords: nil, warmupSets: [lift.id: rows])
        let back = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(back.warmupSets?[lift.id] == rows)
        // A save from before warm-up rows existed reads with none.
        var old = snapshot
        old.warmupSets = nil
        let older = try JSONDecoder().decode(WorkoutSnapshot.self, from: JSONEncoder().encode(old))
        #expect(older.warmupSets == nil)
    }

    @Test func suggestionRowsKeepTheirIdentity() {
        let list = [SmartSets.Warmup(weight: 95, reps: 8, plates: "25"), SmartSets.Warmup(weight: 135, reps: 5, plates: "45")]
        let a = WorkoutSession.suggestionRows(list, done: [1], lift: "bench")
        let b = WorkoutSession.suggestionRows(list, done: [], lift: "bench")
        #expect(a.map(\.id) == b.map(\.id))
        #expect(a[1].done)
        #expect(!b[1].done)
        #expect(Set(a.map(\.id)).count == 2)
    }
}
#endif
