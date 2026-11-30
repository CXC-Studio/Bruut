import SwiftUI

/// One set in the logger.
struct SetEntry: Identifiable, Hashable {
    let id = UUID()
    var weight: Int
    var reps: Int
    let prevWeight: Int
    let prevReps: Int
    var done = false
    var isRecord = false
}

/// The workout in progress. Lives at the root so the tab bar accessory,
/// the logger and the Live Activity all read the same state.
@Observable
final class WorkoutSession {
    enum Field: Hashable { case weight, reps }

    let lifts: [Lift] = Mock.lifts
    var isActive = false
    var showsLogger = false
    var showsDone = false
    var startedAt: Date?
    var finishedAt: Date?

    var liftIndex = 0
    var sets: [String: [SetEntry]] = [:]
    var activeSet = 0
    var field: Field = .weight
    var buffer = ""

    var restEndsAt: Date?
    var restTotal = 150
    /// Set label shown for 2.5 s after rest ends ("Go: set 3").
    var goLabel: String?
    var newRecords: [String] = []

    private var restTask: Task<Void, Never>?
    private var goTask: Task<Void, Never>?

    var lift: Lift { lifts[liftIndex] }
    var currentSets: [SetEntry] { sets[lift.id] ?? [] }
    var setsDone: Int { sets.values.reduce(0) { $0 + $1.filter(\.done).count } }
    var setsTotal: Int { lifts.reduce(0) { $0 + $1.sets } }
    var isResting: Bool { (restEndsAt ?? .distantPast) > .now }
    var volume: Int { sets.values.flatMap { $0 }.filter(\.done).reduce(0) { $0 + $1.weight * $1.reps } }

    init() { reset() }

    func reset() {
        sets = Dictionary(uniqueKeysWithValues: lifts.map { lift in
            (lift.id, (0..<lift.sets).map { n in
                let p = lift.previous(n)
                return SetEntry(weight: lift.today, reps: lift.reps, prevWeight: p.0, prevReps: p.1)
            })
        })
        liftIndex = 0; activeSet = 0; field = .weight; buffer = ""
        restEndsAt = nil; goLabel = nil; newRecords = []
        startedAt = nil; finishedAt = nil
    }

    // MARK: Lifecycle

    func start() {
        if !isActive {
            reset()
            isActive = true
            startedAt = .now
            RestAlerts.shared.prepare()
        }
        showsLogger = true
    }

    func finish() {
        finishedAt = .now
        cancelRest()
        RestAlerts.shared.endActivity()
        showsLogger = false
        showsDone = true
    }

    func close() {
        isActive = false
        showsDone = false
        reset()
    }

    // MARK: Lifts

    func select(_ index: Int) {
        liftIndex = max(0, min(lifts.count - 1, index))
        activeSet = currentSets.firstIndex { !$0.done } ?? max(0, currentSets.count - 1)
        field = .weight
        buffer = ""
    }

    // MARK: Number pad

    func focus(_ set: Int, _ f: Field) {
        commitBuffer()
        activeSet = set
        field = f
    }

    func key(_ k: String) {
        switch k {
        case "⌫": buffer = String(buffer.dropLast())
        case "+5": nudge(field == .weight ? 5 : 1)
        case "−5": nudge(field == .weight ? -5 : -1)
        default:
            guard buffer.count < 4 else { return }
            buffer = (buffer == "0" ? "" : buffer) + k
        }
        if !buffer.isEmpty, let v = Int(buffer) { write(v) }
    }

    private func nudge(_ d: Int) {
        buffer = ""
        let s = currentSets[safe: activeSet]
        let v = (field == .weight ? s?.weight : s?.reps) ?? 0
        write(max(0, v + d))
    }

    private func write(_ v: Int) {
        guard var list = sets[lift.id], list.indices.contains(activeSet) else { return }
        if field == .weight { list[activeSet].weight = v } else { list[activeSet].reps = v }
        sets[lift.id] = list
    }

    private func commitBuffer() { buffer = "" }

    /// Copies last time's numbers into the set.
    func fillFromLast(_ n: Int) {
        guard var list = sets[lift.id], list.indices.contains(n) else { return }
        list[n].weight = list[n].prevWeight
        list[n].reps = list[n].prevReps
        sets[lift.id] = list
    }

    // MARK: Logging

    /// Ticks the set, flags a record, starts rest.
    @discardableResult
    func log(_ n: Int? = nil) -> Bool {
        let n = n ?? activeSet
        guard var list = sets[lift.id], list.indices.contains(n) else { return false }
        commitBuffer()
        list[n].done.toggle()
        var record = false
        if list[n].done {
            let e1 = Double(list[n].weight) * (1 + Double(list[n].reps) / 30)
            record = e1 > Double(lift.e1rm) || list[n].weight > lift.best
            list[n].isRecord = record
            if record, !newRecords.contains(lift.name) { newRecords.append(lift.name) }
        } else {
            list[n].isRecord = false
        }
        sets[lift.id] = list

        if list[n].done {
            if let next = list.firstIndex(where: { !$0.done }) {
                activeSet = next
                field = .weight
                startRest(label: "set \(next + 1)")
            } else if liftIndex < lifts.count - 1 {
                startRest(label: lifts[liftIndex + 1].name)
                liftIndex += 1
                activeSet = 0
            } else {
                cancelRest()
            }
        }
        return record
    }

    // MARK: Rest

    func startRest(label: String) {
        restTotal = lift.restSeconds
        restEndsAt = .now.addingTimeInterval(TimeInterval(restTotal))
        goLabel = nil
        scheduleRestEnd(label: label)
    }

    func adjustRest(_ seconds: Int) {
        guard let end = restEndsAt else { return }
        let newEnd = max(Date.now.addingTimeInterval(1), end.addingTimeInterval(TimeInterval(seconds)))
        restTotal = max(1, restTotal + seconds)
        restEndsAt = newEnd
        scheduleRestEnd(label: pendingLabel)
    }

    func skipRest() {
        cancelRest()
        showGo(pendingLabel)
    }

    private var pendingLabel = ""

    private func scheduleRestEnd(label: String) {
        pendingLabel = label
        restTask?.cancel()
        guard let end = restEndsAt else { return }
        RestAlerts.shared.restStarted(lift: lift.name, next: label, ends: end, total: restTotal, workoutStart: startedAt ?? .now)
        restTask = Task { [weak self] in
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, let self else { return }
            self.restEndsAt = nil
            // Woken late after the app was away: the alarm already rang.
            if Date.now.timeIntervalSince(end) < 2 { RestAlerts.shared.restEndedInForeground() }
            self.showGo(label)
        }
    }

    private func cancelRest() {
        restTask?.cancel()
        restEndsAt = nil
        RestAlerts.shared.restCancelled(workoutStart: startedAt ?? .now, lift: lift.name)
    }

    private func showGo(_ label: String) {
        goLabel = "Go: \(label)"
        goTask?.cancel()
        goTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.goLabel = nil
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
