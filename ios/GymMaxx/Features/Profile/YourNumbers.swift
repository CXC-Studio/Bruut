import SwiftUI

// MARK: - Shared pieces

private func n0(_ v: Double) -> String { Int(v.rounded()).formatted(.number.grouping(.automatic)) }
private func n1(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }
private func pct(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }

/// Height as feet and inches, like 5′11″.
private func feet(_ cm: Double) -> String {
    let inches = Int((cm / 2.54).rounded())
    return "\(inches / 12)′\(inches % 12)″"
}

/// A result: digits that roll, then the unit on the same baseline. At the
/// largest text sizes the unit drops below.
private struct CalcNumber: View {
    let text: String
    var unit = ""
    var font: Font = .numeralHero
    var color: Color = .white
    var rollIn = true
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let number = RollNumber(text, from: rollIn ? RollNumber.zeroed(text) : nil, font: font, color: color)
            .padding(.trailing, 2)
        Group {
            if type.isAccessibilitySize && !unit.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    number
                    Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: Space.g1) {
                    number
                    if !unit.isEmpty {
                        Text(unit).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                            .lineLimit(1).fixedSize()
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text) \(unit)")
    }
}

/// One line of working on a board: what it is, where it came from, the
/// value. The line it adds up to is a size bigger.
private struct MathRow: View {
    let title: String
    var sub: String?
    let value: String
    var total = false
    var divider = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle()
                if let sub { Text(sub).tCap() }
            }
            Spacer(minLength: Space.g2)
            Text(value)
                .font(total ? .numeralRow : .numeralStat)
                .foregroundStyle(Color.white)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .combine)
    }
}

/// An input read from Apple Health: a muted heart, what it is, the value.
private struct InputRow: View {
    let title: String
    let value: String
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "heart.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title).tTitle()
            Spacer(minLength: Space.g2)
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value), from Apple Health")
    }
}

/// The one coral action on a calculator. Once used it goes grey with a
/// green check, so the screen has no coral left to press.
private struct UseButton: View {
    let title: String
    let doneTitle: String
    @Binding var done: Bool
    var action: () -> Void

    var body: some View {
        Button {
            withAnimation(Motion.settle) { done.toggle() }
            if done { action(); Feel.finished() } else { Feel.selection() }
        } label: {
            HStack(spacing: Space.g2) {
                if done {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(Sprint.done)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(done ? doneTitle : title)
            }
        }
        .buttonStyle(.sprint(done ? .secondary : .primary))
    }
}

/// Screen frame for every calculator: the title in the nav bar only, the
/// boards straight under it.
private struct CalcScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) { content }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle(title)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The muted line at the top of a calculator: where its numbers come from.
private struct ContextLine: View {
    let text: String

    var body: some View {
        Text(text)
            .tSub()
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.g1)
    }
}

/// Short choice buttons in a row, like 0.5% a week. The picked one is
/// white with black text.
private struct ChoiceRow<T: Hashable>: View {
    let options: [T]
    let label: (T) -> String
    @Binding var selection: T
    var id: (T) -> String

    var body: some View {
        HStack(spacing: Space.g2) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Button {
                    guard !on else { return }
                    withAnimation(Motion.snap) { selection = o }
                    Feel.selection()
                } label: {
                    Text(label(o))
                        .font(.footnote.weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? Color.black : Sprint.muted)
                        .padding(.horizontal, Space.g2)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? Color.white : Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(id(o))
            }
        }
    }
}

// MARK: - Your numbers

/// Maintenance as the hero board, then every calculator as a row. Inputs
/// fill in from Apple Health and the log, so there's nothing to type.
struct YourNumbersView: View {
    @State private var numbers = BodyNumbers.shared
    /// The strength-score goal Pound for pound's "Aim for" sets, like "DOTS 412".
    @AppStorage(BodyKeys.scoreGoal) private var scoreGoal = ""
    /// Each calculator grows out of its row.
    @Namespace private var zoom

    enum Page: String { case maintenance, target, bodyFat, ffmi, max, score, protein, steps }

    /// The calculators under the hero, in this order.
    private static let rows: [Page] = [.target, .protein, .steps, .max, .score, .bodyFat, .ffmi]

    private struct Tile: Identifiable {
        let page: Page
        let title: String
        let value: String?
        let unit: String
        let sub: String
        var id: Page { page }

        /// The value as the row shows it, like "2,450 kcal".
        var valueText: String {
            guard let value else { return "–" }
            return unit.isEmpty ? value : unit == "%" ? "\(value)%" : "\(value) \(unit)"
        }
    }

    private var tiles: [Tile] {
        let n = numbers
        let t = n.targets(goal: n.goal, rate: n.rate)
        let m = n.maintenance
        let mSub = n.adaptive != nil ? "Adaptive · \(n.stats.days) days" : m != nil ? "Formula for now" : "Needs weight and height"
        let goalSub = n.goal == .hold ? "Hold · at maintenance" : "\(n.goal.rawValue) · \(pct(n.rate))% a week"
        var ffmi: Double?, bmi: Double?
        if let kg = n.kg, let m = n.meters {
            bmi = BodyMath.bmi(kg: kg, m: m)
            if let bf = n.stats.bodyFat { ffmi = BodyMath.ffmi(kg: kg, bodyFat: bf, m: m) }
        }
        let bench = n.bestSets.first { $0.lift.hasPrefix("Bench") }
        let dots = n.score(.dots)
        let burn: Double? = n.stats.stepsToday.flatMap { s in n.lb.map { BodyMath.round(Double(s) * StepRules.kcalPerStepPerLb * $0, to: 10) } }
        return [
            Tile(page: .maintenance, title: "Maintenance", value: m.map(n0), unit: "kcal", sub: mSub),
            Tile(page: .target, title: "Daily target", value: (n.savedTarget.map { Double($0) } ?? t.map { Double($0.kcal) }).map(n0), unit: "kcal", sub: goalSub),
            Tile(page: .bodyFat, title: "Body fat", value: n.stats.bodyFat.map(n0), unit: "%", sub: n.stats.bodyFatSource ?? "Add it in Health"),
            Tile(page: .ffmi, title: "FFMI", value: ffmi.map(n1), unit: "", sub: bmi.map { "BMI says \(n1($0))" } ?? "Needs height"),
            Tile(page: .max, title: "Bench max", value: bench.map { _ in n0(Double(n.estimatedMax("Bench"))) }, unit: "lb",
                 sub: bench.map { "\($0.weight) × \($0.reps) · \($0.when)" } ?? "Log a bench set"),
            Tile(page: .score, title: "DOTS", value: dots.map(n0), unit: "",
                 sub: scoreGoal.isEmpty ? "Total \(n0(Double(n.totalLb))) lb" : "Goal: \(scoreGoal)"),
            Tile(page: .protein, title: "Protein", value: t.map { n0(Double($0.protein)) }, unit: "g",
                 sub: n.goal == .cut ? "1 g per lb on a cut" : "0.8 g per lb"),
            Tile(page: .steps, title: "Steps burn", value: burn.map(n0), unit: "kcal",
                 sub: n.stats.stepsToday.map { "\(n0(Double($0))) steps today" } ?? "From your steps"),
        ]
    }

    private func find(_ p: Page) -> Tile {
        let all = tiles
        return all.first { $0.page == p } ?? all[0]
    }

    var body: some View {
        CalcScreen(title: "Your numbers") {
            link(.maintenance, radius: Radius.card) { hero($0) }

            Board("Calculators") {
                EmptyView()
            } content: {
                ForEach(Array(Self.rows.enumerated()), id: \.element) { k, p in
                    link(p, radius: 0) { row($0, symbol: symbol(p), divider: k < Self.rows.count - 1) }
                }
            }

            if numbers.isSample && !Motion.uiTesting {
                Button("Connect Apple Health") { Task { await numbers.connect() } }
                    .buttonStyle(.sprint(.secondary, .medium))
            }
            Label("Everything here stays on your phone.", systemImage: "lock.fill")
                .font(.caption).foregroundStyle(Sprint.faint)
                .padding(.horizontal, Space.g1)
        }
        .task { if !numbers.loaded { await numbers.refresh() } }
    }

    private func symbol(_ p: Page) -> String {
        switch p {
        case .maintenance: "flame.fill"
        case .target: "target"
        case .protein: "fork.knife"
        case .steps: "figure.walk"
        case .max: "dumbbell.fill"
        case .score: "trophy.fill"
        case .bodyFat: "percent"
        case .ffmi: "figure.strengthtraining.traditional"
        }
    }

    private func link<L: View>(_ p: Page, radius: CGFloat, @ViewBuilder label: (Tile) -> L) -> some View {
        NavigationLink {
            page(p).zoomDestination(p, in: zoom)
        } label: {
            label(find(p)).zoomSource(p, in: zoom, cornerRadius: radius)
        }
        .pressFeel()
        .accessibilityIdentifier("calcTile-\(p.rawValue)")
    }

    /// Where the hero's number comes from, said once under it.
    private var heroLine: String {
        let n = numbers
        if n.adaptive != nil {
            let formula = n.formula.map { " The formula says \(n0($0))." } ?? ""
            return "From \(n.stats.days) days of weight and food.\(formula)"
        }
        if n.formula != nil {
            return "Formula for now. Log food and weigh in, and it switches to your real number after two weeks."
        }
        return "Add your weight, height and age in Apple Health."
    }

    /// What you burn in a day, big, with where it comes from.
    private func hero(_ t: Tile) -> some View {
        let source = numbers.isSample && !Motion.uiTesting ? "Sample lifter" : "From Apple Health"
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(t.title).boardTag()
            } trailing: {
                HStack(spacing: 6) {
                    Text(source).boardTag(14).foregroundStyle(Sprint.muted)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Sprint.faint)
                }
            }
            VStack(alignment: .leading, spacing: Space.g1) {
                if let v = t.value {
                    HeroNumber(value: v, unit: "kcal a day")
                } else {
                    Text("Needs weight and height").tTitle()
                }
                Text(heroLine)
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g2)
            .padding(.bottom, 14)
        }
        .boardCard()
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.title), \(t.value ?? "not set") kilocalories a day. \(heroLine)")
        .accessibilityHint("Opens the calculator")
    }

    private func row(_ t: Tile, symbol: String, divider: Bool) -> some View {
        BoardRow(icon: symbol, title: t.title, detail: t.sub.isEmpty ? nil : t.sub, value: t.valueText,
                 chevron: true, divider: divider)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(t.title), \(t.value ?? "not set") \(t.unit). \(t.sub)")
            .accessibilityHint("Opens the calculator")
    }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p {
        case .maintenance, .steps: MaintenanceCalc()
        case .target, .protein: TargetsCalc()
        case .bodyFat, .ffmi: BodyCompCalc()
        case .max: MaxCalc(lift: "Bench")
        case .score: ScoreCalc()
        }
    }
}

// MARK: - Maintenance

struct MaintenanceCalc: View {
    enum Mode: String, CaseIterable, Identifiable { case adaptive = "Adaptive", formula = "Formula"; var id: Self { self } }
    @State private var numbers = BodyNumbers.shared
    @State private var mode: Mode = BodyNumbers.shared.adaptive == nil ? .formula : .adaptive
    @State private var done = false

    private var value: Double? { mode == .adaptive ? numbers.adaptive : numbers.formula }

    var body: some View {
        CalcScreen(title: "Maintenance") {
            ContextLine(text: "What you burn in a day, from Apple Health and your log.")

            Board("What you burn") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g3) {
                    // `pane-` ids: the screenshot walk picks a method by them.
                    SegmentedTrack(options: Mode.allCases, selected: mode, title: { $0.rawValue },
                                   identifier: { "pane-\($0.rawValue)" }, label: "Method") { picked in
                        withAnimation(Motion.glide) { mode = picked }
                    }
                    if let value {
                        CalcNumber(text: n0(value), unit: "kcal a day")
                    } else {
                        Text(mode == .adaptive ? "Two weeks of food and weigh-ins in Health turns this on." : "Needs your weight, height and age in Health.")
                            .tSub()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
            }

            breakdown
            inputs

            if let value {
                UseButton(title: "Use as my calorie base", doneTitle: "Calorie base set", done: $done) {
                    UserDefaults.standard.set(Int(value), forKey: BodyKeys.calorieBase)
                }
                .accessibilityIdentifier("useCalorieBase")
            }
        }
    }

    private func formulaNote(_ f: Double) -> String {
        guard let a = numbers.adaptive else {
            return "Formulas often miss by 10% either way. Log food and weigh in, and Bruut switches to your real number after two weeks."
        }
        let gap = Int(f - a)
        return "Formulas often miss by 10% either way. This one runs \(abs(gap)) \(gap >= 0 ? "high" : "low") next to your log."
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .tCap()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
    }

    /// The working, line by line, for the method picked.
    @ViewBuilder private var breakdown: some View {
        let n = numbers
        if mode == .adaptive, let eaten = n.stats.eatenAverage, let trend = n.stats.trendPerWeek, let a = n.adaptive {
            Board("The working") {
                EmptyView()
            } content: {
                MathRow(title: "You ate", sub: "\(n.stats.days)-day average", value: n0(eaten))
                MathRow(title: "Trend weight", sub: "lb a week", value: (trend < 0 ? "−" : "+") + n1(abs(trend)))
                MathRow(title: "So you burn", value: n0(a), total: true)
                note("From \(n.stats.days) days of food and weigh-ins. It sharpens every week you log.")
            }
        } else if mode == .formula, let r = n.resting, let f = n.formula {
            Board("The working") {
                EmptyView()
            } content: {
                MathRow(title: "Resting", sub: "Mifflin-St Jeor formula", value: n0(r))
                MathRow(title: "Activity", sub: "\(n0(Double(n.stats.stepsToday ?? 0))) steps, \(n.liftDays) lifts a week",
                        value: "× \(n.activity.formatted(.number.precision(.fractionLength(2))))")
                MathRow(title: "Estimate", value: n0(f), total: true)
                note(formulaNote(f))
            }
        }
    }

    /// What it reads from Apple Health.
    @ViewBuilder private var inputs: some View {
        let n = numbers
        let candidates: [(String, String)?] = [
            n.lb.map { ("Trend weight", "\(n1($0)) lb") },
            n.stats.heightCm.map { ("Height", feet($0)) },
            n.stats.age.map { ("Age", "\($0) yrs") },
            n.stats.stepsToday.map { ("Steps today", n0(Double($0))) },
        ]
        let rows = candidates.compactMap { $0 }
        if !rows.isEmpty {
            Board("From Apple Health") {
                EmptyView()
            } content: {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    InputRow(title: r.0, value: r.1, divider: i < rows.count - 1)
                }
            }
        }
    }
}

// MARK: - Targets

struct TargetsCalc: View {
    @State private var numbers = BodyNumbers.shared
    @State private var goal: BodyGoal = BodyNumbers.shared.goal
    @State private var rate: Double = BodyNumbers.shared.rate
    @State private var done = false

    var body: some View {
        let n = numbers
        CalcScreen(title: "Targets") {
            ContextLine(text: "Cut, hold or bulk, worked out from your maintenance.")

            Board("Your goal") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g3) {
                    // `pane-` ids: the screenshot walk picks a goal by them.
                    SegmentedTrack(options: BodyGoal.allCases, selected: goal, title: { $0.rawValue },
                                   identifier: { "pane-\($0.rawValue)" }, label: "Goal") { picked in
                        withAnimation(Motion.glide) { goal = picked }
                    }
                    if goal.rates.isEmpty {
                        Text("Eat at maintenance. Bruut nudges you if your trend drifts.")
                            .tSub()
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 40, alignment: .leading)
                    } else {
                        ChoiceRow(options: goal.rates, label: { "\(pct($0))% a week" }, selection: $rate, id: { "rate-\(pct($0))" })
                    }
                }
                .padding(14)
            }
            .onChange(of: goal) { _, g in
                rate = g.rates.first ?? 0
                done = false
            }
            .onChange(of: rate) { done = false }

            if let t = n.targets(goal: goal, rate: rate), let lb = n.lb {
                result(t)
                pace(t, lb: lb)
                    .animation(Motion.glide, value: goal)
                UseButton(title: "Set as my goals", doneTitle: "Goals set", done: $done) {
                    numbers.save(t, goal: goal, rate: rate)
                }
                .accessibilityIdentifier("setGoals")
            } else {
                ContextLine(text: "Needs your maintenance first: weight, height and age in Health.")
            }
        }
    }

    /// The day's calories, big, the split under them, and the three macros
    /// as a stat grid.
    private func result(_ t: Targets) -> some View {
        Board("Daily target") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g1) {
                CalcNumber(text: n0(Double(t.kcal)), unit: "kcal a day")
                Text(goal == .hold ? "Same as your maintenance"
                     : "\(n0(Double(t.delta))) \(goal == .cut ? "under" : "over") maintenance, about \(n1(t.lbPerWeek)) lb a week")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                macroBar(t)
                    .padding(.top, Space.g2)
            }
            .padding(14)
            BoardRule()
            HStack(spacing: 0) {
                macro("Protein", t.protein)
                Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                macro("Carbs", t.carbs)
                Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                macro("Fat", t.fat)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Protein, carbs and fat by calories, in the grid's order: white, then
    /// two greys. Nothing here is the action, so nothing is coral.
    private func macroBar(_ t: Targets) -> some View {
        let parts: [(Double, Color)] = [(Double(t.protein * 4), Color.white), (Double(t.carbs * 4), Color.white.opacity(0.55)), (Double(t.fat * 9), Color.white.opacity(0.25))]
        let total = max(1, parts.map(\.0).reduce(0, +))
        return GeometryReader { geo in
            let w = geo.size.width - 6
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(parts[i].1).frame(width: max(4, w * parts[i].0 / total))
                }
            }
        }
        .frame(height: 6)
        .animation(Motion.glide, value: t)
        .accessibilityHidden(true)
    }

    private func macro(_ name: String, _ grams: Int) -> some View {
        StatCell(label: name, value: "\(grams)", unit: "g", valueSize: 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name) \(grams) grams")
    }

    /// When you get there, and the one thing to know about the pace.
    private func pace(_ t: Targets, lb: Double) -> some View {
        let g = numbers.goalWeight
        let title: Text
        let sub: String
        switch goal {
        case .cut:
            if lb > g, t.lbPerWeek > 0 {
                let weeks = (lb - g) / t.lbPerWeek
                let date = Date.now.addingTimeInterval(weeks * 7 * 86_400).formatted(.dateTime.month(.abbreviated).day())
                title = Text("\(Text("\(n1(lb)) to \(n0(g)) lb").fontWeight(.bold)) around \(date), \(Int(weeks.rounded())) weeks")
            } else {
                title = Text("\(Text("You're at \(n0(g)) lb").fontWeight(.bold)), your goal weight")
            }
            sub = rate >= 1 ? "Faster than this tends to cost strength. Protein stays at 1 g per lb." : "Protein goes up to 1 g per lb to hold muscle while you lose."
        case .hold:
            title = Text("\(Text("Hold about \(n0(lb)) lb").fontWeight(.bold)), within 2 lb either way")
            sub = "A good place to push strength between a cut and a bulk."
        case .bulk:
            title = Text("\(Text("About \(n1(t.lbPerWeek * 4.3)) lb a month").fontWeight(.bold)) of trend gain")
            sub = rate > 0.25 ? "Faster bulks add more fat for the same muscle." : "Slow and steady keeps most of the gain as muscle."
        }
        return Board("Pace") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g1) {
                title.font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sub).tCap()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - BMI vs FFMI

struct BodyCompCalc: View {
    @State private var numbers = BodyNumbers.shared
    @State private var source = 0
    @State private var manual: Double = 15
    @Environment(\.dynamicTypeSize) private var type

    private struct Source: Hashable { let name: String; let bf: Double }

    /// Health's reading first. The sample shows the mockup's three ways to measure.
    private var sources: [Source] {
        if numbers.isSample { return [Source(name: "Smart scale", bf: 15), Source(name: "Tape", bf: 13), Source(name: "Mirror", bf: 18)] }
        var out: [Source] = []
        if let bf = numbers.stats.bodyFat { out.append(Source(name: numbers.stats.bodyFatSource ?? "Health", bf: BodyMath.round(bf, to: 1))) }
        out.append(Source(name: "Your guess", bf: manual))
        return out
    }

    private var bf: Double { sources.indices.contains(source) ? sources[source].bf : manual }

    var body: some View {
        let n = numbers
        CalcScreen(title: "BMI vs FFMI") {
            ContextLine(text: "BMI can't see muscle. FFMI counts only lean mass for your height.")
            if let kg = n.kg, let m = n.meters {
                let bmi = BodyMath.bmi(kg: kg, m: m)
                let ffmi = BodyMath.ffmi(kg: kg, bodyFat: bf, m: m)
                Board("Body composition") {
                    EmptyView()
                } content: {
                    HStack(spacing: 0) {
                        cell("BMI", n1(bmi), bmiWord(bmi), tint: Sprint.muted)
                        Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                        cell("FFMI", n1(ffmi), BodyMath.ffmiWord(ffmi), tint: Color.white)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    BoardRule()
                    scale(ffmi)
                        .padding(14)
                }

                Board("Body fat from") {
                    EmptyView()
                } content: {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        HStack(spacing: Space.g2) {
                            ForEach(Array(sources.enumerated()), id: \.offset) { i, s in sourceButton(i, s) }
                        }
                        if !n.isSample {
                            HStack {
                                Text("Your guess").tSub()
                                Spacer()
                                Stepper("\(Int(manual))%", value: $manual, in: 5...40, step: 1)
                                    .labelsHidden()
                                    .onChange(of: manual) { source = sources.count - 1; Feel.key() }
                                Text("\(Int(manual))%").font(.numeralStat).frame(minWidth: 44, alignment: .trailing)
                            }
                        }
                    }
                    .padding(14)
                }

                ContextLine(text: note(bmi: bmi))
                    .contentTransition(.opacity)
                    .animation(Motion.glide, value: source)
            } else {
                ContextLine(text: "Needs your weight and height in Apple Health.")
            }
        }
    }

    private func bmiWord(_ v: Double) -> String {
        v < 18.5 ? "Says underweight" : v < 25 ? "Says healthy" : v < 30 ? "Says overweight" : "Says obese"
    }

    private func cell(_ name: String, _ value: String, _ word: String, tint: Color) -> some View {
        StatCell(label: name, value: value, sub: word, valueSize: 40, tint: tint)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name) \(value). \(word)")
    }

    /// 16 to 26 across. Typical, trained, very muscular, rare, in greys
    /// that get whiter as they get rarer.
    private func scale(_ ffmi: Double) -> some View {
        let zones: [(Double, Double, Color)] = [(16, 20, Sprint.s3), (20, 22, Color.white.opacity(0.3)), (22, 25, Color.white.opacity(0.55)), (25, 26, Color.white.opacity(0.85))]
        let x: (Double, CGFloat) -> CGFloat = { v, w in w * CGFloat((min(max(v, 16), 26) - 16) / 10) }
        return VStack(alignment: .leading, spacing: Space.g2) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    ForEach(0..<zones.count, id: \.self) { i in
                        Capsule().fill(zones[i].2)
                            .frame(width: x(zones[i].1, w) - x(zones[i].0, w) - 2, height: 6)
                            .offset(x: x(zones[i].0, w) + 1)
                    }
                    Circle().fill(Color.white)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Color.black, lineWidth: 2.5))
                        .offset(x: min(max(0, x(ffmi, w) - 8), w - 16))
                        .animation(Motion.settle, value: ffmi)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: 0, height: 0)
                    ForEach([16.0, 20, 22, 25], id: \.self) { v in
                        Text("\(Int(v))").font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(Sprint.faint)
                            .fixedSize()
                            .alignmentGuide(.leading) { d in v == 16 ? 0 : d.width / 2 - x(v, w) }
                    }
                }
            }
            .frame(height: 14)
            if !type.isAccessibilitySize {
                GeometryReader { geo in
                    let w = geo.size.width
                    ZStack(alignment: .topLeading) {
                        Color.clear.frame(width: 0, height: 0)
                        ForEach([("Typical", 18.0), ("Trained", 21), ("Very muscular", 23.5)], id: \.0) { z in
                            Text(z.0).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
                                .fixedSize()
                                .alignmentGuide(.leading) { d in d.width / 2 - x(z.1, w) }
                        }
                    }
                }
                .frame(height: 14)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("FFMI \(n1(ffmi)) on a scale from 16 to 26. \(BodyMath.ffmiWord(ffmi)).")
    }

    private func sourceButton(_ i: Int, _ s: Source) -> some View {
        let on = i == source
        return Button {
            guard !on else { return }
            withAnimation(Motion.snap) { source = i }
            Feel.selection()
        } label: {
            VStack(spacing: 2) {
                Text(s.name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(Int(s.bf))%").font(.numeralStat)
                    .padding(.trailing, 2)
            }
            .foregroundStyle(on ? Color.black : Sprint.muted)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(on ? Color.white : Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("bf-\(i)")
    }

    private func note(bmi: Double) -> String {
        let name = sources.indices.contains(source) ? sources[source].name : ""
        if name == "Tape" { return "Tape methods often read lean, muscular lifters a few points low, so FFMI may read a little high. Treat it as a range." }
        if name == "Mirror" || name == "Your guess" { return "A guess is the roughest way to measure. FFMI moved and BMI didn't, because BMI can't see muscle." }
        if bf <= 20, bmi >= 25 { return "BMI can't tell muscle from fat. At \(Int(bf))% body fat, most of your \(n1(bmi)) is muscle." }
        return "BMI can't tell muscle from fat. FFMI counts only lean mass for your height."
    }
}

// MARK: - Your max

struct MaxCalc: View {
    let lift: String
    @State private var numbers = BodyNumbers.shared
    @State private var weight = 225
    @State private var reps = 5
    @State private var percent = 85
    @State private var done = false
    @Environment(\.dynamicTypeSize) private var type

    private static let percents = [95, 90, 85, 80, 75, 70]

    private var best: BodyNumbers.BestSet? { numbers.bestSets.first { $0.lift.hasPrefix(lift) } }
    private var max1: Double { BodyMath.epley(weight: Double(weight), reps: reps) }
    private func at(_ p: Int) -> Int { Int(BodyMath.round(max1 * Double(p) / 100, to: 5)) }

    var body: some View {
        CalcScreen(title: "Your max") {
            ContextLine(text: cap)

            Board("Your set") {
                EmptyView()
            } content: {
                HStack(spacing: 0) {
                    stepper("Weight", value: weight, id: "weight", minus: { weight = Swift.max(45, weight - 5) }, plus: { weight = Swift.min(800, weight + 5) })
                    Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                    stepper("Reps", value: reps, id: "reps", minus: { reps = Swift.max(1, reps - 1) }, plus: { reps = Swift.min(15, reps + 1) })
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Board("Estimated max") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g2) {
                    CalcNumber(text: n0(max1.rounded(.down)), unit: "lb est. max", rollIn: false)
                    Text(reps == 1 ? "A single is your max" : "Epley: \(weight) × (1 + \(reps) ÷ 30)")
                        .tSub()
                        .monospacedDigit()
                    if reps > 10 {
                        // Amber words with an icon: a caution, never a slab.
                        Label("Past 10 reps the estimate drifts. Log a heavier set to tighten it.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Sprint.amber)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }

            Board("Percent of max") {
                Text("\(percent)%").boardTag(14).foregroundStyle(Sprint.muted).monospacedDigit()
            } content: {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 3 : 6), spacing: 6) {
                    ForEach(Self.percents, id: \.self) { p in percentButton(p) }
                }
                .padding(14)
                BoardRule()
                plates
            }

            UseButton(title: "Make \(goal) my goal", doneTitle: "Goal set: \(goal) lb", done: $done) {
                UserDefaults.standard.set(goal, forKey: BodyKeys.maxGoal)
            }
            .accessibilityIdentifier("maxGoal")
        }
        .animation(Motion.glide, value: reps > 10)
        .onChange(of: weight) { done = false }
        .onChange(of: reps) { done = false }
        .task {
            if let b = best { weight = b.weight; reps = b.reps }
        }
    }

    private var cap: String {
        guard let b = best else { return "\(lift). Set a weight and reps." }
        return b.when == "From setup" ? "\(b.lift), from your setup answer." : "\(b.lift), from your \(b.when) set."
    }

    /// About 5% over today's estimate, to the nearest 5.
    private var goal: Int { Int(BodyMath.round(max1 * 1.05, to: 5)) }

    private func stepper(_ name: String, value: Int, id: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(name).tCap()
            HStack(spacing: Space.g1) {
                roundButton("minus", "\(name) down", id: "\(id)Down") { minus(); Feel.key() }
                RollNumber(value, font: .numeralTile)
                    .padding(.trailing, 2)
                    .frame(maxWidth: .infinity)
                roundButton("plus", "\(name) up", id: "\(id)Up") { plus(); if id == "reps" && reps > 10 { Feel.error() } else { Feel.key() } }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name) \(value)")
    }

    private func roundButton(_ symbol: String, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.footnote.weight(.heavy))
                .frame(width: 32, height: 32)
                .background(Sprint.s2, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    /// A percent of the estimate: the weight, the reps it's good for. The
    /// picked one is white with black figures.
    private func percentButton(_ p: Int) -> some View {
        let on = p == percent
        return Button {
            guard !on else { return }
            withAnimation(Motion.snap) { percent = p }
            Feel.selection()
        } label: {
            VStack(spacing: 2) {
                Text("\(p)%").font(.caption2.weight(.bold))
                    .foregroundStyle(on ? Color.black : Sprint.muted)
                RollNumber(at(p), font: .numeralStat, color: on ? Color.black : Color.white)
                    .padding(.trailing, 1)
                Text("×\(BodyMath.reps(atPercent: Double(p)))").font(.caption2.weight(.semibold))
                    .foregroundStyle(on ? Color.black.opacity(0.6) : Sprint.faint)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(on ? Color.white : Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(p) percent, \(at(p)) pounds, about \(BodyMath.reps(atPercent: Double(p))) reps")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("pct-\(p)")
    }

    private var plates: some View {
        let total = at(percent)
        let side = Plates.perSide(Double(total), bar: Loading.bar, plates: Loading.plates)
        return VStack(alignment: .leading, spacing: Space.g3) {
            Text("\(percent)% is \(total) lb. Each side").tCap()
            HStack(spacing: Space.g4) {
                BarSide(plates: side.list)
                    .frame(width: 120, alignment: .leading)
                    .animation(Motion.settle, value: side.list)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Plates.line(side.list)).font(.numeralStat)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text("on a \(Plates.text(Loading.bar)) lb bar").tCap()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) percent is \(total) pounds. Each side: \(Plates.line(side.list))")
    }
}

// MARK: - Strength score

struct ScoreCalc: View {
    @State private var numbers = BodyNumbers.shared
    @State private var kind: BodyNumbers.Score = .dots
    @State private var done = false

    var body: some View {
        let n = numbers
        let score = n.score(kind)
        CalcScreen(title: "Strength score") {
            ContextLine(text: "Pound for pound, from your estimated maxes and your trend weight.")

            Board("Pound for pound") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: Space.g3) {
                    // `pane-` ids: the screenshot walk picks a score by them.
                    SegmentedTrack(options: BodyNumbers.Score.allCases, selected: kind, title: { $0.rawValue },
                                   identifier: { "pane-\($0.rawValue)" }, label: "Score") { picked in
                        withAnimation(Motion.glide) { kind = picked }
                        done = false
                    }
                    if let s = score {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            CalcNumber(text: kind.decimals ? n1(s) : n0(s), unit: "points")
                                .id(kind)
                            Text(kind.note)
                                .tSub()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("Needs your bodyweight in Apple Health.").tSub()
                    }
                }
                .padding(14)
            }

            if let s = score {
                Board("From your maxes") {
                    EmptyView()
                } content: {
                    MathRow(title: "Squat", value: "\(n0(Double(n.estimatedMax("Squat")))) lb")
                    MathRow(title: "Bench", value: "\(n0(Double(n.estimatedMax("Bench")))) lb")
                    MathRow(title: "Deadlift", value: "\(n0(Double(n.estimatedMax("Deadlift")))) lb")
                    MathRow(title: "Total", value: "\(n0(Double(n.totalLb))) lb", total: true)
                    MathRow(title: "Bodyweight, trend", value: "\(n1(n.lb ?? 0)) lb", divider: false)
                }
                trend
                ContextLine(text: "Built for meet totals. From gym maxes it's an estimate.")
                let aim = kind.decimals ? n1(BodyMath.round(s * 1.05, to: 0.5)) : n0(BodyMath.round(s * 1.05, to: 5))
                UseButton(title: "Aim for \(aim) \(kind.rawValue)", doneTitle: "Goal set: \(aim)", done: $done) {
                    UserDefaults.standard.set("\(kind.rawValue) \(aim)", forKey: BodyKeys.scoreGoal)
                }
                .accessibilityIdentifier("scoreGoal")
            }
        }
    }

    private var trend: some View {
        let h = numbers.dotsHistory
        return Board("Last 90 days") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Best estimated maxes").tCap()
                if h.count > 1, let lo = h.min(), let hi = h.max(), let first = h.first, let last = h.last {
                    Spark(values: h, lo: lo, hi: hi)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .frame(height: 48)
                        .overlay(alignment: .topTrailing) {
                            Circle().fill(Color.white).frame(width: 8, height: 8).offset(x: 4, y: -4)
                        }
                        .accessibilityHidden(true)
                    Text("Up \(Int(last - first)) points since September").tSub()
                } else {
                    Text("Your score builds as you log heavy sets.").tSub()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
}

nonisolated private struct Spark: Shape {
    let values: [Double]
    let lo: Double
    let hi: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let span = max(hi - lo, 0.001)
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: rect.height * CGFloat(1 - (v - lo) / span))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// MARK: - In Eat and Train

/// Eat's weekly question when adaptive maintenance moves: a board with one
/// row and two quiet answers. Eat's own coral stays its only action.
struct MaintenanceNudge: View {
    /// The target Eat shows now.
    let target: Int
    @State private var numbers = BodyNumbers.shared
    @State private var answer: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let answer {
            Label(answer, systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .padding(.horizontal, 14)
                .transition(.opacity)
        } else if let move = numbers.maintenanceMove {
            let shift = move.to - move.from
            VStack(alignment: .leading, spacing: 0) {
                BoardRow(icon: shift < 0 ? "chart.line.downtrend.xyaxis" : "chart.line.uptrend.xyaxis",
                         title: "Your maintenance moved",
                         detail: "\(move.from.grouped) to \(move.to.grouped) from last week's food and weigh-ins. Your target \(shift < 0 ? "drops" : "rises") \(abs(shift)) to stay on pace.",
                         divider: false)
                    .padding(.vertical, Space.g2)
                HStack(spacing: Space.g2) {
                    Button("Update") {
                        numbers.answerNudge(update: true, target: target)
                        Feel.finished()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                            answer = "Target updated to \((target + shift).grouped). Next check is in a week."
                        }
                    }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("nudgeUpdate")
                    Button("Keep \(target.grouped)") {
                        numbers.answerNudge(update: false, target: target)
                        Feel.selection()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                            answer = "Kept \(target.grouped). Bruut asks again next week."
                        }
                    }
                    .buttonStyle(.sprint(.quiet, .small))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
            .boardCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("maintenanceNudge")
        }
    }
}

/// The logger's press-and-hold: a weight as a percent of your max.
struct PercentOfMax: View {
    let weight: Int
    let max: Int

    var body: some View {
        let p = Int((Double(weight) / Double(Swift.max(1, max)) * 100).rounded())
        VStack(alignment: .leading, spacing: 2) {
            Text("\(p)% of \(max)").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text("\(weight)").font(.numeralTile).foregroundStyle(Color.white)
                    .padding(.trailing, 2)
                Text("lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Text(p >= 100 ? "At or past your est. max" : "About \(BodyMath.reps(atPercent: Double(p))) reps in you").tCap()
        }
        .padding(Space.g4)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("percentOfMax")
    }
}
