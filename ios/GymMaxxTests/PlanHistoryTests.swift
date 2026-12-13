#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Private plan and log comparison")
struct PlanHistoryTests {
    private let start = Date(timeIntervalSinceReferenceDate: 750_000_000)
    private struct Fixture {
        var scope: PlanHistory.Scope
        var logs: [WorkoutLog]
        var rows: [LoggedSet]
        var now: Date
        func report(_ limit: Int = 12) -> [PlanHistory.Comparison] {
            PlanHistory.recent(scope: scope, logs: logs, rows: rows, now: now, limit: limit)
        }
    }

    private func make(offset: Int = 0, side: Bool = false, temporary: Bool = false,
                      remove: Int? = nil, extra: Bool = false, drop: Bool = false,
                      partial: Bool = false, changed: Bool = false, id: String = "L",
                      reps: [Int] = [10, 10, 9], scheme: [Int] = [10, 10, 10],
                      skipped: Bool = false) -> Fixture {
        let date = start.addingTimeInterval(Double(offset) * 86400)
        let lift = Lift(id: id, name: "Demo", kit: "Barbell", sets: 3, reps: 10, today: 100,
                        best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0, trend: [],
                        history: [], repBests: [], volume: "", primary: "", secondary: "",
                        steps: [], cue: "", mistake: "", unilateral: side, exerciseID: "b")
        let asked = scheme.map { SetEntry(weight: 100, reps: $0, prevWeight: 0, prevReps: 0,
                                          repsRight: side ? $0 : nil) }
        let req = LiftPrescription(lift: lift, rows: asked, temporary: temporary)
        var done = asked
        for i in done.indices {
            if side { done[i].repsRight = reps[i] } else { done[i].reps = reps[i] }
            done[i].done = !skipped && (!partial || i != 1)
        }
        if changed { done[0].enteredLoad = EnteredLoad("100.125", unit: .lb) }
        if let remove { done.remove(at: remove) }
        if extra { done.append(SetEntry(weight: 110, reps: 20, prevWeight: 0, prevReps: 0, done: true)) }
        var saved: [LoggedSet] = []
        for (position, row) in done.enumerated() where row.done {
            let index = asked.firstIndex { $0.id == row.id }
            saved.append(LoggedSet(lift: "Demo", date: date, position: position, weight: row.weight,
                                   reps: row.reps, repsRight: row.repsRight, rpe: nil, record: false,
                                   prescription: saved.isEmpty ? req : nil, qualified: req.qualifies(done),
                                   targetPosition: index, rowID: row.id, enteredLoad: row.enteredLoad,
                                   exerciseID: lift.exerciseID, equipment: lift.kit, hands: lift.hands,
                                   unilateral: lift.unilateral, occurrence: lift.id))
        }
        if drop, var row = saved.first { row.dropOf = 0; saved.append(row) }
        let attempt = LiftAttempt(name: lift.name, request: req, rows: done, skipped: skipped)
        let log = WorkoutLog(date: date, volume: 0, records: [], sleep: nil, topSet: nil,
                             finished: date.addingTimeInterval(60), attempts: [attempt], sessionID: UUID())
        let scope = PlanHistory.Scope(exercise: "b", equipment: lift.kit, hands: lift.hands,
                                      unilateral: side, gym: nil, station: nil)
        return Fixture(scope: scope, logs: [log], rows: saved, now: start.addingTimeInterval(200 * 86400))
    }

    @Test func setIdentityBeatsOrder() throws {
        var f = make(remove: 1, extra: true, drop: true)
        let expected = f.report()
        let entry = try #require(expected.first)
        #expect(entry.completed == 2 && entry.extras == 1)
        #expect(entry.lines[1].actual == "Removed")
        #expect(entry.lines[2].outcome == "1 rep short")
        f.rows.reverse()
        #expect(f.report() == expected)
        let g = make(extra: true, partial: true)
        #expect(g.report().first?.lines[1].actual == "Not logged")
        let h = make(temporary: true)
        #expect(h.report().first?.temporary == true)
    }

    @Test func exactValuesAndSides() throws {
        let f = make(changed: true)
        let first = try #require(f.report().first?.lines.first)
        #expect(first.actual.hasPrefix("100.125 lb"))
        #expect(first.outcome == "Different load")
        let s = make(side: true)
        #expect(s.report().first?.lines[2].outcome == "Below target on the right")
        #expect(s.report().first?.lines[2].actual.contains("10 left · 9 right") == true)
        let r = make(reps: [12, 10, 8], scheme: [12, 10, 8])
        #expect(r.report().first?.lines.map(\.outcome) == Array(repeating: "Target met", count: 3))
    }

    @Test func unknownOrBrokenLinksAreWithheld() {
        let ok = make()
        var f = ok
        f.logs = []
        #expect(f.report().isEmpty)
        f = ok; f.logs[0].attempts = nil
        #expect(f.report().isEmpty)
        f = ok; f.logs[0].sessionID = nil
        #expect(f.report().isEmpty)
        f = ok; f.logs[0].finished = nil
        #expect(f.report().isEmpty)
        f = ok; f.logs.append(ok.logs[0])
        #expect(f.report().isEmpty)
        f = ok; f.rows.append(ok.rows[0])
        #expect(f.report().isEmpty)
        f = ok; f.rows.removeLast()
        #expect(f.report().isEmpty)
        f = ok; f.rows[0].prescription = nil
        #expect(f.report().isEmpty)
        f = ok; f.rows[1].exerciseID = "other"
        #expect(f.report().isEmpty)
        f = ok; f.rows[1].stationID = UUID()
        #expect(f.report().isEmpty)
        f = ok; f.rows[1].targetPosition = 2
        #expect(f.report().isEmpty)
        f = ok; f.rows[2].repsRight = 9
        #expect(f.report().isEmpty)
        f = ok; f.rows[2].rowID = f.rows[0].rowID
        #expect(f.report().isEmpty)
        f = ok; f.rows[2].weight = -1
        #expect(f.report().isEmpty)
        f = ok; f.now = start
        #expect(f.report().isEmpty)
        f = ok; f.rows[0].lift = "Renamed"
        #expect(f.report() == ok.report())
    }

    @Test func copiedReceiptsAndConflictingUnits() {
        let ok = make()
        var x = ok
        x.rows[1].enteredLoad = EnteredLoad("500", unit: .lb)
        #expect(x.report().isEmpty)
        x = ok
        x.scope.role = "volume"
        #expect(x.report().isEmpty)
        x = ok
        var copy = ok.rows[0]
        copy.occurrence = "Elsewhere"
        x.rows.append(copy)
        #expect(x.report().isEmpty)
        x = ok
        copy.date = start.addingTimeInterval(300)
        x.rows.append(copy)
        #expect(x.report().isEmpty)
        x = ok
        var clone = ok.logs[0]
        clone.date = start.addingTimeInterval(86400)
        clone.finished = clone.date.addingTimeInterval(60)
        clone.sessionID = UUID()
        x.logs.append(clone)
        for var row in ok.rows {
            row.date = clone.date
            x.rows.append(row)
        }
        #expect(x.report().isEmpty)
        x.now = start.addingTimeInterval(60)
        #expect(x.report() == ok.report())
    }

    @Test func skippedOccurrenceNeedsOtherWork() {
        var skipped = make(skipped: true)
        #expect(skipped.report().isEmpty)
        let second = make(id: "Elsewhere")
        skipped.logs[0].attempts?.append(contentsOf: second.logs[0].attempts ?? [])
        skipped.rows = second.rows
        let result = skipped.report()
        #expect(result.count == 2)
        #expect(result.first?.summary == "Skipped")
        #expect(result.last?.slot == 2)
    }

    @Test func onlyLastVerifiedOrdinaryEvidenceCanSeedReturn() {
        func eligible(_ f: Fixture, unit: WeightUnit = Units.current, accepts: Bool = true) -> Int {
            PlanHistory.returnSources(logs: f.logs, rows: f.rows, now: f.now, unit: unit,
                                      isCurrent: { _ in accepts }).count
        }
        var ok = make(reps: [11, 10, 10])
        for i in ok.rows.indices { ok.rows[i].qualified = true }
        #expect(eligible(ok) == 1)
        #expect(eligible(ok, unit: Units.current == .lb ? .kg : .lb) == 0)
        #expect(eligible(ok, accepts: false) == 0)
        var wrong = ok
        wrong.rows[0].qualified = false
        #expect(eligible(wrong) == 0)
        wrong = ok
        wrong.rows[2].reps = 9
        #expect(eligible(wrong) == 0)
        wrong = ok
        wrong.rows[1].enteredLoad = EnteredLoad("100.125", unit: .lb)
        #expect(eligible(wrong) == 0)
        wrong = ok
        wrong.rows.removeLast()
        #expect(eligible(wrong) == 0)
        for event in [make(offset: 1, partial: true), make(offset: 1, skipped: true),
                      make(offset: 1), make(offset: 1, remove: 1, extra: true)] {
            var f = ok
            f.logs += event.logs
            f.rows += event.rows
            #expect(eligible(f) == 0)
        }
        let lighter = make(offset: 2, temporary: true)
        var after = ok
        after.logs += lighter.logs
        after.rows += lighter.rows
        #expect(eligible(after) == 1)
        var repeated = ok
        let second = make(id: "second")
        repeated.logs[0].attempts?.append(contentsOf: second.logs[0].attempts ?? [])
        repeated.rows += second.rows
        #expect(eligible(repeated) == 0)
    }

    @Test func stableOrderAndNoFutureLeak() {
        var all = make()
        let first = all.report()
        for i in 1...75 {
            let other = make(offset: i)
            all.rows.append(contentsOf: other.rows)
            all.logs.append(contentsOf: other.logs)
        }
        let expected = all.report()
        #expect(expected.count == 12)
        #expect(expected.first?.date == start.addingTimeInterval(75 * 86400))
        #expect(all.report(0).isEmpty)
        all.rows.reverse()
        all.logs.reverse()
        #expect(all.report() == expected)
        all.now = start.addingTimeInterval(60)
        #expect(all.report() == first)
    }
}
#endif
