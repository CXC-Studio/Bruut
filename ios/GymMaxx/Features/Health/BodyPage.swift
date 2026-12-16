import Charts
import SwiftUI

/// Body weight (b-pages.js P_BODY): where your weight is really heading
/// under the daily noise, and a five-second weigh-in. The trend as the hero
/// with its weekly pace, the last weigh-in and the 30 and 90 day changes,
/// Log weigh-in; the trend chart with its range; measurements; the newest
/// weigh-ins (all of them on their own page); Apple Health. Historical
/// weight goals are left off this screen, the chart and the empty state
/// included.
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
    @State private var m = BruutMetrics.phone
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
                PrgBackRow {
                    PrgRoundKey(systemName: "questionmark", label: "What trend weight means") { sheet = .trendInfo }
                        .accessibilityIdentifier("trendInfo")
                }
                .padding(.horizontal, m.gutter - 4)
                PrgTitleBlock(label: "", title: "Body weight", m: m)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 8)
                syncNotes
                    .padding(.horizontal, m.gutter)
                if store.hasWeights {
                    hero
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.small ? 10 : 14)
                    PrgCard(m: m, bottom: m.pad - 1) {
                        BodyWeightChart(store: store, m: m)
                    }
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 14 : 16)
                    BodyMeasurementsCard(store: store, log: { sheet = .measure }, open: { sheet = .part($0) })
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.gap)
                    recent
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.gap)
                } else {
                    // Manual entry stays available during a read, after a
                    // cancellation and with no Health access at all.
                    quiet
                }
                healthCard
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
                PrgCard(m: m, bottom: 2) {
                    NavigationLink { YourNumbersView() } label: {
                        PrgRow(glyph: .flame, title: "Your numbers", sub: "Energy use, protein and more", last: true, m: m)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("yourNumbers")
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
                PrgNote(text: "Only log weights when you choose.")
                    .padding(.horizontal, m.gutter)
                    .padding(.top, 14)
            }
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh(on: .black) { await store.refresh() }
        .background(BruutColor.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .keepsSwipeBack()
        .prgMetrics($m)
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

    /// Apple Health's sync state, in a quiet line or two.
    @ViewBuilder private var syncNotes: some View {
        if store.healthRetryNeeded {
            PrgNote(text: "Saved in BRUUT. Some Apple Health changes failed.")
                .padding(.top, 6)
            Button("Retry Apple Health changes") { store.retryHealthSync() }
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .frame(minHeight: 44)
        } else if store.healthSyncPending {
            PrgNote(text: "Saved in BRUUT. Updating Apple Health…")
                .padding(.top, 6)
        }
        if store.healthReadFailed {
            PrgNote(text: "Apple Health could not refresh. Earlier readings may still appear. Check their dates or pull down to refresh.")
                .padding(.top, 6)
        }
    }

    /// "Log weigh-in", the page's one key.
    private var logKey: some View {
        Button { sheet = .log } label: {
            HStack(spacing: 8) {
                PrgGlyphView(glyph: .plus, size: 13, color: BruutColor.text)
                Text("Log weigh-in")
            }
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .frame(maxWidth: .infinity, minHeight: m.small ? 44 : 48)
            .background(Capsule().fill(BruutColor.raised))
            .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) }
            .contentShape(.capsule)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityIdentifier("logWeight")
    }

    // MARK: Hero

    /// The trend and its pace, the last weigh-in, the 30 and 90 day changes,
    /// then Log weigh-in.
    private var hero: some View {
        let one = store.trendDays.count < 2
        let symbol = units.massSymbol
        return VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: one ? "Trend · starts with weigh-in 2" : "Trend · from \(store.readings.count) weigh-ins")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BruutNumber(value: store.trend.map { BodyFormat.one(units.mass($0)) } ?? "–", unit: one ? symbol : "\(symbol) avg",
                            size: m.small ? 34 : 40, unitSize: 15)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                Text(rateText)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("bodyTrend")
            if one {
                PrgCaption("One weigh-in so far. The average needs a few more.", color: BruutColor.grey2)
                    .padding(.top, 6)
            } else if let latest = store.latest {
                PrgCaption(Text("Last weigh-in \(Text(BodyFormat.one(units.mass(latest.value))).foregroundStyle(BruutColor.text)) · \(BodyDates.short(latest.date, calendar: store.calendar))"),
                           color: BruutColor.grey2)
                    .padding(.top, 6)
            }
            let stats = changeStats
            if !stats.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: m.small ? 16 : 22) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                        Text("\(Text(stat.0).font(BruutFont.wide(15, type)).foregroundStyle(BruutColor.text)) \(stat.1)")
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .padding(.top, m.small ? 6 : 10)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bodyChanges")
            }
            logKey
                .padding(.top, m.small ? 10 : 14)
        }
    }

    /// "−0.4 lb a week", "holding steady", or nothing yet.
    private var rateText: String {
        guard let rate = store.weeklyRate else { return "" }
        let shown = units.mass(rate)
        if abs(shown) < 0.05 { return "holding steady" }
        return "\(BodyFormat.signed(shown)) \(units.massSymbol) a week"
    }

    /// ("−2.5", "lb in 30 days"), ("−6.8", "lb in 90 days").
    private var changeStats: [(String, String)] {
        [30, 90].compactMap { days in
            store.change(over: days).map { c in
                (BodyFormat.signed(units.mass(c)), "\(units.massSymbol) in \(days) days")
            }
        }
    }

    // MARK: No weigh-ins

    private var quiet: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                PrgCardLabel(label: "Trend · no weigh-ins yet")
                BruutNumber(value: "–", unit: units.massSymbol, size: m.small ? 34 : 40, color: BruutColor.grey2, unitSize: 15)
                    .padding(.top, 4)
                PrgNote(text: "Weighing in is optional. One number, most mornings, is enough.")
                    .padding(.top, 6)
                logKey
                    .padding(.top, 14)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.small ? 10 : 14)
            PrgCard(m: m) {
                PrgCardLabel(label: "What you get")
                HltEmptyTrend()
                    .frame(height: 56)
                    .padding(.top, 10)
                Text("A smoothed average of your weigh-ins. The scale jumps a pound or two a day with water and food; the average shows where your weight is really heading.")
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 18)
            PrgCard(m: m, bottom: 2) {
                Button { sheet = .measure } label: {
                    PrgRow(glyph: .tape, title: "Measurements", sub: "Waist, arms, chest, body fat", value: "Log", valueColor: BruutColor.text,
                           last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("logMeasurements")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weightEmpty")
    }

    // MARK: Apple Health

    private var healthCard: some View {
        PrgCard(m: m, bottom: 2) {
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
                        PrgRow(glyph: .heart, title: "Apple Health", sub: "Bring in weigh-ins from your scale",
                               value: connecting ? "Connecting…" : "Connect", valueColor: BruutColor.text, m: m)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .disabled(connecting)
                    .accessibilityIdentifier("bodyHealthRead")
                }
                BodyHealthToggle(store: store)
            } else {
                PrgRow(glyph: .heart, title: "Apple Health", sub: "Weigh-ins stay in BRUUT", value: "Off", chevron: false, last: true, m: m)
            }
        }
    }

    // MARK: Recent

    private var recent: some View {
        let units = store.units
        let rows = Array(store.readings.suffix(5).reversed())
        let more = store.readings.count > rows.count
        let since = store.readings.first.map { " since " + BodyDates.day($0.date, calendar: store.calendar) } ?? ""
        return PrgCard(m: m, bottom: 4) {
            PrgCardLabel(label: "Weigh-ins", note: "\(store.readings.count)\(since)")
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                               calendar: store.calendar, divider: i < rows.count - 1 || more, m: m) { open(r) }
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
                if more {
                    NavigationLink { HltWeighInsPage() } label: {
                        HStack(spacing: 8) {
                            Text("Edit or delete any you logged")
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            Text("All \(store.readings.count)")
                                .font(BruutFont.text(15, .medium, type))
                                .foregroundStyle(BruutColor.text)
                            BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                    .accessibilityIdentifier("showAllWeighIns")
                }
            }
            .padding(.top, 4)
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

/// One weigh-in (b-pages.js WROW): where it came from as the glyph, when,
/// the source, and the weight at the right.
struct WeighInRow: View {
    let reading: BodyReading
    let previous: BodyReading?
    let units: BodyUnits
    let calendar: Calendar
    var divider = true
    var m: BruutMetrics = .phone
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let change = previous.map { reading.value - $0.value }
        Button(action: action) {
            HStack(spacing: m.prgTextGap) {
                PrgGlyphView(glyph: reading.isLogged ? .scale : .heart, size: 18, color: BruutColor.grey1)
                    .frame(width: m.prgIcon)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(BodyDates.short(reading.date, calendar: calendar))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                    Text(reading.isLogged ? "Logged in BRUUT" : "\(reading.sourceName) · Apple Health")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(1)
                }
                .padding(.vertical, m.small ? 7 : 9)
                Spacer(minLength: 8)
                BruutNumber(value: BodyFormat.one(units.mass(reading.value)), unit: units.massSymbol,
                            size: m.small ? 16 : 17, unitSize: 11)
            }
            .frame(minHeight: m.prgRow2)
            .overlay(alignment: .bottom) {
                if divider {
                    BruutColor.hair.frame(height: 1)
                        .padding(.leading, m.prgIcon + m.prgTextGap)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken), \(BodyDates.spoken(reading.date))")
        .accessibilityValue([reading.isLogged ? "logged in Bruut" : "from \(reading.sourceName)",
                             change.map { BodyFormat.spoken(units.mass($0), unit: units.massSpoken) + " on the one before" }]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(reading.isLogged ? "Edits this weigh-in. Touch and hold for more." : "Shows where it came from")
        .accessibilityAddTraits(.isButton)
    }
}

/// The empty card's picture: a dashed line where the trend will be.
private struct HltEmptyTrend: View {
    var body: some View {
        let ink: Color = BruutColor.grey3
        let floor: Color = BruutColor.hair
        Canvas { ctx, size in
            var p = Path()
            let w = size.width, h = size.height
            p.move(to: CGPoint(x: 2, y: h * 0.25))
            p.addCurve(to: CGPoint(x: w - 8, y: h * 0.75),
                       control1: CGPoint(x: w * 0.3, y: h * 0.1),
                       control2: CGPoint(x: w * 0.6, y: h * 0.85))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 5]))
            ctx.fill(Path(ellipseIn: CGRect(x: w - 11.4, y: h * 0.75 - 3.4, width: 6.8, height: 6.8)), with: .color(ink))
            var base = Path()
            base.move(to: CGPoint(x: 0, y: h - 0.5))
            base.addLine(to: CGPoint(x: w, y: h - 0.5))
            ctx.stroke(base, with: .color(floor), lineWidth: 1)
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
    var m: BruutMetrics = .phone
    @Environment(\.dynamicTypeSize) private var type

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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                BruutEyebrow(text: "Trend · \(range.spoken.replacingOccurrences(of: "Last ", with: "").lowercased())", color: BruutColor.grey2)
                    .lineLimit(1)
                Spacer(minLength: 4)
                legend
            }
            .frame(minHeight: 16)
            MiniTrack(options: BodyRange.allCases, selected: range, title: { $0.short },
                      identifier: { "bodyRange-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.spoken }) { r in
                range = r
                selected = nil
                Feel.selection()
            }
            .padding(.top, 10)
            PrgCaption(readout(pts, held: held))
                .padding(.top, 8)
            if pts.isEmpty {
                Text("No weigh-ins in this range.")
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(maxWidth: .infinity, minHeight: Self.height)
                    .padding(.top, 12)
            } else {
                chart(pts, held: held)
                    .frame(height: m.small ? 140 : Self.height)
                    .padding(.top, 12)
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

    /// "— average  — scale".
    private var legend: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Capsule().fill(BruutColor.text).frame(width: 10, height: 2.4)
                Text("average")
            }
            HStack(spacing: 4) {
                Circle().fill(BruutColor.grey3).frame(width: 5, height: 5)
                Text("scale")
            }
        }
        .font(BruutFont.text(11, .semibold, type))
        .foregroundStyle(BruutColor.grey2)
        .accessibilityHidden(true)
    }

    /// The held day ("Tue, Dec 8 · scale 182.4 · avg 181.9"), or the
    /// range's change ("Sep 2 – today · −3.1 lb").
    private func readout(_ pts: [TrendDay], held: TrendDay?) -> Text {
        let u = units
        if let held {
            let day = Text(held.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).foregroundStyle(BruutColor.text)
            return Text("\(day) · scale \(BodyFormat.one(u.mass(held.mean))) · avg \(BodyFormat.one(u.mass(held.trend)))")
        }
        guard let first = pts.first, let last = pts.last, pts.count > 1 else {
            return Text("The line starts with your second weigh-in")
        }
        let change = Text("\(BodyFormat.signed(u.mass(last.trend - first.trend))) \(u.massSymbol)").foregroundStyle(BruutColor.text)
        return Text("\(BodyDates.day(first.day, calendar: store.calendar)) – today · \(change)")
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
        let dot: Color = BruutColor.grey3
        let line: Color = BruutColor.text
        let grid: Color = BruutColor.hair
        let axisInk: Color = BruutColor.grey2
        let ring: Color = BruutColor.surface
        let u = units
        let domain = yDomain(pts)
        let dayFormat = xFormat(pts)
        let last = pts.last
        return Chart {
            if let held {
                RuleMark(x: .value("Day", held.day))
                    .foregroundStyle(BruutColor.grey3)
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

    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Save to Apple Health")
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                Text(sub)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(store.healthStatus == .denied ? BruutColor.grey1 : BruutColor.grey2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(BruutColor.green)
        .disabled(store.healthStatus == .unavailable || enabling)
        .padding(.vertical, 12)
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
