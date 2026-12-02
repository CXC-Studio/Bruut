import SwiftUI

/// Search with history first, one-tap + onto a plate, log several at once.
/// Only the screenshot walk opens it: nothing here saves a food yet (the
/// foods, barcode and photo are samples), so Eat shows no way in for real accounts.
struct AddFoodView: View {
    let meal: String
    /// Opens straight into the scanner or the camera from Eat's quick-log row.
    var opening: Opening = .search
    enum Opening { case search, scan, photo }
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var filter = "Recent"
    @State private var plate: [Mock.Food] = []
    @State private var serving: Mock.Food?
    @State private var scanning = false
    @State private var photographing = false

    private var results: [Mock.Food] {
        query.isEmpty ? Mock.recentFoods : Mock.recentFoods.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    searchField
                    otherWays
                    filters
                    history
                }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .bruutBackground()
            .navigationTitle("Add to \(meal.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("close")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !plate.isEmpty { plateTray.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .sprintAnimation(Motion.settle, value: plate.count)
            .sheet(item: $serving) { food in
                ServingSheet(food: food, meal: meal) { add(food) }
            }
            .onAppear {
                switch opening {
                case .scan: scanning = true
                case .photo: photographing = true
                case .search: break
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScanFoodView { food in if !plate.contains(food) { plate.append(food) } }
            }
            .sheet(isPresented: $photographing) {
                PhotoMealView { foods in plate.append(contentsOf: foods.filter { !plate.contains($0) }) }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Space.g2) {
            Image(systemName: "magnifyingglass").foregroundStyle(Sprint.muted).accessibilityHidden(true)
            TextField("Search foods", text: $query)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("foodSearch")
        }
        .padding(.horizontal, Space.g3)
        .frame(height: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }

    /// The two ways to log without typing, as rows on one board.
    private var otherWays: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { scanning = true } label: {
                BoardRow(icon: "barcode.viewfinder", title: "Scan a barcode", detail: "Packaged food", chevron: true)
            }
            .pressFeel()
            .accessibilityLabel("Scan a barcode")
            .accessibilityIdentifier("scanBarcode")
            Button { photographing = true } label: {
                BoardRow(icon: "camera.fill", title: "Snap a meal", detail: "Photo, then check it", chevron: true, divider: false)
            }
            .pressFeel()
            .accessibilityLabel("Snap a meal")
            .accessibilityIdentifier("photoMeal")
        }
        .boardCard()
    }

    private var filters: some View {
        HStack(spacing: Space.g2) {
            ForEach(["Recent", "Frequent", "My foods"], id: \.self) { f in
                Chip(title: f, selected: filter == f, small: true) {
                    guard filter != f else { return }
                    Feel.selection()
                    filter = f
                }
            }
        }
    }

    private var history: some View {
        Board("From your history") {
            Text(results.count == 1 ? "1 food" : "\(results.count) foods").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            ForEach(Array(results.enumerated()), id: \.element.id) { i, food in
                resultRow(food, index: i, divider: i < results.count - 1)
            }
        }
    }

    /// One food: tap the row for the serving pad, tap + to put it on the
    /// plate (a white tick once it's there).
    private func resultRow(_ food: Mock.Food, index i: Int, divider: Bool) -> some View {
        let on = plate.contains(food)
        return HStack(spacing: 0) {
            Button { serving = food } label: {
                BoardRow(title: food.name, detail: "\(food.serving) · \(food.macros)", value: "\(food.kcal) kcal", divider: false)
            }
            .pressFeel()
            .accessibilityIdentifier("food-\(i)")
            Button { add(food) } label: {
                Image(systemName: on ? "checkmark" : "plus")
                    .font(.system(size: 14, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(on ? Color.black : Color.white)
                    .frame(width: 34, height: 34)
                    .background(on ? Color.white : Color.white.opacity(0.08), in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .padding(.trailing, Space.g2)
            .accessibilityLabel(on ? "Take \(food.name) off the plate" : "Add \(food.name)")
            .accessibilityIdentifier("quickAdd-\(i)")
        }
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
    }

    /// The plate so far, and the screen's one action: log it to the meal.
    private var plateTray: some View {
        let count = plate.count == 1 ? "1 food" : "\(plate.count) foods"
        let kcal = plate.reduce(0) { $0 + $1.kcal }
        return ActionButton(title: "Log to \(meal.lowercased())", detail: "\(count) · \(kcal.grouped) kcal", trailing: .check) {
            Feel.entered()
            dismiss()
        }
        .accessibilityIdentifier("logPlate")
        .padding(.horizontal, Space.gutter - 12)
        .background {
            LinearGradient(colors: [Sprint.bg.opacity(0), Sprint.bg], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plateTray")
    }

    private func add(_ food: Mock.Food) {
        if let i = plate.firstIndex(of: food) {
            plate.remove(at: i)
            Feel.selection()
        } else {
            plate.append(food)
            Feel.entered()
        }
    }
}

/// Serving pad, as a form sheet. Starts at last time's amount and shows
/// what's left after, in amber with a warning mark if it puts you over.
struct ServingSheet: View {
    let food: Mock.Food
    let meal: String
    let onAdd: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount = "6"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var unit = "oz"

    private var ounces: Double {
        let v = Double(amount) ?? 0
        return unit == "oz" ? v : v / 28.35
    }
    private var kcal: Int { Int((Double(food.kcal) / 6 * ounces).rounded()) }
    private var after: Int { (FoodToday.target.map { FoodToday.left(target: $0, eaten: FoodToday.eaten) } ?? 0) - kcal }

    private var leavesText: Text {
        let lead: Text = Text("Leaves \(after.grouped) kcal").fontWeight(.semibold)
        guard after < 0 else { return lead.foregroundStyle(Color.white) }
        let mark: Text = Text(Image(systemName: "exclamationmark.triangle.fill"))
        return Text("\(mark) \(lead) · over today's goal").foregroundStyle(Sprint.amber)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Last time: \(food.serving)").tSub()
                amountRow
                leavesText
                    .font(.footnote.weight(.medium))
                    .accessibilityIdentifier("leavesAfter")
                NumberPad(keys: [
                    .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "oz", role: .fn),
                    .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "g", role: .fn),
                    .init(id: "7"), .init(id: "8"), .init(id: "9"), .init(id: "⌫", role: .fn),
                ], height: 42, pressed: [unit]) { key in
                    Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                        switch key {
                        case "oz", "g": unit = key
                        case "⌫": amount = String(amount.dropLast())
                        default: if amount.count < 4 { amount = (amount == "0" ? "" : amount) + key }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g2)
            .navigationTitle(food.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("servingCancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                ActionButton(title: "Add", detail: "\(kcal) kcal to \(meal.lowercased())", trailing: .check) {
                    onAdd()
                    dismiss()
                }
                .accessibilityIdentifier("addServing")
                .padding(.horizontal, Space.gutter - 12)
            }
        }
        .bruutSheet([.medium, .large])
    }

    private var amountRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
            Text(amount.isEmpty ? "0" : amount)
                .font(.numeralHero)
                .contentTransition(.numericText())
            Text(unit).tTitle().foregroundStyle(Sprint.muted)
            Spacer()
            Text("\(kcal)")
                .font(.numeralRow)
                .contentTransition(.numericText(value: Double(kcal)))
            UnitText("kcal")
        }
        .accessibilityElement(children: .combine)
    }
}
