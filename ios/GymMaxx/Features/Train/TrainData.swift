import Foundation
import os

// What Train reads beyond the session: the kit you can use, how long your
// sets really take, the workouts you could repeat and the routines you saved.
// Every number here comes from this phone's own log or settings; nothing is
// made up when there's no data, the value is just missing.

/// The kit this lifter can train with, from "Where do you lift?" (gym, home
/// gym or bands only), the home gym grid, and any kit already in the log.
enum KitFit {
    private static var gym: Int { UserDefaults.standard.integer(forKey: HomeKit.gymKey) }

    /// Squat, bench and press need a bar, a rack and a bench. A commercial gym
    /// has them; a home gym has them when its grid says so; bands only never
    /// does. A lifter who has already logged a barbell squat or bench clearly
    /// has them, whatever the setup said.
    static var barbellStation: Bool {
        if ["Back Squat", "Bench Press", "Front Squat"].contains(where: { !LiftHistory.sets(for: $0).isEmpty }) { return true }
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
        return ProgramKit(barbell: barbell, stations: stations, machines: gym == 0)
    }

    /// Barbell programs need a barbell station; dumbbell programs fit any
    /// kit, swapping bench lifts for floor ones without a bench.
    static func fits(_ program: TrainingProgram) -> Bool { program.needs == .barbell ? barbellStation : true }

    /// What a program needs, as its card says it.
    static func needs(_ program: TrainingProgram) -> String {
        guard program.needs == .dumbbells else { return "Barbell, rack and bench" }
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
        var sets = 0
        for log in timed {
            guard let end = log.finished else { continue }
            let length = end.timeIntervalSince(log.date) / 60
            let count = all.filter { $0.date == log.date }.count
            // Skip a workout left open for hours, or one with no sets saved.
            guard (5...240).contains(length), (count > 0) else { continue }
            minutes += length
            sets += count
        }
        guard sets > 0 else { return nil }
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
            WorkoutEstimate.Block(sets: item.sets.count, rest: item.lift.restSeconds)
        })
    }

    /// Today's workout with nothing logged yet: each set's work plus its
    /// lift's rest, no measured pace. Onboarding's payoff reads it, as the
    /// first Home will once onboarding has started the log afresh.
    static func freshEstimate(_ t: TodayWorkout) -> Int? {
        WorkoutEstimate.minutes(t.items.map { (item: TodayWorkout.Item) -> WorkoutEstimate.Block in
            WorkoutEstimate.Block(sets: item.sets.count, rest: item.lift.restSeconds)
        }, minutesPerSet: nil)
    }

    /// A list of lifts at their planned sets (the comeback, a routine).
    static func estimate(_ lifts: [Lift]) -> Int? {
        estimate(lifts.map { (lift: Lift) -> WorkoutEstimate.Block in
            WorkoutEstimate.Block(sets: lift.sets, rest: lift.restSeconds)
        })
    }
}

/// A workout from the log, as something to do again.
struct PastWorkout: Identifiable {
    struct Item { let name: String; let sets: Int; let reps: Int; let top: Int }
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

    /// The lifts as a plan: same sets and reps, starting from last time's top weight.
    var lifts: [Lift] {
        items.compactMap { item in
            guard let e = ExerciseLibrary.named(item.name) else { return nil }
            return Lift.planned(e, scheme: "\(max(1, item.sets)) × \(max(1, item.reps))", weight: item.top > 0 ? item.top : nil)
        }
    }

    /// The newest workouts on this phone, one per start time, newest first.
    /// Lifts Bruut can't place (a program's volume sets) are left out.
    static func recent(limit: Int = 3, sets all: [LoggedSet] = LiftHistory.all) -> [PastWorkout] {
        guard !all.isEmpty else { return [] }
        let byDate = Dictionary(grouping: all, by: \.date)
        let names = Dictionary(TrainingLog.logs.compactMap { log in log.name.map { (log.date, $0) } }, uniquingKeysWith: { a, _ in a })
        return byDate.keys.sorted(by: >).prefix(limit).compactMap { date -> PastWorkout? in
            let sets = byDate[date] ?? []
            let byLift = Dictionary(grouping: sets, by: \.lift)
            let items = byLift.map { name, list -> (Int, PastWorkout.Item) in
                let first = list.map(\.position).min() ?? 0
                let reps = list.sorted { $0.position < $1.position }.first?.reps ?? 8
                return (first, Item(name: name, sets: list.count, reps: reps, top: list.map(\.weight).max() ?? 0))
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

    /// The routines in some saved bytes: the versioned list, or the bare
    /// array older builds wrote. Empty when they don't read.
    static func decode(_ data: Data) -> [SavedPlan] {
        guard !data.isEmpty else { return [] }
        return store.decode(data) ?? []
    }

    static var all: [SavedPlan] { store.load() }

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

    /// Saves the lifts under a name, replacing a routine of the same name.
    /// Every other routine is kept, however many there are.
    static func save(name: String, lifts: [Lift]) {
        guard !Motion.uiTesting, !lifts.isEmpty else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = clean.isEmpty ? WorkoutSession.autoName(lifts.map(\.name)) : clean
        var list = all.filter { $0.name.lowercased() != title.lowercased() }
        list.insert(SavedPlan(name: title, lifts: lifts.map { $0.withoutHistory.saved }), at: 0)
        store.save(list)
    }

    static func delete(_ name: String) {
        store.save(all.filter { $0.name != name })
    }

    /// A lift you made was renamed: routines with it use the new name.
    static func rename(_ old: String, to new: String) {
        guard !Motion.uiTesting else { return }
        var list = all
        var changed = false
        for i in list.indices {
            for j in list[i].lifts.indices where list[i].lifts[j].name.lowercased() == old.lowercased() {
                list[i].lifts[j].name = new
                changed = true
            }
        }
        if changed { store.save(list) }
    }
}

@MainActor
extension SavedPlan {
    var liftList: [Lift] { lifts.map { Lift(saved: $0) } }
    var setCount: Int { lifts.reduce(0) { $0 + $1.sets } }
}

extension WorkoutSession {
    /// Today's plan replaced by these lifts, saved for next time, without
    /// starting. Only between workouts.
    func makeTodaysPlan(_ lifts: [Lift], name: String) {
        guard !isActive, !lifts.isEmpty else { return }
        adoptPlan(lifts, name: name)
    }

    /// Edit on a program's day: the lifts as you left them become that day
    /// of the program each time it comes round. Today's plan isn't touched.
    func applyProgramEdits(_ lifts: [Lift], name: String) {
        guard !isActive, !lifts.isEmpty, let program = TodayWorkout.chosenProgram else { return }
        ProgramRun.edit(program, lifts: lifts, name: name)
        WidgetSync.publish(self)
    }

    /// Edits to today's plan from Train: the new order, sets and lifts, kept
    /// as the plan Start opens. Supersets whose lifts were removed are broken.
    func applyEdits(_ lifts: [Lift], name: String) {
        guard !isActive, !lifts.isEmpty else { return }
        let ids = Set(lifts.map(\.id))
        self.lifts = lifts
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        title = clean.isEmpty ? TodayPlan.defaultName : clean
        pairs = pairs.filter { ids.contains($0.key) && ids.contains($0.value) }
        pairRest = pairRest.filter { ids.contains($0.key) }
        TodayPlan.save(name: title, lifts: lifts)
        WidgetSync.publish(self)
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
        let list = Self.planned(ready, readiness: readiness?.band).sets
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

    /// The same lift with another number of sets.
    func withSets(_ n: Int) -> Lift {
        var s = saved
        s.sets = min(12, max(1, n))
        return Lift(saved: s)
    }
}
