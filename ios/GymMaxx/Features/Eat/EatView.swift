import SwiftUI

struct EatView: View {
    @State private var meals = Mock.meals
    @State private var query = ""
    @State private var lastAdded: FoodItem.ID?

    private var allItems: [FoodItem] { meals.flatMap(\.items) }
    private var eaten: Int { allItems.map(\.calories).reduce(0, +) }
    private var budget: Int { Mock.calorieGoal + Mock.caloriesBurned }
    private var remaining: Int { budget - eaten }

    private var macros: [Macro] {
        [
            Macro(name: "Protein", value: allItems.map(\.protein).reduce(0, +), goal: 200, accent: .cyan),
            Macro(name: "Carbs", value: allItems.map(\.carbs).reduce(0, +), goal: 280, accent: .amber),
            Macro(name: "Fat", value: allItems.map(\.fat).reduce(0, +), goal: 78, accent: .violet),
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.stack) {
                    CalorieHero(remaining: remaining, eaten: eaten, budget: budget, macros: macros)
                        .padding(.horizontal, Layout.gutter)

                    SectionHeader(title: "Suggested for you")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(Mock.suggestedFoods) { food in
                                SuggestionCard(food: food) { add(food) }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .contentMargins(.horizontal, Layout.gutter, for: .scrollContent)

                    SectionHeader(title: "Today's Meals")
                        .padding(.horizontal, Layout.gutter)
                        .padding(.top, Layout.section - Layout.stack)
                    VStack(spacing: 10) {
                        ForEach(meals) { meal in
                            MealCard(meal: meal, highlighted: lastAdded)
                                .scrollDepth()
                        }
                    }
                    .padding(.horizontal, Layout.gutter)
                }
                .padding(.bottom, 40)
            }
            .background { AmbientBackground(lead: .amber) }
            .navigationTitle("Nutrition")
            .searchable(text: $query, prompt: "Search foods or brands")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Scan barcode", systemImage: "barcode.viewfinder") {}
                }
            }
            .sensoryFeedback(.success, trigger: lastAdded)
        }
    }

    private func add(_ food: FoodItem) {
        let copy = FoodItem(
            name: food.name, portion: food.portion, calories: food.calories,
            protein: food.protein, carbs: food.carbs, fat: food.fat
        )
        guard let index = meals.firstIndex(where: { $0.name == "Dinner" }) else { return }
        withAnimation(Motion.smooth) {
            meals[index].items.append(copy)
            lastAdded = copy.id
        }
    }
}

// MARK: - Hero

private struct CalorieHero: View {
    let remaining: Int
    let eaten: Int
    let budget: Int
    let macros: [Macro]

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Palette.amber.opacity(0.14), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: min(CGFloat(eaten) / CGFloat(budget), 1))
                        .stroke(
                            AngularGradient(colors: [Palette.amber, Palette.rose, Palette.amber], center: .center),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: Palette.amber.opacity(0.5), radius: 8)
                    VStack(spacing: 2) {
                        Text(remaining, format: .number)
                            .font(.metric(30))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(remaining)))
                        Text("kcal left").eyebrowStyle()
                    }
                }
                .frame(width: 140, height: 140)

                VStack(spacing: 8) {
                    row("Budget", budget, Palette.amber.opacity(0.5))
                    row("Food", eaten, Palette.amber)
                    row("Burned", Mock.caloriesBurned, Palette.mint, sign: "−")
                }
            }

            HStack(spacing: 14) {
                ForEach(macros) { macro in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(macro.value, format: .number)
                                .font(.metric(17))
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(macro.value)))
                            Text("/\(macro.goal)g").font(.caption).foregroundStyle(.secondary)
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(macro.accent.color.opacity(0.16))
                                Capsule()
                                    .fill(macro.accent.color.gradient)
                                    .frame(width: proxy.size.width * macro.progress)
                            }
                        }
                        .frame(height: 5)
                        Text(macro.name).eyebrowStyle()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.cyan)
                Text(Mock.insight)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 18, style: .continuous))
        }
        .padding(20)
        .surface(tint: Palette.amber)
        .animation(Motion.smooth, value: eaten)
    }

    private func row(_ label: String, _ value: Int, _ color: Color, sign: String = "") -> some View {
        HStack {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Text("\(sign)\(value.formatted())")
                .font(.metric(15))
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.white.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Suggestions

private struct SuggestionCard: View {
    let food: FoodItem
    let add: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(food.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Add \(food.name)", systemImage: "plus", action: add)
                    .labelStyle(.iconOnly)
                    .font(.system(size: 13, weight: .bold))
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(Palette.amber)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(food.calories, format: .number).font(.metric(20)).monospacedDigit()
                Text("kcal").font(.caption).foregroundStyle(.secondary)
            }
            Text("P \(food.protein) · C \(food.carbs) · F \(food.fat)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 170, height: 150, alignment: .topLeading)
        .surface(radius: Layout.tileRadius)
    }
}

// MARK: - Meals

private struct MealCard: View {
    let meal: Meal
    let highlighted: FoodItem.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(systemName: meal.symbol, tint: Palette.amber, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(meal.name).font(.body.weight(.semibold))
                    Text("\(meal.calories.formatted()) kcal")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(meal.calories)))
                }
                Spacer()
                Button("Add to \(meal.name)", systemImage: "plus") {}
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            }

            if meal.items.isEmpty {
                Text("Nothing logged yet")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.white.opacity(0.1), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
            } else {
                VStack(spacing: 0) {
                    ForEach(meal.items) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.subheadline).lineLimit(1)
                                Text(item.macroLine)
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(item.calories)")
                                .font(.metric(14, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 9)
                        .padding(.horizontal, 12)
                        .background(item.id == highlighted ? Palette.amber.opacity(0.12) : .clear)
                        .transition(.asymmetric(insertion: .push(from: .bottom), removal: .opacity))
                    }
                }
                .background(.white.opacity(0.03), in: .rect(cornerRadius: 14, style: .continuous))
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(16)
        .surface(radius: Layout.tileRadius)
    }
}

#Preview {
    EatView()
}
