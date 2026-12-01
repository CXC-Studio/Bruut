import SwiftUI

/// Search with history first, one-tap + into a glass plate, log several at once.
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
                VStack(alignment: .leading, spacing: Space.g4) {
                    HStack(spacing: Space.g2) {
                        HStack(spacing: Space.g2) {
                            Image(systemName: "magnifyingglass").foregroundStyle(Sprint.muted)
                            TextField("Search foods", text: $query)
                                .textInputAutocapitalization(.never)
                                .accessibilityIdentifier("foodSearch")
                        }
                        .padding(.horizontal, Space.g3)
                        .frame(height: 44)
                        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        Button { scanning = true } label: {
                            Image(systemName: "barcode.viewfinder").font(.system(size: 18, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Scan a barcode")
                        .accessibilityIdentifier("scanBarcode")
                        Button { photographing = true } label: {
                            Image(systemName: "camera").font(.system(size: 17, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Photo of a meal")
                        .accessibilityIdentifier("photoMeal")
                    }
                    HStack(spacing: Space.g2) {
                        ForEach(["Recent", "Frequent", "My foods"], id: \.self) { f in
                            Button(f) { filter = f }
                                .buttonStyle(.sprint(filter == f ? .tint : .secondary, .small))
                        }
                    }
                    Text("From your history").tCap()
                    VStack(spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { i, food in
                            Row(divider: i < results.count - 1) {
                                Button { serving = food } label: {
                                    TitleSub(title: food.name, sub: "\(food.serving) · \(food.macros)")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("food-\(i)")
                            } trailing: {
                                HStack(spacing: Space.g3) {
                                    Text("\(food.kcal)").font(.subheadline.weight(.semibold)).monospacedDigit()
                                    Button { add(food) } label: {
                                        Image(systemName: plate.contains(food) ? "checkmark" : "plus")
                                            .font(.system(size: 14, weight: .bold))
                                            .contentTransition(.symbolEffect(.replace))
                                            .frame(width: 36, height: 36)
                                            .foregroundStyle(plate.contains(food) ? Sprint.coralInk : Sprint.coral)
                                            .background(plate.contains(food) ? Sprint.coral : Sprint.coralSoft, in: .circle)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Add \(food.name)")
                                    .accessibilityIdentifier("quickAdd-\(i)")
                                }
                            }
                        }
                    }
                }
                .sprintScreen()
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .navigationTitle("Add to \(meal.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("close")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !plate.isEmpty { plateTray.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(Motion.brisk, value: plate.count)
            .sensoryFeedback(.increase, trigger: plate.count)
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

    private var plateTray: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(plate.count == 1 ? "1 food" : "\(plate.count) foods").tTitle()
                    .contentTransition(.numericText(value: Double(plate.count)))
                Text("\(plate.reduce(0) { $0 + $1.kcal }.grouped) kcal").tCap()
            }
            Spacer()
            Button("Log to \(meal.lowercased())") { dismiss() }
                .buttonStyle(.glassProminent)
                .tint(Sprint.coral)
                .controlSize(.large)
                .accessibilityIdentifier("logPlate")
        }
        .padding(.leading, Space.g5)
        .padding(.trailing, Space.g2)
        .frame(height: 64)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Space.g3)
        .padding(.bottom, Space.g2)
        .accessibilityIdentifier("plateTray")
    }

    private func add(_ food: Mock.Food) {
        if let i = plate.firstIndex(of: food) { plate.remove(at: i) } else { plate.append(food) }
    }
}

/// Serving pad. Starts at last time's amount and shows what's left after,
/// in amber if it puts you over.
struct ServingSheet: View {
    let food: Mock.Food
    let meal: String
    let onAdd: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount = "6"
    @State private var unit = "oz"

    private var ounces: Double {
        let v = Double(amount) ?? 0
        return unit == "oz" ? v : v / 28.35
    }
    private var kcal: Int { Int((Double(food.kcal) / 6 * ounces).rounded()) }
    private var after: Int { Mock.caloriesLeft - kcal }

    private var leavesText: Text {
        let over = after < 0
        let lead: Text = Text("Leaves \(after.grouped) kcal")
            .foregroundStyle(over ? Sprint.amber : Color.white)
            .fontWeight(.semibold)
        return over ? Text("\(lead) · over today's goal") : lead
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                TitleSub(title: food.name, sub: "Last time: \(food.serving)")
                Spacer()
                CloseButton { dismiss() }
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(amount.isEmpty ? "0" : amount).nXL().contentTransition(.numericText())
                Text(unit).tTitle().foregroundStyle(Sprint.muted)
                Spacer()
                Text("\(kcal)").nM().contentTransition(.numericText(value: Double(kcal)))
                UnitText("kcal")
            }
            leavesText
                .tSub()
                .accessibilityIdentifier("leavesAfter")
            NumberPad(keys: [
                .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "oz", role: .fn),
                .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "g", role: .fn),
                .init(id: "7"), .init(id: "8"), .init(id: "9"), .init(id: "⌫", role: .fn),
            ], height: 42, pressed: [unit]) { key in
                withAnimation(Motion.brisk) {
                    switch key {
                    case "oz", "g": unit = key
                    case "⌫": amount = String(amount.dropLast())
                    default: if amount.count < 4 { amount = (amount == "0" ? "" : amount) + key }
                    }
                }
            }
            Button("Add to \(meal.lowercased())") { onAdd(); dismiss() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("addServing")
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g5)
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
        .presentationDragIndicator(.visible)
    }
}
