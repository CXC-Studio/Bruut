import SwiftUI

/// One set in the logger. Codable so the workout in progress can be saved.
nonisolated struct SetEntry: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var weight: Int
    var reps: Int
    let prevWeight: Int
    let prevReps: Int
    var done = false
    var isRecord = false
    /// One-side lifts: reps on the right. `reps` holds the left.
    var repsRight: Int? = nil
    var prevRight: Int? = nil
    /// Optional effort rating, 6 to 10 in half steps.
    var rpe: Double? = nil
}

/// The workout in progress. Lives at the root so the tab bar accessory,
/// the logger and the Live Activity all read the same state.
@Observable
final class WorkoutSession {
    enum Field: Hashable { case weight, reps, repsRight }

    var lifts: [Lift] = Mock.lifts
    var isActive = false
    var showsLogger = false
    var showsDone = false
    /// The Monday recap, opened from Home or its notification.
    var showsRecap = false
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
    /// Each lift's best so far today, by lift id: history's (or the demo's),
    /// raised by every set ticked, so only a better set is a record again.
    var bests: [String: LiftBest] = [:]
    /// The set that just beat a best, shown as the gold moment.
    var recordMoment: RecordMoment?

    /// Supersets: the first lift's id maps to the second's. One set of
    /// each back to back, then rest once for the pair.
    /// Today's readiness from sleep and HRV, 0 to 100.
    var readiness = Mock.readiness
    /// Match, Beat or Adapt per lift, remembered.
    var picks: [String: Suggestion] = [:]

    /// Warm-ups ticked, by lift. They never count toward volume or records.
    var warmupsDone: [String: Set<Int>] = [:]
    /// Warm-ups hidden for a lift.
    var warmupsHidden: Set<String> = []
    /// The set an effort rating is waiting on, and what it changed.
    var ratingFor: (lift: String, set: Int)?
    var ratingNote: String?

    var pairs: [String: String] = ["lateral": "push"]
    var pairRest: [String: Int] = ["lateral": 90]

    private var restTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?
    private var goTask: Task<Void, Never>?
    /// The set just ticked, for Undo, as (lift position, set). Clears after
    /// a few seconds or on the next tick.
    var undoable: (lift: Int, set: Int)?
    private var undoTask: Task<Void, Never>?
    /// Settings: rest starts by itself when a set is logged.
    static let autoRestKey = "autoRest"
    var autoRest: Bool { UserDefaults.standard.object(forKey: Self.autoRestKey) as? Bool ?? true }
    /// Auto-start is off and a set was just logged: the strip offers Start.
    var restPending = false

    var lift: Lift { lifts[liftIndex] }
    var currentSets: [SetEntry] { sets[lift.id] ?? [] }
    var setsDone: Int { sets.values.reduce(0) { $0 + $1.filter(\.done).count } }
    var setsTotal: Int { lifts.reduce(0) { $0 + $1.sets } }
    var isResting: Bool { (restEndsAt ?? .distantPast) > .now }
    /// Counts both hands for a dumbbell pair, and body weight for bodyweight lifts.
    var volume: Int {
        lifts.reduce(0) { total, lift in
            total + (sets[lift.id] ?? []).filter(\.done).reduce(0) { $0 + lift.volume(of: $1) }
        }
    }

    /// The field a set starts on: weight, or reps for plain bodyweight.
    var firstField: Field { lift.equipment.hasWeight ? .weight : .reps }
    /// What one tap of the +/− key moves.
    var weightStep: Int { Loading.step(lift.equipment) }

    init() {
        reset()
        restoreSaved()
    }

    func reset() {
        // Last time, best and est. max from this phone's history, where a lift has any.
        lifts = lifts.map { LiftHistory.apply($0) }
        sets = Dictionary(uniqueKeysWithValues: lifts.map { lift in (lift.id, Self.entries(for: lift)) })
        liftIndex = 0; activeSet = 0; buffer = ""; field = firstField
        restEndsAt = nil; goLabel = nil; newRecords = []; bests = [:]; recordMoment = nil; undoable = nil; restPending = false
        startedAt = nil; finishedAt = nil
        liftStarts = [:]; pausedAt = nil; pausedTotal = 0
        warmupsDone = [:]; warmupsHidden = []; ratingFor = nil; ratingNote = nil
    }

    /// A lift's sets for today, each with last time's numbers beside it.
    private static func entries(for lift: Lift) -> [SetEntry] {
        let last = lift.unilateral ? LiftHistory.lastWorkout(for: lift.name) : []
        return (0..<lift.sets).map { n in
            let p = lift.previous(n)
            let right = last.isEmpty ? p.1 : (last[min(n, last.count - 1)].repsRight ?? p.1)
            return SetEntry(weight: lift.today, reps: lift.reps, prevWeight: p.0, prevReps: p.1,
                            repsRight: lift.unilateral ? lift.reps : nil, prevRight: lift.unilateral ? right : nil)
        }
    }

    // MARK: Warm-ups and effort

    /// Warm-ups for a lift, built for the plates you own.
    func warmups(for lift: Lift) -> [SmartSets.Warmup] {
        guard UserDefaults.standard.object(forKey: "warmupsOn") as? Bool ?? true else { return [] }
        let kind: SmartSets.LiftKind
        switch lift.equipment {
        case .barbell: kind = lift.name.contains("Deadlift") && !lift.name.contains("Romanian") ? .floorPull : .rackBarbell
        case .dumbbell, .machine, .kettlebell: kind = .dumbbellOrMachine
        default: kind = .isolation
        }
        return SmartSets.warmups(working: lift.today, reps: lift.reps, kind: kind, bar: Loading.bar, plates: Loading.plates, step: weightStep)
    }

    func toggleWarmup(_ i: Int) {
        var done = warmupsDone[lift.id] ?? []
        if done.contains(i) { done.remove(i) } else { done.insert(i); Feel.warmupDone() }
        warmupsDone[lift.id] = done
        saveSoon()
    }

    /// One tap after a set. Adapt moves the next set about 2.5% per point
    /// off the target, capped at 5%. Skipping it changes nothing.
    func rate(_ rpe: Double) {
        guard let r = ratingFor, var list = sets[r.lift], list.indices.contains(r.set) else { return }
        Feel.selection()
        list[r.set].rpe = rpe
        let liftNow = lifts.first { $0.id == r.lift }
        if let liftNow, liftNow.equipment.hasWeight, let next = list.indices.first(where: { $0 > r.set && !list[$0].done }) {
            let before = list[next].weight
            let after = SmartSets.nextWeight(after: list[r.set].weight, rpe: rpe, step: Loading.step(liftNow.equipment))
            if after != before {
                list[next].weight = after
                let diff = after - before
                ratingNote = "Set \(next + 1) from Adapt: \(after). " + (diff > 0 ? "Easier than the target, so \(diff) lb more." : "Harder than the target, so \(-diff) lb less.")
            } else {
                ratingNote = "Right on target. Set \(next + 1) stays at \(after)."
            }
        } else {
            ratingNote = nil
        }
        sets[r.lift] = list
        ratingFor = nil
        saveSoon()
    }

    /// Starts a workout a program built, with each set's weight and reps.
    func start(program plan: [(lift: Lift, sets: [(weight: Int, reps: Int)])]) {
        guard !isActive else { showsLogger = true; return }
        lifts = plan.map(\.lift)
        reset()
        for item in plan {
            guard var list = sets[item.lift.id] else { continue }
            for (i, s) in item.sets.enumerated() where list.indices.contains(i) {
                list[i].weight = s.weight
                list[i].reps = s.reps
            }
            sets[item.lift.id] = list
        }
        // Not start(): that resets the sets and would wipe the program's weights.
        isActive = true
        startedAt = .now
        fromProgram = true
        RestAlerts.shared.prepare()
        showsLogger = true
        saveSoon()
    }

    /// The workout came from the program, so finishing moves it to the next day.
    var fromProgram = false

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
        saveSoon()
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
        let e = lift.equipment
        // Bodyweight: beat it with a rep. Assisted: beat it with less help.
        if e == .bodyweight {
            switch s {
            case .match: return l
            case .beat: return (0, l.reps + 1)
            case .adapt: return readiness >= 75 ? (0, l.reps + 1) : readiness >= 60 ? l : (0, max(1, l.reps - 2))
            }
        }
        let up = e == .assisted ? Loading.nudge(l.weight, up: false, e) : Loading.nudge(l.weight, up: true, e)
        let down = e == .assisted ? Loading.nudge(l.weight, up: true, e) : Loading.nudge(l.weight, up: false, e)
        switch s {
        case .match: return l
        case .beat: return (up, l.reps)
        case .adapt:
            if readiness >= 75 { return (up, l.reps) }
            if readiness >= 60 { return l }
            if e == .barbell {
                let w = (Double(l.weight) * 0.95 / 5).rounded() * 5
                return (Int(w), l.reps)
            }
            return (down, l.reps)
        }
    }

    /// What a set of this lift has to beat right now.
    func best(for lift: Lift) -> LiftBest { bests[lift.id] ?? LiftHistory.seed(lift) }

    /// A set came off (unticked or undone): the lift's best for today goes
    /// back to history plus the sets still ticked, and the lift leaves the
    /// records list when none of its sets holds one.
    private func recountBest(_ id: String) {
        guard let lift = lifts.first(where: { $0.id == id }) else { return }
        let list = sets[id] ?? []
        var b = LiftHistory.seed(lift)
        for s in list where s.done { b = LiftHistory.raised(b, by: s, lift: lift) }
        bests[id] = b
        if !list.contains(where: { $0.isRecord }) { newRecords.removeAll { $0 == lift.name } }
    }

    /// Adds a lift from the library to today's workout and opens it.
    func addLift(_ e: Exercise) {
        let lift = LiftHistory.apply(Lift.fresh(e))
        lifts.append(lift)
        sets[lift.id] = Self.entries(for: lift)
        select(lifts.count - 1)
        saveSoon()
    }

    /// One line on why Adapt picked what it did.
    var adaptWhy: String {
        let a = suggestion(.adapt, for: lift)
        if readiness >= 75 { return "Readiness \(readiness). Adapt matches Beat today." }
        if readiness >= 60 { return "Readiness \(readiness). Same as last time today." }
        if !lift.equipment.hasWeight { return "Readiness \(readiness). \(a.reps) reps today." }
        return CoachVoice.current.shortSleep(a.weight)
    }

    func pick(_ s: Suggestion) {
        if picks[lift.id] != s { Feel.selection() }
        picks[lift.id] = s
        let v = suggestion(s, for: lift)
        guard var list = sets[lift.id] else { return }
        for i in list.indices where !list[i].done {
            list[i].weight = v.weight
            list[i].reps = v.reps
            if lift.unilateral { list[i].repsRight = v.reps }
        }
        sets[lift.id] = list
        buffer = ""
        saveSoon()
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
        // Big lifts use the rest you set in Settings; the rest keep their own.
        let main = UserDefaults.standard.object(forKey: "restMain") as? Int ?? 150
        guard let lift = lifts.first(where: { $0.id == id }) else { return main }
        return lift.restSeconds == 150 ? main : lift.restSeconds
    }

    func makeSuperset(_ a: String, with b: String, rest: Int) {
        breakSuperset(a); breakSuperset(b)
        let ia = lifts.firstIndex { $0.id == a } ?? 0, ib = lifts.firstIndex { $0.id == b } ?? 0
        let (first, second) = ia <= ib ? (a, b) : (b, a)
        pairs[first] = second
        pairRest[first] = max(15, rest)
        saveSoon()
    }

    func breakSuperset(_ id: String) {
        guard let p = partner(of: id) else { return }
        let first = p.isFirst ? id : p.other
        pairs[first] = nil
        pairRest[first] = nil
        saveSoon()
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
            saveSoon()
        }
        showsLogger = true
    }

    /// Whether the finished workout reached Apple Health.
    var healthSave: WorkoutSaver.Status = .waiting

    /// Set when this workout hit the week's target: the streak it made.
    var lockedWeek: Int?

    func finish() {
        if pausedAt != nil { togglePause() }
        if fromProgram { ProgramState.advance(); fromProgram = false }
        finishedAt = .now
        let before = TrainingLog.summary().current
        let top = lifts.compactMap { lift -> (Lift, SetEntry)? in
            guard newRecords.contains(lift.name), let s = (sets[lift.id] ?? []).filter(\.isRecord).max(by: { $0.weight < $1.weight }) else { return nil }
            return (lift, s)
        }.first
        TrainingLog.add(WorkoutLog(date: .now, volume: volume, records: newRecords,
                                   sleep: Recovery.shared.nights.last?.sleep,
                                   topSet: top.map { "\($0.0.name) \($0.1.weight) × \($0.1.reps)" }))
        // Every ticked set, for next time's Last, suggestions and records.
        let stamp = finishedAt ?? .now
        var logged: [LoggedSet] = []
        for lift in lifts {
            for (i, s) in (sets[lift.id] ?? []).enumerated() where s.done {
                logged.append(LoggedSet(lift: lift.name, date: stamp, position: i, weight: s.weight, reps: s.reps,
                                        repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord))
            }
        }
        LiftHistory.add(logged)
        // It's in the log now: nothing left to pick back up.
        discardSaved()
        // Heavy legs today: tomorrow's step goal bends down and still counts.
        let legSets = lifts.filter { ["quads", "hamstrings", "glutes"].contains($0.primary.lowercased()) }
            .reduce(0) { $0 + (sets[$1.id] ?? []).filter(\.done).count }
        if legSets >= 6 { UserDefaults.standard.set(Date.now, forKey: StepsStore.heavyLegsKey) }
        let after = TrainingLog.summary()
        if let b = before, let c = after.current, b.sessions < b.target, c.sessions >= c.target {
            lockedWeek = after.streak
        } else {
            lockedWeek = nil
        }
        Task { await NotificationPlanner.scheduleComeback(lastWorkout: .now) }
        UserDefaults.standard.set(true, forKey: "firstWorkoutDone")
        saveToHealth()
        cancelRest()
        RestAlerts.shared.endActivity()
        showsLogger = false
        showsDone = true
    }

    func saveToHealth() {
        healthSave = .waiting
        let start = startedAt ?? .now, end = finishedAt ?? .now
        Task { healthSave = await WorkoutSaver.save(start: start, end: end) }
    }

    /// The workout as plain text, for when it couldn't be saved anywhere else.
    var summaryText: String {
        var out = ["\(Mock.workoutName), \((finishedAt ?? .now).formatted(date: .abbreviated, time: .shortened))"]
        for lift in lifts {
            let done = (sets[lift.id] ?? []).filter(\.done)
            guard !done.isEmpty else { continue }
            out.append("\(lift.name): " + done.map { "\($0.weight)×\($0.reps)" }.joined(separator: ", "))
        }
        return out.joined(separator: "\n")
    }

    func close() {
        isActive = false
        showsDone = false
        discardSaved()
        lifts = Mock.lifts
        reset()
    }

    // MARK: Saved in progress

    private var saveTask: Task<Void, Never>?

    /// Saves the workout in progress a moment from now, so a run of key taps
    /// writes once. Leaving the app saves straight away with saveNow().
    func saveSoon() {
        guard isActive, finishedAt == nil, !Motion.uiTesting else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// Writes the workout in progress now: the app is going to the
    /// background or the app switcher, where iOS may end it.
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard isActive, finishedAt == nil, !Motion.uiTesting else { return }
        SavedWorkout.save(snapshot)
    }

    private func discardSaved() {
        saveTask?.cancel()
        saveTask = nil
        SavedWorkout.delete()
    }

    private var snapshot: WorkoutSnapshot {
        WorkoutSnapshot(lifts: lifts.map { $0.saved }, sets: sets, liftIndex: liftIndex, activeSet: activeSet,
                        startedAt: startedAt, liftStarts: liftStarts, pausedAt: pausedAt, pausedTotal: pausedTotal,
                        restEndsAt: restEndsAt, restTotal: restTotal, restLabel: pendingLabel, restPending: restPending,
                        newRecords: newRecords, bests: bests, picks: picks.mapValues { $0.rawValue },
                        warmupsDone: warmupsDone, warmupsHidden: warmupsHidden, pairs: pairs, pairRest: pairRest,
                        fromProgram: fromProgram)
    }

    /// Launch: picks up a workout iOS ended while it was under way, sets,
    /// clock, rest and all, on the Live Activity it already had.
    private func restoreSaved() {
        guard !Motion.uiTesting else { return }
        guard UserDefaults.standard.bool(forKey: "onboarded"), let s = SavedWorkout.load(), !s.lifts.isEmpty else {
            SavedWorkout.delete()
            // Nothing to pick up, so a rest timer an earlier launch left on
            // the Lock Screen has no workout behind it.
            RestAlerts.shared.reattach(workoutStart: nil)
            return
        }
        lifts = s.lifts.map { Lift(saved: $0) }
        sets = s.sets
        liftIndex = min(max(0, s.liftIndex), lifts.count - 1)
        activeSet = min(max(0, s.activeSet), max(0, currentSets.count - 1))
        field = firstField
        buffer = ""
        let start = s.startedAt ?? .now
        startedAt = start
        liftStarts = s.liftStarts
        pausedAt = s.pausedAt
        pausedTotal = s.pausedTotal
        restTotal = s.restTotal
        pendingLabel = s.restLabel
        restPending = s.restPending
        newRecords = s.newRecords
        bests = s.bests
        picks = s.picks.compactMapValues { Suggestion(rawValue: $0) }
        warmupsDone = s.warmupsDone
        warmupsHidden = s.warmupsHidden
        pairs = s.pairs
        pairRest = s.pairRest
        fromProgram = s.fromProgram
        isActive = true
        RestAlerts.shared.reattach(workoutStart: start)
        if let end = s.restEndsAt, end > .now {
            restEndsAt = end
            scheduleRestEnd(label: s.restLabel)
        } else if s.restEndsAt != nil {
            // Rest ran out while the app was gone: the Lock Screen goes back to the clock.
            cancelRest()
        }
    }

    // MARK: Lifts

    func select(_ index: Int) {
        let next = max(0, min(lifts.count - 1, index))
        if next != liftIndex { Feel.selection() }
        liftIndex = next
        activeSet = currentSets.firstIndex { !$0.done } ?? max(0, currentSets.count - 1)
        field = firstField
        buffer = ""
        saveSoon()
    }

    // MARK: Number pad

    func focus(_ set: Int, _ f: Field) {
        commitBuffer()
        activeSet = set
        field = f
    }

    func key(_ k: String) {
        // A logged set keeps its numbers until it's unticked, so its record
        // and today's best never go stale.
        guard currentSets[safe: activeSet]?.done != true else { Feel.error(); return }
        switch k {
        case "⌫":
            Feel.backspace()
            buffer = String(buffer.dropLast())
        case "+5": nudge(up: true)
        case "−5": nudge(up: false)
        default:
            guard buffer.count < 4 else { Feel.error(); return }
            Feel.key()
            buffer = (buffer == "0" ? "" : buffer) + k
        }
        if !buffer.isEmpty, let v = Int(buffer) { write(v) }
    }

    private func nudge(up: Bool) {
        buffer = ""
        guard let s = currentSets[safe: activeSet] else { return }
        // A firmer tick only when the number passes last session's.
        let before = field == .weight ? s.weight : field == .reps ? s.reps : (s.repsRight ?? s.reps)
        let last = field == .weight ? s.prevWeight : field == .reps ? s.prevReps : (s.prevRight ?? s.prevReps)
        let after = field == .weight ? Loading.nudge(s.weight, up: up, lift.equipment) : max(0, before + (up ? 1 : -1))
        Feel.step(passedLast: up ? (before <= last && after > last) : (before >= last && after < last))
        switch field {
        case .weight: write(Loading.nudge(s.weight, up: up, lift.equipment))
        case .reps: write(max(0, s.reps + (up ? 1 : -1)))
        case .repsRight: write(max(0, (s.repsRight ?? s.reps) + (up ? 1 : -1)))
        }
    }

    private func write(_ v: Int) {
        guard var list = sets[lift.id], list.indices.contains(activeSet) else { return }
        switch field {
        case .weight: list[activeSet].weight = v
        case .reps: list[activeSet].reps = v
        case .repsRight: list[activeSet].repsRight = v
        }
        sets[lift.id] = list
        saveSoon()
    }

    private func commitBuffer() { buffer = "" }

    /// Copies last time's numbers into the set. A logged set is left alone,
    /// and what was being typed is dropped so the next key starts fresh.
    func fillFromLast(_ n: Int) {
        guard var list = sets[lift.id], list.indices.contains(n), !list[n].done else { return }
        buffer = ""
        list[n].weight = list[n].prevWeight
        list[n].reps = list[n].prevReps
        if lift.unilateral { list[n].repsRight = list[n].prevRight ?? list[n].prevReps }
        sets[lift.id] = list
        Feel.entered()
        saveSoon()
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
            let before = best(for: lift)
            record = LiftHistory.beats(list[n], lift: lift, best: before)
            list[n].isRecord = record
            // The bar goes up with every ticked set, so only a better one fires again.
            bests[lift.id] = LiftHistory.raised(before, by: list[n], lift: lift)
            if record, !newRecords.contains(lift.name) { newRecords.append(lift.name) }
            // The bigger moment wins: a record replaces the set-done feedback.
            if record { showRecord(list[n], number: n, over: before) } else { Feel.setDone() }
        } else {
            list[n].isRecord = false
        }
        sets[lift.id] = list
        saveSoon()

        guard list[n].done else {
            recountBest(lift.id)
            if undoable?.lift == liftIndex && undoable?.set == n { clearUndo() }
            return record
        }
        offerUndo(lift: liftIndex, set: n)
        if liftStarts[lift.id] == nil { liftStarts[lift.id] = .now }
        if UserDefaults.standard.object(forKey: "rpeOn") as? Bool ?? true {
            ratingFor = (lift.id, n)
            ratingNote = nil
        }

        if let p = partner(of: lift.id), let other = index(of: p.other) {
            let otherSets = sets[p.other] ?? []
            if p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A1 logged: straight to A2, same round, no rest.
                liftIndex = other
                activeSet = next
                field = firstField
                showGo("A2 · \(lifts[other].name)")
                return record
            }
            if !p.isFirst, let next = otherSets.firstIndex(where: { !$0.done }) {
                // A2 logged: rest once for the pair, then A1 next round.
                restIfAuto(label: "A1 · round \(next + 1)", seconds: pairRest[p.other] ?? 90)
                liftIndex = other
                activeSet = next
                field = firstField
                return record
            }
        }

        if let next = list.firstIndex(where: { !$0.done }) {
            activeSet = next
            field = firstField
            restIfAuto(label: "set \(next + 1)", seconds: restAfter(lift.id))
        } else if let nextLift = nextOpenLift() {
            restIfAuto(label: lifts[nextLift].name, seconds: restAfter(lift.id))
            liftIndex = nextLift
            activeSet = (sets[lifts[nextLift].id] ?? []).firstIndex { !$0.done } ?? 0
            field = firstField
        } else {
            cancelRest()
        }
        return record
    }

    // MARK: Undo

    private func offerUndo(lift: Int, set: Int) {
        undoable = (lift, set)
        undoTask?.cancel()
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.calm) { self?.undoable = nil }
        }
    }

    private func clearUndo() {
        undoTask?.cancel()
        undoable = nil
    }

    /// Puts the last ticked set back: not done, no record, rest cancelled,
    /// and the set active again with its numbers as they were.
    func undoLast() {
        guard let u = undoable, lifts.indices.contains(u.lift) else { return }
        clearUndo()
        liftIndex = u.lift
        guard var list = sets[lift.id], list.indices.contains(u.set) else { return }
        list[u.set].done = false
        list[u.set].isRecord = false
        sets[lift.id] = list
        recountBest(lift.id)
        activeSet = u.set
        field = firstField
        ratingFor = nil
        recordMoment = nil
        goTask?.cancel()
        goLabel = nil
        if restEndsAt != nil { cancelRest() }
        restPending = false
        Feel.skip()
        saveSoon()
    }

    // MARK: Rest

    /// Rest after a logged set, unless auto-start is off in Settings; then
    /// the strip offers Start instead.
    private func restIfAuto(label: String, seconds: Int) {
        pendingLabel = label
        if autoRest {
            startRest(label: label, seconds: seconds)
        } else {
            if restEndsAt != nil { cancelRest() }
            restPending = true
        }
    }

    /// Starts the rest that auto-start would have, from the strip's button.
    func startPendingRest() {
        startRest(label: pendingLabel.isEmpty ? "set \(activeSet + 1)" : pendingLabel)
    }

    func startRest(label: String, seconds: Int? = nil) {
        restPending = false
        restTotal = seconds ?? restAfter(lift.id)
        restEndsAt = .now.addingTimeInterval(TimeInterval(restTotal))
        goLabel = nil
        scheduleRestEnd(label: label)
        saveSoon()
    }

    func adjustRest(_ seconds: Int) {
        guard let end = restEndsAt else { return }
        let newEnd = max(Date.now.addingTimeInterval(1), end.addingTimeInterval(TimeInterval(seconds)))
        restTotal = max(1, restTotal + seconds)
        restEndsAt = newEnd
        Feel.selection()
        scheduleRestEnd(label: pendingLabel)
        saveSoon()
    }

    func skipRest() {
        Feel.skip()
        cancelRest()
        showGo(pendingLabel)
    }

    private var pendingLabel = ""

    private func scheduleRestEnd(label: String) {
        pendingLabel = label
        restTask?.cancel()
        tickTask?.cancel()
        guard let end = restEndsAt else { return }
        tickTask = Task { [weak self] in
            for mark in [10, 3, 2, 1] {
                let wait = end.timeIntervalSinceNow - TimeInterval(mark)
                guard wait > 0 else { continue }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, self?.restEndsAt == end else { return }
                Feel.restTick(mark)
            }
        }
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
        tickTask?.cancel()
        restEndsAt = nil
        RestAlerts.shared.restCancelled(workoutStart: startedAt ?? .now, lift: lift.name)
        saveSoon()
    }

    /// Shows the gold moment, timed to the record haptic. It stays until
    /// Next set, so Share is still there when you reach for it.
    private func showRecord(_ set: SetEntry, number: Int, over best: LiftBest) {
        Feel.record()
        // The moment says what the set beat: today's best so far, not the
        // one the workout started with.
        var beaten = lift
        beaten.best = best.weight
        beaten.bestReps = best.reps
        beaten.e1rm = best.e1rm
        beaten.bestWhen = best.when
        recordMoment = RecordMoment(lift: beaten, set: set, number: number, ofSets: currentSets.count,
                                    monthCount: recordsThisMonth)
    }

    /// Records logged this calendar month, this workout's included.
    private var recordsThisMonth: Int {
        let cal = TrainingLog.calendar
        let earlier = TrainingLog.logs
            .filter { cal.isDate($0.date, equalTo: .now, toGranularity: .month) }
            .reduce(0) { $0 + $1.records.count }
        return earlier + newRecords.count
    }

    func dismissRecord() {
        withAnimation(Motion.calm) { recordMoment = nil }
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
