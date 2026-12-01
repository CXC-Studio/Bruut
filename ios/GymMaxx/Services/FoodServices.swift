import Foundation
import UIKit

/// Looks up a packaged food by its barcode. The app ships with a mock;
/// a real database plugs in here without touching the screens.
protocol BarcodeFoodLookup {
    func food(for barcode: String) async throws -> Mock.Food?
}

/// Guesses what's on a plate from a photo. Results are always shown for
/// you to confirm or edit before anything is logged.
protocol PlatePhotoEstimator {
    func estimate(_ image: UIImage) async throws -> [PlateGuess]
}

struct PlateGuess: Identifiable, Hashable {
    var id = UUID()
    var food: Mock.Food
    /// 0...1, shown as High, Medium or Low.
    var confidence: Double

    var confidenceLabel: String { confidence >= 0.75 ? "High" : confidence >= 0.5 ? "Medium" : "Low" }
}

enum FoodServices {
    static var barcode: any BarcodeFoodLookup = MockBarcodeLookup()
    static var photo: any PlatePhotoEstimator = MockPhotoEstimator()
}

/// Sample products so scanning works end to end with no account or key.
struct MockBarcodeLookup: BarcodeFoodLookup {
    static let sample = "0850000428004"
    private let catalog: [String: Mock.Food] = [
        "0850000428004": Mock.Food(name: "Fairlife Core Power, chocolate", serving: "1 bottle (14 oz)", kcal: 230, macros: "P 42 · C 8 · F 4"),
        "0722252100900": Mock.Food(name: "RX Bar, chocolate sea salt", serving: "1 bar", kcal: 210, macros: "P 12 · C 23 · F 9"),
        "0818290011701": Mock.Food(name: "Chobani Greek yogurt, plain", serving: "5.3 oz", kcal: 80, macros: "P 15 · C 6 · F 0"),
    ]

    func food(for barcode: String) async throws -> Mock.Food? {
        try await Task.sleep(for: .milliseconds(350))
        return catalog[barcode]
    }
}

/// Returns a fixed plate so the confirm flow can be built and tested.
struct MockPhotoEstimator: PlatePhotoEstimator {
    func estimate(_ image: UIImage) async throws -> [PlateGuess] {
        try await Task.sleep(for: .milliseconds(700))
        return [
            PlateGuess(food: Mock.Food(name: "Grilled chicken breast", serving: "6 oz", kcal: 280, macros: "P 52 · C 0 · F 6"), confidence: 0.86),
            PlateGuess(food: Mock.Food(name: "White rice", serving: "1 cup", kcal: 205, macros: "P 4 · C 45 · F 0"), confidence: 0.72),
            PlateGuess(food: Mock.Food(name: "Broccoli", serving: "1 cup", kcal: 55, macros: "P 4 · C 11 · F 1"), confidence: 0.64),
        ]
    }
}
