import Foundation
import os

// What Train reads beyond the session: the kit you can use, how long your
// sets really take, the workouts you could repeat and the routines you saved.
// Every number here comes from this phone's own log or settings; nothing is
// made up when there's no data, the value is just missing.

/// The kit this lifter can train with, from "Where do you lift?" (gym, home
/// gym or bands only), and the home gym grid.
enum KitFit {
    static let pullUpKey = "homePullUpBar"
    private static var gym: Int { UserDefaults.standard.integer(forKey: HomeKit.gymKey) }

    /// Squat, bench and press need a bar, a rack and a bench. A commercial gym
    /// has them; a home gym has them when its grid says so; bands only never
    /// does. A previous workout does not establish today's access.
    static var barbellStation: Bool {
        switch gym {
        case 0: return true
        case 1:
            let have: Set<EquipmentGlyph.Kind> = HomeKit.have
            return have.contains(.rack) && have.contains(.bench)
        default: return false
        }
    }

    /// No barbell station: dumbbells (and bells, bands, body weight) only.
    static var dumbbellFirst: Bool { !barbellStation }

    /// The kit programs plan around: the barbell station, the stations you
    /// have (all of them at a gym, the home gym grid's at home, none with
    /// bands only), and a gym's cables and machines. A barbell station
    /// always has its rack and bench.
    static var kit: ProgramKit {
        var stations: Set<Station>
        switch gym {
        case 0: stations = Set(Station.allCases)
        case 1:
            let have: Set<EquipmentGlyph.Kind> = HomeKit.have
            stations = Set(Station.allCases.filter { have.contains($0.glyph) })
        default: stations = []
        }
        let barbell = barbellStation
        if barbell { stations.formUnion([.rack, .bench]) }
        let pairs = (gym == 0 || gym == 1) && Loading.dumbbellRack.lightest > 0
        // Build 22: the bands-and-body-weight place has bands (a gym does too).
        return ProgramKit(barbell: barbell, stations: stations, machines: gym == 0, dumbbells: pairs,
                          pullUpBar: gym == 1 && UserDefaults.standard.bool(forKey: pullUpKey), bands: gym == 2)
    }

    /// Use the same station and substitution checks as the day builder.
    static func fits(_ program: TrainingProgram) -> Bool { kit.fits(program) }

    /// What a program needs, as its card says it.
    static func needs(_ program: TrainingProgram) -> String {
        if program.needs == .anyKit { return "A gym, dumbbells or bands" }
        guard program.needs == .dumbbells else {
            if barbellStation && !fits(program) {
                return kit.dumbbells ? "Pull-up station" : "Dumbbells or a pull-up station"
            }
            return "Barbell, rack and bench"
        }
        return kit.stations.contains(.bench) ? "Dumbbells and a bench" : "Dumbbells"
    }

    /// Fitting programs first, each group in its own order.
    static func ordered(_ list: [TrainingProgram]) -> [TrainingProgram] {
        list.filter(fits) + list.filter { !fits($0) }
    }
}

/// How long a set takes you, measured: the finished workouts that kept a
/// start and finish time, divided by the sets logged in them. Nil until two
/// such workouts exist, so no screen shows a guessed duration.
enum TrainPace {
    static var minutesPerSet: Double? {
        let timed = TrainingLog.logs.filter { $0.finished != nil }.suffix(8)
        guard timed.count >= 2 else { return nil }
        let all = LiftHistory.all
        var minutes = 0.0
        var valid = 0
        var sets = 0
        for log in timed {
            guard let end = log.finished else { continue }
            let length = end.timeIntervalSince(log.date) / 60
            let count = all.filter { $0.date == log.date }.count
            // Skip a workout left open for hours, or one with no sets saved.
            guard (5...240).contains(length), (count > 0) else { continue }
            valid += 1
            minutes += length
            sets += count
        }
        guard valid >= 2, sets > 0 else { return nil }
        return minutes / Double(sets)
    }

    /// Minutes for a number of sets at your pace, or nil.
    static func minutes(forSets n: Int) -> Int? {
        guard n > 0, let pace = minutesPerSet else { return nil }
        return max(1, Int((pace * Double(n)).rounded()))
    }

    /// How long a plan should take (`WorkoutEstimate`): your measured pace
    /// when the log has it, else each set's work plus its lift's rest.
    static func estimate(_ blocks: [WorkoutEstimate.Block]) -> Int? {
        WorkoutEstimate.minutes(blocks, minutesPerSet: minutesPerSet)
    }

    /// Today's workout, set for set as Start opens it.
    static func estimate(_ t: TodayWorkout) -> Int? {
        estimate(t.items.map { (item: TodayWorkout.Item) -> WorkoutEstimate.Block in
            WorkoutEstimate.Block(sets: item.sets.count, rest: WorkoutSession.baseRest(for: item.lift).seconds)
        })
    }

    /// Today's workout with nothing logged yet: each set's work plus its
    /// lift's rest, no measured pace. Onboarding's payoff reads it, as the
    /// first Home will once onboarding has started the log afresh.
    static func freshEstimate(_ t: TodayWorkout) -> Int? {
        WorkoutEstimate.minutes(t.items.map { (item: TodayWorkout.Item) -> WorkoutEstimate.Block in
            WorkoutEstimate.Block(sets: item.sets.count, rest: WorkoutSession.baseRest(for: item.lift).seconds)
        }, minutesPerSet: nil)
    }

    /// A list of lifts at their planned sets (the comeback, a routine).
    static func estimate(_ lifts: [Lift]) -> Int? {
        estimate(lifts.map { (lift: Lift) -> WorkoutEstimate.Block in
            WorkoutEstimate.Block(sets: lift.sets, rest: WorkoutSession.baseRest(for: lift).seconds)
        })
    }
}

/// A workout from the log, as something to do again.
struct PastWorkout: Identifiable {
    struct Item {
        let name: String
        let sets: Int
        let reps: Int
        let top: Int
        var occurrence: String? = nil
    }
    let date: Date
    let name: String
    let items: [Item]
    var id: Date { date }

    var setCount: Int { items.reduce(0) { $0 + $1.sets } }

    /// "Bench Press, Incline DB Press + 3 more".
    var liftsLine: String {
        let names = items.map(\.name)
        guard names.count > 2 else { return names.joined(separator: ", ") }
        return "\(names[0]), \(names[1]) + \(names.count - 2) more"
    }

    /// The top weight and first rep count are historical facts. Combining
    /// them across all sets can turn a ramp into a much harder workout.
    /// Only a matching ordinary prescription supplies reusable targets.
    struct Template {
        let lift: Lift
        let request: LiftPrescription?
    }

    var templates: [Template] {
        let markers = TrainingLog.logs.filter { $0.date == date }
        let attempts = markers.count == 1 ? markers[0].attempts ?? [] : []
        return items.compactMap { item in
            guard let e = ExerciseLibrary.named(item.name) else { return nil }
            let fresh = Template(lift: Lift.fresh(e), request: nil)
            guard let slot = item.occurrence, !slot.isEmpty,
                  let r = attempts.first(where: { $0.request.occurrence == slot })?.request,
                  !r.program, !r.temporary, r.displayUnit == Units.current.rawValue,
                  let weight = r.routineWeight, (0...100_000).contains(weight),
                  let reps = r.routineReps, (1...10_000).contains(reps),
                  !r.targets.isEmpty, r.targets.allSatisfy({ target in
                      let row = target.numbers
                      return (0...100_000).contains(row.weight) && (1...10_000).contains(row.reps) &&
                          (1...10_000).contains(row.repsRight ?? 1) && (row.repsRight != nil) == e.unilateral
                  }) else { return fresh }
            var source = Lift.planned(e, scheme: "\(r.targets.count) × \(reps)", weight: weight, occurrenceID: slot)
            source.repStyle = r.repStyle
            guard Progression.supportsRoutine(source),
                  LiftHistory.verifiedReview(r, on: date, for: source) != nil else { return fresh }
            return Template(lift: source, request: r)
        }
    }

    /// The automatic fallback may resume the verified source occurrence.
    var lifts: [Lift] { templates.map(\.lift) }

    private struct Slot: Hashable {
        let name: String
        let occurrence: String?
    }

    /// The newest workouts on this phone, one per start time, newest first.
    /// Lifts Bruut can't place (a program's volume sets) are left out.
    static func recent(limit: Int = 3, sets all: [LoggedSet] = LiftHistory.all) -> [PastWorkout] {
        guard !all.isEmpty else { return [] }
        let byDate = Dictionary(grouping: all, by: \.date)
        let names = Dictionary(TrainingLog.logs.compactMap { log in log.name.map { (log.date, $0) } }, uniquingKeysWith: { a, _ in a })
        return byDate.keys.sorted(by: >).prefix(limit).compactMap { date -> PastWorkout? in
            let sets = byDate[date] ?? []
            let byLift = Dictionary(grouping: sets.enumerated(), by: {
                Slot(name: $0.element.lift, occurrence: $0.element.occurrence)
            })
            let items = byLift.map { slot, indexed -> (Int, PastWorkout.Item) in
                let list = indexed.map(\.element)
                let first = indexed.first?.offset ?? 0
                let reps = list.sorted { $0.position < $1.position }.first?.reps ?? 8
                return (first, Item(name: slot.name, sets: list.count, reps: reps, top: list.map(\.weight).max() ?? 0,
                                    occurrence: slot.occurrence))
            }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
            .filter { ExerciseLibrary.named($0.name) != nil }
            guard !items.isEmpty else { return nil }
            let name = names[date] ?? WorkoutSession.autoName(items.map(\.name))
            return PastWorkout(date: date, name: name, items: items)
        }
    }
}

/// Routines you saved from Train, kept as plain plans in UserDefaults, newest
/// first. Using one makes it today's plan, the same way a finished workout
/// does. UI tests never write here.
///
/// There's no cap: every routine you save is kept until you delete it.
/// (Until 9 Dec 2026 a 21st save silently deleted the oldest.) A free-tier
/// limit, when there is one, must refuse the save with a message, never
/// drop a routine. Saved through `HistoryStore`, so a list that doesn't
/// read is kept aside rather than written over, and the list it replaces
/// stays as the backup. Lists saved before that (a bare JSON array) read.
@MainActor
enum SavedRoutines {
    static let key = "savedRoutines"
    static let version = 1
    private static let log = Logger(subsystem: "com.skyhuddle.bruut", category: "history")

    /// Where the routines are kept. Unit tests point it at a suite of their own.
    static var defaults: UserDefaults = .standard

    private static var store: HistoryStore<SavedPlan> {
        HistoryStore(key: key, version: version, defaults: defaults, log: log)
    }

    // A supported envelope may contain unsupported plans. Decoding then
    // writing that list would silently strip fields from a newer app.
    private static func checked(_ data: Data) -> [SavedPlan]? {
        guard let plans = store.decode(data) else {
            _ = store.load(snapshot: data) // Preserve unreadable bytes, never replace the primary.
            return nil
        }
        guard plans.allSatisfy({ $0.version == SavedPlan.currentVersion }) else { return nil }
        return plans
    }

    /// The routines in some saved bytes: the versioned list, or the bare
    /// array older builds wrote. Empty when they don't read.
    static func decode(_ data: Data) -> [SavedPlan] {
        guard !data.isEmpty else { return [] }
        return checked(data) ?? []
    }

    static var all: [SavedPlan] {
        // Older routines share exercise IDs. Only expose the migrated
        // namespace after the exact list we read has been safely replaced.
        let bytes = defaults.data(forKey: key)
        guard let bytes, var plans = checked(bytes) else { return [] }
        guard plans.contains(where: { $0.routineID == nil }) else { return plans }
        for i in plans.indices where plans[i].routineID == nil { plans[i].routineID = UUID() }
        return store.save(plans, replacing: bytes) ? plans : (defaults.data(forKey: key).flatMap { checked($0) } ?? [])
    }

    /// The plans the Plans page lists: yours, or under -uiTesting (which
    /// never saves any) two of the demo lifter's days, so the walk shows
    /// the page filled. Real accounts only ever see what they saved.
    static var shown: [SavedPlan] {
        guard Motion.uiTesting else { return all }
        return DemoLog.days.filter { $0.name == "Upper Day" || $0.name == "Leg Day" }.map { day in
            let lifts: [Lift] = day.lifts.compactMap { l in
                guard let e = ExerciseLibrary.named(l.name), let top = l.table.last else { return nil }
                return Lift.planned(e, scheme: "\(l.sets) × \(top.reps)", weight: top.weight)
            }
            return SavedPlan(name: day.name, lifts: lifts.map { $0.withoutHistory.saved })
        }
    }

    static func resolve(_ ref: RoutineReference) -> SavedPlan? {
        let list = shown
        guard let i = ref.uniqueIndex(in: list.map(\.reference), fixtures: Motion.uiTesting) else { return nil }
        return list[i]
    }

    static func title(_ typed: String, lifts: [Lift]) -> String {
        RoutineReference.title(typed, generated: WorkoutSession.autoName(lifts.map(\.name)))
    }

    /// Insert only. A replacement requires an explicit editor action with
    /// the saved routine snapshot, revalidated at the time of writing.
    /// `pairs` are the draft's supersets, by its lifts' ids.
    @discardableResult static func save(name: String, lifts: [Lift], progression: ProgressionSetup? = nil,
                                        pairs: [String: String] = [:], pairRest: [String: Int] = [:]) -> Bool {
        guard !Motion.uiTesting, !lifts.isEmpty else { return false }
        let prior = defaults.data(forKey: key)
        let existing: [SavedPlan]
        if let prior {
            guard let list = checked(prior) else { return false }
            existing = list
        } else { existing = [] }
        let title = Self.title(name, lifts: lifts)
        guard !title.isEmpty, !existing.contains(where: { RoutineReference.conflicts(title, with: $0.name) }) else { return false }
        var list = existing
        list.insert(SavedPlan(name: title, lifts: lifts.map { $0.withoutHistory.saved }, progression: progression)
            .pairing(pairs, rest: pairRest), at: 0)
        return store.save(list, replacing: prior)
    }

    /// A logger can change just its source slot for future visits. Never
    /// select by name or regenerate the IDs of the routine's other lifts.
    static func updateStyle(from source: Lift, to revised: Lift) -> Bool {
        guard !Motion.uiTesting, source.id == revised.id, source.exerciseID == revised.exerciseID,
              let data = defaults.data(forKey: key), var plans = checked(data) else { return false }
        let matches = plans.indices.flatMap { p in
            plans[p].liftList.enumerated().compactMap { i, current -> (Int, Int)? in
                guard current.id == source.id, current.exerciseID == source.exerciseID,
                      current.repStyle == source.repStyle, current.sets == source.sets,
                      current.name == source.name, current.kit == source.kit, current.restSeconds == source.restSeconds, current.restOrigin == source.restOrigin,
                      current.reps == source.reps, current.today == source.today else { return nil }
                return (p, i)
            }
        }
        guard matches.count == 1, let (p, i) = matches.first else { return false }
        plans[p].lifts[i].repStyle = revised.repStyle
        plans[p].lifts[i].today = revised.today
        plans[p].lifts[i].reps = revised.reps
        plans[p].lifts[i].restSeconds = revised.restSeconds
        plans[p].lifts[i].restOrigin = revised.restOrigin
        return store.save(plans, replacing: data)
    }

    /// Compare the saved snapshot before applying an editor or row action.
    /// In particular, do not overwrite a logger style edit or resurrect a deleted routine.
    private static func change(_ prior: SavedPlan, body: (inout [SavedPlan], Int) -> Bool) -> Bool {
        guard !Motion.uiTesting, prior.routineID != nil,
              let bytes = defaults.data(forKey: key), var list = checked(bytes),
              let index = prior.reference.uniqueIndex(in: list.map(\.reference)) else { return false }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let expected = try? encoder.encode(prior), (try? encoder.encode(list[index])) == expected,
              body(&list, index) else { return false }
        return store.save(list, replacing: bytes)
    }

    static func remove(_ prior: SavedPlan) -> Bool {
        change(prior) { list, index in list.remove(at: index); return true }
    }

    static func move(_ prior: SavedPlan, by delta: Int) -> Bool {
        change(prior) { list, index in
            guard (-1...1).contains(delta), list.indices.contains(index + delta) else { return false }
            list.swapAt(index, index + delta)
            return true
        }
    }

    static func edit(_ prior: SavedPlan, name: String, lifts: [Lift]) -> Bool {
        edit(prior, name: name, lifts: lifts, progression: prior.progression)
    }

    /// The same, with the routine's progression default as the editor left it.
    /// Without `pairs` the routine keeps its own supersets.
    static func edit(_ prior: SavedPlan, name: String, lifts: [Lift], progression: ProgressionSetup?,
                     pairs: [String: String]? = nil, pairRest: [String: Int]? = nil) -> Bool {
        let title = TrainLayout.normalized(name)
        guard !title.isEmpty, !lifts.isEmpty else { return false }
        return change(prior) { list, index in
            guard let id = prior.routineID, !list.indices.contains(where: {
                $0 != index && RoutineReference.conflicts(title, with: list[$0].name)
            }) else { return false }
            let previous = prior.liftList
            var used = Set<String>()
            let saved = lifts.map { lift -> SavedLift in
                var stored = lift.withoutHistory.saved
                let retained = previous.first {
                    $0.id == lift.id && $0.exerciseID == lift.exerciseID && $0.name == lift.name && $0.kit == lift.kit
                }
                if retained == nil || !used.insert(lift.id).inserted {
                    stored.id = "routine-\(id.uuidString)-\(UUID().uuidString)"
                }
                return stored
            }
            // A slot can get a new id as it's saved: its superset follows it.
            let mine = prior.supersets
            let kept = PlanPairs.renamed(pairs ?? mine.pairs, rest: pairRest ?? mine.rest,
                                         from: lifts.map(\.id), to: saved.map(\.id))
            list[index] = SavedPlan(routineID: id, name: title, lifts: saved, progression: progression)
                .pairing(kept.pairs, rest: kept.rest)
            return true
        }
    }

    /// The supersets of the routine these lifts were opened from, by their
    /// slot ids. None for any other lifts: only a routine's slots have
    /// ids in its own namespace (`RoutineReference.slotIDs`).
    static func supersets(for lifts: [Lift]) -> (pairs: [String: String], rest: [String: Int]) {
        let ids = lifts.map(\.id)
        if ids.contains(where: { $0.hasPrefix("routine-") }) {
            for plan in all {
                let mine = plan.supersets
                let kept = PlanPairs.renamed(mine.pairs, rest: mine.rest, from: ids, to: ids)
                if !kept.pairs.isEmpty { return kept }
            }
        }
        return (pairs: [:], rest: [:])
    }

    static func delete(_ name: String) {
        guard let data = defaults.data(forKey: key), let list = checked(data) else { return }
        store.save(list.filter { $0.name != name }, replacing: data)
    }

    /// A lift you made was renamed: routines with it use the new name.
    static func rename(_ old: String, to new: String, exerciseID: String? = nil) {
        guard !Motion.uiTesting else { return }
        guard let data = defaults.data(forKey: key), var list = checked(data) else { return }
        var changed = false
        for i in list.indices {
            for j in list[i].lifts.indices where list[i].lifts[j].name.lowercased() == old.lowercased() {
                guard exerciseID == nil || list[i].lifts[j].exerciseID == nil || list[i].lifts[j].exerciseID == exerciseID else { continue }
                list[i].lifts[j].name = new
                changed = true
            }
        }
        if changed { store.save(list, replacing: data) }
    }
}

@MainActor
extension SavedPlan {
    var reference: RoutineReference { RoutineReference(id: routineID, name: name) }

    var liftList: [Lift] {
        let ids = RoutineReference.slotIDs(scope: routineID ?? UUID(), stored: lifts.map(\.id))
        return lifts.enumerated().map { index, stored in
            var slot = stored
            slot.id = ids[index]
            return Lift(saved: slot)
        }
    }
    /// The supersets by the ids `liftList` gives the lifts.
    var supersets: (pairs: [String: String], rest: [String: Int]) {
        PlanPairs.renamed(pairs ?? [:], rest: pairRest ?? [:], from: lifts.map(\.id), to: liftList.map(\.id))
    }
    var setCount: Int { lifts.reduce(0) { $0 + $1.sets } }
}

extension WorkoutSession {
    /// An empty workout with the lifts picked for it, open on the first:
    /// adding a lift opens it, so the last one would be up otherwise.
    func startEmpty(adding picked: [Exercise]) {
        guard !isActive else { showsLogger = true; return }
        startEmpty()
        for e in picked { addLift(e) }
        if picked.count > 1 { select(0) }
    }

    /// Today's plan replaced by these lifts, saved for next time, without
    /// starting. Only between workouts.
    @discardableResult func makeTodaysPlan(_ lifts: [Lift], name: String) -> Bool {
        adoptPlan(lifts, name: name)
    }

    /// Edit on a program's day: the lifts as you left them become that day
    /// of the program each time it comes round. Today's plan isn't touched.
    @discardableResult
    func applyProgramEdits(_ lifts: [Lift], name: String, expected: OpenDay? = nil,
                           ranges: [String: ProgramRangeEdit] = [:]) -> Bool {
        guard !isActive, !lifts.isEmpty, let program = TodayWorkout.chosenProgram,
              ProgramRun.edit(program, lifts: lifts, name: name, expected: expected, ranges: ranges) else { return false }
        WidgetSync.publish(self)
        return true
    }

    /// Edits to today's plan from Train: the new order, sets and lifts, kept
    /// as the plan Start opens, with its supersets (this session's when none
    /// are given). Supersets whose lifts were removed are broken.
    @discardableResult func applyEdits(_ lifts: [Lift], name: String, pairs edited: [String: String]? = nil,
                                       pairRest editedRest: [String: Int]? = nil) -> Bool {
        guard !isActive, !lifts.isEmpty else { return false }
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ids = lifts.map(\.id)
        let kept = PlanPairs.renamed(edited ?? pairs, rest: editedRest ?? pairRest, from: ids, to: ids)
        guard TodayPlan.save(name: text.isEmpty ? TodayPlan.defaultName : text, lifts: lifts,
                             pairs: kept.pairs, pairRest: kept.rest) else { return false }
        self.lifts = lifts
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        title = clean.isEmpty ? TodayPlan.defaultName : clean
        pairs = kept.pairs
        pairRest = kept.rest
        WidgetSync.publish(self)
        return true
    }

    /// The top weight Start will open each lift on: the progression's
    /// suggestion where it made one, else the plan's weight. Under way, the
    /// workout's own sets.
    func plannedTop(_ lift: Lift) -> Int {
        plannedItem(lift)?.top ?? sets[lift.id]?.map(\.weight).max() ?? lift.today
    }

    /// One plan lift as Start would open it now (`today`'s item for it),
    /// or nil under way or for a lift not in the plan.
    func plannedItem(_ lift: Lift) -> TodayWorkout.Item? {
        guard !isActive, lifts.contains(where: { $0.id == lift.id }) else { return nil }
        let ready = Self.preparedForPlan(lift)
        let list = Self.planned(ready, readiness: nil).sets
        return TodayWorkout.Item(lift: ready, sets: list.map { TodayWorkout.PlannedSet(weight: $0.weight, reps: $0.reps) })
    }
}

extension Lift {
    /// The weight column on a Train board: "230", "BW", "+25", or a dash
    /// for a lift with no weight yet. The unit line says "each" for a pair.
    func boardWeight(_ w: Int) -> (value: String, unit: String?) {
        let n = Units.number(w)
        switch equipment {
        case .bodyweight: return ("BW", nil)
        case .weighted: return (w > 0 ? "+\(n)" : "BW", nil)
        case .assisted: return (w > 0 ? n : "–", "assist")
        default:
            guard w > 0 else { return ("–", nil) }
            return (n, isPair ? "each" : nil)
        }
    }

    /// A row's words beside the lift's weight: "3 × 8 · each hand" for a
    /// pair, so the weight never reads as the two together. As they are for
    /// any other lift, and for one with no weight yet (`top` 0). Every row
    /// that shows a weight takes its words through here.
    func eachHand(_ words: String, top: Int? = nil) -> String {
        isPair && (top ?? 1) > 0 ? words + " · each hand" : words
    }

    /// The same lift with another number of sets.
    func withSets(_ n: Int) -> Lift {
        var s = saved
        s.sets = min(12, max(1, n))
        return Lift(saved: s)
    }
}
