import Foundation

/// Only hide rows if replacing them with one row actually saves space.
nonisolated enum TrainLayout {
    static func visible(total: Int, available: CGFloat, pitch: CGFloat) -> Int {
        guard total > 2, pitch > 0, available < CGFloat(total) * pitch else { return total }
        return max(1, Int(max(0, available) / pitch) - 1)
    }

    static func summary(_ names: [String], fits: (String) -> Bool) -> String {
        var best = ""
        for count in 1...max(1, names.count) where count <= names.count {
            let remaining = names.count - count
            let trial = names.prefix(count).joined(separator: " · ") + (remaining > 0 ? " and \(remaining) more" : "")
            if fits(trial) { best = trial }
        }
        return best.isEmpty && !names.isEmpty ? "Show all" : best
    }

    /// Prefer the least recently practised of the last four weeks.
    /// First in saved order wins a tie, including never-trained routines.
    static func suggestion(lastDates: [Date?], since cutoff: Date) -> Int? {
        let recent = lastDates.indices.filter { (lastDates[$0] ?? .distantPast) >= cutoff }
        return (recent.isEmpty ? Array(lastDates.indices) : recent).min {
            (lastDates[$0] ?? .distantPast) < (lastDates[$1] ?? .distantPast)
        }
    }

    static func normalized(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func fits(_ name: String, measure: (String) -> Bool) -> Bool {
        var line = ""
        var lines = 1
        for word in name.split(separator: " ") {
            let trial = line.isEmpty ? String(word) : line + " " + word
            if measure(trial) { line = trial }
            else {
                lines += 1
                guard lines <= 3, measure(String(word)) else { return false }
                line = String(word)
            }
        }
        return true
    }
}

extension TrainLayout {
    /// Inverse of RepStyle.rungs. Multiple integer steps can produce the
    /// same number of sessions. Offer only achievable counts.
    nonisolated static func jumpSteps(low: Int, high: Int) -> [Int] {
        guard (1...100).contains(low), (1...100).contains(high), high > low else { return [] }
        let span = high - low
        var seen = Set<Int>()
        return (1...span).filter { seen.insert((span + $0 - 1) / $0).inserted }.reversed()
    }
}

/// Stored names are mutable and reusable. Only legacy rows without a UUID
/// and the UI fixture builder (which generates fresh UUIDs) use names.
nonisolated struct RoutineReference: Hashable, Sendable {
    let id: UUID?
    let name: String

    func uniqueIndex(in rows: [RoutineReference], fixtures: Bool = false) -> Int? {
        let matches = rows.indices.filter { i in
            if fixtures { return rows[i].name == name }
            if let id { return rows[i].id == id }
            return rows[i].id == nil && rows[i].name == name
        }
        return matches.count == 1 ? matches.first : nil
    }
}

extension RoutineReference {
    static func title(_ typed: String, generated: @autoclosure () -> String) -> String {
        let name = TrainLayout.normalized(typed)
        return name.isEmpty ? TrainLayout.normalized(generated()) : name
    }

    static func conflicts(_ title: String, with other: String) -> Bool {
        TrainLayout.normalized(title).caseInsensitiveCompare(TrainLayout.normalized(other)) == .orderedSame
    }

    /// Existing builds derived a slot's identity from its original position.
    /// Retain that identity across moves. New slots get a separate UUID.
    nonisolated static func slotIDs(scope: UUID, stored: [String]) -> [String] {
        let prefix = "routine-\(scope.uuidString)-"
        guard Set(stored).count == stored.count, stored.allSatisfy({ value in
            guard value.hasPrefix(prefix) else { return false }
            let suffix = String(value.dropFirst(prefix.count))
            return UUID(uuidString: suffix) != nil || (Int(suffix).map { $0 >= 0 && String($0) == suffix } ?? false)
        }) else { return stored.indices.map { prefix + String($0) } }
        return stored
    }
}
