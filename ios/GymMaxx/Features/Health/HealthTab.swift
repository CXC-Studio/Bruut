import SwiftUI

/// Health (mockups/app-v1 src/t-health.js): Home's header; Steps, Water and
/// Body weight as cards; your numbers (Maintenance and Protein as rough
/// ranges, BMI); then Supplements, Apple Health and Measurements. Opening
/// this tab never starts a connection or changes a goal: Connect and the
/// add keys are the only things that ask.
struct HealthTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @State private var bodyStore = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var supplements = SupplementStore.shared
    @State private var access = HealthAccess.shared
    @State private var adding = false
    @State private var toast: String?
    @State private var m = BruutMetrics.phone
    @AppStorage("userName") private var name = ""
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        let now = HomeDemo.now
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PrgTabHeader(title: now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                             sub: headerLine(now), m: m, identifier: "healthHero")
                stepsCard
                    .padding(.top, m.small ? 12 : 16)
                waterCard
                    .padding(.top, m.gap)
                bodyCard
                    .padding(.top, m.gap)
                PrgSection(title: "Your numbers")
                    .padding(.top, m.prgSectionTop)
                yourNumbers
                    .padding(.top, 4)
                PrgSection(title: "More")
                    .padding(.top, m.prgSectionTop)
                more
                    .padding(.top, 4)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 4)
            .clearsNav()
        }
        .scrollIndicators(.hidden)
        .tabTop(.health)
        // The screenshot walk's look at the tab's foot (-homeScrolled).
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : nil)
        .bruutRefresh {
            await BodyStore.shared.refresh()
            await steps.refresh()
        }
        .prgMetrics($m)
        .statusFade(BruutColor.page)
        .bruutBackground(BruutColor.page)
        .sheet(isPresented: $adding) { WeightEntrySheet(store: bodyStore, mode: .new) }
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .clearsNav()
                .transition(.opacity)
                .task(id: toast) {
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
                }
            }
        }
        .task {
            // Reads only: the tab never asks for Health access.
            await numbers.refresh()
            if !steps.hasTodayReading { await steps.refresh() }
        }
        .accessibilityIdentifier("healthTab")
    }

    /// "Push Pull Legs · week 3" on a program, else Home's greeting.
    private func headerLine(_ now: Date) -> String {
        let w = session.today
        if let program = w.program, !program.isEmpty {
            return [program, w.weekText?.lowercased()].compactMap { $0 }.joined(separator: " · ")
        }
        return HomeView.greeting(now, name: name)
    }

    // MARK: Steps

    private var stepsCard: some View {
        let goal = steps.goal.goal
        let has = steps.hasTodayReading
        let count = has ? steps.count : 0
        let met = has && steps.kind != .save && goal > 0 && count >= goal
        let connect = !has && access.needsAccess
        let week = HltSteps.week(history: steps.history, today: has ? count : nil, now: HomeDemo.now)
        return Button { path.append(Route.steps) } label: {
            PrgCard(m: m, bottom: m.pad - 1) {
                PrgCardLabel(label: "Steps", note: has ? "Health" : nil, chevron: !connect)
                    .padding(.trailing, connect ? 84 : 0)
                PrgNumberRow(value: has ? count.formatted() : "–", unit: has && goal > 0 ? "/ \(HltSteps.short(goal))" : nil,
                             color: has ? BruutColor.text : BruutColor.grey2, size: m.tileNumber)
                PrgCaption(stepsCaption(has: has, count: count, goal: goal, met: met, connect: connect),
                           color: met ? BruutColor.green : BruutColor.grey1)
                BruutMeter(fraction: goal > 0 ? min(1, Double(count) / Double(goal)) : 0,
                           color: met ? BruutColor.green : BruutColor.text)
                    .padding(.top, 10)
                if week.contains(where: { $0.steps > 0 }) {
                    VStack(spacing: 4) {
                        PrgBars(values: week.map { Double($0.steps) }, current: week.count - 1,
                                target: goal > 0 ? Double(goal) : nil,
                                top: Double(max(goal, week.map(\.steps).max() ?? 0)) * 1.15)
                            .frame(height: m.small ? 28 : 32)
                        HStack(spacing: 0) {
                            ForEach(week.indices, id: \.self) { i in
                                Text(week[i].letter)
                                    .font(BruutFont.text(11, .medium, type))
                                    .foregroundStyle(i == week.count - 1 ? BruutColor.text : BruutColor.grey2)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(.top, 14)
                }
            }
            .contentShape(.rect)
            .zoomSource(ZoomID.steps, in: zoom, cornerRadius: BruutRadius.card)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue(has ? "\(count.formatted()) steps" + (goal > 0 ? ", goal \(goal.formatted())" : "")
                            : (connect ? "Needs Apple Health" : "No reading today"))
        .accessibilityHint("Opens steps")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthSteps")
        .overlay(alignment: .topTrailing) {
            if connect {
                Button("Connect") {
                    Feel.play(.tick)
                    Task { await steps.connect() }
                }
                .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim3))
                .padding(.top, 6)
                .padding(.trailing, 6)
                .accessibilityIdentifier("healthConnect")
            }
        }
    }

    private func stepsCaption(has: Bool, count: Int, goal: Int, met: Bool, connect: Bool) -> String {
        guard has else { return connect ? "Needs Apple Health" : "No reading today" }
        if steps.kind == .save { return "Day saved" }
        guard goal > 0 else { return "Goal paused" }
        return met ? "Goal met" : "\((goal - count).formatted()) to go"
    }

    // MARK: Water

    private var waterCard: some View {
        let amount = Int(water.unit.rounded(water.todayMilliliters))
        let goal = Int(water.unit.rounded(water.goalMilliliters))
        let unit = water.unit.label
        let segments = 8
        let filled = water.hasGoal ? min(segments, Int((water.progress * Double(segments)).rounded(.down))) : 0
        let caption = !water.hasGoal ? "No goal set" : (water.reachedGoal ? "Goal met" : "\(water.remainingText) to go")
        return Button { path.append(Route.water) } label: {
            PrgCard(m: m) {
                PrgCardLabel(label: "Water")
                    .padding(.trailing, 84)
                PrgNumberRow(value: amount.formatted(), unit: goal > 0 ? "/ \(goal) \(unit)" : unit, size: m.tileNumber)
                PrgCaption(caption, color: water.reachedGoal ? BruutColor.green : BruutColor.grey1)
                BruutSegments(count: segments, filled: filled, color: water.reachedGoal ? BruutColor.green : BruutColor.blue)
                    .padding(.top, 10)
            }
            .contentShape(.rect)
            .zoomSource(ZoomID.water, in: zoom, cornerRadius: BruutRadius.card)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water")
        .accessibilityValue(water.accessibilitySummary)
        .accessibilityHint("Opens water")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthWater")
        .overlay(alignment: .topTrailing) {
            Button {
                let entry: WaterEntry? = moments.perform { water.addQuick() }
                if let entry { toast = "Added " + water.unit.drinkLabel(entry.milliliters) }
            } label: {
                Text(water.quickAddText)
                    .minimumScaleFactor(0.7)
            }
            .buttonStyle(BruutPillStyle(ink: BruutColor.blueText, fill: BruutColor.waterChip, outline: nil))
            .padding(.top, 6)
            .padding(.trailing, 6)
            .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
            .accessibilityIdentifier("healthAddWater")
        }
    }

    // MARK: Body weight

    private var bodyCard: some View {
        let units = bodyStore.units
        let days = Array(bodyStore.trendDays.suffix(91))
        return Button { path.append(Route.body) } label: {
            PrgCard(m: m, bottom: bodyStore.trend == nil ? m.pad : m.pad - 1) {
                PrgCardLabel(label: "Body weight")
                    .padding(.trailing, 110)
                if let trend = bodyStore.trend {
                    PrgNumberRow(value: BodyFormat.one(units.mass(trend)), unit: "\(units.massSymbol) avg", size: m.tileNumber)
                    PrgCaption(rateLine(units))
                    if days.count >= 2 {
                        VStack(spacing: 4) {
                            HltTrend(points: days.map { units.mass($0.trend) }, goal: bodyStore.goal.map { units.mass($0) })
                                .frame(height: m.small ? 36 : 40)
                            BruutAxis(leading: days.first.map { $0.day.formatted(.dateTime.month(.abbreviated).day()) } ?? "",
                                      trailing: "Now")
                        }
                        .padding(.top, 12)
                    }
                } else {
                    Text("No weigh-ins yet")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .padding(.top, 8)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Body weight")
        .accessibilityValue(bodyStore.trend.map { "\(BodyFormat.one(units.mass($0))) \(units.massSymbol) average, \(rateLine(units))" }
                            ?? "No weigh-ins yet")
        .accessibilityHint("Opens body weight")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthBody")
        .overlay(alignment: .topTrailing) {
            Button("Add weight") { adding = true }
                .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim3))
                .padding(.top, 6)
                .padding(.trailing, 6)
                .accessibilityIdentifier("healthAddWeight")
        }
    }

    /// "−0.5 lb a week · goal 175", "Steady", "Settles over two weeks".
    private func rateLine(_ units: BodyUnits) -> String {
        var parts: [String] = []
        if let rate = bodyStore.weeklyRate {
            let shown = units.mass(abs(rate))
            parts.append(shown < 0.05 ? "Steady" : "\(rate > 0 ? "+" : "−")\(BodyFormat.one(shown)) \(units.massSymbol) a week")
        } else {
            parts.append("Settles over two weeks")
        }
        if let goal = bodyStore.goal { parts.append("goal \(BodyFormat.trimmed(units.mass(goal)))") }
        return parts.joined(separator: " · ")
    }

    // MARK: Your numbers

    private var yourNumbers: some View {
        let facts = HltFacts(trendKg: bodyStore.trend, heightCm: numbers.stats.heightCm, bodyFat: numbers.stats.bodyFat)
        return VStack(spacing: 0) {
            NavigationLink { HltEnergyPage() } label: {
                PrgRow(glyph: .flame, title: "Maintenance", m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthMaintenance")
            NavigationLink { HltNumbersPage() } label: {
                PrgRow(glyph: .egg, title: "Protein", value: facts.protein.map { "\($0.lowerBound)–\($0.upperBound) g" } ?? "—", m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthProtein")
            NavigationLink { HltNumbersPage() } label: {
                PrgRow(glyph: .ruler, title: "BMI", value: facts.bmi.map { String(format: "%.1f", $0) } ?? "—", last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthBMI")
        }
    }

    // MARK: More

    private var more: some View {
        let count = supplements.items.count
        let taken = supplements.takenToday
        let on = access.asked
        return VStack(spacing: 0) {
            Button { path.append(Route.supplements) } label: {
                PrgRow(glyph: .pill, title: "Supplements", value: count == 0 ? "Add" : "\(taken) of \(count)",
                       valueColor: count > 0 && taken == count ? BruutColor.green : BruutColor.grey1, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthSupplements")
            NavigationLink { SettingsView(section: .access) } label: {
                PrgRow(glyph: .heart, glyphColor: on ? BruutColor.red : BruutColor.grey1, title: "Apple Health",
                       value: on ? "On" : "Off", m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthAccess")
            Button { path.append(Route.body) } label: {
                PrgRow(glyph: .tape, title: "Measurements", last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthMeasurements")
        }
    }
}

enum HealthLookKeys {
    /// The grey key fill: the raised surface.
    static var key: Color { BruutColor.raised }
}

// MARK: - The tab's numbers

/// Steps for the card's seven bars: the last six days and today.
enum HltSteps {
    struct Day: Hashable {
        let date: Date
        let steps: Int
        /// "M", "T"…
        let letter: String
    }

    static func week(history: [StepDay], today: Int?, now: Date, calendar: Calendar = .current) -> [Day] {
        let start = calendar.startOfDay(for: now)
        let byDay = Dictionary(history.map { (calendar.startOfDay(for: $0.date), $0.steps) }, uniquingKeysWith: { Swift.max($0, $1) })
        return (0..<7).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: start) ?? start
            let steps = back == 0 ? (today ?? byDay[day] ?? 0) : (byDay[day] ?? 0)
            let letter = String(day.formatted(.dateTime.weekday(.narrow)))
            return Day(date: day, steps: steps, letter: letter)
        }
    }

    /// "10k", "7,500".
    static func short(_ n: Int) -> String {
        n >= 1_000 && n % 1_000 == 0 ? "\(n / 1_000)k" : n.formatted()
    }
}

/// The protein range and BMI from trend weight and Health's height, and
/// FFMI once a body-fat reading exists. Nothing here is saved.
struct HltFacts {
    let trendKg: Double?
    let heightCm: Double?
    let bodyFat: Double?

    /// Grams a day: 1.4–1.8 g per kg (the calculator's rule).
    var protein: ClosedRange<Int>? {
        guard let kg = trendKg, let cm = heightCm else { return nil }
        return ProteinEstimate(height: String(format: "%.1f", cm), weight: String(format: "%.2f", kg), imperial: false)?.range
    }

    var bmi: Double? {
        guard let kg = trendKg, let cm = heightCm, cm > 0 else { return nil }
        return BodyMath.bmi(kg: kg, m: cm / 100)
    }

    var ffmi: Double? {
        guard let kg = trendKg, let cm = heightCm, cm > 0, let fat = bodyFat, fat > 0, fat < 70 else { return nil }
        return BodyMath.ffmi(kg: kg, bodyFat: fat, m: cm / 100)
    }
}

// MARK: - The trend chart

/// Body weight's trend: the smooth line ending on a white dot, a dashed
/// line at the goal when it sits near the trend.
struct HltTrend: View {
    let points: [Double]
    var goal: Double? = nil

    var body: some View {
        let points = points
        let goal = goal
        let hair = BruutColor.hair
        let ink = BruutColor.text
        Canvas { c, size in
            var floor = Path()
            floor.move(to: CGPoint(x: 0, y: size.height - 0.5))
            floor.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
            c.stroke(floor, with: .color(hair), lineWidth: 1)
            guard points.count >= 2, var lo = points.min(), var hi = points.max() else { return }
            // Show the goal only when it is within reach of the line's scale.
            let span0 = max(hi - lo, 0.5)
            let shownGoal = goal.flatMap { g in (lo - span0 * 1.5...hi + span0 * 1.5).contains(g) ? g : nil }
            if let g = shownGoal { lo = min(lo, g); hi = max(hi, g) }
            let span = max(hi - lo, 0.5)
            let x0: CGFloat = 1, x1 = size.width - 4
            let y0: CGFloat = 4, y1 = size.height - 4
            func y(_ v: Double) -> CGFloat { y0 + (y1 - y0) * CGFloat(1 - (v - lo) / span) }
            if let g = shownGoal {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y(g)))
                line.addLine(to: CGPoint(x: size.width, y: y(g)))
                c.stroke(line, with: .color(ink.opacity(0.42)), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }
            let pts = points.enumerated().map { i, v in
                CGPoint(x: x0 + (x1 - x0) * CGFloat(i) / CGFloat(points.count - 1), y: y(v))
            }
            c.stroke(BruutTrend.smooth(pts), with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            if let last = pts.last {
                c.fill(Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(ink))
            }
        }
        .accessibilityHidden(true)
    }
}
