import Foundation

// Demo data ported from the web prototype (src/lib/mock.ts).
// Weights in lb, fluids in fl oz.

struct ScoreComponent: Identifiable {
    let name: String
    let value: Int
    let weight: Int
    let accent: Accent
    var id: String { name }
}

struct Macro: Identifiable {
    let name: String
    let value: Int
    let goal: Int
    let accent: Accent
    var id: String { name }
    var progress: Double { min(Double(value) / Double(goal), 1) }
}

struct Metric: Identifiable {
    let name: String
    let symbol: String
    let value: String
    let unit: String?
    let detail: String
    let progress: Double?
    let accent: Accent
    var id: String { name }
}

struct Trend: Identifiable {
    let name: String
    let value: String
    let detail: String
    let points: [Double]
    let accent: Accent
    var id: String { name }
}

struct Streak: Identifiable {
    let name: String
    let days: Int
    let symbol: String
    let accent: Accent
    var id: String { name }
}

struct PlannedWorkout {
    let name: String
    let block: String
    let muscles: [String]
    let minutes: Int
    let calories: Int
    let lifts: Int
}

enum Mock {
    static let firstName = "Skyler"
    static let initials = "S"

    static let score = 84
    static let scoreDelta = 6
    static let scoreBreakdown: [ScoreComponent] = [
        .init(name: "Training", value: 92, weight: 30, accent: .cyan),
        .init(name: "Nutrition", value: 78, weight: 25, accent: .amber),
        .init(name: "Hydration", value: 60, weight: 15, accent: .cyan),
        .init(name: "Supplements", value: 88, weight: 15, accent: .violet),
        .init(name: "Sleep", value: 90, weight: 15, accent: .mint),
    ]

    static let insight = "320 cal under goal. A 6 oz chicken bowl closes the gap."

    static let calorieGoal = 2680
    static let caloriesEaten = 1842
    static let caloriesBurned = 482
    static var caloriesLeft: Int { calorieGoal - caloriesEaten + caloriesBurned }

    static let macros: [Macro] = [
        .init(name: "Protein", value: 148, goal: 200, accent: .cyan),
        .init(name: "Carbs", value: 186, goal: 280, accent: .amber),
        .init(name: "Fat", value: 52, goal: 78, accent: .violet),
    ]

    static let streaks: [Streak] = [
        .init(name: "Training", days: 23, symbol: "flame.fill", accent: .amber),
        .init(name: "Nutrition", days: 11, symbol: "leaf.fill", accent: .mint),
        .init(name: "Supps", days: 18, symbol: "pills.fill", accent: .violet),
    ]

    static let workout = PlannedWorkout(
        name: "Push Day",
        block: "Push · Week 4",
        muscles: ["Chest", "Shoulders", "Triceps"],
        minutes: 58,
        calories: 410,
        lifts: 6
    )

    static let metrics: [Metric] = [
        .init(name: "Steps", symbol: "figure.walk", value: "8,421", unit: nil, detail: "of 10,000", progress: 0.84, accent: .mint),
        .init(name: "Water", symbol: "drop.fill", value: "58", unit: "oz", detail: "of 96 oz", progress: 0.60, accent: .cyan),
        .init(name: "Weight", symbol: "scalemass.fill", value: "184.2", unit: "lb", detail: "−0.6 lb today", progress: nil, accent: .violet),
        .init(name: "Active", symbol: "flame.fill", value: "482", unit: "cal", detail: "of 650 cal", progress: 0.74, accent: .amber),
    ]

    static let trends: [Trend] = [
        .init(name: "Weight", value: "184.2 lb", detail: "−1.9 lb · 30d", points: [186.1, 185.6, 185.3, 184.9, 185.0, 184.5, 184.2], accent: .violet),
        .init(name: "Volume", value: "17,000 lb", detail: "+18% w/w", points: [12.1, 14.0, 11.8, 15.4, 13.7, 16.2, 17.0], accent: .cyan),
        .init(name: "Macros", value: "92%", detail: "7-day adherence", points: [78, 82, 75, 88, 90, 84, 92], accent: .mint),
    ]

    static var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case ..<12: "Good morning"
        case ..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    static var dateLine: String {
        Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }
}
