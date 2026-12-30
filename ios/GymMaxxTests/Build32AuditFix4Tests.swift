#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Build 32, audit fix 4: the line under the row that set a record, and the
/// record it opens for the rest of the workout.
@MainActor
@Suite("Build 32 audit: a record's line", .serialized)
struct Build32AuditFix4Tests {
    private func open(_ weight: Int, _ reps: Int) -> SetEntry {
        SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    }

    /// A session on the bench with 185 × 5 in its history, saving nothing.
    private func withBench(_ sets: [SetEntry], _ body: (WorkoutSession, Lift) throws -> Void) rethrows {
        try withLiftHistory { _ in
            let prior = WorkoutSession.persists
            let handler = WorkoutControl.handler
            WorkoutSession.persists = false
            defer {
                WorkoutSession.persists = prior
                WorkoutControl.handler = handler
            }
            LiftHistory.add([logged("Bench Press", TestDay.one, 0, 185, 5)])
            let s = WorkoutSession()
            s.lifts = [newBench()]
            s.reset()
            s.isActive = true
            s.sets = [s.lifts[0].id: sets]
            s.activeSet = 0
            try body(s, s.lifts[0])
        }
    }

    // MARK: The words

    @Test func theLineSaysTheRecordAndWhatItBeat() {
        #expect(RecordLine.lead + RecordLine.rest("est. max 276, was 270") == "New record · est. max 276, was 270")
        #expect(RecordLine.spoken("est. max 276, was 270") == "New record, est. max 276, was 270")
        // History that can't say what it beat.
        #expect(RecordLine.rest("").isEmpty)
        #expect(RecordLine.spoken("") == "New record")
    }

    /// The dock's banner stays away while the line can be read, and only then.
    @Test func theBannerGoesByTheLine() {
        // A record's row, 48, over its line.
        let row = CGRect(x: 0, y: 200, width: 402, height: 48 + RecordLine.height)
        let lineTop = row.maxY - RecordLine.height
        #expect(!RecordSeen.hidden(row: row, top: lineTop, height: 500))
        #expect(RecordSeen.hidden(row: row, top: lineTop + 1, height: 500))
        // The numbers in view and the line under the foot.
        #expect(RecordSeen.hidden(row: row, top: 0, height: row.maxY - 1))
        #expect(!RecordSeen.hidden(row: row, top: 0, height: row.maxY))
    }

    // MARK: Opening it

    @Test func theRecordOpensLongAfterItWasNews() throws {
        try withBench([open(190, 5), open(190, 5), open(190, 5)]) { s, lift in
            #expect(s.log(0))
            let id = s.currentSets[0].id
            let first = try #require(s.openRecord(of: id, in: lift))
            #expect(first.kind == .heaviest)
            s.recordSheetClosed()
            // The banner has gone, and so has everything waiting for it.
            #expect(s.recordBanner == nil && s.recordsWaiting.isEmpty)
            _ = s.log(1)
            let again = try #require(s.openRecord(of: id, in: lift))
            #expect(again.setID == id)
            #expect(again.setText == first.setText)
            #expect(again.bannerLine == first.bannerLine)
            #expect(again.previousLine == first.previousLine)
            #expect(again.setLabel == first.setLabel)
        }
    }

    @Test func openingOneThatWaitsCountsAsSeen() throws {
        try withBench([open(190, 5), open(195, 5)]) { s, lift in
            s.showsLogger = false
            #expect(s.log(0))
            #expect(s.recordsWaiting.count == 1)
            let id = s.currentSets[0].id
            #expect(s.openRecord(of: id, in: lift)?.setID == id)
            #expect(s.recordsWaiting.isEmpty)
            s.recordSheetClosed()
            #expect(s.recordsWaiting.isEmpty)
        }
    }

    @Test func aSetThatIsNoRecordOpensNothing() throws {
        try withBench([open(190, 5), open(180, 5)]) { s, lift in
            #expect(s.log(0))
            _ = s.log(1)
            #expect(s.openRecord(of: s.currentSets[1].id, in: lift) == nil)
            let id = s.currentSets[0].id
            // Unticked: the record went with it.
            _ = s.log(0)
            #expect(!s.currentSets[0].done)
            #expect(s.openRecord(of: id, in: lift) == nil)
        }
    }
}
#endif
