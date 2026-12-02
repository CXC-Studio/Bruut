import SwiftUI

struct EatView: View {
    enum Mode: String, CaseIterable, Identifiable { case left = "Left", eaten = "Eaten"; var id: Self { self } }
    @State private var mode: Mode = .left
    @State private var addingTo: String?
    @State private var opening: AddFoodView.Opening = .search
    private var imports = MealImports.shared
    @State private var numbers = BodyNumbers.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Bruut can't save a food yet: search, barcode, photo and the plate
    /// only run in the screenshot walk. Real accounts see what Apple Health
    /// has for today and no add buttons that go nowhere.
    private var canLog: Bool { Motion.uiTesting }

    /// Your calorie target, or nil until you set one or Health has enough to work it out.
    private var goal: Int? { FoodToday.target }
    private var eaten: Int { FoodToday.eaten }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                RootHeader(small: Day.today, title: "Eat")
                todayBoard
                if let goal { MaintenanceNudge(target: goal) }
                importBar
                if canLog {
                    ForEach(Mock.meals) { meal in
                        MealBoard(name: meal.name, foods: meal.foods, imported: imports.foods(in: meal.name)) {
                            opening = .search
                            addingTo = meal.name
                        }
                    }
                } else {
                    healthMeals
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            // Pull to refresh: today's meals and the numbers the target
            // comes from, read from Apple Health again.
            await numbers.refresh()
            await imports.refresh()
        }
        .bruutBackground()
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

    // MARK: - Today

    /// The day on one board: kcal left as the hero (tap to flip to eaten),
    /// eaten and protein beside it, a bar for the day, then the ways to log
    /// and the one coral action, "Log dinner".
    private var todayBoard: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Today").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                goalLink
            }
            heroRow
            progress
            proteinNudge
            // On-target days need a food history Bruut doesn't keep yet.
            if Motion.uiTesting { week }
            if canLog {
                quickLog
                ActionButton(title: "Log \(nowMeal.lowercased())", trailing: .plus) {
                    opening = .search
                    addingTo = nowMeal
                }
                .accessibilityLabel("Log \(nowMeal.lowercased())")
                .accessibilityIdentifier("logMeal")
            }
        }
        .boardCard()
    }

    /// "Goal 2,680 ›": the way into your targets.
    private var goalLink: some View {
        NavigationLink { TargetsCalc() } label: {
            HStack(spacing: 3) {
                Text(goal.map { "Goal \($0.grouped)" } ?? "Set a goal")
                Image(systemName: "chevron.right").font(.caption2.weight(.heavy))
            }
            .boardTag(14)
            .foregroundStyle(Sprint.muted)
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(goal.map { "Goal \($0.grouped) calories. Change targets" } ?? "No calorie goal yet. Set targets")
        .accessibilityIdentifier("eatTargets")
    }

    /// The big number: what's left of the target, or what's eaten.
    private var bigText: String {
        if mode == .eaten { return eaten.grouped }
        guard let goal else { return "–" }
        return FoodToday.left(target: goal, eaten: eaten).grouped
    }

    private var heroRow: some View {
        HStack(alignment: .bottom, spacing: Space.g3) {
            Button {
                Feel.selection()
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { mode = mode == .left ? .eaten : .left }
            } label: {
                HeroNumber(value: bigText, unit: mode == .left ? "kcal left" : "kcal eaten")
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Switches between calories left and calories eaten")
            .accessibilityIdentifier("eatToggle")
            sideStats
                .padding(.bottom, Space.g2)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }

    /// Eaten (or left, when the hero shows eaten) and protein, beside the hero.
    private var sideStats: some View {
        VStack(alignment: .leading, spacing: 6) {
            if mode == .eaten, let goal {
                IconStat(mark: .symbol("flag.fill"), value: FoodToday.left(target: goal, eaten: eaten).grouped, label: "left", size: 20)
            } else if mode == .left {
                IconStat(mark: .symbol("fork.knife"), value: eaten.grouped, label: "eaten", size: 20)
            }
            if FoodToday.hasFood {
                IconStat(mark: .symbol("fish.fill"), value: "\(FoodToday.protein)", label: "g protein", size: 20)
            }
        }
    }

    /// The line under the bar: protein against its target, or the sum
    /// that explains the big number until there is one.
    private var progressLine: String {
        if let target = FoodToday.proteinTarget, FoodToday.hasFood {
            return "Protein \(FoodToday.protein) of \(target) g"
        }
        guard let goal else { return "Set a calorie target to see what's left." }
        if !FoodToday.hasFood { return "\(goal.grouped) target. Nothing counted yet today." }
        return "\(goal.grouped) − \(eaten.grouped) eaten"
    }

    /// A white bar for how much of the goal is eaten, then the protein line.
    private var progress: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            if let goal {
                CalorieBar(fraction: Double(eaten) / Double(max(1, goal)))
            }
            Text(progressLine)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    /// Protein still to go, once there's a target and something counted
    /// today: a quiet row, which opens search for this meal in the walk.
    @ViewBuilder private var proteinNudge: some View {
        if let target = FoodToday.proteinTarget, FoodToday.hasFood {
            let toGo = max(0, target - FoodToday.protein)
            if toGo > 0 {
                BoardRule()
                if canLog {
                    Button {
                        opening = .search
                        addingTo = nowMeal
                    } label: {
                        BoardRow(icon: "fork.knife", title: "\(toGo) g protein to go",
                                 detail: "A 6 oz chicken breast covers it.", chevron: true, divider: false)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("nudgeAdd")
                } else {
                    BoardRow(icon: "fork.knife", title: "\(toGo) g protein to go",
                             detail: "Of your \(target) g, from what Apple Health has for today.", divider: false)
                }
            }
        }
    }

    private var week: some View {
        let days = Mock.eatWeek
        let hits = days.filter { $0.1 == true }.count
        let counted = days.filter { $0.1 != nil }.count
        let squares = days.enumerated().map { pair in
            WeekSquare(id: pair.offset, letter: pair.element.0, kind: Self.squareKind(pair.element.1), isToday: pair.element.1 == nil)
        }
        return VStack(alignment: .leading, spacing: Space.g2) {
            Text("On target \(hits) of \(counted) days").tCap()
            WeekSquares(days: squares, height: 22)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { BoardRule() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: on target \(hits) of \(counted) days")
    }

    /// A day on target is green; one off target stays open; today is today.
    private static func squareKind(_ hit: Bool?) -> WeekSquare.Kind {
        guard let hit else { return .today }
        return hit ? .trained : .open
    }

    /// Logging one tap from the top of Eat: search, barcode or a photo,
    /// into the meal for this time of day.
    private var quickLog: some View {
        HStack(spacing: Space.g2) {
            quickButton("Search", icon: "magnifyingglass", id: "quickSearch", opens: .search)
            quickButton("Scan", icon: "barcode.viewfinder", id: "quickScan", opens: .scan)
            quickButton("Photo", icon: "camera", id: "quickPhoto", opens: .photo)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, Space.g1)
        .overlay(alignment: .top) { BoardRule() }
    }

    private func quickButton(_ title: String, icon: String, id: String, opens: AddFoodView.Opening) -> some View {
        Button {
            opening = opens
            addingTo = nowMeal
        } label: {
            QuietButton(title: title, icon: icon)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "Search" ? "Search foods for \(nowMeal.lowercased())" : title == "Scan" ? "Scan a barcode" : "Photo of a meal")
        .accessibilityIdentifier(id)
    }

    // MARK: - Imports and meals

    @ViewBuilder private var importBar: some View {
        if !imports.connected {
            HStack(spacing: Space.g3) {
                Text("Log food in MyFitnessPal or Cal AI? Bring those meals in through Apple Health.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Connect") { Task { await imports.connect() } }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("connectMeals")
            }
            .padding(14)
            .boardCard()
        } else if let first = imports.foods.first {
            Text("\(first.meal) came in from \(first.source) through Apple Health.")
                .tSub()
                .padding(.horizontal, 14)
        }
    }

    /// Real accounts: the meals Apple Health has for today, or what fills
    /// this space once there are some.
    @ViewBuilder private var healthMeals: some View {
        let names = ["Breakfast", "Lunch", "Dinner", "Snacks"].filter { !imports.foods(in: $0).isEmpty }
        if names.isEmpty {
            Board("Meals") {
                Text("Nothing yet").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Nothing counted today").tTitle()
                    Text(imports.connected
                         ? "Apple Health has no meals for today yet. Logging food in Bruut itself is on the way."
                         : "Logging food in Bruut itself is on the way. Until then, meals you log in another app count here once you connect.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("eatEmpty")
        } else {
            ForEach(names, id: \.self) { name in
                MealBoard(name: name, foods: [], imported: imports.foods(in: name), add: nil)
            }
        }
    }
}

private struct MealTarget: Identifiable { let id: String }

/// The day's calories as a white 5 pt bar on a white 12% track.
private struct CalorieBar: View {
    let fraction: Double

    var body: some View {
        let f = min(1, max(0, fraction))
        Capsule()
            .fill(Sprint.track)
            .frame(height: 5)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(Color.white).frame(width: g.size.width * f)
                }
            }
            .accessibilityHidden(true)
    }
}

/// One meal as its own board: the name as the tag, kcal (and protein from
/// Health) on the right, a row per food, and a quiet "+ Add" at the foot.
/// An empty meal is one muted line with the add beside it.
private struct MealBoard: View {
    let name: String
    let foods: [Mock.Food]
    let imported: [ImportedFood]
    /// Opens Add food for this meal; nil where Bruut can't log yet.
    let add: (() -> Void)?

    private var empty: Bool { foods.isEmpty && imported.isEmpty }

    private var summary: String {
        if empty { return "Nothing yet" }
        let kcal = foods.reduce(0) { $0 + $1.kcal } + imported.reduce(0) { $0 + $1.kcal }
        if imported.isEmpty { return "\(kcal.grouped) kcal" }
        let protein = imported.reduce(0) { $0 + $1.protein }
        return "\(kcal.grouped) kcal · \(protein) g"
    }

    var body: some View {
        Board(name) {
            Text(summary).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            if empty {
                emptyLine
            } else {
                rows
            }
        }
    }

    private var emptyLine: some View {
        HStack(spacing: Space.g3) {
            Text("Nothing logged").tSub()
            Spacer(minLength: Space.g2)
            addButton
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(minHeight: 52)
    }

    @ViewBuilder private var rows: some View {
        ForEach(Array(foods.enumerated()), id: \.element.id) { i, f in
            FoodRow(name: f.name, detail: f.serving, kcal: f.kcal,
                    divider: i < foods.count - 1 || !imported.isEmpty || add != nil)
        }
        ForEach(Array(imported.enumerated()), id: \.element.id) { i, f in
            FoodRow(name: f.name, detail: "\(f.protein) g protein", source: f.source, kcal: f.kcal,
                    divider: i < imported.count - 1 || add != nil)
        }
        if add != nil {
            HStack(spacing: 0) {
                addButton
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, Space.g1)
        }
    }

    @ViewBuilder private var addButton: some View {
        if let add {
            Button(action: add) {
                QuietButton(title: "Add", icon: "plus")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to \(name.lowercased())")
            .accessibilityIdentifier("add-\(name)")
        }
    }
}

/// One food on a meal's board: the name (and where it came from, muted),
/// the serving or protein in muted, and the kcal as the row's number.
private struct FoodRow: View {
    let name: String
    let detail: String
    var source: String? = nil
    let kcal: Int
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                if let source {
                    Text("from \(source)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Space.g2)
            Text(detail)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            Text(kcal.grouped)
                .font(.numeralRow)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: source == nil ? 48 : 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let base = "\(name), \(detail), \(kcal) calories"
        guard let source else { return base }
        return base + ", from " + source
    }
}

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
