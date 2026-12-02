import Foundation

// What Train reads beyond the session: the kit you can use, how long your
// sets really take, the workouts you could repeat and the routines you saved.
// Every number here comes from this phone's own log or settings; nothing is
// made up when there's no data, the value is just missing.

/// The kit this lifter can train with, from "Where do you lift?" (gym, home
/// gym or bands only), the home gym grid, and any kit already in the log.
enum KitFit {
    private static var gym: Int { UserDefaults.standard.integer(forKey: HomeKit.gymKey) }

    /// The kinds of equipment Train should assume you have.
    static var owned: Set<Equipment> {
        var out: Set<Equipment>
        switch gym {
        case 1:
            // Onboarding asks a home gym for its bar and plates, so a bar is
            // there; the grid says which stations go with it.
            out = [.barbell, .dumbbell, .kettlebell, .bodyweight, .weighted]
            let have = HomeKit.have
            if have.contains(.latpull) { out.insert(.cable) }
            if have.contains(.legpress) { out.insert(.machine) }
        case 2:
            out = [.bodyweight]
        default:
            out = Set(Equipment.allCases)
        }
        for name in loggedLiftNames {
            if let e = ExerciseLibrary.named(name) { out.insert(e.equipment) }
        }
        return out
    }

    /// Squat, bench and press need a bar, a rack and a bench. A commercial gym
    /// has them; a home gym has them when its grid says so; bands only never
    /// does. A lifter who has already logged a barbell squat or bench clearly
    /// has them, whatever the setup said.
    static var barbellStation: Bool {
        if loggedLiftNames.contains(where: { ["back squat", "bench press", "front squat"].contains($0.lowercased()) }) { return true }
        switch gym {
        case 0: return true
        case 1:
            let have = HomeKit.have
            return have.contains(.rack) && have.contains(.bench)
        default: return false
        }
    }

    /// No barbell station: dumbbells (and bells, bands, body weight) only.
    static var dumbbellFirst: Bool { !barbellStation }

    /// Every program Bruut ships is built on squat, bench, deadlift and press
    /// with a bar, so each one needs a barbell station.
    static func fits(_ program: TrainingProgram) -> Bool { barbellStation }

    /// What a program needs, as its card says it.
    static func needs(_ program: TrainingProgram) -> String { "Barbell, rack and bench" }

    /// Fitting programs first, each group in its own order.
    static func ordered(_ list: [TrainingProgram]) -> [TrainingProgram] {
        list.filter(fits) + list.filter { !fits($0) }
    }

    private static var loggedLiftNames: Set<String> { Set(LiftHistory.all.map(\.lift)) }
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
    static func recent(limit: Int = 3) -> [PastWorkout] {
        let all = LiftHistory.all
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
@MainActor
enum SavedRoutines {
    static let key = "savedRoutines"
    static let limit = 20

    static func decode(_ data: Data) -> [SavedPlan] {
        guard !data.isEmpty else { return [] }
        return (try? JSONDecoder().decode([SavedPlan].self, from: data)) ?? []
    }

    static var all: [SavedPlan] { decode(UserDefaults.standard.data(forKey: key) ?? Data()) }

    /// Saves the lifts under a name, replacing a routine of the same name.
    static func save(name: String, lifts: [Lift]) {
        guard !Motion.uiTesting, !lifts.isEmpty else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = clean.isEmpty ? WorkoutSession.autoName(lifts.map(\.name)) : clean
        var list = all.filter { $0.name.lowercased() != title.lowercased() }
        list.insert(SavedPlan(name: title, lifts: lifts.map { $0.withoutHistory.saved }), at: 0)
        write(Array(list.prefix(limit)))
    }

    static func delete(_ name: String) {
        write(all.filter { $0.name != name })
    }

    private static func write(_ list: [SavedPlan]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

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

    /// An ad-hoc workout: the logger opens on the one lift you picked, and
    /// you add the rest as you go. Named from what you train when it ends.
    func startAdHoc(with e: Exercise) {
        guard !isActive else { showsLogger = true; return }
        lifts = [Lift.fresh(e)]
        title = TodayPlan.defaultName
        pairs = [:]
        pairRest = [:]
        start()
    }

    /// The top weight Start will open each lift on: the progression's
    /// suggestion where it made one, else the plan's weight.
    func plannedTop(_ lift: Lift) -> Int {
        sets[lift.id]?.map(\.weight).max() ?? lift.today
    }
}

extension Lift {
    /// The weight column on a Train board: "230", "BW", "+25", or a dash
    /// for a lift with no weight yet. The unit line says "each" for a pair.
    func boardWeight(_ w: Int) -> (value: String, unit: String?) {
        switch equipment {
        case .bodyweight: return ("BW", nil)
        case .weighted: return (w > 0 ? "+\(w)" : "BW", nil)
        case .assisted: return (w > 0 ? "\(w)" : "–", "assist")
        default:
            guard w > 0 else { return ("–", nil) }
            return ("\(w)", isPair ? "each" : nil)
        }
    }

    /// The same lift with another number of sets.
    func withSets(_ n: Int) -> Lift {
        var s = saved
        s.sets = min(12, max(1, n))
        return Lift(saved: s)
    }
}
