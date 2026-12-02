import SwiftUI

struct EatView: View {
    enum Mode: String, CaseIterable, Identifiable { case left = "Left", eaten = "Eaten"; var id: Self { self } }
    @State private var mode: Mode = .left
    @State private var addingTo: String?
    @State private var opening: AddFoodView.Opening = .search
    private var imports = MealImports.shared
    @State private var numbers = BodyNumbers.shared

    /// Bruut can't save a food yet: search, barcode, photo and the plate
    /// only run in the screenshot walk. Real accounts see what Apple Health
    /// has for today and no add buttons that go nowhere.
    private var canLog: Bool { Motion.uiTesting }

    /// Your calorie target, or nil until you set one or Health has enough to work it out.
    private var goal: Int? { FoodToday.target }
    private var eaten: Int { FoodToday.eaten }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                ScreenHeader(small: Day.today, title: "Eat")
                hero
                if canLog { quickLog }
                proteinNudge
                if let goal { MaintenanceNudge(target: goal) }
                importBar
                if canLog {
                    ForEach(Mock.meals) { meal in mealSection(meal) }
                } else {
                    healthMeals
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            // Pull to refresh: today's meals and the numbers the target
            // comes from, read from Apple Health again.
            await numbers.refresh()
            await imports.refresh()
        }
        .background(Sprint.bg)
        .task {
            if !numbers.loaded { await numbers.refresh() }
            await imports.refresh()
        }
        .fullScreenCover(item: Binding(get: { addingTo.map(MealTarget.init) }, set: { addingTo = $0?.id })) { target in
            AddFoodView(meal: target.id, opening: opening)
        }
    }

    /// The meal you're most likely logging, from the time of day.
    private var nowMeal: String {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 11 ? "Breakfast" : h < 15 ? "Lunch" : h < 21 ? "Dinner" : "Snacks"
    }

    /// Logging one tap from the top of Eat: search, barcode or a photo,
    /// into the meal for this time of day.
    private var quickLog: some View {
        HStack(spacing: Space.g2) {
            quickButton("Search", icon: "magnifyingglass", id: "quickSearch", tinted: true) { opening = .search }
            quickButton("Scan", icon: "barcode.viewfinder", id: "quickScan") { opening = .scan }
            quickButton("Photo", icon: "camera", id: "quickPhoto") { opening = .photo }
        }
    }

    private func quickButton(_ title: String, icon: String, id: String, tinted: Bool = false, _ set: @escaping () -> Void) -> some View {
        Button {
            set()
            addingTo = nowMeal
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tinted ? Sprint.coralInk : .white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(tinted ? Sprint.coral : Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "Search" ? "Search foods for \(nowMeal.lowercased())" : title == "Scan" ? "Scan a barcode" : "Photo of a meal")
        .accessibilityIdentifier(id)
    }

    /// Protein still to go, once there's a target and something counted today.
    @ViewBuilder private var proteinNudge: some View {
        if let target = FoodToday.proteinTarget, FoodToday.hasFood {
            let toGo = max(0, target - FoodToday.protein)
            if toGo > 0 {
                HStack(spacing: Space.g3) {
                    Image(systemName: "fork.knife").font(.system(size: 15, weight: .bold)).foregroundStyle(Sprint.coral)
                        .frame(width: 40, height: 40)
                        .background(Sprint.coralSoft, in: .rect(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(toGo) g protein to go").font(.subheadline.weight(.semibold))
                        Text(canLog ? "A 6 oz chicken breast covers it." : "Of your \(target) g, from what Apple Health has for today.").tSub()
                    }
                    Spacer(minLength: 0)
                    if canLog {
                        Button("Add") { opening = .search; addingTo = "Dinner" }
                            .buttonStyle(.sprint(.tint, .small))
                            .accessibilityIdentifier("nudgeAdd")
                    }
                }
                .padding(Space.g3)
                .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
            }
        }
    }

    /// The big number in the ring: what's left of the target, or what's eaten.
    private var bigText: String {
        if mode == .eaten { return eaten.grouped }
        guard let goal else { return "–" }
        return FoodToday.left(target: goal, eaten: eaten).grouped
    }

    /// The sum under the ring, so the big number never needs explaining.
    private var sumText: String {
        guard let goal else { return "Set a calorie target to see what's left." }
        if !FoodToday.hasFood { return "\(goal.grouped) target. Nothing counted yet today." }
        return "\(goal.grouped) − \(eaten.grouped) eaten"
    }

    /// Protein against its target once there is one. The screenshot walk
    /// keeps the mockup's three macros.
    private var macros: [Mock.Macro] {
        if Motion.uiTesting { return Mock.macros }
        guard let target = FoodToday.proteinTarget else { return [] }
        return [Mock.Macro(name: "Protein", value: FoodToday.protein, goal: target)]
    }

    /// The day as a ring: how much of the goal is eaten, with the number
    /// in the middle. Tap the ring to flip between left and eaten. Macros
    /// sit in a tray under it, and the week's on-target days close the card.
    private var hero: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let fraction: Double = goal.map { min(1, Double(eaten) / Double(max(1, $0))) } ?? 0
        let goalText = goal.map { "Goal \($0.grouped)" } ?? "Set a goal"
        return VStack(spacing: Space.g4) {
            HStack {
                Caps(text: "Today", color: Sprint.coral)
                Spacer(minLength: 0)
                NavigationLink { TargetsCalc() } label: {
                    HStack(spacing: 3) {
                        Text(goalText)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                    }
                    .tCap()
                    .frame(minHeight: 32)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(goal.map { "Goal \($0.grouped) calories. Change targets" } ?? "No calorie goal yet. Set targets")
                .accessibilityIdentifier("eatTargets")
            }
            Button {
                withAnimation(Motion.calm) { mode = mode == .left ? .eaten : .left }
            } label: {
                ZStack {
                    Circle().stroke(Sprint.s2, lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(LinearGradient(colors: [Sprint.coral.opacity(0.75), Sprint.coral], startPoint: .top, endPoint: .bottom),
                                style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(bigText).font(.display(52, .black)).monospacedDigit()
                            .contentTransition(.numericText())
                        HStack(spacing: 4) {
                            Caps(text: mode == .left ? "Calories left" : "Calories eaten")
                            Image(systemName: "arrow.left.arrow.right").font(.system(size: 8, weight: .heavy)).foregroundStyle(Sprint.faint)
                        }
                    }
                }
                .frame(width: 184, height: 184)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: mode)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Switches between calories left and calories eaten")
            .accessibilityIdentifier("eatToggle")
            Text(sumText).tSub()
            let macros = self.macros
            if !macros.isEmpty {
                HStack(alignment: .top, spacing: Space.g4) {
                    ForEach(macros) { m in
                        VStack(alignment: .leading, spacing: 6) {
                            Caps(text: m.name)
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text("\(mode == .left ? max(0, m.goal - m.value) : m.value)").font(.display(24, .heavy)).monospacedDigit()
                                    .contentTransition(.numericText())
                                UnitText(mode == .left ? "g left" : "of \(m.goal)")
                            }
                            Bar(value: Double(m.value) / Double(max(1, m.goal)), height: 4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(Space.g3)
                .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
            }
            // On-target days need a food history Bruut doesn't keep yet.
            if Motion.uiTesting { week }
        }
        .padding(Space.g4)
        .background {
            ZStack {
                Sprint.s1
            }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    private var week: some View {
        HStack(spacing: Space.g3) {
            Text("On target 5 of 6 days").tCap()
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(Array(Mock.eatWeek.enumerated()), id: \.offset) { _, day in
                    VStack(spacing: 3) {
                        Group {
                            if let hit = day.1 {
                                Circle().fill(hit ? Sprint.green : Color.clear)
                                    .overlay(Circle().strokeBorder(hit ? Color.clear : Sprint.faint, lineWidth: 1.5))
                            } else {
                                Circle().strokeBorder(Sprint.coral, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                            }
                        }
                        .frame(width: 9, height: 9)
                        Text(day.0).font(.system(size: 9, weight: .semibold)).foregroundStyle(day.1 == nil ? .white : Sprint.faint)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("This week: on target 5 of 6 days")
    }

    @ViewBuilder private var importBar: some View {
        if !imports.connected {
            HStack(spacing: Space.g3) {
                Text("Log food in MyFitnessPal or Cal AI? Bring those meals in through Apple Health.").tSub()
                Spacer(minLength: 0)
                Button("Connect") { Task { await imports.connect() } }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("connectMeals")
            }
        } else if let first = imports.foods.first {
            Text("\(first.meal) came in from \(first.source) through Apple Health.").tSub()
        }
    }

    /// Real accounts: the meals Apple Health has for today, or what fills
    /// this space once there are some.
    @ViewBuilder private var healthMeals: some View {
        let names = ["Breakfast", "Lunch", "Dinner", "Snacks"].filter { !imports.foods(in: $0).isEmpty }
        if names.isEmpty {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Nothing counted today").tTitle()
                Text(imports.connected
                     ? "Apple Health has no meals for today yet. Logging food in Bruut itself is on the way."
                     : "Logging food in Bruut itself is on the way. Until then, meals you log in another app count here once you connect.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("eatEmpty")
        } else {
            ForEach(names, id: \.self) { name in
                mealSection(Mock.Meal(name: name, foods: []), canAdd: false)
            }
        }
    }

    private func mealIcon(_ name: String) -> String {
        switch name {
        case "Breakfast": "sunrise.fill"
        case "Lunch": "sun.max.fill"
        case "Dinner": "moon.stars.fill"
        default: "carrot.fill"
        }
    }

    /// Each meal is its own card: an icon, the name and its calories on
    /// top, the foods inside, and + to add more.
    private func mealSection(_ meal: Mock.Meal, canAdd: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        let imported = imports.foods(in: meal.name)
        let empty = meal.foods.isEmpty && imported.isEmpty
        let kcal = meal.kcal + imported.reduce(0) { $0 + $1.kcal }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.g3) {
                Image(systemName: mealIcon(meal.name)).font(.system(size: 14, weight: .bold))
                    .foregroundStyle(empty ? Sprint.muted : Sprint.coral)
                    .frame(width: 34, height: 34)
                    .background(empty ? Sprint.s2 : Sprint.coralSoft, in: .rect(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(meal.name).font(.display(19, .heavy)).textCase(.uppercase)
                    Text(empty ? "Nothing yet" : "\(kcal.grouped) kcal").tSub()
                }
                Spacer()
                if canAdd {
                    Button { opening = .search; addingTo = meal.name } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(Sprint.coral)
                            .background(Sprint.coralSoft, in: .circle)
                            .frame(width: 44, height: 44)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add to \(meal.name.lowercased())")
                    .accessibilityIdentifier("add-\(meal.name)")
                }
            }
            .padding(.vertical, Space.g2)
            if !empty {
                Rectangle().fill(Sprint.line).frame(height: 1)
                ForEach(Array(meal.foods.enumerated()), id: \.element.id) { i, f in
                    Row(divider: i < meal.foods.count - 1 || !imported.isEmpty) {
                        TitleSub(title: f.name, sub: f.serving)
                    } trailing: {
                        Text("\(f.kcal)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(imported) { f in
                    Row(divider: false) {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            Text(f.name).tTitle()
                            Text("\(f.protein) g protein · \(Text("from \(f.source)").foregroundStyle(Sprint.coral))").tSub()
                        }
                    } trailing: {
                        Text("\(f.kcal)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g1)
        .background(Sprint.s1, in: shape)
        .overlay {
            if empty {
                shape.strokeBorder(Sprint.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            } else {
                shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
            }
        }
    }
}

private struct MealTarget: Identifiable { let id: String }

/// Today's food, worked out in one place so Home and Eat always agree.
/// Bruut keeps no food log of its own yet, so eaten is what Apple Health
/// has for today: meals other apps saved there. The screenshot walk keeps
/// the mockup's day.
@MainActor
enum FoodToday {
    /// The calorie target you saved, or today's from your Health numbers.
    static var target: Int? {
        if Motion.uiTesting { return BodyNumbers.shared.savedTarget ?? Mock.calorieGoal }
        return BodyNumbers.shared.dailyTarget
    }

    /// The protein target you saved, or today's from your Health numbers.
    static var proteinTarget: Int? {
        if Motion.uiTesting { return Mock.macros.first?.goal }
        if let saved = UserDefaults.standard.object(forKey: BodyKeys.proteinTarget) as? Int, saved > 0 { return saved }
        let numbers = BodyNumbers.shared
        guard let protein = numbers.targets(goal: numbers.goal, rate: numbers.rate)?.protein, protein > 0 else { return nil }
        return protein
    }

    static var eaten: Int {
        if Motion.uiTesting { return Mock.eaten }
        return MealImports.shared.foods.reduce(0) { $0 + $1.kcal }
    }

    /// Grams of protein counted today.
    static var protein: Int {
        if Motion.uiTesting { return Mock.macros.first?.value ?? 0 }
        return MealImports.shared.foods.reduce(0) { $0 + $1.protein }
    }

    /// Anything counted today at all.
    static var hasFood: Bool { Motion.uiTesting || !MealImports.shared.foods.isEmpty }

    /// Calories left: the target minus what's eaten. The one sum Home, Eat
    /// and the serving sheet all use.
    static func left(target: Int, eaten: Int) -> Int { target - eaten }
}
