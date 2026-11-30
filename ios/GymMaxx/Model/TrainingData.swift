import Foundation

struct WorkoutSet: Identifiable, Hashable {
    let id = UUID()
    var reps: Int
    var weight: Int
    var done: Bool
    let previousReps: Int
    let previousWeight: Int
}

struct Exercise: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let target: String
    let lastWeight: Int
    let suggestion: Int
    let personalBest: Int
    let isPRAttempt: Bool
    var sets: [WorkoutSet]

    var completedSets: Int { sets.filter(\.done).count }
}

struct PersonalRecord: Identifiable {
    let lift: String
    let weight: Int
    let when: String
    let progress: [Double]
    var id: String { lift }
}

struct Routine: Identifiable {
    let name: String
    let daysPerWeek: Int
    let lastDone: String
    let accent: Accent
    var id: String { name }
}

struct Session: Identifiable {
    let name: String
    let when: String
    let volume: String
    let prs: Int
    var id: String { when }
}

extension Mock {
    /// Sets not yet logged start pre-filled with last session's reps and
    /// today's suggested weight.
    private static func sets(_ previous: [(Int, Int)], logged: [(Int, Int)] = [], suggestion: Int) -> [WorkoutSet] {
        previous.enumerated().map { index, prev in
            if index < logged.count {
                return WorkoutSet(reps: logged[index].0, weight: logged[index].1, done: true, previousReps: prev.0, previousWeight: prev.1)
            }
            return WorkoutSet(reps: prev.0, weight: suggestion, done: false, previousReps: prev.0, previousWeight: prev.1)
        }
    }

    static let exercises: [Exercise] = [
        Exercise(
            name: "Barbell Bench Press", target: "4 × 6", lastWeight: 225, suggestion: 230, personalBest: 245, isPRAttempt: false,
            sets: sets([(6, 225), (6, 225), (5, 225), (5, 225)], logged: [(6, 225), (6, 230)], suggestion: 230)
        ),
        Exercise(
            name: "Incline DB Press", target: "3 × 10", lastWeight: 75, suggestion: 80, personalBest: 85, isPRAttempt: true,
            sets: sets([(10, 75), (10, 75), (8, 75)], suggestion: 80)
        ),
        Exercise(
            name: "Cable Fly", target: "3 × 12", lastWeight: 35, suggestion: 35, personalBest: 40, isPRAttempt: false,
            sets: sets([(12, 35), (12, 35), (10, 35)], suggestion: 35)
        ),
        Exercise(
            name: "Seated OHP", target: "4 × 8", lastWeight: 135, suggestion: 140, personalBest: 155, isPRAttempt: false,
            sets: sets([(8, 135), (8, 135), (7, 135), (6, 135)], suggestion: 140)
        ),
        Exercise(
            name: "Lateral Raise", target: "3 × 15", lastWeight: 20, suggestion: 20, personalBest: 25, isPRAttempt: false,
            sets: sets([(15, 20), (15, 20), (12, 20)], suggestion: 20)
        ),
        Exercise(
            name: "Tricep Pushdown", target: "3 × 12", lastWeight: 60, suggestion: 65, personalBest: 70, isPRAttempt: false,
            sets: sets([(12, 60), (12, 60), (10, 60)], suggestion: 65)
        ),
    ]

    static let personalRecords: [PersonalRecord] = [
        .init(lift: "Bench", weight: 245, when: "12d ago", progress: [205, 215, 225, 230, 235, 240, 245]),
        .init(lift: "Squat", weight: 365, when: "5d ago", progress: [305, 315, 325, 335, 345, 355, 365]),
        .init(lift: "Deadlift", weight: 445, when: "20d ago", progress: [385, 395, 405, 415, 425, 435, 445]),
        .init(lift: "OHP", weight: 165, when: "This week", progress: [135, 140, 145, 150, 155, 160, 165]),
    ]

    static let routines: [Routine] = [
        .init(name: "Push / Pull / Legs", daysPerWeek: 6, lastDone: "Yesterday", accent: .cyan),
        .init(name: "Upper / Lower", daysPerWeek: 4, lastDone: "3d ago", accent: .violet),
        .init(name: "Full Body Strength", daysPerWeek: 3, lastDone: "Last week", accent: .mint),
    ]

    static let sessions: [Session] = [
        .init(name: "Pull Day", when: "Yesterday · 1h 02m", volume: "14,200 lb", prs: 1),
        .init(name: "Leg Day", when: "2d ago · 1h 14m", volume: "22,600 lb", prs: 0),
        .init(name: "Push Day", when: "3d ago · 56m", volume: "13,900 lb", prs: 2),
    ]
}
