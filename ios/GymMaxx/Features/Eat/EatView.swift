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
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: Day.today, title: "Eat")
                hero
                quickLog
                HStack(spacing: Space.g3) {
                    Text("\(Text("52 g protein to go.").foregroundStyle(.white).fontWeight(.semibold)) A 6 oz chicken breast covers it.").tSub()
                    Spacer(minLength: 0)
                    Button("Add") { opening = .search; addingTo = "Dinner" }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("nudgeAdd")
                }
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

    /// One number, tap it to flip between left and eaten. Macros sit as
    /// three columns under it, and the week's on-target days close the card.
    private var hero: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack(alignment: .top) {
                Button {
                    withAnimation(Motion.calm) { mode = mode == .left ? .eaten : .left }
                } label: {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        HStack(spacing: 4) {
                            Text(mode == .left ? "Calories left" : "Calories eaten").tCap()
                            Image(systemName: "arrow.left.arrow.right").font(.system(size: 9, weight: .heavy)).foregroundStyle(Sprint.faint)
                        }
                        Text(bigNumber.grouped).font(.display(72, .black)).monospacedDigit()
                            .contentTransition(.numericText(value: Double(bigNumber)))
                        Text("\(goal.grouped) − \(Mock.eaten.grouped) eaten + \(Mock.burned) burned").tSub()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: mode)
                .accessibilityHint("Switches between calories left and calories eaten")
                .accessibilityIdentifier("eatToggle")
                Spacer(minLength: 0)
                NavigationLink { TargetsCalc() } label: {
                    HStack(spacing: 3) {
                        Text("Goal \(goal.grouped)")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                    }
                    .tCap()
                    .frame(minHeight: 44, alignment: .top)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Goal \(goal.grouped) calories. Change targets")
                .accessibilityIdentifier("eatTargets")
            }
            HStack(alignment: .top, spacing: Space.g4) {
                ForEach(Mock.macros) { m in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(m.name).tCap()
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(mode == .left ? m.goal - m.value : m.value)").font(.display(26, .heavy)).monospacedDigit()
                                .contentTransition(.numericText())
                            UnitText(mode == .left ? "g left" : "of \(m.goal)")
                        }
                        Bar(value: Double(m.value) / Double(m.goal), height: 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            Rectangle().fill(Sprint.line).frame(height: 1)
            week
        }
        .panel()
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

    private func mealSection(_ meal: Mock.Meal) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            HStack {
                Text(meal.name).tM()
                Spacer()
                if meal.kcal > 0 { Text("\(meal.kcal.grouped) kcal").tCap() }
                Button { opening = .search; addingTo = meal.name } label: {
                    Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                        .frame(width: 32, height: 32)
                        .foregroundStyle(Sprint.coral)
                        .background(Sprint.coralSoft, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(meal.name.lowercased())")
                .accessibilityIdentifier("add-\(meal.name)")
            }
            let imported = imports.foods(in: meal.name)
            if meal.foods.isEmpty && imported.isEmpty {
                Button { opening = .search; addingTo = meal.name } label: {
                    Label("Add \(meal.name.lowercased())", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Sprint.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                }
                .buttonStyle(.plain)
            } else {
                ForEach(Array(meal.foods.enumerated()), id: \.element.id) { i, f in
                    Row(divider: i < meal.foods.count - 1) {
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
    }
}

private struct MealTarget: Identifiable { let id: String }
