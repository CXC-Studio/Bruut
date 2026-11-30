import Foundation

struct FoodItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let portion: String?
    let calories: Int
    let protein: Int
    let carbs: Int
    let fat: Int

    var macroLine: String {
        [portion, "P \(protein) · C \(carbs) · F \(fat)"].compactMap(\.self).joined(separator: " · ")
    }
}

struct Meal: Identifiable, Hashable {
    let name: String
    let symbol: String
    var items: [FoodItem]
    var id: String { name }
    var calories: Int { items.map(\.calories).reduce(0, +) }
}

extension Mock {
    static let meals: [Meal] = [
        Meal(name: "Breakfast", symbol: "sunrise.fill", items: [
            FoodItem(name: "Greek Yogurt + Berries", portion: "8 oz", calories: 220, protein: 24, carbs: 28, fat: 4),
            FoodItem(name: "Espresso with oat milk", portion: "6 oz", calories: 92, protein: 2, carbs: 9, fat: 5),
            FoodItem(name: "3 Whole Eggs, scrambled", portion: nil, calories: 300, protein: 21, carbs: 2, fat: 22),
        ]),
        Meal(name: "Lunch", symbol: "sun.max.fill", items: [
            FoodItem(name: "Chicken Bowl, brown rice", portion: "12 oz", calories: 620, protein: 52, carbs: 64, fat: 14),
            FoodItem(name: "Sparkling water", portion: "12 oz", calories: 0, protein: 0, carbs: 0, fat: 0),
            FoodItem(name: "Apple", portion: "1 medium", calories: 120, protein: 0, carbs: 30, fat: 0),
        ]),
        Meal(name: "Dinner", symbol: "moon.stars.fill", items: []),
        Meal(name: "Snacks", symbol: "carrot.fill", items: [
            FoodItem(name: "Whey Protein Shake", portion: nil, calories: 180, protein: 30, carbs: 6, fat: 3),
            FoodItem(name: "Almonds", portion: "1 oz", calories: 170, protein: 6, carbs: 6, fat: 15),
            FoodItem(name: "RX Bar", portion: nil, calories: 210, protein: 12, carbs: 24, fat: 9),
        ]),
    ]

    static let suggestedFoods: [FoodItem] = [
        FoodItem(name: "Grilled Chicken", portion: "6 oz", calories: 280, protein: 52, carbs: 0, fat: 6),
        FoodItem(name: "Whey Protein Shake", portion: nil, calories: 180, protein: 30, carbs: 6, fat: 3),
        FoodItem(name: "Greek Yogurt", portion: "6 oz", calories: 150, protein: 22, carbs: 8, fat: 0),
        FoodItem(name: "Cottage Cheese", portion: "1 cup", calories: 180, protein: 24, carbs: 8, fat: 5),
    ]
}
