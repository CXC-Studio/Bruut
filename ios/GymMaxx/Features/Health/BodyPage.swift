import Charts
import SwiftUI

/// Body weight (b-pages.js P_BODY): your latest weigh-in exactly as you
/// entered it, with one quiet line for the trend, and Log weight; the
/// chart with its range; the newest weigh-ins (all of them on their own
/// page); measurements and calculators; Apple Health. Historical weight
/// goals are left off this screen, the chart and the empty state included.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Everything the page opens.
    enum BodySheet: Identifiable {
        case log
        case edit(UUID)
        case trendInfo
        case allWeights
        case health(BodyReading)

        var id: String {
            switch self {
            case .log: "log"
            case .edit(let id): "edit-\(id)"
            case .trendInfo: "trend"
            case .allWeights: "all"
            case .health(let r): "health-\(r.id)"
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
        HltRefreshPage(title: "Body weight", identifier: "bodyPane", refresh: { await store.refresh() }, action: {
            BruutHeaderKey(systemName: "questionmark", label: "What the trend is") { sheet = .trendInfo }
                .accessibilityIdentifier("trendInfo")
        }, content: {
            PrgTitleBlock(label: titleLabel, title: "Body weight", m: m)
                .padding(.horizontal, m.gutter)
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
                recent
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            } else {
                // Manual entry stays available during a read, after a
                // cancellation and with no Health access at all.
                quiet
            }
            PrgCard(m: m, bottom: 2) {
                NavigationLink { MsrPage() } label: {
                    PrgRow(glyph: .tape, title: "Measurements", value: MsrFacts.newest(store).map { "\($0.title) \($0.text)" } ?? "Add", m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("bodyMeasurements")
                NavigationLink { YourNumbersView() } label: {
                    PrgRow(glyph: .calculator, title: "Calculators", last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("yourNumbers")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.gap)
            healthCard
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
        })
        .prgMetrics($m)
        .bodyUndo(store)
        .task { await store.refreshIfNeeded() }
        .safeAreaInset(edge: .bottom) {
            if failedDelete != nil {
                BodyDeleteRetry(attempt: $failedDelete, currentUnits: store.units,
                                remove: { store.deleteWeight($0.id, screenUnits: $0.units) })
                    .clearsNav(else: 0)
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .log: WeightEntrySheet(store: store, mode: .new)
            case .edit(let id): WeightEntrySheet(store: store, mode: .edit(id))
            case .trendInfo: TrendInfoSheet()
            case .allWeights: AllWeighInsSheet(store: store)
            case .health(let r): HealthReadingSheet(reading: r, units: units, isWeight: true)
            }
        }
    }

    /// When the number under the title was weighed.
    private var titleLabel: String {
        store.latest.map { BodyDates.short($0.date, calendar: store.calendar) } ?? "No weigh-ins yet"
    }

    /// Apple Health's sync state, in a quiet line or two.
    @ViewBuilder private var syncNotes: some View {
        if store.healthRetryNeeded {
            PrgNote(text: "Saved in Bruut. Some Apple Health changes failed.")
                .padding(.top, 6)
            Button { store.retryHealthSync() } label: {
                Text("Retry Apple Health changes")
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
        } else if store.healthSyncPending {
            PrgNote(text: "Saved in Bruut. Updating Apple Health…")
                .padding(.top, 6)
        }
        if store.healthReadFailed {
            PrgNote(text: "Apple Health didn’t refresh. Pull down to try again.")
                .padding(.top, 6)
        }
    }

    /// "Log weight", the page's one key.
    private var logKey: some View {
        Button { sheet = .log } label: {
            HStack(spacing: 8) {
                PrgGlyphView(glyph: .plus, size: HomeType.size(18, type), color: BruutColor.text)
                Text("Log weight")
            }
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .frame(maxWidth: .infinity, minHeight: m.small ? 44 : 48)
            .background(Capsule().fill(BruutColor.raised))
            .contentShape(.capsule)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier("logWeight")
    }

    // MARK: Hero

    /// Your latest weigh-in, the trend in one quiet line once there is one,
    /// then Log weight.
    private var hero: some View {
        let latest = store.latest
        let trend = HltWeight.trendLine(store)
        return VStack(alignment: .leading, spacing: 0) {
            BruutNumber(value: latest.map { BodyFormat.one(units.mass($0.value)) } ?? "–", unit: units.massSymbol,
                        size: m.small ? 34 : 40, unitSize: 15)
                .contentTransition(.numericText())
                .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: latest?.value)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Latest weigh-in")
                .accessibilityValue(latest.map { "\(BodyFormat.one(units.mass($0.value))) \(units.massSpoken)" } ?? "")
                .accessibilityIdentifier("bodyLatest")
            if let trend {
                PrgCaption(trend)
                    .padding(.top, 4)
                    .accessibilityIdentifier("bodyTrend")
            }
            logKey
                .padding(.top, m.small ? 10 : 14)
        }
    }

    // MARK: No weigh-ins

    private var quiet: some View {
        VStack(alignment: .leading, spacing: 0) {
            BruutNumber(value: "–", unit: units.massSymbol, size: m.small ? 34 : 40, color: BruutColor.grey2, unitSize: 15)
            HltEmptyTrend()
                .frame(height: 56)
                .padding(.top, 14)
            logKey
                .padding(.top, 16)
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 10 : 14)
        .padding(.bottom, 8)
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
                PrgRow(glyph: .heart, title: "Apple Health", sub: "Weigh-ins stay in Bruut", value: "Off", chevron: false, last: true, m: m)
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
                            BruutEndChevron()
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

/// One weigh-in (b-pages.js WROW): when, where it came from if that wasn't
/// here, then the change on the one before and the weight at the right.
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
        // In the unit on screen, between the two numbers as they read there.
        let change = previous.map { HltWeighInWords.change(reading.value, from: $0.value, units: units) }
        Button(action: action) {
            HStack(spacing: m.prgTextGap) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BodyDates.short(reading.date, calendar: calendar))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                    // Build 29: a weigh-in you logged says nothing more; one
                    // from another app says where it came from.
                    if !reading.isLogged {
                        HStack(spacing: 5) {
                            PrgGlyphView(glyph: .heart, size: 12, color: BruutColor.grey2)
                            Text("\(reading.sourceName) · Apple Health")
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.vertical, m.small ? 7 : 9)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // Still spoken at the large text sizes, where the date
                    // needs the room.
                    if let change, !type.isAccessibilitySize {
                        Text(BodyFormat.signed(change))
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                    BruutNumber(value: BodyFormat.one(units.mass(reading.value)), unit: units.massSymbol,
                                size: m.small ? 16 : 17, unitSize: 11)
                }
            }
            .frame(minHeight: m.prgRow2)
            .overlay(alignment: .bottom) {
                if divider {
                    BruutColor.hair.frame(height: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken), \(BodyDates.spoken(reading.date))")
        .accessibilityValue([reading.isLogged ? "logged in Bruut" : "from \(reading.sourceName)",
                             change.map { BodyFormat.spoken($0, unit: units.massSpoken) + " on the one before" }]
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

// MARK: - Deleted, with Undo

/// "Weigh-in deleted · Undo" at the foot of a page that lists them, for five
/// seconds as in Water. Only the page on top has it: a page under another
/// would say it twice to VoiceOver.
private struct BodyUndo: ViewModifier {
    let store: BodyStore
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if here, let gone = store.removed {
                    UndoToast(message: gone.message) {
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = store.undoRemoval() }
                    }
                    .id(gone.id)
                    .clearsNav()
                    .transition(.opacity)
                    .task(id: gone.id) {
                        try? await Task.sleep(for: .seconds(5))
                        guard !Task.isCancelled else { return }
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { store.forgetRemoval() }
                    }
                }
            }
            .onAppear { here = true }
            .onDisappear {
                here = false
                store.forgetRemoval()
            }
    }
}

extension View {
    /// Offers Undo after a weigh-in or a measurement was deleted here or on
    /// a sheet over this page.
    func bodyUndo(_ store: BodyStore) -> some View { modifier(BodyUndo(store: store)) }
}

// MARK: - Chart

/// 3 MONTHS with the range switch, then each day's weigh-in as a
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
                BruutEyebrow(text: "\(range.spoken.replacingOccurrences(of: "Last ", with: "").lowercased())", color: BruutColor.grey2)
                    .lineLimit(1)
                Spacer(minLength: 4)
                legend
            }
            .frame(minHeight: 16)
            MiniTrack(options: BodyRange.allCases, selected: range, title: { $0.short },
                      identifier: { "bodyRange-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.spoken }) { r in
                // The switch plays its own tick.
                withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) {
                    range = r
                    selected = nil
                }
            }
            .padding(.top, 10)
            PrgCaption(readout(pts, held: held))
                .padding(.top, 8)
            // One chart fades into the next where it stands: a line can't
            // move between ranges with different days in them.
            ZStack {
                if pts.isEmpty {
                    Text("No weigh-ins in this range.")
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(maxWidth: .infinity, minHeight: Self.height)
                        .transition(.opacity)
                } else {
                    chart(pts, held: held)
                        .frame(height: m.small ? 140 : Self.height)
                        .id(range)
                        .transition(.opacity)
                }
            }
            .padding(.top, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bodyweightChart")
        .onAppear {
            // A held day about three weeks back, as the mockup scrubs it.
            if Motion.uiTesting, ProcessInfo.processInfo.arguments.contains("-chartScrub"), pts.count > 4 { selected = max(0, pts.count - 25) }
        }
        .task {
            guard !drawn else { return }
            if reduceMotion { drawn = true } else { withAnimation(Motion.draw) { drawn = true } }
        }
    }

    /// Trend and weigh-in count.
    private var legend: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Capsule().fill(BruutColor.text).frame(width: 10, height: 2.4)
                Text("trend")
            }
            HStack(spacing: 4) {
                Circle().fill(BruutColor.grey3).frame(width: 5, height: 5)
                Text("weigh-ins")
            }
        }
        .font(BruutFont.text(11, .semibold, type))
        .foregroundStyle(BruutColor.grey2)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityHidden(true)
    }

    /// The held day ("Tue, Dec 8 · 182.4 · trend 181.9"), or the
    /// range's change ("Sep 2 – today · −3.1 lb").
    private func readout(_ pts: [TrendDay], held: TrendDay?) -> Text {
        let u = units
        if let held {
            let day = Text(held.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).foregroundStyle(BruutColor.text)
            return Text("\(day) · \(BodyFormat.one(u.mass(held.mean))) · trend \(BodyFormat.one(u.mass(held.trend)))")
        }
        guard let first = pts.first, let last = pts.last, pts.count > 1 else {
            guard store.trendDays.count > 1 else { return Text("The line starts with your second weigh-in") }
            return Text(HltWeight.lastWeighed(store))
        }
        let change = Text("\(BodyFormat.signed(u.mass(last.trend - first.trend))) \(u.massSymbol)").foregroundStyle(BruutColor.text)
        // The line ends at the last weigh-in, which may not be today's.
        let end = store.calendar.isDateInToday(last.day) ? "today" : BodyDates.day(last.day, calendar: store.calendar)
        return Text("\(BodyDates.day(first.day, calendar: store.calendar)) – \(end) · \(change)")
    }

    // MARK: Plot

    private func yDomain(_ pts: [TrendDay]) -> ClosedRange<Double> {
        let vs = pts.flatMap { [units.mass($0.mean), units.mass($0.trend)] }
        guard let lo = vs.min(), let hi = vs.max() else { return 0...1 }
        let pad = max(hi - lo, 2) * 0.14
        return (lo - pad)...(hi + pad)
    }

    private func xDomain(_ pts: [TrendDay]) -> ClosedRange<Date> {
        let end = store.calendar.startOfDay(for: .now).addingTimeInterval(86_400)
        let start = range.start(endingAt: .now, calendar: store.calendar) ?? (pts.first?.day ?? end.addingTimeInterval(-30 * 86_400))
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
        let span = domain.upperBound - domain.lowerBound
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
                    if let d = v.as(Double.self) { Text(WeightAxis.label(d, span: span)) }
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
        guard let a = pts.first?.day, Date.now.timeIntervalSince(a) > 300 * 86_400 else {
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

/// The weight chart's scale labels. Whole numbers, except where the marks
/// fall between them: rounded, those repeat ("83, 83, 84").
nonisolated enum WeightAxis {
    /// `span` is the whole scale, top to bottom, three marks or so on it.
    static func label(_ value: Double, span: Double) -> String {
        let whole = value.rounded()
        return span < 4 || abs(value - whole) > 0.01 ? BodyFormat.one(value) : "\(Int(whole))"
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
        case .unavailable: "Apple Health isn’t available on this device. Body stays in Bruut."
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
        .toggleStyle(.bruutSwitch)
        .disabled(store.healthStatus == .unavailable || enabling)
        .padding(.vertical, 12)
        .onAppear { store.refreshHealthStatus() }
        .accessibilityIdentifier("bodyHealth")
    }
}

// MARK: - Trend explainer

/// What the trend line is, in two sentences.
struct TrendInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            SheetHeader(title: "The trend line") { dismiss() }
            Text("Your weight moves a little every day with food and water. The line smooths that out. The dots are what you weighed.")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.g4)
        .bruutSheet([.medium, .large])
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
            Text("\(reading.sourceName) saved this to Apple Health. Change or delete it in the Health app and Bruut will follow.")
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
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let target = attempt {
            VStack(alignment: .leading, spacing: 4) {
                Text(target.units == currentUnits
                     ? "Couldn’t delete it. Try again, or restart Bruut to reload your entries."
                     : "Units changed. Cancel and reopen this screen before deleting.")
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 20) {
                    Button { attempt = nil } label: {
                        Text("Cancel")
                            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .foregroundStyle(BruutColor.grey1)
                    Spacer(minLength: 0)
                    Button(role: .destructive) {
                        if remove(target) {
                            attempt = nil
                            done()
                        }
                    } label: {
                        Text("Try again")
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .foregroundStyle(BruutColor.redText)
                }
                .font(BruutFont.text(15, .semibold, type))
                .buttonStyle(PrgRowButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .background(BruutColor.surface, in: .rect(cornerRadius: BruutRadius.card, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

struct BodySaveWarning: View {
    let changedUnits: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(changedUnits
             ? "Units changed. Close and reopen this form before saving."
             : "Couldn’t save it. Try again, or restart Bruut to reload your entries.")
            .font(BruutFont.text(13, .semibold, type))
            .foregroundStyle(BruutColor.redText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
