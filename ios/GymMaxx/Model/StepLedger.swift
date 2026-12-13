import Foundation

/// The goal on a civil day, independent of ever receiving a step sample.
/// Nil kind means the numeric goal is all that survived from an old version.
nonisolated struct StepTarget: Codable, Hashable, Sendable {
    let goal: Int
    var kind: StepDayKind?
    var saved = false
    // An explicit choice belongs only to this civil day's entry.
    var personalGoal: Int? = nil
    var excused: Bool { saved || kind == .save || kind == .sick }
    var effectiveKind: StepDayKind {
        if kind == .sick { return .sick }
        return saved ? .save : (kind ?? .normal)
    }
}

/// V8 stored a UTC date string for the instant of local midnight. Import
/// with the upgrade zone once. The original zone cannot be recovered.
/// New dates are local Gregorian labels, stable across later travel.
nonisolated struct StepLedger: Codable, Equatable {
    static let legacyKey = "stepGoalLog"
    static let key = "stepTargetsV2"
    var version = 2
    var days: [String: StepTarget] = [:]
    var importZone: String?

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = calendar.timeZone
        let fields = civil.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", fields.year ?? 0, fields.month ?? 0, fields.day ?? 0)
    }

    private static func legacyDay(_ raw: String, calendar: Calendar) -> String? {
        let format = Date.ISO8601FormatStyle().year().month().day()
        guard let stamp = try? format.parse(raw), format.format(stamp) == raw else { return nil }
        // Try the same label, then the next local day east of UTC. Check
        // the actual midnight rather than today's offset (DST can differ).
        for offset in [0.0, 86_400.0] {
            var civil = Calendar(identifier: .gregorian)
            civil.timeZone = calendar.timeZone
            var utc = civil
            utc.timeZone = .gmt
            var fields = utc.dateComponents([.year, .month, .day], from: stamp.addingTimeInterval(offset))
            fields.hour = 12
            if let noon = civil.date(from: fields), format.format(civil.startOfDay(for: noon)) == raw {
                return dayKey(noon, calendar: civil)
            }
        }
        return nil
    }

    static func read(_ defaults: UserDefaults, calendar: Calendar) -> Self? {
        if let stored = defaults.object(forKey: key) {
            guard let raw = stored as? Data,
                  let ledger = try? JSONDecoder().decode(Self.self, from: raw),
                  ledger.version == 2, ledger.days.values.allSatisfy({ (0...20_000).contains($0.goal) })
            else { return nil }
            return ledger
        }
        var ledger = StepLedger()
        guard let old = defaults.object(forKey: legacyKey) else { return ledger }
        guard let entries = old as? [String: Int] else { return nil }
        ledger.importZone = calendar.timeZone.identifier
        for (raw, goal) in entries {
            guard let day = legacyDay(raw, calendar: calendar), (0...20_000).contains(goal),
                  ledger.days[day] == nil else { return nil }
            ledger.days[day] = StepTarget(goal: goal, kind: goal == 0 ? .sick : nil)
        }
        return ledger
    }

    /// A future or damaged copy is never silently replaced. Keep V8's
    /// original dictionary untouched for owner export and rollback.
    @discardableResult
    static func write(_ target: StepTarget, date: Date, calendar: Calendar, defaults: UserDefaults) -> Self? {
        let before = defaults.data(forKey: key)
        guard (0...20_000).contains(target.goal), target.kind != .lowSleep,
              var ledger = read(defaults, calendar: calendar) else { return nil }
        let day = dayKey(date, calendar: calendar)
        if before != nil && ledger.days[day] == target { return ledger }
        ledger.days[day] = target
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let bytes = try? encoder.encode(ledger), defaults.data(forKey: key) == before,
              before != nil || defaults.object(forKey: key) == nil else { return nil }
        defaults.set(bytes, forKey: key)
        return defaults.data(forKey: key) == bytes ? ledger : nil
    }

    func savesLeft(on date: Date, calendar: Calendar) -> Int {
        let month = Self.dayKey(date, calendar: calendar).prefix(7)
        return max(0, 2 - days.filter {
            $0.key.hasPrefix(month) && ($0.value.saved || $0.value.kind == .save)
        }.count)
    }
}

/// Historical days keep their recorded target. Only the current goal is
/// re-evaluated after a correction. Drops and warmups aren't working rows.
enum StepLegWork {
    static func latest(logs: [WorkoutLog], rows: [LoggedSet], legacy: Date?, now: Date) -> Date? {
        let recent = TrainingLog.verifiedVisits(logs, now: now).filter {
            StepAdjustment.active(finish: $0.finished ?? $0.date, at: now)
        }
        guard !recent.isEmpty else { return nil }
        let dates = Set(recent.map(\.date))
        let byStart = Dictionary(grouping: rows.filter {
            dates.contains($0.date) && $0.dropOf == nil && ($0.reps > 0 || ($0.repsRight ?? 0) > 0)
        }, by: \.date)
        return recent.compactMap { log -> Date? in
            let finish = log.finished ?? log.date
            guard let work = byStart[log.date], work.count >= 6 else { return nil }
            if let intended = log.stepLegRows {
                let retained = Set(work.compactMap(\.rowID))
                guard retained.intersection(intended).count >= 6 else { return nil }
            } else {
                // A V8 marker alone can survive deleting a session. Require
                // the matching receipt and six surviving primary leg rows.
                guard let legacy, legacy <= now, abs(legacy.timeIntervalSince(finish)) < 120 else { return nil }
                let legs = work.filter { row in
                    let name = row.lift.hasSuffix(", volume") ? String(row.lift.dropLast(8)) : row.lift
                    guard let exercise = ExerciseLibrary.named(name),
                          row.exerciseID == nil || exercise.id == row.exerciseID else { return false }
                    return ["quads", "glutes", "hamstrings"].contains(exercise.muscle.lowercased())
                }
                guard Set(legs.compactMap(\.rowID)).count >= 6 else { return nil }
            }
            return finish
        }.max()
    }
}
