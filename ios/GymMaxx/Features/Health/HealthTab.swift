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
    /// How tall the page shows: `foldTop` is read again when it changes.
    @State private var pageHeight: CGFloat = 0
    @Environment(\.navRoom) private var navRoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var zoom

    private static let pageTop: CGFloat = 4

    /// The nav's top edge in the page's column; nil with no nav (as on
    /// Progress).
    private var foldTop: CGFloat? {
        let shown = pageHeight
        guard navRoom > 0 else { return nil }
        if let top = NavFold.windowNavTop() { return top - Self.pageTop }
        return shown > 0 ? shown - BottomNav.floating(workout: false) - Self.pageTop : nil
    }

    var body: some View {
        let now = HomeDemo.now
        let factor = HomeType.factor(type)
        ScrollView {
            // Build 32: the shorter cards of build 31 left Measurements'
            // first line half behind the nav at rest. The parts at the foot
            // rest readable above it, or wholly under it, as on Progress.
            NavFoldStack(navTop: foldTop, solid: NavEdgeFade.solid) {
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
                    .navFold(HealthFold.body(gap: m.gap, factor: factor))
                MsrHealthCard(m: m, open: { path.append(Route.measurements) }, measure: { path.append(Route.measure(nil)) })
                    .padding(.top, m.gap)
                    .navFold(HealthFold.measurements(m, factor: factor))
                calculatorsRow
                    .padding(.top, HealthFold.calculatorsLead)
                    .navFold(HealthFold.calculators(m, factor: factor))
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, Self.pageTop)
            .clearsNav()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pageHeight = $0 }
        .scrollIndicators(.hidden)
        .tabTop(.health)
        // The screenshot walk's look at the tab's foot and middle.
        .defaultScrollAnchor(HomeDemo.scrolled ? .bottom : HomeDemo.middle ? .center : nil)
        .bruutRefreshReading {
            await BodyStore.shared.refresh()
            await steps.refresh()
            // Without Apple Health both end at once with nothing read.
            return Motion.uiTesting || (ExternalAccess.featuresOn && (access.asked || bodyStore.readsHealth))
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
                            : (connect ? "Needs Apple Health" : stepsMissing))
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

    private var stepsMissing: String {
        HealthPageWords.stepsMissing(loaded: steps.loaded || !ExternalAccess.featuresOn, any: steps.hasSteps)
    }

    private func stepsCaption(has: Bool, count: Int, goal: Int, met: Bool) -> String {
        guard has else { return stepsMissing }
        if steps.kind == .save { return "Day saved" }
        guard goal > 0 else { return "Goal paused" }
        return met ? "Goal met" : "\((goal - count).formatted()) to go"
    }

    // MARK: Water

    /// The bottle shows the fill level. Quick adds remain separate controls.
    private var waterHero: some View {
        let amount = Int(water.unit.rounded(water.todayMilliliters))
        let unit = water.unit.label
        let line = water.goalLine
        let large = type.isAccessibilitySize
        let bottleWidth: CGFloat = m.small ? 68 : 76
        let size: CGFloat = m.small ? 42 : 48
        return Button { path.append(Route.water) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Water")
                    .font(BruutFont.text(17, .semibold, type))
                    .foregroundStyle(BruutColor.text)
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
                // Room for the quick adds, drawn over the card below so they
                // are their own buttons.
                Color.clear.frame(height: max(44, HomeType.size(15, type) * 1.2 + 16) + 18)
            }
            .padding(.trailing, large ? 0 : bottleWidth + 12)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: m.small ? 200 : 216, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                if !large {
                    WaterBottleView(fill: water.bottleFill, style: .compact, disturbance: water.changeCount,
                                    celebrate: moments.celebrations, tiltEnabled: false)
                        .frame(width: bottleWidth, height: bottleWidth * 2.4)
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

    /// The number rises with the bottle: the pour takes most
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
                // The toast speaks for itself as it appears; one already up
                // only changes its number, so a second drink is said here.
                if toast != nil {
                    AccessibilityNotification.Announcement(water.addedSpoken(entry.milliliters)).post()
                }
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

    /// The history and the quick log each have their own touch target.
    private var bodyCard: some View {
        let units = bodyStore.units
        let latest = bodyStore.latest
        let layout = type >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            Button { path.append(Route.body) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    if let latest {
                        BruutNumber(value: BodyFormat.one(units.mass(latest.value)), unit: units.massSymbol, size: 17)
                            .contentTransition(.numericText())
                        Text("Body weight")
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                    } else {
                        Text("No weigh-ins yet")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Body weight")
            .accessibilityValue(latest.map { reading in
                ["\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken)", HltWeight.trendLine(bodyStore)]
                    .compactMap { $0 }.joined(separator: ", ")
            } ?? "No weigh-ins yet")
            .accessibilityHint("Opens body weight and trends")
            .accessibilityIdentifier("healthBody")
            Button { adding = true } label: {
                HStack(spacing: 8) {
                    Text("Log weight")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    BruutEndChevron()
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("healthAddWeight")
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { BruutColor.hair.frame(height: 1) }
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

/// What of Health's last three parts has to be readable above the nav for
/// the part to rest there (`NavFoldStack`); else it rests wholly under it.
/// Each is a whole part: none of them is long enough to rest half shown.
enum HealthFold {
    /// How far above the nav a part has to end, as on Progress.
    static let clear: CGFloat = 8
    static let calculatorsLead: CGFloat = 8

    /// Body weight's row: its 8 above and below, and the number over its
    /// label (never less than the 44 pt of its touch target).
    static func body(gap: CGFloat, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: gap, height: 16 + max(44, 40 * factor), clear: clear)
    }

    /// Measurements' card: its figure, or its three lines of words where
    /// larger text makes them the taller.
    static func measurements(_ m: BruutMetrics, factor: CGFloat) -> NavFoldRest {
        let figure: CGFloat = m.small ? 72 : 80
        return NavFoldRest(lead: m.gap, height: (m.pad - 2) + 14 + max(figure, 36 + 34 * factor) + m.pad, clear: clear)
    }

    /// The Calculators row.
    static func calculators(_ m: BruutMetrics, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: calculatorsLead, height: max(m.prgRow1, 28 + 20 * factor), clear: clear)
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
    static func trendLine(_ store: BodyStore, now: Date = .now) -> String? {
        guard store.trendDays.count >= 2, let trend = store.trend else { return nil }
        let words = "Trend \(BodyFormat.one(store.units.mass(trend)))"
        // A pace is about now: after two weeks off the scale there is none.
        if let last = store.latest?.date, isOld(last, now: now, calendar: store.calendar) {
            return words + " · last weighed " + day(last, store)
        }
        return pace(store).map { words + " · " + $0 } ?? words
    }

    /// Two weeks or more since that weigh-in.
    static func isOld(_ last: Date, now: Date, calendar: Calendar) -> Bool {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day ?? 0
        return days >= 14
    }

    /// "Last weighed Oct 20", for a chart with nothing recent to draw.
    static func lastWeighed(_ store: BodyStore) -> String {
        store.latest.map { "Last weighed " + day($0.date, store) } ?? "No weigh-ins yet"
    }

    private static func day(_ date: Date, _ store: BodyStore) -> String { BodyDates.day(date, calendar: store.calendar) }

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
