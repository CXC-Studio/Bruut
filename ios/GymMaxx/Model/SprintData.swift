import Foundation

// Demo data, matching the approved Sprint mockups. Weights in lb, fluids in fl oz.

/// A drop set in a past session: the working set it followed (its position,
/// from 0) and its numbers, "185×8".
nonisolated struct DropLine: Hashable, Codable, Sendable {
    let after: Int
    let set: String
}

nonisolated struct LiftSession: Identifiable, Hashable, Codable, Sendable {
    let date: String
    let sets: [String]   // "225×6"
    /// Drop sets, for showing under their sets. Never part of `sets`, so
    /// last time, bests and records don't see them. Nil in older saves.
    var drops: [DropLine]? = nil
    var id: String { date }
    var topIndex: Int {
        var top = 0
        for (i, s) in sets.enumerated() where weight(s) > weight(sets[top]) { top = i }
        return top
    }
    private func weight(_ s: String) -> Int { Int(s.split(separator: "×").first ?? "") ?? 0 }
}

struct Lift: Identifiable, Hashable {
    let id: String
    let name: String
    let kit: String
    let sets: Int
    let reps: Int
    let today: Int
    // Best, est. max and history start as the plan's (or the demo's) and are
    // replaced by what you logged on this phone, once there is any.
    var best: Int
    var bestReps: Int
    var bestWhen: String
    var e1rm: Int
    let gain: Int
    let trend: [Double]
    var history: [LiftSession]
    let repBests: [(reps: Int, weight: Int)]
    let volume: String
    let primary: String
    let secondary: String
    let steps: [String]
    let cue: String
    let mistake: String
    var restSeconds: Int = 150
    /// Dumbbells or bells held at once: two for a pair, one for a goblet squat.
    var hands: Int = 2
    /// One arm or leg at a time, logged left and right.
    var unilateral = false
    /// False for a program's extra volume sets, which never count as records.
    var keepsRecords = true

    var target: String { "\(sets) × \(reps)" }
    var lastLine: String {
        guard let last = history.first else { return "" }
        let w = last.sets.first?.split(separator: "×").first ?? ""
        let r = last.sets.compactMap { $0.split(separator: "×").last }.joined(separator: ", ")
        return "Today \(weightText(today)) · last \(w) × \(r)"
    }
    /// Last time's weight and reps for set n.
    func previous(_ n: Int) -> (Int, Int) {
        guard let s = history.first?.sets, !s.isEmpty else { return (today, reps) }
        let parts = s[min(n, s.count - 1)].split(separator: "×")
        return (Int(parts.first ?? "") ?? today, Int(parts.last ?? "") ?? reps)
    }

    static func == (a: Lift, b: Lift) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Mock {
    static let lifts: [Lift] = [
        Lift(id: "bench", name: "Bench Press", kit: "Barbell", sets: 4, reps: 6, today: 230, best: 245, bestReps: 1, bestWhen: "Nov 18", e1rm: 270, gain: 24,
             trend: [246, 250, 253, 256, 259, 262, 266, 270],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["225×6", "225×6", "225×5", "225×5"]),
                       LiftSession(date: "Mon, Nov 23", sets: ["225×6", "225×5", "220×5", "220×5"]),
                       LiftSession(date: "Wed, Nov 18", sets: ["245×1", "225×5", "225×5", "215×6"]),
                       LiftSession(date: "Sat, Nov 14", sets: ["220×6", "220×6", "220×6", "220×5"]),
                       LiftSession(date: "Tue, Nov 10", sets: ["215×6", "215×6", "215×6", "215×6"])],
             repBests: [(1, 245), (3, 235), (5, 230), (6, 225), (8, 205), (10, 185)], volume: "5,280", primary: "Chest", secondary: "front delts and triceps",
             steps: ["Lie back with your eyes under the bar and feet flat.", "Pinch your shoulder blades together. Grip just outside shoulder width.", "Lower to your lower chest in about two seconds, elbows near 45°.", "Press up and slightly back until your arms lock out."],
             cue: "Wrists stacked over elbows. The bar touches your chest, it doesn't bounce.", mistake: "Flaring the elbows straight out, which loads the shoulders instead of the chest."),
        Lift(id: "incline", name: "Incline DB Press", kit: "Dumbbells", sets: 3, reps: 10, today: 80, best: 85, bestReps: 8, bestWhen: "Oct 30", e1rm: 101, gain: 9,
             trend: [92, 93, 95, 96, 97, 98, 100, 101],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["75×10", "75×10", "75×8"]), LiftSession(date: "Mon, Nov 23", sets: ["75×10", "75×9", "75×8"]), LiftSession(date: "Wed, Nov 18", sets: ["70×10", "70×10", "70×10"])],
             repBests: [(5, 90), (8, 85), (10, 75), (12, 70)], volume: "2,325", primary: "Upper chest", secondary: "front delts and triceps",
             steps: ["Set the bench to about 30°.", "Start with the dumbbells over your shoulders, palms forward.", "Lower them to the sides of your upper chest.", "Press up and in until they nearly touch."],
             cue: "Shoulder blades stay back against the bench.", mistake: "A bench set too steep, which turns it into a shoulder press.", restSeconds: 120),
        Lift(id: "fly", name: "Cable Fly", kit: "Cable", sets: 3, reps: 12, today: 35, best: 40, bestReps: 10, bestWhen: "Oct 21", e1rm: 53, gain: 4,
             trend: [49, 49, 50, 50, 51, 52, 52, 53],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["35×12", "35×12", "35×10"]), LiftSession(date: "Mon, Nov 23", sets: ["35×12", "35×11", "35×10"])],
             repBests: [(10, 40), (12, 35), (15, 30)], volume: "1,190", primary: "Chest", secondary: "front delts",
             steps: ["Set both pulleys at shoulder height. Take a split stance.", "Elbows soft, sweep your hands together in front of your chest.", "Squeeze for a second, then open slowly to a stretch."],
             cue: "Hug a tree. The elbow angle never changes.", mistake: "Bending the elbows as you go, which turns it into a press.", restSeconds: 90),
        Lift(id: "ohp", name: "Seated OHP", kit: "Barbell", sets: 4, reps: 8, today: 140, best: 155, bestReps: 5, bestWhen: "Nov 2", e1rm: 180, gain: 12,
             trend: [168, 170, 171, 173, 175, 176, 178, 180],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["135×8", "135×8", "135×7", "135×6"]), LiftSession(date: "Mon, Nov 23", sets: ["135×8", "135×7", "135×7", "130×6"])],
             repBests: [(5, 155), (8, 140), (10, 125)], volume: "3,915", primary: "Shoulders", secondary: "triceps and upper chest",
             steps: ["Sit tall, back on the pad, bar at chin height.", "Brace and press straight up.", "Move your head back as the bar passes, then lock out."],
             cue: "Ribs down. No leaning back to finish a rep.", mistake: "Arching the lower back to move more weight."),
        Lift(id: "lateral", name: "Lateral Raise", kit: "Dumbbells", sets: 3, reps: 15, today: 20, best: 25, bestReps: 12, bestWhen: "Oct 12", e1rm: 35, gain: 2,
             trend: [33, 33, 34, 34, 34, 35, 35, 35],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["20×15", "20×15", "20×12"])],
             repBests: [(12, 25), (15, 20)], volume: "840", primary: "Side delts", secondary: "upper traps",
             steps: ["Dumbbells at your sides, slight bend in the elbows.", "Raise them out to shoulder height.", "Lower over two to three seconds."],
             cue: "Lead with the elbows, not the hands.", mistake: "Swinging the weight up with your hips.", restSeconds: 90),
        Lift(id: "push", name: "Tricep Pushdown", kit: "Cable", sets: 3, reps: 12, today: 65, best: 70, bestReps: 10, bestWhen: "Nov 6", e1rm: 92, gain: 6,
             trend: [86, 87, 88, 88, 89, 90, 91, 92],
             history: [LiftSession(date: "Fri, Nov 27", sets: ["60×12", "60×12", "60×10"])],
             repBests: [(10, 70), (12, 60)], volume: "2,040", primary: "Triceps", secondary: "nothing else",
             steps: ["Elbows tucked at your sides.", "Push down until your arms are straight.", "Let it rise until your forearms pass parallel."],
             cue: "Only your forearms move.", mistake: "Elbows drifting forward so your body weight does the work.", restSeconds: 90),
    ]

    static let workoutName = "Push Day"

    enum DayState { case hit, rest, today }
    static let week: [(String, DayState)] = [("T", .hit), ("W", .rest), ("T", .hit), ("F", .hit), ("S", .hit), ("S", .hit), ("M", .today)]
    static let streak = 23

    struct ProgramDay: Identifiable { let day: String; let name: String; let note: String; let state: State; var id: String { day + name }
        enum State { case past, today, upcoming } }
    static let program: [ProgramDay] = [
        ProgramDay(day: "Fri", name: "Push", note: "13,900 lb", state: .past),
        ProgramDay(day: "Sat", name: "Legs", note: "22,600 lb", state: .past),
        ProgramDay(day: "Sun", name: "Pull", note: "14,200 lb", state: .past),
        ProgramDay(day: "Mon", name: "Push", note: "", state: .today),
        ProgramDay(day: "Tue", name: "Legs", note: "Tomorrow", state: .upcoming),
        ProgramDay(day: "Wed", name: "Rest", note: "", state: .upcoming),
    ]

    struct Record: Identifiable { let lift: String; let when: String; let weight: Int; let gain: Int; var id: String { lift } }
    static let records: [Record] = [
        Record(lift: "Bench Press", when: "Nov 18", weight: 245, gain: 5),
        Record(lift: "Back Squat", when: "Nov 25", weight: 365, gain: 10),
        Record(lift: "Deadlift", when: "Nov 10", weight: 445, gain: 10),
        Record(lift: "Overhead Press", when: "Nov 2", weight: 165, gain: 5),
    ]

    // MARK: Eat
    static let calorieGoal = 2680, eaten = 1842, burned = 482
    static var caloriesLeft: Int { calorieGoal - eaten + burned }
    struct Macro: Identifiable { let name: String; let value: Int; let goal: Int; var id: String { name } }
    static let macros = [Macro(name: "Protein", value: 148, goal: 200), Macro(name: "Carbs", value: 186, goal: 280), Macro(name: "Fat", value: 52, goal: 78)]

    struct Food: Identifiable, Hashable { let name: String; let serving: String; let kcal: Int; var macros: String = ""; var id: String { name } }
    struct Meal: Identifiable { let name: String; let foods: [Food]; var id: String { name }; var kcal: Int { foods.reduce(0) { $0 + $1.kcal } } }
    static let meals: [Meal] = [
        Meal(name: "Breakfast", foods: [Food(name: "Greek yogurt and berries", serving: "8 oz", kcal: 220), Food(name: "Espresso with oat milk", serving: "6 oz", kcal: 92), Food(name: "3 eggs, scrambled", serving: "3 large", kcal: 300)]),
        Meal(name: "Lunch", foods: [Food(name: "Chicken bowl, brown rice", serving: "12 oz", kcal: 620), Food(name: "Apple", serving: "1 medium", kcal: 120)]),
        Meal(name: "Dinner", foods: []),
        Meal(name: "Snacks", foods: [Food(name: "Whey protein shake", serving: "1 scoop", kcal: 180), Food(name: "Almonds", serving: "1 oz", kcal: 170), Food(name: "RX Bar", serving: "1 bar", kcal: 210)]),
    ]
    static let recentFoods: [Food] = [
        Food(name: "Grilled chicken breast", serving: "6 oz", kcal: 280, macros: "P 52 · C 0 · F 6"),
        Food(name: "Whey protein shake", serving: "1 scoop", kcal: 180, macros: "P 30 · C 6 · F 3"),
        Food(name: "Greek yogurt, plain", serving: "6 oz", kcal: 150, macros: "P 22 · C 8 · F 0"),
        Food(name: "Cottage cheese", serving: "1 cup", kcal: 180, macros: "P 24 · C 8 · F 5"),
        Food(name: "Jasmine rice, cooked", serving: "1 cup", kcal: 205, macros: "P 4 · C 45 · F 0"),
        Food(name: "Salmon fillet", serving: "6 oz", kcal: 350, macros: "P 38 · C 0 · F 22"),
    ]
    /// Days on target this week, oldest first. nil is today.
    static let eatWeek: [(String, Bool?)] = [("T", true), ("W", true), ("T", false), ("F", true), ("S", true), ("S", true), ("M", nil)]

    // MARK: Health
    static let readiness = 78
    struct Vital: Identifiable { let name: String; let value: String; let unit: String; let normal: String; let ok: Bool; var id: String { name } }
    static let vitals = [
        Vital(name: "HRV", value: "64", unit: "ms", normal: "52–70", ok: true),
        Vital(name: "Resting heart rate", value: "58", unit: "bpm", normal: "56–62", ok: true),
        Vital(name: "Sleep", value: "7:24", unit: "h", normal: "6:50–7:40", ok: true),
        Vital(name: "Respiratory rate", value: "15.9", unit: "/min", normal: "14–15.5", ok: false),
    ]
    /// Two weeks of nights in hours, last night last (7:24 matches Today).
    static let sleepNights: [Double] = [7.4, 6.9, 7.8, 5.6, 7.2, 8.1, 7.0, 6.4, 7.6, 7.9, 5.8, 7.3, 7.1, 7.4]
    static let weighIns: [Double] = [186.1, 185.8, 186.0, 185.6, 185.3, 185.5, 185.0, 184.9, 185.0, 184.6, 184.5, 184.7, 184.2]
    struct Measure: Identifiable { let name: String; let value: String; let unit: String; let change: String; var id: String { name } }
    static let measures = [
        Measure(name: "Body fat", value: "14.8", unit: "%", change: "−0.3"),
        Measure(name: "Lean mass", value: "157.0", unit: "lb", change: "+0.2"),
        Measure(name: "Waist", value: "32.5", unit: "in", change: "−0.2"),
        Measure(name: "Chest", value: "42.1", unit: "in", change: "+0.1"),
        Measure(name: "Arms", value: "15.6", unit: "in", change: "+0.2"),
    ]
    struct Supplement: Identifiable { let name: String; let dose: String; var taken: Bool; var id: String { name } }
    struct Slot: Identifiable { let name: String; var items: [Supplement]; var id: String { name } }
    static let slots = [
        Slot(name: "Morning", items: [Supplement(name: "Creatine", dose: "5 g", taken: true), Supplement(name: "Vitamin D3", dose: "5,000 IU", taken: true), Supplement(name: "Omega-3", dose: "2 g", taken: true), Supplement(name: "Magnesium glycinate", dose: "400 mg", taken: true)]),
        Slot(name: "Before training", items: [Supplement(name: "Caffeine", dose: "200 mg", taken: true), Supplement(name: "Beta-alanine", dose: "3.2 g", taken: true)]),
        Slot(name: "Night", items: [Supplement(name: "Zinc", dose: "25 mg", taken: true), Supplement(name: "Ashwagandha", dose: "600 mg", taken: false), Supplement(name: "L-theanine", dose: "200 mg", taken: false)]),
    ]
    struct Regimen: Identifiable { let name: String; let detail: String; let week: Int; let of: Int; var id: String { name } }
    static let protocols = [
        Regimen(name: "TRT · Test cyp", detail: "100 mg · Mon, Thu · next Thu", week: 14, of: 26),
        Regimen(name: "GLP-1 microdose", detail: "0.25 mg · Sundays · next Sun", week: 6, of: 12),
        Regimen(name: "Creatine loading", detail: "5 g · daily", week: 3, of: 4),
    ]
    struct Marker: Identifiable, Hashable {
        let id: String; let name: String; let value: Double; let display: String; let unit: String
        let rangeText: String; let scale: ClosedRange<Double>; let ok: ClosedRange<Double>; let history: [(Double, String)]
        var inRange: Bool { ok.contains(value) }
        var verdict: String { inRange ? "In range" : value > ok.upperBound ? "Above" : "Below" }
        static func == (a: Marker, b: Marker) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }
    static let markers = [
        Marker(id: "ldl", name: "LDL", value: 118, display: "118", unit: "mg/dL", rangeText: "Under 100", scale: 0...200, ok: 0...100, history: [(128, "Aug 30"), (124, "Dec 2"), (118, "Mar 18")]),
        Marker(id: "fer", name: "Ferritin", value: 42, display: "42", unit: "ng/mL", rangeText: "50 to 400", scale: 0...450, ok: 50...400, history: [(38, "Aug 30"), (40, "Dec 2"), (42, "Mar 18")]),
        Marker(id: "tes", name: "Testosterone", value: 742, display: "742", unit: "ng/dL", rangeText: "264 to 916", scale: 0...1100, ok: 264...916, history: [(688, "Aug 30"), (710, "Dec 2"), (742, "Mar 18")]),
        Marker(id: "vd", name: "Vitamin D", value: 58, display: "58", unit: "ng/mL", rangeText: "30 to 100", scale: 0...120, ok: 30...100, history: [(44, "Aug 30"), (51, "Dec 2"), (58, "Mar 18")]),
        Marker(id: "hdl", name: "HDL", value: 62, display: "62", unit: "mg/dL", rangeText: "Over 40", scale: 0...100, ok: 40...100, history: [(58, "Aug 30"), (60, "Dec 2"), (62, "Mar 18")]),
        Marker(id: "a1c", name: "HbA1c", value: 5.2, display: "5.2", unit: "%", rangeText: "Under 5.7", scale: 4...7, ok: 4...5.7, history: [(5.3, "Aug 30"), (5.2, "Dec 2"), (5.2, "Mar 18")]),
        Marker(id: "ck", name: "Creatine kinase (CK)", value: 612, display: "612", unit: "U/L", rangeText: "30 to 220", scale: 0...800, ok: 30...220, history: [(240, "Aug 30"), (188, "Dec 2"), (612, "Mar 18")]),
        Marker(id: "cre", name: "Creatinine", value: 1.28, display: "1.28", unit: "mg/dL", rangeText: "0.7 to 1.2", scale: 0.4...1.8, ok: 0.7...1.2, history: [(1.12, "Aug 30"), (1.21, "Dec 2"), (1.28, "Mar 18")]),
    ]

    // MARK: Profile
    /// Last 35 days: 0 rest, 1 partial, 2 trained, 3 record.
    static let calendar = [2, 2, 1, 2, 3, 2, 0, 2, 2, 2, 0, 2, 3, 2, 2, 1, 2, 2, 2, 2, 0, 2, 3, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2]
    struct Badge: Identifiable { let mark: String; let name: String; let gold: Bool; let locked: Bool; let note: String; let detail: String; var id: String { name } }
    static let badges = [
        Badge(mark: "PR", name: "First record", gold: true, locked: false, note: "Earned Sep 4", detail: "Beat your best on any lift."),
        Badge(mark: "30", name: "30-day streak", gold: false, locked: false, note: "Earned Oct 28", detail: "Train on every planned day for 30 days in a row. Next tier at 60 days: you are 23 days in."),
        Badge(mark: "7×", name: "Perfect week", gold: false, locked: false, note: "Earned 4 times", detail: "Hit every planned workout in a week."),
        Badge(mark: "5A", name: "Early bird", gold: false, locked: false, note: "Earned Nov 2", detail: "Finish a workout before 7 AM."),
        Badge(mark: "P", name: "Protein pro", gold: true, locked: false, note: "Earned Nov 20", detail: "Hit your protein goal 14 days in a row."),
        Badge(mark: "H₂O", name: "Hydrated", gold: false, locked: true, note: "12 of 30 days", detail: "Hit your water goal 30 days in a row."),
    ]
}
