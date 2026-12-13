import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Deliberately separate from records, reminders, Health, programs and all coach inputs.
struct ManualEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let exercise: String
    let reps: Int
    let load: Decimal?
    let unit: String

    init?(exercise: String, reps: String, load: String, unit: String, date: Date = .now) {
        let name = exercise.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...80).contains(name.count), !name.contains(where: { $0.isNewline }),
              (1...4).contains(reps.utf8.count), reps.utf8.allSatisfy({ (48...57).contains($0) }),
              let count = Int(reps), (1...9999).contains(count),
              ["kg", "lb"].contains(unit) else { return nil }
        let number = load.replacingOccurrences(of: ",", with: ".")
        if number.isEmpty {
            self.load = nil
        } else {
            guard number.range(of: #"^[0-9]{1,5}(\.[0-9]{1,3})?\z"#, options: .regularExpression) != nil,
                  let parsed = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            self.load = parsed
        }
        self.id = UUID()
        self.date = date
        self.exercise = name
        self.reps = count
        self.unit = unit
    }
}

struct ManualJournal {
    let directory: URL

    static var local: Self {
        Self(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ManualTraining", isDirectory: true))
    }
    private var file: URL { directory.appendingPathComponent("sets.json") }

    // Codable bypasses the form initializer. Reject a corrupt or ambiguous
    // history without rewriting the file or picking a winner for repeated IDs.
    private func validate(_ rows: [ManualEntry]) throws {
        var ids = Set<UUID>()
        for row in rows {
            let amount = row.load.map { NSDecimalNumber(decimal: $0).stringValue } ?? ""
            guard ids.insert(row.id).inserted, row.date.timeIntervalSinceReferenceDate.isFinite,
                  let valid = ManualEntry(exercise: row.exercise, reps: String(row.reps),
                                          load: amount, unit: row.unit),
                  valid.exercise == row.exercise, valid.load == row.load else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
    }

    private func readLocked() throws -> [ManualEntry] {
        do {
            let rows = try JSONDecoder().decode([ManualEntry].self, from: Data(contentsOf: file))
            try validate(rows)
            return rows
        }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return [] }
    }

    struct Snapshot: Equatable {
        let entries: [ManualEntry]
        fileprivate let revision: UUID
    }

    private var marker: URL { directory.appendingPathComponent(".revision") }

    // A stable lock file, separate from the atomically replaced data. Keep it
    // across erasures so a second opener cannot lock another inode. Never wait
    // on the UI thread for a suspended process. Busy means reopen and retry.
    private func coordinated<T>(_ action: () throws -> T) throws -> T {
        var folder = directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        guard try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
        else { throw CocoaError(.fileWriteUnknown) }
        #endif
        let lock = folder.appendingPathComponent(".journal.lock")
        let descriptor = open(lock.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { _ = close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileWriteFileExists) }
        return try action()
    }

    private func rotate() throws -> UUID {
        let revision = UUID()
        try Data(revision.uuidString.utf8).write(to: marker, options: [.atomic, .completeFileProtection])
        return revision
    }

    private func revisionLocked() throws -> UUID {
        do {
            let data = try Data(contentsOf: marker)
            guard let revision = UUID(uuidString: String(decoding: data, as: UTF8.self)) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return revision
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try rotate()
        }
    }

    func read() throws -> [ManualEntry] { try coordinated { try readLocked() } }

    func snapshot() throws -> Snapshot {
        try coordinated { Snapshot(entries: try readLocked(), revision: try revisionLocked()) }
    }

    // The revision invalidates pre-erase views, even if the list was empty
    // before and after. Rotate first. An interrupted edit then costs a reload,
    // never a false success. No user content is stored in the marker or lock.
    @discardableResult
    func write(_ entries: [ManualEntry], replacing expected: Snapshot) throws -> Snapshot {
        try coordinated {
            guard try revisionLocked() == expected.revision, try readLocked() == expected.entries
            else { throw CocoaError(.fileWriteFileExists) }
            return try replaceLocked(entries)
        }
    }

    // Compatibility for legacy callers without a revision. An empty prior
    // only authorizes creation of a new journal, never reuse after deletion.
    func write(_ entries: [ManualEntry], replacing expected: [ManualEntry] = []) throws {
        try coordinated {
            guard try readLocked() == expected else { throw CocoaError(.fileWriteFileExists) }
            if expected.isEmpty {
                do {
                    _ = try Data(contentsOf: marker)
                    throw CocoaError(.fileWriteFileExists)
                } catch let error as CocoaError where error.code == .fileReadNoSuchFile { }
            }
            _ = try replaceLocked(entries)
        }
    }

    private func replaceLocked(_ entries: [ManualEntry]) throws -> Snapshot {
        try validate(entries)
        let revision = try rotate()
        if entries.isEmpty {
            try removeLocked()
        } else {
            try JSONEncoder().encode(entries).write(to: file, options: [.atomic, .completeFileProtection])
        }
        return Snapshot(entries: entries, revision: revision)
    }

    private func removeLocked() throws {
        do { try FileManager.default.removeItem(at: file) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return }
    }

    @discardableResult
    func erase() throws -> Snapshot {
        try coordinated { try replaceLocked([]) }
    }
}
