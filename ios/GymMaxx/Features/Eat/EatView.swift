import SwiftUI

struct EatView: View {
    enum Mode: String, CaseIterable, Identifiable { case left = "Left", eaten = "Eaten"; var id: Self { self } }
    @State private var mode: Mode = .left
    @State private var addingTo: String?
    private var imports = MealImports.shared
    @State private var numbers = BodyNumbers.shared

    /// Your target once you've set one in Your numbers, else the plan's.
    private var goal: Int { numbers.savedTarget ?? Mock.calorieGoal }
    private var bigNumber: Int { mode == .left ? goal - Mock.eaten + Mock.burned : Mock.eaten }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: Day.today, title: "Eat")
                week
                hero
                MaintenanceNudge(target: goal)
                HStack(spacing: Space.g3) {
                    Text("\(Text("52 g protein to go.").foregroundStyle(.white).fontWeight(.semibold)) A 6 oz chicken breast covers it.").tSub()
                    Spacer(minLength: 0)
                    Button("Add") { addingTo = "Dinner" }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("nudgeAdd")
                }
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
            AddFoodView(meal: target.id)
        }
    }

    private var week: some View {
        HStack(spacing: Space.g2) {
            ForEach(Array(Mock.eatWeek.enumerated()), id: \.offset) { _, day in
                VStack(spacing: Space.g1) {
                    Group {
                        if let hit = day.1 {
                            Circle().fill(hit ? Sprint.green : Color.clear)
                                .overlay(Circle().strokeBorder(hit ? Color.clear : Sprint.faint, lineWidth: 1.5))
                        } else {
                            Circle().strokeBorder(Sprint.coral, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        }
                    }
                    .frame(width: 10, height: 10)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    Text(day.0).font(.caption2.weight(.semibold)).foregroundStyle(day.1 == nil ? .white : Sprint.muted)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("This week: on target 5 of 6 days")
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack {
                Picker("Show", selection: $mode.animation(Motion.calm)) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                Spacer()
                NavigationLink { TargetsCalc() } label: {
                    HStack(spacing: 3) {
                        Text("Goal \(goal.grouped)")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                    }
                    .tCap()
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Goal \(goal.grouped) calories. Change targets")
                .accessibilityIdentifier("eatTargets")
            }
            VStack(alignment: .leading, spacing: Space.g1) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text(bigNumber.grouped).nXL().contentTransition(.numericText(value: Double(bigNumber)))
                    Text(mode == .left ? "kcal left" : "kcal eaten").tTitle().foregroundStyle(Sprint.muted)
                }
                Text("\(goal.grouped) − \(Mock.eaten.grouped) eaten + \(Mock.burned) burned").tSub()
            }
            VStack(spacing: Space.g2) {
                ForEach(Mock.macros) { m in
                    HStack(spacing: Space.g3) {
                        Text(m.name).tCap().frame(width: 52, alignment: .leading)
                        Bar(value: Double(m.value) / Double(m.goal))
                        Text(mode == .left ? "\(m.goal - m.value) g left" : "\(m.value) of \(m.goal) g").tCap()
                            .frame(width: 80, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .panel()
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
                Button { addingTo = meal.name } label: {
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
                Button { addingTo = meal.name } label: {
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
