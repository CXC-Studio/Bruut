import Charts
import SwiftUI

/// Health › Body (DESIGN.md, "Body"): your trend weight as the one huge
/// number, a sentence that works out the rate and how far to go (green only
/// toward your goal, never red), the 30 and 90 day change, the one white
/// "Log weight", the chart to scrub, the newest measurements as tiles, the
/// five newest weigh-ins, Save to Apple Health, and the calculators.
struct BodyPage: View {
    @State private var store = BodyStore.shared
    @State private var recovery = Recovery.shared
    @State private var sheet: BodySheet? = BodyPage.staged
    @Environment(\.openURL) private var openURL

    /// Everything the page opens.
    enum BodySheet: Identifiable {
        case log
        case edit(UUID)
        case goal
        case trendInfo
        case allWeights
        case health(BodyReading)
        case measure
        case part(BodyPart)

        var id: String {
            switch self {
            case .log: "log"
            case .edit(let id): "edit-\(id)"
            case .goal: "goal"
            case .trendInfo: "trend"
            case .allWeights: "all"
            case .health(let r): "health-\(r.id)"
            case .measure: "measure"
            case .part(let p): "part-\(p.rawValue)"
            }
        }
    }

    /// The screenshot walk opens the log sheet over the page.
    private static var staged: BodySheet? {
        Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "logSheet" ? .log : nil
    }

    private var units: BodyUnits { store.units }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Body") {
                    HeaderCircle(systemName: "questionmark", label: "What trend weight means") { sheet = .trendInfo }
                        .accessibilityIdentifier("trendInfo")
                }
                .padding(.bottom, Space.g3)
                if store.hasWeights {
                    hero
                        .padding(.bottom, Space.g5)
                    BodyWeightChart(store: store)
                        .padding(.bottom, Space.g6)
                } else if store.loaded {
                    empty
                        .padding(.bottom, Space.g6)
                } else {
                    HStack(spacing: Space.g3) {
                        ProgressView().tint(Sprint.muted)
                        Text("Reading Apple Health").font(.subheadline.weight(.medium)).foregroundStyle(Sprint.muted)
                    }
                    .frame(minHeight: 160)
                }
                BodyMeasurementsCard(store: store,
                                     log: { sheet = .measure },
                                     open: { sheet = .part($0) })
                    .padding(.bottom, Space.g6)
                if store.hasWeights {
                    recent
                        .padding(.bottom, Space.g6)
                }
                if store.healthStatus != .unavailable {
                    BodyHealthToggle(store: store)
                        .padding(.horizontal, 16)
                        .aheadTile(radius: 22)
                        .padding(.bottom, Space.g3)
                }
                NavigationLink { YourNumbersView() } label: {
                    AheadSettingsRow(icon: "chart.bar.fill", title: "Your numbers", value: "Maintenance, body fat", divider: false)
                        .aheadTile(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("yourNumbers")
                .padding(.bottom, Space.g5)
                Label("Weigh-ins from Apple Health and Bruut · stays on this phone", systemImage: "lock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .task { await store.refreshIfNeeded() }
        .sheet(item: $sheet) { s in
            switch s {
            case .log: WeightEntrySheet(store: store, mode: .new, measure: { sheet = .measure })
            case .edit(let id): WeightEntrySheet(store: store, mode: .edit(id))
            case .goal: WeightEntrySheet(store: store, mode: .goal)
            case .trendInfo: TrendInfoSheet()
            case .allWeights: AllWeighInsSheet(store: store)
            case .health(let r): HealthReadingSheet(reading: r, units: units, isWeight: true)
            case .measure: MeasurementsEntrySheet(store: store)
            case .part(let p): BodyPartSheet(store: store, part: p)
            }
        }
        .accessibilityIdentifier("bodyPane")
    }

    // MARK: Hero

    private var hero: some View {
        let trend = store.trend ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(BodyFormat.one(units.mass(trend)))
                    .wide(.hero)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(units.massSymbol)
                    .font(HealthLook.bigUnit)
                    .foregroundStyle(Sprint.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Trend weight \(BodyFormat.one(units.mass(trend))) \(units.massSpoken)")
            .accessibilityIdentifier("bodyTrend")
            Button { sheet = .goal } label: {
                MathLine(text: sentence(trend), size: HealthLook.sentence)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Sets your goal weight")
            .accessibilityIdentifier("bodyGoal")
            .padding(.top, Space.g1)
            let stats = changeStats
            if !stats.isEmpty {
                StatsRow(stats: stats)
                    .padding(.top, 10)
                    .accessibilityIdentifier("bodyChanges")
            }
            Button { sheet = .log } label: {
                Label("Log weight", systemImage: "scalemass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.sprint(.primary, .large))
            .accessibilityIdentifier("logWeight")
            .padding(.top, Space.g4)
        }
    }

    /// "Down 0.6 lb a week. 6.2 lb to 178." The rate green only when it
    /// heads toward your goal.
    private func sentence(_ trend: Double) -> Text {
        var out = Text("")
        if let rate = store.weeklyRate {
            let shown = units.mass(rate)
            if abs(shown) < 0.05 {
                out = Text("\(Text("Steady").foregroundStyle(Color.white).fontWeight(.heavy)) over 4 weeks.")
            } else {
                let tint: Color = store.tone(rate) == .toward ? Sprint.done : Color.white
                let words = "\(shown < 0 ? "Down" : "Up") \(BodyFormat.one(abs(shown))) \(units.massSymbol)"
                out = Text("\(Text(words).foregroundStyle(tint).fontWeight(.heavy)) a week.")
            }
        } else {
            out = Text("A weekly rate shows after two weeks of weigh-ins.")
        }
        if let goal = store.goal, let start = store.goalStart {
            if BodyGoalMath.reached(current: trend, goal: goal, start: start) {
                out = Text("\(out) \(Text("Goal reached.").foregroundStyle(Sprint.done).fontWeight(.heavy))")
            } else {
                let left = BodyGoalMath.remaining(current: trend, goal: goal, start: start)
                let bold = Text("\(BodyFormat.one(units.mass(left))) \(units.massSymbol)").foregroundStyle(Color.white).fontWeight(.heavy)
                out = Text("\(out) \(bold) to \(BodyFormat.trimmed(units.mass(goal))).")
            }
        } else {
            out = Text("\(out) Set a goal.")
        }
        return out
    }

    /// "−2.5 lb in 30 days · −6.8 lb in 90 days".
    private var changeStats: [AheadStat] {
        [30, 90].compactMap { days in
            store.change(over: days).map { c in
                AheadStat(value: BodyFormat.signed(units.mass(c)), word: "\(units.massSymbol) in \(days) days")
            }
        }
    }

    // MARK: Empty

    private var empty: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("No weigh-ins yet").wide(.screen).foregroundStyle(Sprint.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("Log your weight here, or weigh in on a scale that saves to Apple Health. Your trend starts with the first one.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
            Button { sheet = .log } label: {
                Label("Log weight", systemImage: "scalemass").frame(maxWidth: .infinity)
            }
            .buttonStyle(.sprint(.primary, .large))
            .accessibilityIdentifier("logWeight")
            if recovery.needsAccess {
                Button {
                    Task {
                        await recovery.connect()
                        await store.refresh()
                    }
                } label: {
                    GreyPill(title: "Connect Apple Health", icon: "heart.fill")
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weightEmpty")
    }

    // MARK: Recent

    private var recent: some View {
        let rows = Array(store.readings.suffix(5).reversed())
        return VStack(alignment: .leading, spacing: Space.g2) {
            HealthCaps(title: "Weigh-ins", trailing: "\(store.readings.count)")
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                               calendar: store.calendar, divider: i < rows.count - 1 || store.readings.count > rows.count) { open(r) }
                        .contextMenu {
                            if let id = r.entryID {
                                Button("Edit", systemImage: "pencil") { sheet = .edit(id) }
                                Button("Delete", systemImage: "trash", role: .destructive) { store.deleteWeight(id) }
                            } else {
                                Button("Open the Health app", systemImage: "heart") { openHealth() }
                            }
                        }
                }
                if store.readings.count > rows.count {
                    Button { sheet = .allWeights } label: {
                        HStack {
                            Text("Show all \(store.readings.count)").font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("showAllWeighIns")
                }
            }
            .aheadTile(radius: 22)
        }
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { sheet = .edit(id) } else { sheet = .health(r) }
    }

    private func openHealth() {
        if let url = URL(string: "x-apple-health://") { openURL(url) }
    }
}

// MARK: - Pieces

/// One weigh-in: when, where from, the weight and the change since the one before.
struct WeighInRow: View {
    let reading: BodyReading
    let previous: BodyReading?
    let units: BodyUnits
    let calendar: Calendar
    var divider = true
    let action: () -> Void

    var body: some View {
        let change = previous.map { reading.value - $0.value }
        Button(action: action) {
            HStack(spacing: Space.g3) {
                Image(systemName: reading.isLogged ? "hand.point.up.left.fill" : "heart.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 28, height: 28)
                    .background(Sprint.s2, in: .rect(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BodyDates.short(reading.date, calendar: calendar))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(reading.isLogged ? "Logged in Bruut" : reading.sourceName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(BodyFormat.one(units.mass(reading.value))).wide(.row)
                        UnitText(units.massSymbol)
                    }
                    if let change {
                        Text(BodyFormat.signed(units.mass(change)))
                            .font(.caption2.weight(.bold)).monospacedDigit()
                            .foregroundStyle(Sprint.muted)
                    }
                }
            }
            .padding(.horizontal, Space.g4)
            .frame(minHeight: 50)
            .overlay(alignment: .bottom) {
                if divider { TileRule().padding(.leading, 56) }
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken), \(BodyDates.spoken(reading.date))")
        .accessibilityValue([reading.isLogged ? "logged in Bruut" : "from \(reading.sourceName)",
                             change.map { BodyFormat.spoken(units.mass($0), unit: units.massSpoken) + " on the one before" }]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(reading.isLogged ? "Edits this weigh-in. Touch and hold for more." : "Shows where it came from")
        .accessibilityAddTraits(.isButton)
    }
}

/// The empty hero's picture: a dashed line where the trend will be.
private struct EmptyTrendArt: View {
    var body: some View {
        let ink: Color = Sprint.s3
        Canvas { ctx, size in
            var p = Path()
            let w = size.width, h = size.height
            p.move(to: CGPoint(x: 0, y: h * 0.35))
            p.addCurve(to: CGPoint(x: w, y: h * 0.7),
                       control1: CGPoint(x: w * 0.35, y: h * 0.2),
                       control2: CGPoint(x: w * 0.6, y: h * 0.85))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7]))
        }
        .accessibilityHidden(true)
    }
}

/// Dates the Body pane writes, short and spoken.
enum BodyDates {
    /// "Today, 7:40 AM", "Yesterday, 7:40 AM", "Tue, Nov 24", "Nov 24, 2025".
    static func short(_ d: Date, calendar: Calendar = .current) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(d) { return "Today, " + time }
        if calendar.isDateInYesterday(d) { return "Yesterday, " + time }
        if calendar.isDate(d, equalTo: .now, toGranularity: .year) {
            return d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return d.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "Today", "Yesterday", "Mon" within the week, else "Nov 24".
    static func relative(_ d: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(d) { return "Today" }
        if calendar.isDateInYesterday(d) { return "Yesterday" }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: calendar.startOfDay(for: .now)).day,
           (days > 0) && (days < 7) {
            return d.formatted(.dateTime.weekday(.abbreviated))
        }
        return day(d, calendar: calendar)
    }

    /// "Nov 24" or "Nov 24, 2025".
    static func day(_ d: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(d, equalTo: .now, toGranularity: .year)
            ? d.formatted(.dateTime.month(.abbreviated).day())
            : d.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func spoken(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.wide).month(.wide).day().hour().minute())
    }
}

// MARK: - Chart

/// TREND · 3 MONTHS with the range switch, then each day's weigh-in as a
/// small grey dot, the trend as a white line ending in a dot, and the goal
/// dashed. Drag to read any day: one soft tick per day, and a callout with
/// the day, its weigh-in and the trend.
struct BodyWeightChart: View {
    let store: BodyStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var range: BodyRange = .quarter
    @State private var picked: Date?
    @State private var selected: Int?
    @State private var drawn = Motion.uiTesting

    private static let height: CGFloat = 150

    private var units: BodyUnits { store.units }

    private var points: [TrendDay] {
        range.points(store.trendDays, now: .now, calendar: store.calendar)
    }

    var body: some View {
        let pts = points
        let held = selected.flatMap { pts.indices.contains($0) ? pts[$0] : nil }
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: Space.g2) {
                Caps(text: "Trend · \(range.spoken.replacingOccurrences(of: "Last ", with: ""))")
                Spacer(minLength: Space.g2)
                // The switch steps aside while a day is held.
                MiniTrack(options: BodyRange.allCases, selected: range, title: { $0.short },
                          identifier: { "bodyRange-\($0.rawValue)" }, label: "Range") { r in
                    range = r
                    selected = nil
                    Feel.selection()
                }
                .fixedSize()
                .opacity(held == nil ? 1 : 0)
                .allowsHitTesting(held == nil)
            }
            if pts.isEmpty {
                Text("No weigh-ins in this range.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .frame(maxWidth: .infinity, minHeight: Self.height)
            } else {
                chart(pts, held: held)
                    .frame(height: Self.height)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bodyweightChart")
        .onAppear {
            // A held day about three weeks back, as the mockup scrubs it.
            if ProcessInfo.processInfo.arguments.contains("-chartScrub"), pts.count > 4 { selected = max(0, pts.count - 25) }
        }
        .task {
            guard !drawn else { return }
            if reduceMotion { drawn = true } else { withAnimation(.easeOut(duration: 0.8)) { drawn = true } }
        }
    }

    // MARK: Plot

    /// The goal joins the scale only when it's near the data; a goal far
    /// off would squash the line flat.
    private func goalFits(_ goal: Double, _ pts: [TrendDay]) -> Bool {
        let vs = pts.flatMap { [$0.mean, $0.trend] }
        guard let lo = vs.min(), let hi = vs.max() else { return false }
        let reach = max(hi - lo, 1.5)
        return goal >= lo - reach && goal <= hi + reach
    }

    private func yDomain(_ pts: [TrendDay]) -> ClosedRange<Double> {
        var vs = pts.flatMap { [units.mass($0.mean), units.mass($0.trend)] }
        if let goal = store.goal, goalFits(goal, pts) { vs.append(units.mass(goal)) }
        guard let lo = vs.min(), let hi = vs.max() else { return 0...1 }
        let pad = max(hi - lo, 2) * 0.14
        return (lo - pad)...(hi + pad)
    }

    private func xDomain(_ pts: [TrendDay]) -> ClosedRange<Date> {
        let end = (pts.last?.day ?? .now).addingTimeInterval(86_400)
        let start = range.start(endingAt: pts.last?.day ?? .now, calendar: store.calendar) ?? (pts.first?.day ?? end.addingTimeInterval(-30 * 86_400))
        return min(start, end.addingTimeInterval(-7 * 86_400))...end
    }

    private func chart(_ pts: [TrendDay], held: TrendDay?) -> some View {
        // Read here: chart closures may run off the main actor.
        let dot: Color = Color.white.opacity(0.34)
        let line: Color = Color.white
        let goalInk: Color = Color.white.opacity(0.42)
        let grid: Color = Color.white.opacity(0.10)
        let axisInk: Color = Sprint.faint
        let ring: Color = Sprint.bg
        let u = units
        let goal = store.goal.flatMap { goalFits($0, pts) ? u.mass($0) : nil }
        let domain = yDomain(pts)
        let dayFormat = xFormat(pts)
        let last = pts.last
        let symbol = u.massSymbol
        let calloutFont: Font = .wide(.small)
        return Chart {
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(goalInk)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Goal \(BodyFormat.trimmed(goal))").font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.7))
                    }
            }
            if let held {
                RuleMark(x: .value("Day", held.day))
                    .foregroundStyle(Color.white.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(pts) { p in
                PointMark(x: .value("Day", p.day), y: .value("Weighed", u.mass(p.mean)))
                    .foregroundStyle(dot)
                    .symbolSize(pts.count > 120 ? 8 : 14)
            }
            ForEach(pts) { p in
                LineMark(x: .value("Day", p.day), y: .value("Trend", u.mass(p.trend)), series: .value("Series", "Trend"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(line)
                    .lineStyle(StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
            }
            if let last {
                PointMark(x: .value("Day", last.day), y: .value("Trend", u.mass(last.trend)))
                    .symbolSize(70)
                    .foregroundStyle(line)
            }
            if let held {
                PointMark(x: .value("Day", held.day), y: .value("Trend", u.mass(held.trend)))
                    .symbolSize(150)
                    .foregroundStyle(ring)
                PointMark(x: .value("Day", held.day), y: .value("Trend", u.mass(held.trend)))
                    .symbolSize(64)
                    .foregroundStyle(line)
                    .annotation(position: .top, spacing: 8, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 0) {
                            Text("\(held.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · trend \(BodyFormat.one(u.mass(held.trend)))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.black.opacity(0.6))
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text(BodyFormat.one(u.mass(held.mean))).font(calloutFont)
                                Text(symbol).font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(Color.black)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white, in: .rect(cornerRadius: 10, style: .continuous))
                    }
            }
        }
        .chartXScale(domain: xDomain(pts))
        .chartYScale(domain: domain)
        .chartXSelection(value: $picked)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(grid)
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text("\(Int(d.rounded()))") }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(axisInk)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: dayFormat, centered: false)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(axisInk)
            }
        }
        .chartPlotStyle { plot in
            plot.mask(alignment: .leading) {
                Rectangle()
                    .padding(.horizontal, -8)
                    .padding(.vertical, -40)
                    .scaleEffect(x: drawn || reduceMotion ? 1 : 0, anchor: .leading)
            }
        }
        .onChange(of: picked) { _, date in scrub(to: date, pts) }
        // One adjustable element: swipe up or down to move a day.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight chart, \(range.spoken.lowercased())")
        .accessibilityValue(spoken(held ?? pts.last))
        .accessibilityHint("Swipe up or down to move between days.")
        .accessibilityAdjustableAction { direction in
            let i = selected ?? (pts.count - 1)
            let j = min(max(0, i + (direction == .increment ? 1 : -1)), pts.count - 1)
            if j != i { selected = j }
        }
        .accessibilityIdentifier("bodyScrub")
    }

    private func xFormat(_ pts: [TrendDay]) -> Date.FormatStyle {
        guard let a = pts.first?.day, let b = pts.last?.day, b.timeIntervalSince(a) > 300 * 86_400 else {
            return Date.FormatStyle().month(.abbreviated)
        }
        return Date.FormatStyle().month(.abbreviated).year(.twoDigits)
    }

    /// Snaps to the nearest day; a tick only when that changes. Nil means
    /// the finger lifted: the day stays held.
    private func scrub(to date: Date?, _ pts: [TrendDay]) {
        guard let date, !pts.isEmpty else { return }
        let i = pts.indices.min { abs(pts[$0].day.timeIntervalSince(date)) < abs(pts[$1].day.timeIntervalSince(date)) }
        if let i, i != selected {
            selected = i
            Feel.selection()
        }
    }

    private func spoken(_ p: TrendDay?) -> String {
        guard let p else { return "" }
        return "\(p.day.formatted(.dateTime.weekday(.wide).month(.wide).day())), weighed \(BodyFormat.one(units.mass(p.mean))) \(units.massSpoken), trend \(BodyFormat.one(units.mass(p.trend)))"
    }
}

// MARK: - Apple Health toggle

/// "Save to Apple Health" for Body, the water toggle's twin.
struct BodyHealthToggle: View {
    let store: BodyStore
    @State private var enabling = false

    private var binding: Binding<Bool> {
        Binding {
            store.healthStatus == .on || store.healthStatus == .denied
        } set: { on in
            if on {
                enabling = true
                Task {
                    await store.enableHealthSync()
                    enabling = false
                }
            } else {
                store.disableHealthSync()
            }
        }
    }

    private var sub: String {
        switch store.healthStatus {
        case .off: "Weigh-ins, body fat and waist you log here are also saved to Apple Health."
        case .on: "What you log, change or delete here is kept in step in Apple Health. Other sites stay in Bruut."
        case .denied: "Allow in Settings > Health > Bruut"
        case .unavailable: "Apple Health isn't available on this device. Body stays in Bruut."
        }
    }

    var body: some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Save to Apple Health").tTitle()
                HStack(alignment: .firstTextBaseline, spacing: Space.g1) {
                    if store.healthStatus == .denied {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Sprint.warning)
                            .accessibilityHidden(true)
                    }
                    Text(sub).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Sprint.green)
        .disabled(store.healthStatus == .unavailable || enabling)
        .padding(.vertical, Space.g3)
        .onAppear { store.refreshHealthStatus() }
        .accessibilityIdentifier("bodyHealth")
    }
}

// MARK: - Trend explainer

/// What trend weight is, in plain words.
struct TrendInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                SheetHeader(title: "Trend weight") { dismiss() }
                Text("The scale moves a pound or two a day with water, salt, food and the bathroom. Fat and muscle don't move that fast. Your trend weight is what's left when you average the noise out.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Space.g3) {
                    infoRow("1", "Each day, the trend moves a tenth of the way toward that day's weigh-in. Weigh twice in a day and Bruut uses the average.")
                    infoRow("2", "Miss days and the next weigh-in counts for the days you missed, so a gap doesn't freeze the trend.")
                    infoRow("3", "One heavy morning moves the trend a tenth as much. A real change shows within about two weeks.")
                    infoRow("4", "The changes (7, 30, 90 days) and the weekly rate are the trend's, not the scale's.")
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .boardCard()
                Text("It's the same idea as The Hacker's Diet, Happy Scale and MacroFactor: an exponentially weighted moving average. The dots on the chart are your weigh-ins; the line is the trend.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Text("Weigh in the same way each time: morning, after the bathroom, before food. Daily is best; three times a week is enough.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g4)
        }
        .bruutSheet([.medium, .large])
    }

    private func infoRow(_ n: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            Text(n).font(.numeralStat).foregroundStyle(Sprint.muted).frame(width: 18)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A weigh-in or measurement from another app: where it came from, and
/// where to change it.
struct HealthReadingSheet: View {
    let reading: BodyReading
    let units: BodyUnits
    var isWeight = true
    var site: BodySite? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: "From \(reading.sourceName)")
                SheetHeader(title: BodyDates.short(reading.date)) { dismiss() }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(valueText).bigNumber(64)
                Text(unitText).tTitle().foregroundStyle(Sprint.muted)
            }
            Text("\(reading.sourceName) saved this to Apple Health, so it's \(reading.sourceName)'s to change. Edit or delete it in the Health app, and Bruut follows the next time it reads Health.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
            Button("Open the Health app") {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
            }
            .buttonStyle(.sprint(.secondary, .medium))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.g4)
        .bruutSheet([.medium, .large])
    }

    private var valueText: String {
        if isWeight { return BodyFormat.one(units.mass(reading.value)) }
        guard let site else { return BodyFormat.one(reading.value) }
        return BodyFormat.one(units.shown(reading.value, site: site))
    }

    private var unitText: String {
        if isWeight { return units.massSymbol }
        return site.map { units.symbol(for: $0) } ?? ""
    }
}
