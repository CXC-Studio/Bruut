import Foundation
import HealthKit
import Observation

/// A food another app saved to Apple Health, like MyFitnessPal or Cal AI.
struct ImportedFood: Identifiable, Hashable {
    var id: String
    var name: String
    var kcal: Int
    var protein: Int
    var source: String
    var meal: String
}

/// Brings in meals other apps logged. Food stays lite in Bruut: you keep
/// the food app you like and the totals show up here.
protocol MealImporter {
    func requestAccess() async throws
    func foods(on day: Date) async throws -> [ImportedFood]
}

/// Reads food entries from Apple Health on the phone. Read only.
struct HealthKitMealImporter: MealImporter {
    private let store = HKHealthStore()
    private let energy = HKQuantityType(.dietaryEnergyConsumed)
    private let protein = HKQuantityType(.dietaryProtein)

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [], read: [energy, protein])
    }

    func foods(on day: Date) async throws -> [ImportedFood] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? day
        let range = HKQuery.predicateForSamples(withStart: start, end: end)
        let bundle = Bundle.main.bundleIdentifier ?? ""
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.correlation(type: HKCorrelationType(.food), predicate: range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let found = try await descriptor.result(for: store)
        return found.compactMap { food -> ImportedFood? in
            let source = food.sourceRevision.source
            guard source.bundleIdentifier != bundle else { return nil }
            let kcal = food.objects(for: energy).compactMap { ($0 as? HKQuantitySample)?.quantity.doubleValue(for: .kilocalorie()) }.reduce(0, +)
            let grams = food.objects(for: protein).compactMap { ($0 as? HKQuantitySample)?.quantity.doubleValue(for: .gram()) }.reduce(0, +)
            let name = food.metadata?[HKMetadataKeyFoodType] as? String ?? "Food"
            return ImportedFood(id: food.uuid.uuidString, name: name, kcal: Int(kcal.rounded()), protein: Int(grams.rounded()),
                                source: source.name, meal: Self.meal(for: food.startDate))
        }
    }

    private static func meal(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case ..<11: "Breakfast"
        case ..<16: "Lunch"
        case ..<21: "Dinner"
        default: "Snacks"
        }
    }
}

/// Sample import for the simulator and UI tests.
struct MockMealImporter: MealImporter {
    func requestAccess() async throws {}
    func foods(on day: Date) async throws -> [ImportedFood] {
        [ImportedFood(id: "mfp-1", name: "Chicken bowl, brown rice", kcal: 620, protein: 48, source: "MyFitnessPal", meal: "Lunch")]
    }
}

/// Today's imported foods, kept in memory and refreshed from Health.
@Observable
final class MealImports {
    static let shared = MealImports()
    /// Remembered, so meals keep counting after a relaunch without asking again.
    static let connectedKey = "mealImportsConnected"
    private(set) var foods: [ImportedFood] = []
    private(set) var connected = !Motion.uiTesting && UserDefaults.standard.bool(forKey: MealImports.connectedKey)

    /// Only Apple Health. A phone without it has nothing to bring in, and
    /// sample meals never count as yours outside the screenshot walk.
    private var importer: any MealImporter {
        Motion.uiTesting ? MockMealImporter() : HealthKitMealImporter()
    }

    func connect() async {
        try? await importer.requestAccess()
        connected = true
        if !Motion.uiTesting { UserDefaults.standard.set(true, forKey: Self.connectedKey) }
        await refresh()
    }

    func refresh() async {
        guard connected else { return }
        foods = (try? await importer.foods(on: .now)) ?? []
    }

    func foods(in meal: String) -> [ImportedFood] { foods.filter { $0.meal == meal } }
}
