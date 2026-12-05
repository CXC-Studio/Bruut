import Charts
import SwiftUI

/// Health: readiness, steps and water, then Body, Supplements and Labs as
/// rows that open their own pages (design/bruut-ahead/DESIGN.md, "Health").
/// Flat black, no wash: readiness carries the colour. The tab root is
/// `HealthView()`; each row pushes `HealthView(page:)` with that one pane.
struct HealthView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case today = "Today", body = "Body", stack = "Stack", labs = "Labs"
        var id: Self { self }

        /// The page's name in its header.
        var title: String {
            switch self {
            case .today: "Health"
            case .body: "Body"
            case .stack: "Supplements"
            case .labs: "Labs"
            }
        }

        /// Every pane shows only real data. Stack is the supplements you
        /// add yourself (it starts empty), Labs the panels you import.
        static var shown: [Pane] { allCases }
    }

    /// The pushed page, or nil for the tab root (Today and the rows).
    var page: Pane? = nil
    @State private var pane: Pane = .today
    @State private var marker: Mock.Marker?
    @State private var addingLabs = false
    @State private var showsHealthRecords = false
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var recovery = Recovery.shared
    @State private var labStore = LabStore.shared
    /// Steps and the water tracker, pushed from Today's tiles.
    @State private var showsSteps = false
    @State private var showsWater = false
    @Environment(\.zoomNamespace) private var zoom
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Today's call, read from `Recovery` on each draw. Nil means no
    /// readiness today, and the Today pane shows why instead of a number.
    private var call: HealthCall? { HealthCall.today }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.boardGap) {
                if page == nil { DayHeader(title: "Health") }

                Group {
                    switch page ?? .today {
                    case .today: today
                    case .body:
                        BodyPane()
                        yourNumbers
                    case .stack: SupplementsPane()
                    case .labs: if Motion.uiTesting { labs } else { realLabs }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            await Recovery.shared.refresh()
            await BodyStore.shared.refresh()
            await StepsStore.shared.refresh()
            await MainActor.run { SupplementStore.shared.reload() }
        }
        .task { await BodyStore.shared.refresh() }
        .bruutBackground()
        .modifier(HealthPageChrome(page: page))
        .sheet(item: $marker) { MarkerSheet(marker: $0) }
        .sheet(isPresented: $addingLabs) { LabImportView() }
        .alert("Apple Health records", isPresented: $showsHealthRecords) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This needs the Health Records capability turned on for Bruut first. Until then, add a PDF or a photo.")
        }
        .navigationDestination(isPresented: $showsSteps) {
            StepsView().zoomDestination(ZoomID.steps, in: zoom)
        }
        .navigationDestination(isPresented: $showsWater) {
            WaterTrackerView().zoomDestination(ZoomID.water, in: zoom)
        }
    }

    /// Today, Body, Stack, Labs: the kit's page tabs, white under the
    /// picked one. They span the screen's content width; the negative inset
    /// undoes the screen margin, since the tabs bring their own.
    private var tabs: some View {
        PageTabs(options: Pane.shown, selected: pane, title: { $0.rawValue },
                 identifier: { "pane-\($0.rawValue)" }) { p in
            Feel.selection()
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) { pane = p }
        }
        .padding(.horizontal, -Space.gutter)
        .accessibilityIdentifier("healthPane")
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: Space.boardGap) {
            if deload {
                HealthDeloadCard {
                    Feel.entered()
                    UserDefaults.standard.set(3, forKey: "waveWeek")
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { deload = false }
                } snooze: {
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { deload = false }
                }
                .transition(.blurReplace)
            }
            if let call {
                VerdictCard(call: call)
                if Motion.uiTesting {
                    ReadingsPanel(readings: call.readings)
                    // The plan board and the legs question are demo content
                    // (Mock lifts, a fixed split), so only UI tests show them.
                    TodayPlanCard(call: call)
                    LegsCheckCard()
                } else if !call.readings.isEmpty {
                    ReadingsPanel(readings: call.readings,
                                  note: "Readiness is guidance from your sleep, HRV and resting heart rate against your own normal. It isn't a diagnosis.")
                }
            } else {
                readinessEmpty
            }
            tiles
            healthRows
            if Motion.uiTesting {
                sleepChart
                SleepScoreCard()
            } else {
                realSleep
            }
            Label("From Apple Health · stays on this phone", systemImage: "lock.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.faint)
                .frame(maxWidth: .infinity)
        }
    }

    /// The same two tiles as Home: steps, and the water card with the
    /// bottle, the flood past the goal and the quick add. Steps stretches to
    /// the water card's height.
    private var tiles: some View {
        HStack(alignment: .top, spacing: Space.g3) {
            StepsTile(open: { showsSteps = true }, identifier: "stepsCard")
                .task { if !StepsStore.shared.loaded { await StepsStore.shared.connect() } }
                .frame(maxHeight: .infinity)
            WaterCard(open: { showsWater = true })
                .frame(maxHeight: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Body, Supplements and Labs on one board, a row each, each opening
    /// its own page with the Health tab still lit.
    private var healthRows: some View {
        let latest = BodyStore.shared.latest
        let panels = labStore.panels.count
        return Board("Your body") {
            EmptyView()
        } content: {
            NavigationLink { HealthView(page: .body) } label: {
                BoardRow(icon: "scalemass.fill", title: "Body", detail: "Weight, trend and measurements",
                         value: latest.map { _ in "Logged" } ?? "Log weight", chevron: true)
            }
            .pressFeel()
            .accessibilityIdentifier("healthBody")
            NavigationLink { HealthView(page: .stack) } label: {
                BoardRow(icon: "pills.fill", title: "Supplements", detail: "Today's stack and the evidence",
                         chevron: true)
            }
            .pressFeel()
            .accessibilityIdentifier("healthSupplements")
            NavigationLink { HealthView(page: .labs) } label: {
                BoardRow(icon: "testtube.2", title: "Labs", detail: "Blood panels in lifting terms",
                         value: panels == 0 ? "Add" : "\(panels) \(panels == 1 ? "panel" : "panels")",
                         chevron: true, divider: false)
            }
            .pressFeel()
            .accessibilityIdentifier("healthLabs")
        }
    }

    /// Your numbers (maintenance, body fat, FFMI, strength score), under Body.
    private var yourNumbers: some View {
        Board("Calculators") {
            EmptyView()
        } content: {
            NavigationLink { YourNumbersView() } label: {
                BoardRow(icon: "chart.bar.fill", title: "Your numbers", detail: "Maintenance, body fat, maxes",
                         chevron: true, divider: false)
            }
            .pressFeel()
            .accessibilityIdentifier("yourNumbers")
        }
    }

    /// Sleep as a board: white bars, amber under 6 hours, against the
    /// dashed 8 hour goal (`TrendChart`'s sleep kind).
    private func sleepBoard<Content: View>(_ trailing: String, @ViewBuilder content: () -> Content) -> some View {
        Board("Sleep") {
            Text(trailing).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            content()
                .padding(14)
        }
    }

    /// Two weeks of demo nights, for the screenshot walk.
    private var sleepChart: some View {
        let nights = Mock.sleepNights
        let avg = nights.reduce(0, +) / Double(nights.count)
        return sleepBoard(String(format: "2 weeks · avg %.1f h", avg)) {
            TrendChart(kind: .sleep, points: TrendPoint.series(nights, dates: TrendPoint.dates(nights.count, every: 1)),
                       caption: "Last night", context: "Amber under 6 hours, against the 8 hour goal",
                       contextTint: Sprint.muted, height: 130, identifier: "sleepChart")
        }
    }

    /// No readiness today: NO READING YET in steel ink with the clock disc,
    /// why, and the next step. Never a number.
    @ViewBuilder private var readinessEmpty: some View {
        if !recovery.loaded {
            Board("Readiness") {
                EmptyView()
            } content: {
                HStack(spacing: Space.g3) {
                    ProgressView().tint(Sprint.muted)
                    Text("Reading Apple Health").tSub()
                }
                .padding(14)
            }
        } else {
            let empty = recovery.emptyState
            Board("Readiness") {
                Text("Today").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                StateHeadline(kind: .neutral, title: "No reading yet",
                              line: "\(empty.title). \(empty.detail) Until then, workouts run as written.",
                              size: .hero)
                if recovery.needsAccess {
                    Button { nextStep() } label: {
                        QuietButton(title: "Connect Apple Health", icon: "heart.fill")
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.bottom, Space.g2)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("readinessEmpty")
        }
    }

    /// Two weeks of real nights from Apple Health, or how to get them.
    @ViewBuilder private var realSleep: some View {
        let nights = Array(recovery.nights.suffix(14))
        if nights.isEmpty {
            if recovery.loaded {
                HealthEmptyBoard(tag: "Sleep", systemImage: "moon.zzz",
                                 title: "No sleep in Apple Health yet",
                                 message: "Wear your Apple Watch to bed, or set up Sleep in the Health app, and your nights show here.",
                                 actionTitle: recovery.needsAccess ? "Connect Apple Health" : "Open the Health app",
                                 action: { nextStep() })
                    .accessibilityIdentifier("sleepEmpty")
            }
        } else {
            let avg = Recovery.mean(nights.map(\.sleep)) ?? 0
            let latest = recovery.lastNight != nil
                ? "Last night"
                : "Latest " + (nights.last?.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? "")
            sleepBoard(String(format: "%d nights · avg %.1f h", nights.count, avg)) {
                TrendChart(kind: .sleep, points: TrendPoint.series(nights.map(\.sleep), dates: nights.map(\.date)),
                           caption: latest, context: "Amber under 6 hours, against the 8 hour goal",
                           contextTint: Sprint.muted, height: 130, identifier: "sleepChart")
            }
        }
    }

    /// Opens the Health permission sheet if Bruut hasn't asked yet, or the
    /// Health app, where sleep and weigh-ins are set up.
    private func nextStep() {
        if recovery.needsAccess {
            Task {
                await recovery.connect()
                await BodyStore.shared.refresh()
            }
        } else if let url = URL(string: "x-apple-health://") {
            openURL(url)
        }
    }

    // MARK: Body
    // The Body pane lives in BodyPane.swift.

    // MARK: Labs

    /// Add a panel and Apple Health, quiet, at the foot of the labs board.
    private var labActions: some View {
        HStack(spacing: Space.g2) {
            Button { addingLabs = true } label: {
                QuietButton(title: "Add a panel", icon: "plus")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("addLabs")
            Button { showsHealthRecords = true } label: {
                QuietButton(title: "From Apple Health", icon: "heart.fill")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g1)
    }

    /// The demo panel, for the screenshot walk: one row per marker with its
    /// range bar, the first marker to watch over time, and a note.
    private var labs: some View {
        let markers = Mock.markers
        let watch = markers.filter { !$0.inRange }
        return VStack(alignment: .leading, spacing: Space.boardGap) {
            Board("Latest panel") {
                Text("Mar 18 · Quest").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                ForEach(markers) { m in
                    Button { marker = m } label: {
                        LabMarkerRow(name: m.name, value: m.display, unit: m.unit,
                                     band: LabBand(scale: m.scale, ok: m.ok, value: m.value), chevron: true)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("marker-\(m.id)")
                }
                labActions
            }
            if let first = watch.first {
                Board("\(first.name) over time") {
                    Text("\(first.history.count) panels").boardTag(14).foregroundStyle(Sprint.muted)
                } content: {
                    MarkerChart(marker: first)
                        .frame(height: 120)
                        .padding(14)
                }
            }
            Board("Before your next draw") {
                EmptyView()
            } content: {
                Text("Skip hard training for 48 hours and tell the lab you take creatine. Both move CK and creatinine.")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
            }
            Text("Bruut explains. Your doctor interprets. Lab results stay on this phone.").tSub()
                .padding(.horizontal, Space.g1)
        }
    }

    /// Only the panels you added and checked. Starts empty.
    private var realLabs: some View {
        VStack(alignment: .leading, spacing: Space.boardGap) {
            if labStore.panels.isEmpty {
                Board("Your labs") {
                    EmptyView()
                } content: {
                    EmptyState(systemImage: "cross.vial", title: "No lab results yet",
                               message: "Add a PDF or a photo of a report. You check every value before it's saved, and results stay on this phone.")
                        .padding(.horizontal, 14)
                    BoardRule()
                    labActions
                }
            } else {
                ForEach(Array(labStore.panels.enumerated()), id: \.element.id) { i, panel in
                    panelBoard(panel, latest: i == 0)
                }
            }
            Text(labStore.panels.isEmpty
                 ? "Bruut shows what the report says. Your doctor interprets."
                 : "Touch and hold a panel to delete it. Bruut shows what the report says. Your doctor interprets.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.g1)
        }
    }

    /// One saved panel: a row per marker, with a range bar when the report
    /// printed a range Bruut can read.
    private func panelBoard(_ panel: LabStore.Panel, latest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(latest ? "Latest panel" : "Panel").boardTag().fixedSize()
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("\(panel.added.formatted(.dateTime.month(.abbreviated).day())) · \(panel.source)")
                    .boardTag(14)
                    .truncationMode(.middle)
                    .foregroundStyle(Sprint.muted)
            }
            ForEach(Array(panel.readings.enumerated()), id: \.offset) { i, r in
                let band = LabBand.report(r.range, value: r.value)
                LabMarkerRow(name: r.name, value: r.value.formatted(), unit: r.unit, band: band,
                             detail: band == nil ? (r.range.map { "Report range \($0)" } ?? "No range on report") : nil,
                             divider: latest || (i < panel.readings.count - 1))
            }
            if latest { labActions }
        }
        .boardCard()
        .contextMenu {
            Button("Delete this panel", systemImage: "trash", role: .destructive) {
                labStore.delete(panel.id)
            }
        }
    }
}

// MARK: - Lab rows

/// Where a lab value sits: the scale its bar is drawn on, the range the
/// report calls normal, and the value.
nonisolated struct LabBand: Sendable {
    let scale: ClosedRange<Double>
    let ok: ClosedRange<Double>
    let value: Double

    /// "High" or "Low" when the value is out of range, nil in range.
    var flag: String? {
        if value > ok.upperBound { return "High" }
        if value < ok.lowerBound { return "Low" }
        return nil
    }

    /// The band from a report's printed range ("70 to 99", "under 100",
    /// "over 40"), or nil when there's none Bruut can read.
    static func report(_ text: String?, value: Double) -> LabBand? {
        guard let text else { return nil }
        let numbers: [Double] = text.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        let lower = text.lowercased()
        let ok: ClosedRange<Double>
        if lower.hasPrefix("under"), let x = numbers.first, (x > 0) {
            ok = 0...x
        } else if lower.hasPrefix("over"), let x = numbers.first, (x > 0) {
            ok = x...max(x * 2, value * 1.2)
        } else if numbers.count >= 2, (numbers[0] < numbers[1]) {
            ok = numbers[0]...numbers[1]
        } else {
            return nil
        }
        let span = ok.upperBound - ok.lowerBound
        let low = max(0, min(ok.lowerBound - span * 0.5, value - span * 0.1))
        let high = max(ok.upperBound + span * 0.5, value + span * 0.1)
        guard (high > low) else { return nil }
        return LabBand(scale: low...high, ok: ok, value: value)
    }
}

/// One lab marker on a board: the name (with an amber HIGH or LOW tag when
/// it's out of range), its range bar under it (green zone, a white dot,
/// amber out of range), and the value in white with its unit.
struct LabMarkerRow: View {
    let name: String
    let value: String
    let unit: String
    var band: LabBand? = nil
    /// Shown in place of the bar when there's no range to draw.
    var detail: String? = nil
    var chevron = false
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let flag = band?.flag {
                        StateTag(text: flag, tint: Sprint.amber, ink: Color.black)
                    }
                }
                if let band {
                    RangeBar(lower: band.scale.lowerBound, upper: band.scale.upperBound,
                             okLow: band.ok.lowerBound, okHigh: band.ok.upperBound, value: band.value)
                        .frame(maxWidth: 170)
                } else if let detail {
                    Text(detail).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Space.g2)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value)
                    .font(.numeralRow)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .fixedSize()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2.weight(.semibold))
                        .tracking(0.5)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(value) \(unit)")
        .accessibilityValue(spokenRange)
    }

    private var spokenRange: String {
        guard let band else { return detail ?? "" }
        if let flag = band.flag { return "\(flag), outside the range" }
        return "In range"
    }
}

/// One marker across your panels: the in-range zone as a green band, the
/// values as a white line, each point white in range and amber outside it.
struct MarkerChart: View {
    let marker: Mock.Marker

    var body: some View {
        // Chart builders can't read main-actor statics: read them here.
        let band: Color = Sprint.done.opacity(0.16)
        let amber: Color = Sprint.amber
        let faint: Color = Sprint.faint
        let ok = marker.ok
        let low = max(ok.lowerBound, marker.scale.lowerBound)
        let high = min(ok.upperBound, marker.scale.upperBound)
        let points = Array(marker.history.enumerated())
        Chart {
            ForEach(points, id: \.offset) { _, p in
                AreaMark(x: .value("Panel", p.1), yStart: .value("Range low", low), yEnd: .value("Range high", high))
                    .foregroundStyle(band)
            }
            ForEach(points, id: \.offset) { _, p in
                LineMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                    .foregroundStyle(Color.white)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                PointMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                    .foregroundStyle(ok.contains(p.0) ? Color.white : amber)
                    .symbolSize(90)
            }
        }
        .chartYScale(domain: marker.scale)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(faint)
            }
        }
        .accessibilityLabel("\(marker.name) across \(marker.history.count) panels")
    }
}

/// One lab marker across your last panels: an info sheet.
struct MarkerSheet: View {
    let marker: Mock.Marker
    @Environment(\.dismiss) private var dismiss

    private var flag: String? {
        if marker.value > marker.ok.upperBound { return "High" }
        if marker.value < marker.ok.lowerBound { return "Low" }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.boardGap) {
                SheetHeader(title: marker.name) { dismiss() }
                Board("Last \(marker.history.count) panels") {
                    Text("Range \(marker.rangeText) \(marker.unit)").boardTag(14).foregroundStyle(Sprint.muted)
                } content: {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                            Text(marker.display).font(.numeralBig).foregroundStyle(Color.white)
                            Text(marker.unit).tTitle().foregroundStyle(Sprint.muted)
                            Spacer(minLength: Space.g2)
                            if let flag {
                                StateTag(text: flag, tint: Sprint.amber, ink: Color.black)
                            } else {
                                StateTag(text: "In range")
                            }
                        }
                        .accessibilityElement(children: .combine)
                        MarkerChart(marker: marker)
                            .frame(height: 130)
                    }
                    .padding(14)
                }
                if let context = Mock.liftingContext(marker.id) {
                    Board("For a lifter") {
                        EmptyView()
                    } content: {
                        Text(context).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                    }
                } else {
                    Text(marker.inRange ? "Steady across your last three panels." : "Moving toward range across your last three panels. Bring it up at your next checkup.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Bruut explains. Your doctor interprets.").tCap()
            }
            .sprintScreen()
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .bruutSheet([.medium, .large])
    }
}

/// A Health board with nothing in it yet: the kit's empty state, what's
/// missing, and the next step when there is one.
private struct HealthEmptyBoard: View {
    let tag: String
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        Board(tag) {
            EmptyView()
        } content: {
            EmptyState(systemImage: systemImage, title: title, message: message,
                       actionTitle: actionTitle, action: action)
                .padding(.horizontal, 14)
        }
    }
}

/// The tab root hides the bar and fades into black under the status bar;
/// a pushed page shows the bar with its name and the back button.
private struct HealthPageChrome: ViewModifier {
    let page: HealthView.Pane?

    func body(content: Content) -> some View {
        if let page {
            content
                .navigationTitle(page.title)
                .toolbarVisibility(.visible, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
                .minimizingTopBar()
        } else {
            content.statusFade()
        }
    }
}
