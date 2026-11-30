import Foundation

struct Supplement: Identifiable, Hashable {
    let name: String
    let dose: String
    var taken: Bool
    var id: String { name }
}

struct SupplementSlot: Identifiable, Hashable {
    let time: String
    let symbol: String
    var items: [Supplement]
    var id: String { time }
}

struct Biomarker: Identifiable {
    enum Status { case optimal, high, low }
    let name: String
    let value: String
    let unit: String
    let status: Status
    let range: String
    var id: String { name }
}

struct Measurement: Identifiable {
    let name: String
    let value: String
    let delta: String
    let isGood: Bool
    var id: String { name }
}

struct Protocol_: Identifiable {
    let name: String
    let schedule: String
    let dose: String
    let week: Int
    let totalWeeks: Int
    let accent: Accent
    var id: String { name }
}

extension Mock {
    static let steps = 8421
    static let stepGoal = 10000
    static let activeCalories = 482
    static let restingHeartRate = 58
    static let sleepHours = 7.4
    static let waterOz = 58
    static let waterGoalOz = 96

    /// Last 35 days, oldest first. 0 = missed, 1 = partial, 2 = hit, 3 = PR.
    static let calendarDays: [Int] = [
        2, 2, 1, 2, 3, 2, 0,
        2, 2, 2, 0, 2, 3, 2,
        2, 1, 2, 2, 2, 2, 0,
        2, 3, 2, 2, 2, 2, 1,
        2, 2, 2, 2, 2, 2, 2,
    ]

    static let supplementSlots: [SupplementSlot] = [
        SupplementSlot(time: "Morning", symbol: "sunrise.fill", items: [
            .init(name: "Creatine", dose: "5 g", taken: true),
            .init(name: "Vitamin D3", dose: "5,000 IU", taken: true),
            .init(name: "Omega-3", dose: "2 g", taken: true),
            .init(name: "Magnesium Glycinate", dose: "400 mg", taken: true),
        ]),
        SupplementSlot(time: "Pre-Workout", symbol: "bolt.fill", items: [
            .init(name: "Caffeine", dose: "200 mg", taken: true),
            .init(name: "Beta-Alanine", dose: "3.2 g", taken: true),
        ]),
        SupplementSlot(time: "Night", symbol: "moon.stars.fill", items: [
            .init(name: "Zinc", dose: "25 mg", taken: true),
            .init(name: "Ashwagandha", dose: "600 mg", taken: false),
            .init(name: "L-Theanine", dose: "200 mg", taken: false),
        ]),
    ]

    static let biomarkers: [Biomarker] = [
        .init(name: "Testosterone", value: "742", unit: "ng/dL", status: .optimal, range: "264–916"),
        .init(name: "Vitamin D", value: "58", unit: "ng/mL", status: .optimal, range: "30–100"),
        .init(name: "LDL Cholesterol", value: "118", unit: "mg/dL", status: .high, range: "< 100"),
        .init(name: "HDL", value: "62", unit: "mg/dL", status: .optimal, range: "> 40"),
        .init(name: "HbA1c", value: "5.2", unit: "%", status: .optimal, range: "< 5.7"),
        .init(name: "Ferritin", value: "42", unit: "ng/mL", status: .low, range: "50–400"),
    ]

    static let measurements: [Measurement] = [
        .init(name: "Weight", value: "184.2 lb", delta: "−0.6", isGood: true),
        .init(name: "Body Fat", value: "14.8%", delta: "−0.3", isGood: true),
        .init(name: "Lean Mass", value: "157.0 lb", delta: "+0.2", isGood: true),
        .init(name: "Waist", value: "32.5 in", delta: "−0.2", isGood: true),
        .init(name: "Chest", value: "42.1 in", delta: "+0.1", isGood: true),
        .init(name: "Arms", value: "15.6 in", delta: "+0.2", isGood: true),
    ]

    static let protocols: [Protocol_] = [
        .init(name: "TRT · Test Cyp", schedule: "Mon · Thu", dose: "100 mg", week: 14, totalWeeks: 26, accent: .cyan),
        .init(name: "GLP-1 Microdose", schedule: "Sunday", dose: "0.25 mg", week: 6, totalWeeks: 12, accent: .violet),
        .init(name: "Creatine Loading", schedule: "Daily", dose: "5 g", week: 3, totalWeeks: 4, accent: .mint),
    ]
}
