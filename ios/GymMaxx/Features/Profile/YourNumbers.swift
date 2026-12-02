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

/// Coral eyebrow over a big italic title.
private struct CalcHeader: View {
    let cap: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(cap).font(.caption.weight(.semibold)).foregroundStyle(Sprint.coral)
            Text(title).tXL().lineLimit(2).minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A result: digits that roll, then the unit on the same baseline. The
/// trailing pad leaves room for the italic lean so the last digit never
/// touches the unit. At the largest text sizes the unit drops below.
private struct CalcNumber: View {
    let text: String
    var unit = ""
    var size: CGFloat = 64
    var color: Color = .white
    var rollIn = true
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let number = RollNumber(text, from: rollIn ? RollNumber.zeroed(text) : nil,
                                font: .numeral(size), color: color)
            .padding(.trailing, size * 0.07)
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

/// One line of working: what it is, where it came from, the value.
private struct MathRow: View {
    let title: String
    var sub: String?
    let value: String
    var accent = false
    var divider = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle()
                if let sub { Text(sub).tCap() }
            }
            Spacer(minLength: Space.g2)
            Text(value).font(.numeral(22))
                .foregroundStyle(accent ? Sprint.coral : .white)
                .padding(.trailing, 2)
                .fixedSize()
        }
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) { if divider { Rectangle().fill(Sprint.line).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }
}

/// Where an input came from: Apple Health or your profile.
private struct InputChip: View {
    let value: String
    var cap: String?
    var health = true

    var body: some View {
        HStack(spacing: Space.g2) {
            Image(systemName: health ? "heart.fill" : "person.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(health ? Color.white : Sprint.muted)
                .frame(width: 18, height: 18)
                .background(health ? Color(red: 1, green: 0.22, blue: 0.37) : Sprint.s3, in: .rect(cornerRadius: 5, style: .continuous))
            Text(value).font(.footnote.weight(.semibold)).monospacedDigit()
            if let cap { Text(cap).font(.caption).foregroundStyle(Sprint.muted) }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(.horizontal, Space.g3)
        .frame(minHeight: 40)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value) \(cap ?? ""), from \(health ? "Apple Health" : "your profile")")
    }
}

/// The one coral action on a calculator. It turns into a check once used.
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
                if done { Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy)).transition(.scale.combined(with: .opacity)) }
                Text(done ? doneTitle : title)
            }
        }
        .buttonStyle(.sprint(done ? .tint : .primary))
    }
}

/// Screen frame for every calculator.
private struct CalcScreen<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) { content }
                .sprintScreen()
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private extension View {
    /// The softer card used inside a calculator: s1 at the control radius.
    func calcCard() -> some View {
        padding(.horizontal, Space.g4)
            .padding(.vertical, Space.g1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }
}

/// Short choice buttons in a row, like 0.5% a week.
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
                        .foregroundStyle(on ? Color.white : Sprint.muted)
                        .padding(.horizontal, Space.g2)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                                .strokeBorder(on ? Sprint.coral : Color.clear, lineWidth: 1.5)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(id(o))
            }
        }
    }
}

// MARK: - Your numbers

/// Eight live tiles, each opening its calculator. Inputs fill in from Apple
/// Health and the log, so there's nothing to type.
struct YourNumbersView: View {
    @State private var numbers = BodyNumbers.shared
    /// The strength-score goal Pound for pound's "Aim for" sets, like "DOTS 412".
    @AppStorage(BodyKeys.scoreGoal) private var scoreGoal = ""
    @Environment(\.dynamicTypeSize) private var type
    /// Each calculator grows out of its tile.
    @Namespace private var zoom

    enum Page: String { case maintenance, target, bodyFat, ffmi, max, score, protein, steps }

    private struct Tile: Identifiable {
        let page: Page
        let title: String
        let value: String?
        let unit: String
        let sub: String
        var gold = false
        var id: Page { page }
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
                 sub: bench.map { "\($0.weight) × \($0.reps) · \($0.when)" } ?? ""),
            Tile(page: .score, title: "DOTS", value: dots.map(n0), unit: "",
                 sub: scoreGoal.isEmpty ? "Total \(n0(Double(n.totalLb))) lb" : "Goal: \(scoreGoal)", gold: true),
            Tile(page: .protein, title: "Protein", value: t.map { n0(Double($0.protein)) }, unit: "g",
                 sub: n.goal == .cut ? "1 g per lb on a cut" : "0.8 g per lb"),
            Tile(page: .steps, title: "Steps burn", value: burn.map(n0), unit: "kcal",
                 sub: n.stats.stepsToday.map { "\(n0(Double($0))) steps today" } ?? "From your steps"),
        ]
    }

    private func find(_ p: Page) -> (Int, Tile) {
        let all = tiles
        let i = all.firstIndex { $0.page == p } ?? 0
        return (i, all[i])
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.g3, alignment: .top), count: type.isAccessibilitySize ? 1 : 2)
        CalcScreen {
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: numbers.isSample && !Motion.uiTesting ? "Sample lifter for now" : "From Apple Health and your log", color: Sprint.coral)
                Text("Your numbers").tXL().lineLimit(1).minimumScaleFactor(0.75)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            link(.target) { i, t in hero(t, index: i) }

            section("Fuel") {
                ListCard {
                    ForEach(Array([Page.maintenance, .protein, .steps].enumerated()), id: \.element) { k, p in
                        link(p) { i, t in row(t, index: i, symbol: symbol(p), divider: k < 2) }
                    }
                }
            }

            section("Strength") {
                LazyVGrid(columns: columns, spacing: Space.g3) {
                    link(.max) { i, t in tile(t, index: i) }
                    link(.score) { i, t in tile(t, index: i) }
                }
            }

            section("Body") {
                LazyVGrid(columns: columns, spacing: Space.g3) {
                    link(.bodyFat) { i, t in tile(t, index: i) }
                    link(.ffmi) { i, t in tile(t, index: i) }
                }
            }

            if numbers.isSample && !Motion.uiTesting {
                Button("Connect Apple Health") { Task { await numbers.connect() } }
                    .buttonStyle(.sprint(.secondary, .medium))
            }
            Label("Everything here stays on your phone.", systemImage: "lock.fill")
                .font(.caption).foregroundStyle(Sprint.faint)
        }
        .task { if !numbers.loaded { await numbers.refresh() } }
    }

    private func symbol(_ p: Page) -> String {
        switch p {
        case .maintenance: "flame.fill"
        case .protein: "fork.knife"
        case .steps: "figure.walk"
        default: "number"
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: title).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func link<L: View>(_ p: Page, @ViewBuilder label: (Int, Tile) -> L) -> some View {
        let (i, t) = find(p)
        return NavigationLink {
            page(p).zoomDestination(p, in: zoom)
        } label: {
            label(i, t).zoomSource(p, in: zoom, cornerRadius: p == .target ? 24 : Radius.panel)
        }
        .pressFeel()
        .accessibilityIdentifier("calcTile-\(p.rawValue)")
    }

    /// The day's calorie target, big, with the maintenance it comes from.
    private func hero(_ t: Tile, index: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Caps(text: "\(t.title) · \(t.sub)", color: Sprint.coral)
                Spacer(minLength: Space.g2)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            if let v = t.value {
                HStack(alignment: .lastTextBaseline, spacing: Space.g1) {
                    RollNumber(v, from: RollNumber.zeroed(v), font: .numeral(64), color: .white)
                        .padding(.trailing, 5)
                    Text("kcal a day").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted).fixedSize()
                }
            } else {
                Text("Needs weight and height").tTitle()
            }
            let m = find(.maintenance).1, pr = find(.protein).1
            HeroStatTray(stats: [
                (value: m.value ?? "–", label: "Maintenance"),
                (value: pr.value.map { "\($0) g" } ?? "–", label: "Protein"),
            ])
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: Sprint.coral, ghost: .plate) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.title), \(t.value ?? "not set") kilocalories a day. \(t.sub)")
        .accessibilityHint("Opens the calculator")
    }

    private func row(_ t: Tile, index: Int, symbol: String, divider: Bool) -> some View {
        Row(divider: divider) {
            HStack(spacing: Space.g3) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Sprint.coral)
                    .frame(width: 36, height: 36)
                    .background(Sprint.coralSoft, in: .rect(cornerRadius: 10, style: .continuous))
                TitleSub(title: t.title, sub: t.sub)
            }
        } trailing: {
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                if let v = t.value {
                    RollNumber(v, from: RollNumber.zeroed(v), delay: .milliseconds(70 * index),
                               font: .numeral(22), color: .white)
                    if !t.unit.isEmpty { Text(t.unit).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted).fixedSize() }
                } else {
                    Text("–").font(.display(22, .heavy)).foregroundStyle(Sprint.faint)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
                    .padding(.leading, Space.g1)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.title), \(t.value ?? "not set") \(t.unit). \(t.sub)")
        .accessibilityHint("Opens the calculator")
    }

    private func tile(_ t: Tile, index: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: t.title, color: t.gold ? Sprint.gold : Sprint.muted)
            Spacer(minLength: 0)
            if let v = t.value {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    RollNumber(v, from: RollNumber.zeroed(v), delay: .milliseconds(70 * index),
                               font: .numeral(38), color: t.gold ? Sprint.gold : .white)
                        .padding(.trailing, 3)
                    if !t.unit.isEmpty { Text(t.unit).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted).fixedSize() }
                }
            } else {
                Text("–").font(.display(38, .heavy)).foregroundStyle(Sprint.faint)
            }
            Text(t.sub).font(.caption).foregroundStyle(Sprint.muted)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background {
            ZStack {
                Sprint.s1
            }
        }
        .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
        .contentShape(.rect)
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
        let n = numbers
        CalcScreen {
            CalcHeader(cap: "Maintenance", title: "What you burn")
            Picker("Method", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .onChange(of: mode) { Feel.selection() }
            if let value {
                CalcNumber(text: n0(value), unit: "kcal a day")
            } else {
                Text(mode == .adaptive ? "Two weeks of food and weigh-ins in Health turns this on." : "Needs your weight, height and age in Health.").tSub()
            }
            breakdown
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.g2), GridItem(.flexible())], spacing: Space.g2) {
                if let lb = n.lb { InputChip(value: "\(n1(lb)) lb", cap: "trend") }
                if let cm = n.stats.heightCm { InputChip(value: feet(cm)) }
                if let age = n.stats.age { InputChip(value: "\(age)", cap: "yrs") }
                if let s = n.stats.stepsToday { InputChip(value: n0(Double(s)), cap: "steps") }
            }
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

    @ViewBuilder private var breakdown: some View {
        let n = numbers
        VStack(alignment: .leading, spacing: 0) {
            if mode == .adaptive, let eaten = n.stats.eatenAverage, let trend = n.stats.trendPerWeek, let a = n.adaptive {
                MathRow(title: "You ate", sub: "\(n.stats.days)-day average", value: n0(eaten))
                MathRow(title: "Trend weight", sub: "lb a week", value: (trend < 0 ? "−" : "+") + n1(abs(trend)))
                MathRow(title: "So you burn", value: n0(a), accent: true, divider: false)
                Text("From \(n.stats.days) days of food and weigh-ins. It sharpens every week you log.").tCap()
                    .padding(.bottom, Space.g3)
            } else if mode == .formula, let r = n.resting, let f = n.formula {
                MathRow(title: "Resting", sub: "Mifflin-St Jeor formula", value: n0(r))
                MathRow(title: "Activity", sub: "\(n0(Double(n.stats.stepsToday ?? 0))) steps, \(n.liftDays) lifts a week", value: "× \(n.activity.formatted(.number.precision(.fractionLength(2))))")
                MathRow(title: "Estimate", value: n0(f), accent: true, divider: false)
                Text(formulaNote(f)).tCap()
                .padding(.bottom, Space.g3)
            }
        }
        .calcCard()
        .animation(Motion.glide, value: mode)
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
        CalcScreen {
            CalcHeader(cap: "Targets", title: "Cut, hold or bulk")
            Picker("Goal", selection: $goal) { ForEach(BodyGoal.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .onChange(of: goal) { _, g in
                    rate = g.rates.first ?? 0
                    done = false
                    Feel.selection()
                }
            if goal.rates.isEmpty {
                Text("Eat at maintenance. Bruut nudges you if your trend drifts.").tSub()
                    .frame(minHeight: 40, alignment: .leading)
            } else {
                ChoiceRow(options: goal.rates, label: { "\(pct($0))% a week" }, selection: $rate, id: { "rate-\(pct($0))" })
                    .onChange(of: rate) { done = false }
            }
            if let t = n.targets(goal: goal, rate: rate), let lb = n.lb {
                VStack(alignment: .leading, spacing: Space.g1) {
                    CalcNumber(text: n0(Double(t.kcal)), unit: "kcal a day", size: 56)
                    Text(goal == .hold ? "Same as your maintenance"
                         : "\(n0(Double(t.delta))) \(goal == .cut ? "under" : "over") maintenance, about \(n1(t.lbPerWeek)) lb a week").tSub()
                }
                macroBar(t)
                HStack(spacing: Space.g2) {
                    macro("Protein", t.protein, Sprint.coral)
                    macro("Carbs", t.carbs, .white)
                    macro("Fat", t.fat, Sprint.faint)
                }
                goalCard(t, lb: lb)
                    .animation(Motion.glide, value: goal)
                UseButton(title: "Set as my goals", doneTitle: "Goals set", done: $done) {
                    numbers.save(t, goal: goal, rate: rate)
                }
                .accessibilityIdentifier("setGoals")
            } else {
                Text("Needs your maintenance first: weight, height and age in Health.").tSub()
            }
        }
    }

    private func macroBar(_ t: Targets) -> some View {
        let parts: [(Double, Color)] = [(Double(t.protein * 4), Sprint.coral), (Double(t.carbs * 4), .white), (Double(t.fat * 9), Sprint.faint)]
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

    private func macro(_ name: String, _ grams: Int, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(name).tCap().lineLimit(1).minimumScaleFactor(0.8)
            }
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                RollNumber(grams, from: 0, font: .numeral(28)).padding(.trailing, 2)
                Text("g").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
        }
        .padding(Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(grams) grams")
    }

    private func goalCard(_ t: Targets, lb: Double) -> some View {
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
        return VStack(alignment: .leading, spacing: Space.g1) {
            title.font(.subheadline)
            Text(sub).tCap()
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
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
        CalcScreen {
            CalcHeader(cap: "Body", title: "BMI vs FFMI")
            if let kg = n.kg, let m = n.meters {
                let bmi = BodyMath.bmi(kg: kg, m: m)
                let ffmi = BodyMath.ffmi(kg: kg, bodyFat: bf, m: m)
                HStack(spacing: Space.g3) {
                    card("BMI", n1(bmi), bmiWord(bmi), accent: false)
                    card("FFMI", n1(ffmi), BodyMath.ffmiWord(ffmi), accent: true)
                }
                scale(ffmi)
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Body fat from").tCap()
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
                            Text("\(Int(manual))%").font(.numeral(20)).frame(minWidth: 44, alignment: .trailing)
                        }
                    }
                }
                Text(note(bmi: bmi)).tSub()
                    .contentTransition(.opacity)
                    .animation(Motion.glide, value: source)
            } else {
                Text("Needs your weight and height in Apple Health.").tSub()
            }
        }
    }

    private func bmiWord(_ v: Double) -> String {
        v < 18.5 ? "Says underweight" : v < 25 ? "Says healthy" : v < 30 ? "Says overweight" : "Says obese"
    }

    private func card(_ name: String, _ value: String, _ word: String, accent: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(accent ? Sprint.coral : Sprint.muted)
            RollNumber(value, from: RollNumber.zeroed(value), font: .numeral(48), color: accent ? .white : Sprint.muted)
                .padding(.trailing, 4)
            Text(word).tCap().lineLimit(1).minimumScaleFactor(0.8)
                .contentTransition(.opacity)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent ? Sprint.coralSoft.opacity(0.5) : Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(accent ? Sprint.coral : Color.clear, lineWidth: 1.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(value). \(word)")
    }

    /// 16 to 26 across. Typical, trained, very muscular, rare.
    private func scale(_ ffmi: Double) -> some View {
        let zones: [(Double, Double, Color)] = [(16, 20, Sprint.s3), (20, 22, Sprint.coral.opacity(0.45)), (22, 25, Sprint.coral.opacity(0.75)), (25, 26, Sprint.coral)]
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
                    .foregroundStyle(on ? Color.white : Sprint.muted)
                Text("\(Int(s.bf))%").font(.numeral(20))
                    .foregroundStyle(on ? Color.white : Sprint.muted)
                    .padding(.trailing, 2)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(on ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(on ? Sprint.coral : Color.clear, lineWidth: 1.5)
            }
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
        CalcScreen {
            CalcHeader(cap: cap, title: "Your max")
            HStack(spacing: Space.g2) {
                stepper("Weight", value: weight, id: "weight", minus: { weight = Swift.max(45, weight - 5) }, plus: { weight = Swift.min(800, weight + 5) })
                stepper("Reps", value: reps, id: "reps", minus: { reps = Swift.max(1, reps - 1) }, plus: { reps = Swift.min(15, reps + 1) })
            }
            VStack(alignment: .leading, spacing: Space.g1) {
                CalcNumber(text: n0(max1.rounded(.down)), unit: "lb est. max", size: 56, rollIn: false)
                Text(reps == 1 ? "A single is your max" : "Epley: \(weight) × (1 + \(reps) ÷ 30)").tSub()
                    .monospacedDigit()
            }
            if reps > 10 {
                Label("Past 10 reps the estimate drifts. Log a heavier set to tighten it.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.amber)
                    .padding(Space.g3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Sprint.amber.opacity(0.12), in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 3 : 6), spacing: 6) {
                ForEach(Self.percents, id: \.self) { p in percentButton(p) }
            }
            plates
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
        guard let b = best else { return lift }
        return b.when == "From setup" ? "\(b.lift) · from setup" : "\(b.lift) · from your \(b.when) set"
    }

    /// About 5% over today's estimate, to the nearest 5.
    private var goal: Int { Int(BodyMath.round(max1 * 1.05, to: 5)) }

    private func stepper(_ name: String, value: Int, id: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(name).tCap()
            HStack(spacing: Space.g1) {
                roundButton("minus", "\(name) down", id: "\(id)Down") { minus(); Feel.key() }
                RollNumber(value, font: .numeral(28))
                    .padding(.trailing, 2)
                    .frame(maxWidth: .infinity)
                roundButton("plus", "\(name) up", id: "\(id)Up") { plus(); if id == "reps" && reps > 10 { Feel.error() } else { Feel.key() } }
            }
        }
        .padding(Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name) \(value)")
    }

    private func roundButton(_ symbol: String, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .heavy))
                .frame(width: 32, height: 32)
                .background(Sprint.s3, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func percentButton(_ p: Int) -> some View {
        let on = p == percent
        return Button {
            guard !on else { return }
            withAnimation(Motion.snap) { percent = p }
            Feel.selection()
        } label: {
            VStack(spacing: 2) {
                Text("\(p)%").font(.caption2.weight(.bold)).foregroundStyle(on ? Sprint.coral : Sprint.muted)
                RollNumber(at(p), font: .numeral(20))
                    .padding(.trailing, 1)
                Text("×\(BodyMath.reps(atPercent: Double(p)))").font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(on ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(on ? Sprint.coral : Color.clear, lineWidth: 1.5)
            }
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
                    Text(Plates.line(side.list)).font(.numeral(20))
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text("on a \(Plates.text(Loading.bar)) lb bar").tCap()
                }
            }
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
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
        CalcScreen {
            CalcHeader(cap: "Strength score", title: "Pound for pound")
            Picker("Score", selection: $kind) { ForEach(BodyNumbers.Score.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .onChange(of: kind) { Feel.selection(); done = false }
            if let s = n.score(kind) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    CalcNumber(text: kind.decimals ? n1(s) : n0(s), unit: "points", color: Sprint.gold)
                        .id(kind)
                    Text(kind.note).tSub()
                }
                VStack(spacing: 0) {
                    MathRow(title: "Squat", value: "\(n0(Double(n.estimatedMax("Squat")))) lb")
                    MathRow(title: "Bench", value: "\(n0(Double(n.estimatedMax("Bench")))) lb")
                    MathRow(title: "Deadlift", value: "\(n0(Double(n.estimatedMax("Deadlift")))) lb")
                    MathRow(title: "Total", value: "\(n0(Double(n.totalLb))) lb", accent: true)
                    MathRow(title: "Bodyweight, trend", value: "\(n1(n.lb ?? 0)) lb", divider: false)
                }
                .calcCard()
                trend
                Text("Built for meet totals. From gym maxes it's an estimate.").tCap()
                let aim = kind.decimals ? n1(BodyMath.round(s * 1.05, to: 0.5)) : n0(BodyMath.round(s * 1.05, to: 5))
                UseButton(title: "Aim for \(aim) \(kind.rawValue)", doneTitle: "Goal set: \(aim)", done: $done) {
                    UserDefaults.standard.set("\(kind.rawValue) \(aim)", forKey: BodyKeys.scoreGoal)
                }
                .accessibilityIdentifier("scoreGoal")
            } else {
                Text("Needs your bodyweight in Apple Health.").tSub()
            }
        }
    }

    @ViewBuilder private var trend: some View {
        let h = numbers.dotsHistory
        VStack(alignment: .leading, spacing: Space.g2) {
            Text("Best estimated maxes, last 90 days").tCap()
            if h.count > 1, let lo = h.min(), let hi = h.max() {
                Spark(values: h, lo: lo, hi: hi)
                    .stroke(Sprint.gold, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .frame(height: 48)
                    .overlay(alignment: .topTrailing) {
                        Circle().fill(Sprint.gold).frame(width: 8, height: 8).offset(x: 4, y: -4)
                    }
                    .accessibilityHidden(true)
                Text("Up \(Int(h.last! - h.first!)) points since September").tSub()
            } else {
                Text("Your score builds as you log heavy sets.").tSub()
            }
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

/// Eat's weekly question when adaptive maintenance moves.
struct MaintenanceNudge: View {
    /// The target Eat shows now.
    let target: Int
    @State private var numbers = BodyNumbers.shared
    @State private var answer: String?

    var body: some View {
        if let answer {
            Label(answer, systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .transition(.opacity)
        } else if let move = numbers.maintenanceMove {
            let shift = move.to - move.from
            VStack(alignment: .leading, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Your maintenance moved").tTitle()
                    Text("\(move.from.grouped) to \(move.to.grouped) from last week's food and weigh-ins. Your target \(shift < 0 ? "drops" : "rises") \(abs(shift)) to stay on pace.").tSub()
                }
                HStack(spacing: Space.g2) {
                    Button("Update") {
                        numbers.answerNudge(update: true, target: target)
                        Feel.finished()
                        withAnimation(Motion.glide) { answer = "Target updated to \((target + shift).grouped). Next check is in a week." }
                    }
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("nudgeUpdate")
                    Button("Keep \(target.grouped)") {
                        numbers.answerNudge(update: false, target: target)
                        Feel.selection()
                        withAnimation(Motion.glide) { answer = "Kept \(target.grouped). Bruut asks again next week." }
                    }
                    .buttonStyle(.sprint(.secondary, .small))
                }
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Sprint.coral.opacity(0.5), lineWidth: 1)
            }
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
                Text("\(weight)").font(.numeral(28)).foregroundStyle(Sprint.coral)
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
