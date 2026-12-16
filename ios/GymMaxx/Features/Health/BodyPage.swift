import Charts
import SwiftUI

/// Observed weight trend and measurements. Historical weight goals are
/// excluded from this screen, including the chart and empty state.
struct BodyPage: View {
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var eligibility = ""
    private var canConnect: Bool {
        _ = eligibility
        return ExternalAccess.featuresOn
    }
    @State private var store = BodyStore.shared
    @State private var access = HealthAccess.shared
    @State private var connecting = false
    @State private var sheet: BodySheet? = BodyPage.staged
    @Environment(\.openURL) private var openURL
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type

    /// Everything the page opens.
    enum BodySheet: Identifiable {
        case log
        case edit(UUID)
        case trendInfo
        case allWeights
        case health(BodyReading)
        case measure
        case part(BodyPart)

        var id: String {
            switch self {
            case .log: "log"
            case .edit(let id): "edit-\(id)"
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

    @State private var failedDelete: BodyDeleteAttempt?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Body", date: Day.header(HomeDemo.now)) {
                    HeaderCircle(systemName: "questionmark", label: "What trend weight means") { sheet = .trendInfo }
                        .accessibilityIdentifier("trendInfo")
                }
                if store.healthRetryNeeded {
                    HealthFootnote(text: "Saved in Bruut. Some Apple Health changes failed.")
                    Button("Retry Apple Health changes") { store.retryHealthSync() }
                } else if store.healthSyncPending {
                    HealthFootnote(text: "Saved in Bruut. Updating Apple Health…")
                }
                if store.healthReadFailed {
                    HealthFootnote(text: "Apple Health could not refresh. Earlier readings may still appear. Check their dates or pull down to refresh.")
                        .padding(.bottom, 10)
                }
                if store.hasWeights {
                    HealthTitleBlock(eyebrow: "Trend · from your weigh-ins", title: "Body weight",
                                     facts: "\(store.readings.count) weigh-ins" + (store.readings.first.map { " since " + HomeDate.line($0.date) } ?? ""))
                    hero
                        .padding(.top, 16)
                    VStack(alignment: .leading, spacing: 0) {
                        BodyWeightChart(store: store)
                    }
                    .padding(16)
                    .aheadTile()
                    .padding(.top, 20)
                    BodyMeasurementsCard(store: store, log: { sheet = .measure }, open: { sheet = .part($0) })
                        .padding(.top, 10)
                    recent
                        .padding(.top, 10)
                } else {
                    // Manual entry stays available during a read, after a
                    // cancellation and with no Health access at all.
                    quiet
                }
                if canConnect && store.healthStatus != .unavailable {
                    if !access.bodyAsked {
                        Button {
                            connecting = true
                            Task {
                                await access.connectBody()
                                await store.refresh()
                                connecting = false
                            }
                        } label: {
                            HealthRow(icon: "heart.fill", title: "Read from Apple Health",
                                      sub: "Weight, body fat and waist", iconColor: HealthLook.healthPink)
                        }
                        .buttonStyle(.plain)
                        .disabled(connecting)
                        .accessibilityIdentifier("bodyHealthRead")
                        .padding(.horizontal, 16)
                        .aheadTile()
                        .padding(.top, 10)
                    }
                    BodyHealthToggle(store: store)
                        .padding(.horizontal, 16)
                        .aheadTile()
                        .padding(.top, 10)
                }
                NavigationLink { YourNumbersView() } label: {
                    HealthRow(icon: "chart.bar.fill", title: "Your numbers", sub: "Energy use, protein and more")
                        .padding(.leading, 16)
                        .padding(.trailing, 12)
                        .padding(.vertical, 4)
                        .aheadTile()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("yourNumbers")
                .padding(.top, 10)
                HealthFootnote(text: "Only log weights when you choose.")
                    .padding(.top, 14)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh(on: .black) { await store.refresh() }
        .aheadPage()
        .task { await store.refreshIfNeeded() }
        .safeAreaInset(edge: .top) {
            BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                            remove: { store.deleteWeight($0.id, screenUnits: $0.units) })
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .log: WeightEntrySheet(store: store, mode: .new, measure: { sheet = .measure })
            case .edit(let id): WeightEntrySheet(store: store, mode: .edit(id))
            case .trendInfo: TrendInfoSheet()
            case .allWeights: AllWeighInsSheet(store: store)
            case .health(let r): HealthReadingSheet(reading: r, units: units, isWeight: true)
            case .measure: MeasurementsEntrySheet(store: store)
            case .part(let p): BodyPartSheet(store: store, part: p)
            }
        }
        .accessibilityIdentifier("bodyPane")
    }

    /// "Log weight", the one white button, with the scale glyph.
    private var logButton: some View {
        Button { sheet = .log } label: {
            Label("Log weight", systemImage: "scalemass.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.sprint(.primary, .large))
        .accessibilityIdentifier("logWeight")
    }

    // MARK: Hero

    /// One card (Health round 06): the trend and its weekly change, Log
    /// weight beside it (it floated over the page in build 17 and covered
    /// the measurement labels), then the 30 and 90 day changes.
    private var hero: some View {
        let trend = store.trend ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HomeNumberLine(number: BodyFormat.one(units.mass(trend)), unit: units.massSymbol, size: 34)
                        .progressLine()
                    Text(HealthPageWords.bodyLine)
                        .font(HomeType.font(15, .semibold, type))
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .progressLine()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bodyTrend")
                Spacer(minLength: 0)
                Button { sheet = .log } label: {
                    Label("Log weight", systemImage: "plus")
                        .font(HomeType.font(15, .semibold, type))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(HealthLookKeys.key, in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("logWeight")
            }
            let stats = changeStats
            if !stats.isEmpty {
                StatsRow(stats: stats)
                    .padding(.top, 14)
                    .accessibilityIdentifier("bodyChanges")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .homeOpenSurface()
    }

    /// "−2.5 lb in 30 days · −6.8 lb in 90 days".
    private var changeStats: [AheadStat] {
        [30, 90].compactMap { days in
            store.change(over: days).map { c in
                AheadStat(value: BodyFormat.signed(units.mass(c)), word: "\(units.massSymbol) in \(days) days")
            }
        }
    }

    // MARK: No weigh-ins

    private var quiet: some View {
        let words = HealthPageWords.bodyQuiet(goal: nil)
        return VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: words.caps, title: words.title, why: words.why)
                .padding(.top, 10)
            logButton
                .padding(.top, 14)
            VStack(spacing: 0) {
                HealthTileHead(title: "What the trend gives you").padding(.bottom, 4)
                HealthRow(icon: "waveform.path.ecg", title: "Trend weight", sub: "Smooths out water days", chevron: false) {
                    HealthQuietValue(text: "2nd weigh-in")
                }
                .overlay(alignment: .bottom) { TileRule() }
                Button { sheet = .measure } label: {
                    HealthRow(icon: "ruler.fill", title: "Measurements", sub: "Waist, arms, chest, body fat") {
                        Label("Tape", systemImage: "plus").font(HealthLook.rowQuiet).foregroundStyle(Color.white)
                            .fixedSize()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("logMeasurements")
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 20)

        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weightEmpty")
    }

    // MARK: Recent

    private var recent: some View {
        let units = store.units
        let rows = Array(store.readings.suffix(5).reversed())
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Weigh-ins", trailing: Text("\(store.readings.count)"))
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                           calendar: store.calendar, divider: i < rows.count - 1 || store.readings.count > rows.count) { open(r) }
                    .contextMenu {
                        if let id = r.entryID {
                            Button("Edit", systemImage: "pencil") { sheet = .edit(id) }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                failedDelete = store.deleteWeight(id, screenUnits: units) ? nil : BodyDeleteAttempt(id: id, units: units)
                            }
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
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(HealthLook.chevron)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("showAllWeighIns")
            }
        }
        .aheadTile()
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
                    .foregroundStyle(BruutColor.grey1)
                    .frame(width: 28, height: 28)
                    .background(Sprint.s2, in: .rect(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BodyDates.short(reading.date, calendar: calendar))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(reading.isLogged ? "Logged in Bruut" : reading.sourceName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(BruutColor.grey1)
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
                            .foregroundStyle(BruutColor.grey1)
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
            VStack(alignment: .leading, spacing: Space.g2) {
                ViewThatFits(in: .horizontal) {
                    Caps(text: "Trend · \(range.spoken.replacingOccurrences(of: "Last ", with: ""))").fixedSize()
                    Caps(text: "Trend").fixedSize()
                }
                // The switch steps aside while a day is held.
                MiniTrack(options: BodyRange.allCases, selected: range, title: { $0.short },
                          identifier: { "bodyRange-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.spoken }) { r in
                    range = r
                    selected = nil
                    Feel.selection()
                }
                .opacity(held == nil ? 1 : 0)
                .allowsHitTesting(held == nil)
            }
            if pts.isEmpty {
                Text("No weigh-ins in this range.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BruutColor.grey1)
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
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-chartScrub"), pts.count > 4 { selected = max(0, pts.count - 25) }
        }
        .task {
            guard !drawn else { return }
            if reduceMotion { drawn = true } else { withAnimation(.easeOut(duration: 0.8)) { drawn = true } }
        }
    }

    // MARK: Plot

    private func yDomain(_ pts: [TrendDay]) -> ClosedRange<Double> {
        let vs = pts.flatMap { [units.mass($0.mean), units.mass($0.trend)] }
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
        let grid: Color = Color.white.opacity(0.10)
        let axisInk: Color = Sprint.faint
        let ring: Color = Sprint.bg
        let u = units
        let domain = yDomain(pts)
        let dayFormat = xFormat(pts)
        let last = pts.last
        let symbol = u.massSymbol
        let calloutFont: Font = .wide(.small)
        return Chart {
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
        case .off: "Turning this on requests read and write access and can send earlier weight, body fat and waist entries. Check for duplicates after edits."
        case .on: "Bruut tries to sync weight, body fat and waist where allowed. Check edits and deletions in Apple Health."
        case .denied: "Weight sharing is unavailable. Check write permissions in Apple Health."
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
        .tint(BruutColor.green)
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
                    infoRow("1", "Bruut averages same-day readings. Early readings have more influence. After ten distinct days of readings, a next-day update moves 10% toward the new average.")
                    infoRow("2", "A longer gap gives the next reading more influence. No values are added for missing days.")
                    infoRow("3", "A trend from only a few measurements can be misleading.")
                    infoRow("4", "Displayed changes compare smoothed values.")
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .boardCard()
                Text("It's the same idea as The Hacker's Diet, Happy Scale and MacroFactor: an exponentially weighted moving average. The dots on the chart are your weigh-ins; the line is the trend.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Text("Logging weight is optional. Differences in measurement conditions can affect comparisons.")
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
            Text(n).font(.numeralStat).foregroundStyle(BruutColor.grey1).frame(width: 18)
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
                Text(unitText).tTitle().foregroundStyle(BruutColor.grey1)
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

struct BodyDeleteAttempt {
    let id: UUID
    let units: BodyUnits
}

/// Keep the initiating screen open. Retrying a deletion targets the same row.
struct BodyDeleteRetry: View {
    @Binding var attempt: BodyDeleteAttempt?
    let currentUnits: BodyUnits
    let remove: (BodyDeleteAttempt) -> Bool
    var done: () -> Void = {}

    var body: some View {
        if let target = attempt {
            VStack {
                Text(target.units == currentUnits
                     ? "Couldn’t delete in Bruut. Retry or restart Bruut to reload your entries."
                     : "Units changed. Cancel and reopen this screen before deleting.")
                HStack {
                    Button("Cancel") { attempt = nil }
                    Button("Retry delete", role: .destructive) {
                        if remove(target) {
                            attempt = nil
                            done()
                        }
                    }
                }
            }
            .padding()
            .background(.regularMaterial)
        }
    }
}

struct BodySaveWarning: View {
    let changedUnits: Bool

    var body: some View {
        Text(changedUnits
             ? "Units changed. Close and reopen this form before saving."
             : "Couldn’t save in Bruut. Retry or restart Bruut to reload your entries.")
            .font(.footnote)
            .foregroundStyle(Sprint.amber)
    }
}
