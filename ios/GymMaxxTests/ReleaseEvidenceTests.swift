#if DEBUG
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Testing
@testable import GymMaxx

/// Isolated fixtures only. No preference resets, App Group access or real sample writes.
@MainActor
@Suite("Local build and journal checks")
struct ReleaseEvidenceTests {
    @Test func compiledVariantMatchesApp() {
        #if BRUUT_LOG_ONLY
        #expect(!TrainingMode.plansAvailable)
        #else
        #expect(TrainingMode.plansAvailable)
        #endif
    }

    @Test func widgetReadsOnlyTheMirroredWeightUnit() {
        var readUnused = false
        func stale() -> String? { readUnused = true; return "lb" }
        let widget = Units.preference(inExtension: true, local: stale(), mirrored: "kg")
        let unavailable = Units.preference(inExtension: true, local: stale(), mirrored: nil)
        let phone = Units.preference(inExtension: false, local: "kg", mirrored: stale())
        #expect(widget == "kg" && phone == "kg")
        #expect(unavailable == nil)
        #expect(!readUnused)
    }

    @Test func independentOpenersCannotResurrectAnErasedLog() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = ManualJournal(directory: dir)
        let b = ManualJournal(directory: dir)
        let stamp = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try #require(ManualEntry(exercise: "Row", reps: "6", load: "12,125", unit: "kg", date: stamp))
        let second = try #require(ManualEntry(exercise: "Row", reps: "6", load: "27.5", unit: "lb", date: stamp))
        let stale = try b.snapshot()
        let saved = try a.write([first, second], replacing: a.snapshot())
        #expect(try b.read() == [first, second])
        #expect(throws: CocoaError.self) { try b.write([second], replacing: stale) }
        let empty = try b.erase()
        #expect(throws: CocoaError.self) { try a.write([first], replacing: saved) }
        #expect(throws: CocoaError.self) { try b.write([first], replacing: stale) }
        #expect(try a.read().isEmpty)
        _ = try a.write([second, first], replacing: empty)
        #expect(try b.read() == [second, first])
    }

    @Test func busyJournalRefusesWriteAndRetriesWithoutLosingDecimal() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = ManualJournal(directory: dir)
        let original = try journal.snapshot()
        let first = try #require(ManualEntry(exercise: "Row", reps: "5", load: "12,125", unit: "kg"))
        let lock = dir.appendingPathComponent(".journal.lock")
        do {
            let fd = open(lock.path, O_RDWR | O_NOFOLLOW)
            try #require(fd >= 0)
            defer { _ = close(fd) }
            try #require(flock(fd, LOCK_EX | LOCK_NB) == 0)
            #expect(throws: CocoaError.self) { try journal.write([first], replacing: original) }
        }
        #expect(try journal.snapshot() == original)
        _ = try journal.write([first], replacing: original)
        #expect(try ManualJournal(directory: dir).read() == [first])
        #if os(iOS)
        let values = try dir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
        #endif
    }

    @Test func corruptRevisionDoesNotReplaceData() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = ManualJournal(directory: dir)
        let row = try #require(ManualEntry(exercise: "Row", reps: "8", load: "", unit: "kg"))
        let saved = try journal.write([row], replacing: journal.snapshot())
        let file = dir.appendingPathComponent("sets.json")
        let original = try Data(contentsOf: file)
        try Data("invalid".utf8).write(to: dir.appendingPathComponent(".revision"))
        #expect(throws: CocoaError.self) { try journal.write([], replacing: saved) }
        #expect(try Data(contentsOf: file) == original)
    }

    @Test func preserveBothArchiveLocationsWithoutInterpretingThem() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Labs"), withIntermediateDirectories: true)
        let archive = LegacyHealthArchive(base: dir)
        let old = Data([1, 2, 3])
        let current = Data("[]".utf8)
        try old.write(to: dir.appendingPathComponent("labs.json"))
        try current.write(to: dir.appendingPathComponent("Labs/labs.json"))
        #expect(try archive.files() == ["labs.json": old, "Labs/labs.json": current])
        #expect(archive.eraseAll())
        #expect(archive.eraseAll())
        #expect(try archive.files().isEmpty)
    }
}
#endif
