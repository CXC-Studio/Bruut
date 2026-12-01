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
    /// When each lift's first set was logged, for the live checklist.
    var liftStarts: [String: Date] = [:]
    /// Pause stops the workout clock; time paused is left out of the total.
    var pausedAt: Date?
    var pausedTotal: TimeInterval = 0
    /// Who you're lifting with tonight (Train together), by handle.
    var crew: [GymFriend] = GymFriend.sample.filter(\.joined)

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

    /// Supersets: the first lift's id maps to the second's. One set of
    /// each back to back, then rest once for the pair.
    /// Today's readiness from sleep and HRV, 0 to 100.
    var readiness = Mock.readiness
    /// Match, Beat or Adapt per lift, remembered.
    var picks: [String: Suggestion] = [:]

    var pairs: [String: String] = ["lateral": "push"]
    var pairRest: [String: Int] = ["lateral": 90]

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
        liftStarts = [:]; pausedAt = nil; pausedTotal = 0
    }

    // MARK: Clock and pause

    var isPaused: Bool { pausedAt != nil }

    /// The start time the clock counts from, moved later by any pauses.
    var clockStart: Date? { startedAt.map { $0.addingTimeInterval(pausedTotal) } }

    /// Seconds trained so far, pauses left out.
    func elapsed(at now: Date = .now) -> TimeInterval {
        guard let start = clockStart else { return 0 }
        return max(0, (pausedAt ?? now).timeIntervalSince(start))
    }

    func togglePause() {
        if let p = pausedAt {
            pausedTotal += Date.now.timeIntervalSince(p)
            pausedAt = nil
        } else {
            pausedAt = .now
        }
    }

    /// Minutes left at about 2.5 min a set, rest included.
    var minutesLeft: Int { Int((Double(setsTotal - setsDone) * 2.5).rounded()) }

    /// Where a lift started, as time into the workout.
    func startOffset(of id: String) -> String? {
        guard let t = liftStarts[id], let start = clockStart else { return nil }
        return max(0, t.timeIntervalSince(start)).clock
    }

    func isLiftDone(_ id: String) -> Bool { !(sets[id] ?? []).contains { !$0.done } }

    // MARK: Match, beat or adapt

    var liftStarted: Bool { currentSets.contains(where: \.done) }

    /// Last time's top set for a lift.
    func last(_ lift: Lift) -> (weight: Int, reps: Int) {
        let p = lift.previous(0)
        return (p.0, p.1)
    }

    func suggestion(_ s: Suggestion, for lift: Lift) -> (weight: Int, reps: Int) {
        let l = last(lift)
        let step = 5
        switch s {
        case .match: return l
        case .beat: return (l.weight + step, l.reps)
        case .adapt:
            if readiness >= 75 { return (l.weight + step, l.reps) }
            if readiness >= 60 { return l }
            let w = (Double(l.weight) * 0.95 / 5).rounded() * 5
            return (Int(w), l.reps)
        }
    }

    /// One line on why Adapt picked what it did.
    var adaptWhy: String {
        let a = suggestion(.adapt, for: lift)
        if readiness >= 75 { return "Readiness \(readiness). Adapt matches Beat today." }
        if readiness >= 60 { return "Readiness \(readiness). Same as last time today." }
        return CoachVoice.current.shortSleep(a.weight)
    }

    func pick(_ s: Suggestion) {
        picks[lift.id] = s
        let v = suggestion(s, for: lift)
        guard var list = sets[lift.id] else { return }
        for i in list.indices where !list[i].done {
            list[i].weight = v.weight
            list[i].reps = v.reps
        }
        sets[lift.id] = list
        buffer = ""
    }

    /// Weight of the set being entered.
    var activeWeight: Int { currentSets[safe: activeSet]?.weight ?? lift.today }

    // MARK: Supersets

    /// The lift paired with this one, and whether this one goes first (A1).
    func partner(of id: String) -> (other: String, isFirst: Bool)? {
        if let second = pairs[id] { return (second, true) }
        if let first = pairs.first(where: { $0.value == id })?.key { return (first, false) }
        return nil
    }

    var inSuperset: Bool { partner(of: lift.id) != nil }

    /// The A1 lift of the current superset.
    var supersetFirst: String? {
        guard let p = partner(of: lift.id) else { return nil }
        return p.isFirst ? lift.id : p.other
    }

    /// Round of the current superset, counted from A1's next open set.
    var supersetRound: (now: Int, of: Int)? {
        guard let first = supersetFirst, let second = pairs[first] else { return nil }
        let a = sets[first] ?? [], b = sets[second] ?? []
        let total = max(a.count, b.count)
        let open = min(a.firstIndex { !$0.done } ?? a.count, b.firstIndex { !$0.done } ?? b.count)
        return (min(open + 1, total), total)
    }

    func restAfter(_ id: String) -> Int {
        if let p = partner(of: id) { return pairRest[p.isFirst ? id : p.other] ?? 90 }
        return lifts.first { $0.id == id }?.restSeconds ?? 150
    }

    func makeSuperset(_ a: String, with b: String, rest: Int) {
        breakSuperset(a); breakSuperset(b)
        let ia = lifts.firstIndex { $0.id == a } ?? 0, ib = lifts.firstIndex { $0.id == b } ?? 0
        let (first, second) = ia <= ib ? (a, b) : (b, a)
        pairs[first] = second
        pairRest[first] = max(15, rest)
    }

    func breakSuperset(_ id: String) {
        guard let p = partner(of: id) else { return }
        let first = p.isFirst ? id : p.other
        pairs[first] = nil
        pairRest[first] = nil
    }

    /// The first lift after the current one (and its partner) with sets left.
    private func nextOpenLift() -> Int? {
        var group = [liftIndex]
        if let p = partner(of: lift.id), let i = lifts.firstIndex(where: { $0.id == p.other }) { group.append(i) }
        let after = (group.max() ?? liftIndex) + 1
        let open: (Int) -> Bool = { i in (self.sets[self.lifts[i].id] ?? []).contains { !$0.done } }
        if after < lifts.count, let i = (after..<lifts.count).first(where: open) { return i }
        return lifts.indices.first(where: open)
    }

    private func index(of id: String) -> Int? { lifts.firstIndex { $0.id == id } }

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
        if pausedAt != nil { togglePause() }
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

        guard list[n].done else { return record }
        if liftStarts[lift.id] == nil { liftStarts[lift.id] = .now }

        if let p = partner(of: lift.id), let other = index(of: p.other) {
            let otherSets = sets[p.other] ?? []
            if p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A1 logged: straight to A2, same round, no rest.
                liftIndex = other
                activeSet = next
                field = .weight
                showGo("A2 · \(lifts[other].name)")
                return record
            }
            if !p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A2 logged: rest once for the pair, then A1 next round.
                startRest(label: "A1 · round \(next + 1)", seconds: pairRest[p.other] ?? 90)
                liftIndex = other
                activeSet = next
                field = .weight
                return record
            }
        }

        if let next = list.firstIndex(where: { !$0.done }) {
            activeSet = next
            field = .weight
            startRest(label: "set \(next + 1)", seconds: restAfter(lift.id))
        } else if let nextLift = nextOpenLift() {
            startRest(label: lifts[nextLift].name, seconds: restAfter(lift.id))
            liftIndex = nextLift
            activeSet = (sets[lifts[nextLift].id] ?? []).firstIndex { !$0.done } ?? 0
            field = .weight
        } else {
            cancelRest()
        }
        return record
    }

    // MARK: Rest

    func startRest(label: String, seconds: Int? = nil) {
        restTotal = seconds ?? restAfter(lift.id)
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
