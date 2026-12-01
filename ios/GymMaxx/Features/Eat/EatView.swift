import SwiftUI

struct EatView: View {
    enum Mode: String, CaseIterable, Identifiable { case left = "Left", eaten = "Eaten"; var id: Self { self } }
    @State private var mode: Mode = .left
    @State private var addingTo: String?
    @State private var opening: AddFoodView.Opening = .search
    private var imports = MealImports.shared
    @State private var numbers = BodyNumbers.shared

    /// Your target once you've set one in Your numbers, else the plan's.
    private var goal: Int { numbers.savedTarget ?? Mock.calorieGoal }
    private var bigNumber: Int { mode == .left ? goal - Mock.eaten + Mock.burned : Mock.eaten }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                ScreenHeader(small: Day.today, title: "Eat")
                hero
                quickLog
                HStack(spacing: Space.g3) {
                    Image(systemName: "fork.knife").font(.system(size: 15, weight: .bold)).foregroundStyle(Sprint.coral)
                        .frame(width: 40, height: 40)
                        .background(Sprint.coralSoft, in: .rect(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("52 g protein to go").font(.subheadline.weight(.semibold))
                        Text("A 6 oz chicken breast covers it.").tSub()
                    }
                    Spacer(minLength: 0)
                    Button("Add") { opening = .search; addingTo = "Dinner" }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("nudgeAdd")
                }
                .padding(Space.g3)
                .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
                MaintenanceNudge(target: goal)
                importBar
                ForEach(Mock.meals) { meal in mealSection(meal) }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .task { await imports.refresh() }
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

    /// The day as a ring: how much of the goal is eaten, with the number
    /// in the middle. Tap the ring to flip between left and eaten. Macros
    /// sit in a tray under it, and the week's on-target days close the card.
    private var hero: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let fraction = min(1, Double(Mock.eaten) / Double(max(1, goal)))
        return VStack(spacing: Space.g4) {
            HStack {
                Caps(text: "Today", color: Sprint.coral)
                Spacer(minLength: 0)
                NavigationLink { TargetsCalc() } label: {
                    HStack(spacing: 3) {
                        Text("Goal \(goal.grouped)")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                    }
                    .tCap()
                    .frame(minHeight: 32)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Goal \(goal.grouped) calories. Change targets")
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
                        .shadow(color: Sprint.coral.opacity(0.45), radius: 8)
                    VStack(spacing: 0) {
                        Text(bigNumber.grouped).font(.display(52, .black)).monospacedDigit()
                            .contentTransition(.numericText(value: Double(bigNumber)))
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
            Text("\(goal.grouped) − \(Mock.eaten.grouped) eaten + \(Mock.burned) burned").tSub()
            HStack(alignment: .top, spacing: Space.g4) {
                ForEach(Mock.macros) { m in
                    VStack(alignment: .leading, spacing: 6) {
                        Caps(text: m.name)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(mode == .left ? m.goal - m.value : m.value)").font(.display(24, .heavy)).monospacedDigit()
                                .contentTransition(.numericText())
                            UnitText(mode == .left ? "g left" : "of \(m.goal)")
                        }
                        Bar(value: Double(m.value) / Double(m.goal), height: 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Space.g3)
            .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
            week
        }
        .padding(Space.g4)
        .background {
            ZStack {
                Sprint.s1
                RadialGradient(colors: [Sprint.coral.opacity(0.18), .clear], center: .top, startRadius: 0, endRadius: 260)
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
            Text("\(first.meal) came in from \(first.source) through Apple Health. Edits stay in Bruut.").tSub()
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
    private func mealSection(_ meal: Mock.Meal) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        let imported = imports.foods(in: meal.name)
        let empty = meal.foods.isEmpty && imported.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.g3) {
                Image(systemName: mealIcon(meal.name)).font(.system(size: 14, weight: .bold))
                    .foregroundStyle(empty ? Sprint.muted : Sprint.coral)
                    .frame(width: 34, height: 34)
                    .background(empty ? Sprint.s2 : Sprint.coralSoft, in: .rect(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(meal.name).font(.display(19, .heavy)).textCase(.uppercase)
                    Text(empty ? "Nothing yet" : "\(meal.kcal.grouped) kcal").tSub()
                }
                Spacer()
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
