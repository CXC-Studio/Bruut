#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
@Suite("Separate manual log")
struct ManualTrainingTests {
    @Test func validDecimalKeepsItsOriginalUnit() throws {
        let row = try #require(ManualEntry(exercise: " Rows ", reps: "10", load: "12,125", unit: "kg"))
        #expect(row.load == Decimal(12125) / Decimal(1000))
        #expect(row.exercise == "Rows")
        #expect(row.unit == "kg")
        #expect(ManualEntry(exercise: "Rows", reps: "0", load: "", unit: "kg") == nil)
        #expect(ManualEntry(exercise: "Rows", reps: "1", load: "12x", unit: "lb") == nil)
    }

    @Test func staleEditsAndDuplicateRowsCannotReplaceTheJournal() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = ManualJournal(directory: dir)
        let one = try #require(ManualEntry(exercise: "Row", reps: "8", load: "12.125", unit: "kg"))
        #expect(ManualEntry(exercise: "Row", reps: "8", load: "12\n", unit: "kg") == nil)
        let first = try journal.snapshot()
        let saved = try journal.write([one], replacing: first)
        #expect(throws: CocoaError.self) { try journal.write([], replacing: first) }
        #expect(throws: CocoaError.self) { try journal.write([one, one], replacing: saved) }
        #expect(try journal.read() == [one])
        try journal.erase()
        #expect(throws: CocoaError.self) { try journal.write([one], replacing: saved) }
        #expect(throws: CocoaError.self) { try journal.write([one], replacing: first) }
        #expect(try journal.read().isEmpty)
        let fresh = try journal.snapshot()
        try journal.write([one], replacing: fresh)
        #expect(try journal.read() == [one])
    }

    @Test func failedReadPreservesOriginalData() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = ManualJournal(directory: folder)
        let row = try #require(ManualEntry(exercise: "Rows", reps: "8", load: "", unit: "lb"))
        try log.write([row])
        #expect(try log.read() == [row])
        let url = folder.appendingPathComponent("sets.json")
        let bytes = Data("[{".utf8)
        try bytes.write(to: url)
        #expect(throws: DecodingError.self) { _ = try log.read() }
        #expect(try Data(contentsOf: url) == bytes)
        try log.erase()
        #expect(try log.read().isEmpty)
    }
}
#endif
