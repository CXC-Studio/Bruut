#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// Notes on a set and on a workout: optional, stored with the set and the
/// workout, and data saved before notes existed reads exactly as it did.
@MainActor
@Suite("Notes", .serialized)
struct NotesTests {
    // MARK: Old data, as saved before 9 Dec 2026

    /// A set exactly as builds before notes saved it.
    static let oldSet = #"{"lift":"Bench Press","date":810000000,"position":0,"weight":225,"reps":5,"rpe":8,"record":false}"#
    /// A workout from the log, as saved before notes.
    static let oldLog = #"{"date":810000000,"volume":5280,"records":["Bench Press"],"finished":810002000,"name":"Push Day"}"#
    /// A logger set, as a saved workout in progress held it.
    static let oldEntry = #"{"id":"6F1D7D2C-6B8E-4D0B-9D3C-1E0B2A9C4F11","weight":225,"reps":5,"prevWeight":220,"prevReps":5,"done":true,"isRecord":false}"#

    @Test func anOldSetReadsWithNoNote() throws {
        let s = try JSONDecoder().decode(LoggedSet.self, from: Data(Self.oldSet.utf8))
        #expect(s.note == nil)
        #expect(s.weight == 225)
        #expect(s.reps == 5)
        #expect(s.rpe == 8)
        #expect(s.dropOf == nil)
    }

    @Test func anOldWorkoutReadsWithNoNote() throws {
        let log = try JSONDecoder().decode(WorkoutLog.self, from: Data(Self.oldLog.utf8))
        #expect(log.note == nil)
        #expect(log.name == "Push Day")
        #expect(log.volume == 5280)
    }

    @Test func anOldLoggerSetReadsWithNoNote() throws {
        let e = try JSONDecoder().decode(SetEntry.self, from: Data(Self.oldEntry.utf8))
        #expect(e.note == nil)
        #expect(e.done)
        #expect(e.prevWeight == 220)
    }

    /// A whole saved history list in the old shape reads, and saving it
    /// again with a note added keeps everything else.
    @Test func anOldHistoryListReadsAndKeepsItsSets() throws {
        try withLiftHistory { d in
            d.set(Data("[\(Self.oldSet)]".utf8), forKey: LiftHistory.key)
            LiftHistory.defaults = d
            let sets = LiftHistory.sets(for: "Bench Press")
            #expect(sets.count == 1)
            #expect(sets.first?.note == nil)
            #expect(LiftHistory.lastNote(for: "Bench Press") == nil)
        }
    }

    @Test func newNotesRoundTrip() throws {
        var s = LoggedSet(lift: "Bench Press", date: TestDay.one, position: 1, weight: 225, reps: 5,
                          repsRight: nil, rpe: nil, record: false)
        s.note = "Paused on the chest"
        let back = try JSONDecoder().decode(LoggedSet.self, from: JSONEncoder().encode(s))
        #expect(back == s)
        #expect(back.note == "Paused on the chest")

        let log = WorkoutLog(date: TestDay.one, volume: 100, records: [], note: "Packed gym")
        let logBack = try JSONDecoder().decode(WorkoutLog.self, from: JSONEncoder().encode(log))
        #expect(logBack.note == "Packed gym")

        var e = SetEntry(weight: 225, reps: 5, prevWeight: 0, prevReps: 0)
        e.note = "Belt on"
        let eBack = try JSONDecoder().decode(SetEntry.self, from: JSONEncoder().encode(e))
        #expect(eBack.note == "Belt on")
    }

    /// A set with no note writes no key at all: older builds read it.
    @Test func noNoteWritesNoKey() throws {
        let s = LoggedSet(lift: "Bench Press", date: TestDay.one, position: 0, weight: 225, reps: 5,
                          repsRight: nil, rpe: nil, record: false)
        let json = try #require(String(data: JSONEncoder().encode(s), encoding: .utf8))
        #expect(!json.contains("note"))
    }

    @Test func notesAreTrimmedAndBlankIsNone() {
        #expect(Notes.clean("  Belt on \n") == "Belt on")
        #expect(Notes.clean("   ") == nil)
        #expect(Notes.clean(nil) == nil)
        #expect(Notes.clean(String(repeating: "a", count: 400))?.count == Notes.limit)
        #expect(Notes.oneLine("a\nb") == "a b")
    }

    // MARK: The workout

    private func session() -> WorkoutSession {
        WorkoutSession.persists = false
        let s = WorkoutSession()
        s.lifts = [Mock.lifts[0], Mock.lifts[2]]
        s.reset()
        s.isActive = true
        s.startedAt = Date.now.addingTimeInterval(-30 * 60)
        s.showsLogger = true
        return s
    }

    /// Notes written in the logger are saved with the set and the workout
    /// when it's finished, and the next time the lift comes up it shows.
    @Test func notesAreSavedWithTheWorkout() throws {
        try withTrainingLog { _ in
            try withLiftHistory { _ in
                let s = session()
                let bench = s.lifts[0].id
                _ = s.log(0)
                _ = s.log(1)
                s.setNote("Paused 1 s", lift: bench, set: 1)
                s.setNote("   ", lift: bench, set: 0)
                s.setWorkoutNote("Far rack")
                #expect(s.sets[bench]?[1].note == "Paused 1 s")
                #expect(s.sets[bench]?[0].note == nil)
                s.finish()
                let saved = LiftHistory.sets(for: s.lifts[0].name).sorted { $0.position < $1.position }
                #expect(saved.map(\.note) == [nil, "Paused 1 s"])
                #expect(TrainingLog.logs.last?.note == "Far rack")
                #expect(LiftHistory.lastNote(for: s.lifts[0].name)?.text == "Paused 1 s")
                // A note added on Done reaches the workout in the log.
                s.setWorkoutNote("Far rack, then the near one")
                #expect(TrainingLog.logs.last?.note == "Far rack, then the near one")
                s.setWorkoutNote(nil)
                #expect(TrainingLog.logs.last?.note == nil)
                s.close()
                WorkoutSession.persists = true
            }
        }
    }

    /// A note never changes a set's numbers or its record.
    @Test func aNoteLeavesTheSetAlone() {
        let s = session()
        let bench = s.lifts[0].id
        _ = s.log(0)
        let before = s.sets[bench]?[0]
        s.setNote("Easy", lift: bench, set: 0)
        let after = s.sets[bench]?[0]
        #expect(after?.weight == before?.weight)
        #expect(after?.reps == before?.reps)
        #expect(after?.done == true)
        #expect(after?.isRecord == before?.isRecord)
        WorkoutSession.persists = true
    }

    /// The CSV has the set's and the workout's notes, quoted.
    @Test func theExportHasTheNotes() throws {
        var s = LoggedSet(lift: "Bench Press", date: TestDay.one, position: 0, weight: 225, reps: 5,
                          repsRight: nil, rpe: nil, record: false)
        s.note = "Said \"easy\""
        let log = WorkoutLog(date: TestDay.one, volume: 1125, records: [], note: "Far rack")
        let csv = try #require(WorkoutExport.csv(sets: [s], logs: [log]))
        let row = try #require(csv.components(separatedBy: "\n").last)
        #expect(row.hasSuffix(",\"Said \"\"easy\"\"\",\"Far rack\""))
    }
}
#endif
