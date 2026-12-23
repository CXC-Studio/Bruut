import SwiftUI

/// Health (build 29): the tab's name and the date; Water as the tab's one hero, with the
/// bottle; Steps; Supplements by time of day; Body weight; Measurements;
/// then one Calculators row at the foot (the calculator tiles live on its page and
/// the profile's). Opening this tab never starts a connection or changes a
/// goal: Connect and the add keys are the only things that ask.
struct HealthTab: View {
    @Binding var path: NavigationPath
    @State private var bodyStore = BodyStore.shared
    @State private var numbers = BodyNumbers.shared
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var access = HealthAccess.shared
    @State private var adding = false
    /// Steps › Connect opens "Steps from Apple Health" first (build 29).
    @State private var asksHealth = false
    @State private var toast: String?
    /// Goes up with each add, restarting the toast's 5 s: the same drink
    /// twice says the same words.
    @State private var toastToken = 0
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var zoom

    var body: some View {
        let now = HomeDemo.now
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PrgTabHeader(title: "Health", sub: now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                             m: m, identifier: "healthHero", subAlways: true)
                waterHero
                    .padding(.top, m.small ? 12 : 16)
                stepsCard
                    .padding(.top, m.gap)
                HltSupplementCard(m: m) { path.append(Route.supplements) }
                    .padding(.top, m.gap)
                bodyCard
                    .padding(.top, m.gap)
                MsrHealthCard(m: m, open: { path.append(Route.measurements) }, measure: { path.append(Route.measure(nil)) })
                    .padding(.top, m.gap)
                calculatorsRow
                    .padding(.top, 8)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 4)
            .clearsNav()
        }
        .scrollIndicators(.hidden)
        .tabTop(.health)
        // The screenshot walk's look at the tab's foot and middle.
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : HomeDemo.middle ? .center : nil)
        .bruutRefresh {
            await BodyStore.shared.refresh()
            await steps.refresh()
        }
        .prgMetrics($m)
        .statusFade(BruutColor.page, tab: true)
        .bruutBackground(BruutColor.page)
        .sheet(isPresented: $adding) { WeightEntrySheet(store: bodyStore, mode: .new) }
        .navigationDestination(isPresented: $asksHealth) { HealthStepsAskPage() }
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : Motion.fade) { self.toast = nil }
                }
                .clearsNav()
                .transition(.opacity)
                .task(id: toastToken) {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(Motion.fade) { self.toast = nil }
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

    // MARK: Steps

    private var stepsCard: some View {
        let goal = steps.goal.goal
        let has = steps.hasTodayReading
        let count = has ? steps.count : 0
        let met = has && steps.kind != .save && goal > 0 && count >= goal
        let connect = !has && access.needsAccess
        // At the large text sizes the words go under the meter, so the
        // number keeps the card's width.
        let large = type.isAccessibilitySize
        return Button { path.append(Route.steps) } label: {
            PrgCard(m: m) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(has ? count.formatted() : "–")
                                .font(BruutFont.wide(m.tileNumber, type))
                                .tracking(-0.03 * m.tileNumber)
                                .foregroundStyle(has ? BruutColor.text : BruutColor.grey2)
                                .contentTransition(.numericText(value: Double(count)))
                                .animation(Motion.animation(Motion.roll, reduceMotion: reduceMotion), value: count)
                            Text("steps")
                                .font(BruutFont.text(14, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(minHeight: 32)
                        BruutMeter(fraction: goal > 0 ? min(1, Double(count) / Double(goal)) : 0,
                                   color: met ? BruutColor.green : BruutColor.text)
                            .padding(.top, 10)
                            .animation(Motion.animation(Motion.roll, reduceMotion: reduceMotion), value: count)
                        if large, !connect {
                            stepsWords(has: has, count: count, goal: goal, met: met)
                                .padding(.top, 8)
                        }
                    }
                    if !connect {
                        if !large { stepsWords(has: has, count: count, goal: goal, met: met) }
                        BruutEndChevron(size: 9)
                    } else {
                        Color.clear.frame(width: 84, height: 1)
                    }
                }
            }
            .contentShape(.rect)
            .zoomSource(ZoomID.steps, in: zoom, cornerRadius: BruutRadius.card)
        }
        .buttonStyle(BruutPressStyle(scale: 0.98))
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
                    Feel.selection()
                    asksHealth = true
                }
                .buttonStyle(.bruutChip)
                .padding(.top, m.pad - 2)
                .padding(.trailing, m.pad)
                .accessibilityIdentifier("healthConnect")
            }
        }
    }

    /// "588 to go", beside the number, or under the meter at large text.
    private func stepsWords(has: Bool, count: Int, goal: Int, met: Bool) -> some View {
        Text(stepsCaption(has: has, count: count, goal: goal, met: met))
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(met ? BruutColor.green : BruutColor.grey2)
            .monospacedDigit()
            .lineLimit(1)
    }

    private func stepsCaption(has: Bool, count: Int, goal: Int, met: Bool) -> String {
        guard has else { return "No reading today" }
        if steps.kind == .save { return "Day saved" }
        guard goal > 0 else { return "Goal paused" }
        return met ? "Goal met" : "\((goal - count).formatted()) to go"
    }

    // MARK: Water

    /// Build 29: Water is Health's one hero (L2, radius 28): the bottle at
    /// the right, the day's amount large, "of 100 oz · 42 to go", the eight
    /// segments and two quick adds. The card opens the Water page.
    private var waterHero: some View {
        let amount = Int(water.unit.rounded(water.todayMilliliters))
        let goal = Int(water.unit.rounded(water.goalMilliliters))
        let unit = water.unit.label
        let segments = 8
        // The last lit segment part-fills, as on the Water page.
        let filled = water.progress * Double(segments)
        let line = !water.hasGoal ? "No goal set"
            : (water.reachedGoal ? "of \(goal) \(unit) · goal met" : "of \(goal) \(unit) · \(water.remainingText) to go")
        let large = type.isAccessibilitySize
        // 5:12, so 96 wide stands 230 tall: its base 16 off the card's foot,
        // level with the quick adds, and the pour clear of the top.
        let bottleWidth: CGFloat = m.small ? 84 : 96
        let size: CGFloat = m.small ? 54 : 64
        return Button { path.append(Route.water) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // Tight, the last digit at its own width: tightened too,
                    // the text's box is narrower than the "8" and cuts it.
                    Text.tight(amount.formatted(), -0.06 * size)
                        .font(BruutFont.wide(size, type))
                        .foregroundStyle(BruutColor.text)
                        .contentTransition(.numericText(value: Double(amount)))
                        .animation(pour, value: amount)
                    Text(unit)
                        .font(BruutFont.text(18, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
                Text(line)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(water.reachedGoal ? BruutColor.green : BruutColor.grey1)
                    .monospacedDigit()
                    .padding(.top, 8)
                BruutSegments(count: segments, filled: filled, color: water.reachedGoal ? BruutColor.green : BruutColor.blue)
                    .frame(maxWidth: 190)
                    .padding(.top, 16)
                    .animation(pour, value: filled)
                // Room for the quick adds, drawn over the card below so they
                // are their own buttons.
                Color.clear.frame(height: max(44, HomeType.size(15, type) * 1.2 + 16) + 18)
            }
            .padding(.trailing, large ? 0 : bottleWidth + 12)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 250, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                if !large {
                    WaterBottleView(fill: water.progress, style: .compact, disturbance: water.changeCount,
                                    celebrate: moments.celebrations, tiltEnabled: false)
                        .frame(width: bottleWidth)
                        .padding(.bottom, 16)
                        .padding(.trailing, 26)
                        .accessibilityHidden(true)
                }
            }
            .bruutHero()
            .contentShape(.rect)
            .zoomSource(ZoomID.water, in: zoom, cornerRadius: BruutRadius.hero)
        }
        .buttonStyle(BruutPressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water")
        .accessibilityValue(water.accessibilitySummary)
        .accessibilityHint("Opens water")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthWater")
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: 8) {
                quickAdd(water.quickAddMilliliters, id: "healthAddWater")
                if let second = secondDrink { quickAdd(second, id: "healthAddWater2") }
            }
            .padding(.leading, 20)
            .padding(.bottom, 20)
        }
    }

    /// The number and the segments rise with the bottle: the pour takes most
    /// of a second, so they take 0.6 s rather than the quick roll.
    private var pour: Animation? {
        BruutSpring.pick(Animation.spring(response: 0.6, dampingFraction: 1), reduceMotion: reduceMotion)
    }

    /// The next of your drink's sizes up from the quick add (+16 oz beside
    /// +12 oz).
    private var secondDrink: Double? {
        water.unit.presets.map { water.unit.inMilliliters($0) }.first { $0 > water.quickAddMilliliters + 1 }
    }

    private func quickAdd(_ ml: Double, id: String) -> some View {
        Button {
            let entry: WaterEntry? = moments.perform { water.add(ml, unit: .milliliters) }
            if let entry {
                withAnimation(Motion.uiTesting ? nil : Motion.fade) {
                    toast = "Added " + water.unit.drinkLabel(entry.milliliters)
                }
                toastToken += 1
            }
        } label: {
            // 44 tall: the tab's most tapped key.
            Text(water.presetText(ml))
                .font(BruutFont.text(15, .bold, type))
                .foregroundStyle(BruutColor.blueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(Capsule().fill(BruutColor.waterChip))
                .contentShape(.capsule)
        }
        .buttonStyle(WaterPress())
        .accessibilityLabel("Add \(water.unit.spoken(ml, style: .preset))")
        .accessibilityIdentifier(id)
    }

    // MARK: Body weight

    /// Your latest weigh-in, as you entered it. The trend is the line under
    /// it and one quiet line of words.
    private var bodyCard: some View {
        let units = bodyStore.units
        let latest = bodyStore.latest
        let days = Array(bodyStore.trendDays.suffix(91))
        return Button { path.append(Route.body) } label: {
            PrgCard(m: m, bottom: days.count >= 2 ? m.pad - 1 : m.pad) {
                if let latest {
                    PrgNumberRow(value: BodyFormat.one(units.mass(latest.value)), unit: units.massSymbol, size: m.tileNumber)
                    PrgCaption(HltWeight.trendLine(bodyStore) ?? BodyDates.relative(latest.date, calendar: bodyStore.calendar))
                    if days.count >= 2 {
                        VStack(spacing: 4) {
                            HltTrend(points: days.map { units.mass($0.trend) })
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
                        // As tall as the chip beside it, so they share a line.
                        .frame(minHeight: BruutButton.chipHeight)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Body weight")
        .accessibilityValue(latest.map { reading in
            ["\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken)", HltWeight.trendLine(bodyStore)]
                .compactMap { $0 }.joined(separator: ", ")
        } ?? "No weigh-ins yet")
        .accessibilityHint("Opens body weight")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthBody")
        .overlay(alignment: .topTrailing) {
            // On the card's own margins, like everything else in it.
            Button("Log weight") { adding = true }
                .buttonStyle(.bruutChip)
                .padding(.top, m.pad - 2)
                .padding(.trailing, m.pad)
                .accessibilityIdentifier("healthAddWeight")
        }
    }

    // MARK: Calculators

    /// The one row at the foot: every calculator is on its page.
    private var calculatorsRow: some View {
        Button { path.append(Route.calculators) } label: {
            PrgRow(glyph: .calculator, title: "Calculators", last: true, m: m)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityIdentifier("healthCalculators")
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

// MARK: - Body weight's words

/// What every body-weight card says under your latest weigh-in.
enum HltWeight {
    /// "Trend 184.2 · −0.6 a week": the smoothed line in words, always
    /// second to the weigh-in. Nil with one weigh-in: there is no trend yet.
    static func trendLine(_ store: BodyStore) -> String? {
        guard store.trendDays.count >= 2, let trend = store.trend else { return nil }
        let words = "Trend \(BodyFormat.one(store.units.mass(trend)))"
        return pace(store).map { words + " · " + $0 } ?? words
    }

    /// "−0.6 a week", "steady"; nil until there is a rate to tell.
    static func pace(_ store: BodyStore) -> String? {
        guard let rate = store.weeklyRate else { return nil }
        let shown = store.units.mass(rate)
        return abs(shown) < 0.05 ? "steady" : "\(BodyFormat.signed(shown)) a week"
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
