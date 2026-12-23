import Foundation

/// Never import or interpret these files. The two locations can differ
/// after an interrupted V8 upgrade. Preserve both, even malformed bytes.
nonisolated struct LegacyHealthArchive {
    let base: URL
    init(base: URL = URL.applicationSupportDirectory) { self.base = base }

    private var locations: [String] { ["Labs/labs.json", "labs.json"] }

    private func regularFile(_ name: String) throws -> URL? {
        let file = base.appendingPathComponent(name)
        do {
            if name.contains("/") {
                let parent = try file.deletingLastPathComponent().resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard parent.isDirectory == true, parent.isSymbolicLink != true else {
                    throw CocoaError(.fileReadNoPermission)
                }
            }
            let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true else {
                throw CocoaError(.fileReadNoPermission)
            }
            return file
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    func files() throws -> [String: Data] {
        var result: [String: Data] = [:]
        for name in locations {
            if let file = try regularFile(name) { result[name] = try Data(contentsOf: file) }
        }
        return result
    }

    /// Explicit user action only. Do not recursively erase an unknown folder.
    @discardableResult
    func eraseAll() -> Bool {
        var ok = true
        for name in locations {
            do { if let file = try regularFile(name) { try FileManager.default.removeItem(at: file) } }
            catch let error as CocoaError where error.code == .fileNoSuchFile { continue }
            catch { ok = false }
        }
        return ok
    }

    nonisolated struct Export: Codable {
        nonisolated struct PriorReading: Codable {
            let date: Date
            let hours: Double
        }
        let version: Int
        let originalFilesBase64: [String: Data]
        let earlierSleep: [PriorReading]
        let priorRestCredits: [Double]
        let originalStepGoals: [String: Int]
        let dailyTargets: [String: StepTarget]
    }

    /// Whether there is anything older to save or erase. Files that can't be
    /// read count, so the way to retry or erase them stays.
    static func isWorthShowing(files: [String: Data]?, sleep: Bool, stepGoals: Int, restCredits: Int) -> Bool {
        guard let files else { return true }
        return !files.isEmpty || sleep || stepGoals > 0 || restCredits > 0
    }

    @MainActor var isWorthShowing: Bool {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { return false }
        var sleep = false
        if case .items(let logs) = TrainingLog.store.read() { sleep = logs.contains { $0.sleep != nil } }
        return Self.isWorthShowing(files: try? files(), sleep: sleep,
                                   stepGoals: UserDefaults.standard.dictionary(forKey: StepLedger.legacyKey)?.count ?? 0,
                                   restCredits: UserDefaults.standard.array(forKey: TrainingLog.restDaysKey)?.count ?? 0)
    }

    /// No active dashboard, preview or HealthKit query opens this archive.
    @MainActor func snapshot() throws -> Data {
        guard ExternalAccess.featuresOn, !Motion.uiTesting else { throw CocoaError(.fileReadNoPermission) }
        let logs: [WorkoutLog]
        switch TrainingLog.store.read() {
        case .unreadable: throw CocoaError(.fileReadCorruptFile)
        case .missing: logs = []
        case .items(let stored): logs = stored
        }
        let defaults = UserDefaults.standard
        let readings = logs.compactMap { log in
            log.sleep.map { Export.PriorReading(date: log.date, hours: $0) }
        }
        let oldGoals = defaults.object(forKey: StepLedger.legacyKey)
        guard oldGoals == nil || oldGoals is [String: Int],
              let ledger = StepLedger.read(defaults, calendar: .current) else { throw CocoaError(.fileReadCorruptFile) }
        let credits = defaults.object(forKey: TrainingLog.restDaysKey)
        guard credits == nil || credits is [Double] else { throw CocoaError(.fileReadCorruptFile) }
        let export = try Export(version: 1, originalFilesBase64: files(), earlierSleep: readings,
                                priorRestCredits: credits as? [Double] ?? [],
                                originalStepGoals: oldGoals as? [String: Int] ?? [:], dailyTargets: ledger.days)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(export)
    }
}
