import Charts
import SwiftUI

/// Health (design/bruut-ahead/DESIGN.md, "Health"): the tab opens on one
/// number, readiness, and what it means for today's workout. Under it the
/// steps and water tiles, then Body, Supplements and Labs as three rows on
/// one tile, each opening its own page, then sleep. Flat black: readiness
/// carries the colour.
struct HealthView: View {
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var recovery = Recovery.shared
    @State private var logging = false
    @State private var toast: String?
    @State private var toastToken = 0
    @Environment(WorkoutSession.self) private var session
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Today's call, read from `Recovery` on each draw. Nil means no
    /// readiness today: the tab says why instead of a number.
    private var call: HealthCall? { HealthCall.today }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader(title: "Health")
                    .padding(.bottom, Space.g2)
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
                    .padding(.bottom, Space.g4)
                }
                if let call {
                    readiness(call)
                } else {
                    readinessEmpty
                        .padding(.bottom, Space.g5)
                }
                HStack(alignment: .top, spacing: 10) {
                    HealthStepsTile()
                    HealthWaterTile { note($0) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 10)
                HealthRowsTile { logging = true }
                    .padding(.bottom, Space.g6)
                sleep
                    .padding(.bottom, Space.g5)
                Label("From Apple Health · stays on this phone", systemImage: "lock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.faint)
                    .frame(maxWidth: .infinity)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            await Recovery.shared.refresh()
            await BodyStore.shared.refresh()
            await StepsStore.shared.refresh()
            await MainActor.run { SupplementStore.shared.reload() }
        }
        .task {
            await BodyStore.shared.refresh()
            if !StepsStore.shared.loaded { await StepsStore.shared.connect() }
        }
        .bruutBackground()
        .statusFade()
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .padding(.bottom, 96)
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $logging) { WeightEntrySheet(store: BodyStore.shared, mode: .new) }
        .task(id: toastToken) {
            guard toastToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }

    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    // MARK: Readiness

    /// The score, the gauge, what it does to today's workout, and last
    /// night's three numbers. The hero opens the Readiness page.
    private func readiness(_ call: HealthCall) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Route.readiness) {
                VStack(alignment: .leading, spacing: 14) {
                    ReadinessHero(call: call)
                    ReadinessMeter(score: call.readiness)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens readiness")
            .accessibilityIdentifier("healthReadiness")
            ReadinessSentence(band: call.verdict, workout: session.title)
                .padding(.top, 18)
            let stats = Self.stats(call.readings)
            if !stats.isEmpty {
                StatsRow(stats: stats)
                    .padding(.top, 10)
            }
        }
        .padding(.bottom, Space.g5)
    }

    /// "7:24 sleep · 64 HRV · 58 resting HR".
    static func stats(_ readings: [Reading]) -> [AheadStat] {
        let words = ["Sleep": "sleep", "HRV": "HRV", "Resting heart rate": "resting HR"]
        return ReadingOrder.sorted(readings).compactMap { r in
            words[r.name].map { AheadStat(value: r.display, word: $0) }
        }
    }

    /// No readiness today: "No reading yet" in grey, why, and the next step.
    /// Never a number.
    @ViewBuilder private var readinessEmpty: some View {
        if !recovery.loaded {
            HStack(spacing: Space.g3) {
                ProgressView().tint(Sprint.muted)
                Text("Reading Apple Health").font(.subheadline.weight(.medium)).foregroundStyle(Sprint.muted)
            }
            .frame(minHeight: 120)
        } else {
            let empty = recovery.emptyState
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("No reading yet")
                    .wide(.screen)
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(empty.title). \(empty.detail) Until then, workouts run as written.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
                if recovery.needsAccess {
                    Button { nextStep() } label: {
                        GreyPill(title: "Connect Apple Health", icon: "heart.fill")
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("readinessEmpty")
        }
    }

    // MARK: Sleep

    /// Two weeks of nights as bars, scrolled with a finger: white, amber
    /// under 6 hours, against the dashed 8 hour goal.
    @ViewBuilder private var sleep: some View {
        let nights: [(Date, Double)] = Motion.uiTesting
            ? Array(zip(TrendPoint.dates(Mock.sleepNights.count, every: 1), Mock.sleepNights))
            : recovery.nights.suffix(14).map { ($0.date, $0.sleep) }
        if nights.isEmpty {
            if recovery.loaded {
                VStack(alignment: .leading, spacing: Space.g2) {
                    HealthCaps(title: "Sleep")
                    Text("No sleep in Apple Health yet. Wear your Apple Watch to bed, or set up Sleep in the Health app, and your nights show here.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { nextStep() } label: {
                        GreyPill(title: recovery.needsAccess ? "Connect Apple Health" : "Open the Health app", icon: "heart.fill")
                    }
                    .buttonStyle(.plain)
                }
                .accessibilityIdentifier("sleepEmpty")
            }
        } else {
            let values = nights.map(\.1)
            let avg = values.reduce(0, +) / Double(values.count)
            VStack(alignment: .leading, spacing: Space.g3) {
                HealthCaps(title: "Sleep", trailing: "\(nights.count) nights · avg \(Recovery.hm(avg))")
                TrendChart(kind: .sleep, points: TrendPoint.series(values, dates: nights.map(\.0)),
                           caption: recovery.lastNight != nil || Motion.uiTesting ? "Last night" : "Latest",
                           context: "Amber under 6 hours, against the 8 hour goal",
                           contextTint: Sprint.muted, height: 130, identifier: "sleepChart")
                    .padding(Space.g4)
                    .aheadTile(radius: 22)
            }
        }
    }

    /// Asks Apple Health if Bruut hasn't yet, or opens the Health app.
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
}

// MARK: - The two tiles

/// Steps on Health: the count, "of 10,000 · 74%" and twenty segments,
/// green at the goal. Opens Steps.
struct HealthStepsTile: View {
    @State private var steps = StepsStore.shared

    var body: some View {
        let goal = max(steps.goal.goal, 1)
        let count = steps.count
        let met = steps.loaded && count >= goal
        let pct = Int((Double(count) / Double(goal) * 100).rounded())
        NavigationLink(value: Route.steps) {
            VStack(alignment: .leading, spacing: 0) {
                Label("Steps", systemImage: "figure.walk")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: 26, alignment: .leading)
                Text(steps.loaded ? count.formatted() : "–")
                    .wide(.tile)
                    .foregroundStyle(met ? Sprint.done : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .padding(.top, Space.g2)
                Text(steps.loaded ? "of \(goal.formatted()) · \(pct)%" : "From Apple Health")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Space.g3)
                SegmentBar(fraction: steps.loaded ? Double(count) / Double(goal) : 0,
                           fill: met ? Sprint.done : Color.white)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .aheadTile(radius: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps")
        .accessibilityValue(steps.loaded ? "\(count.formatted()) of \(goal.formatted())" : "Not read yet")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepsCard")
    }
}

/// Water on Health: today in ounces, "of 100 oz · 58%", twenty blue
/// segments, and your drink as a chip that adds it in one tap.
struct HealthWaterTile: View {
    /// Says what was added, for the page's Undo.
    let added: (String) -> Void
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared

    var body: some View {
        let reached = water.reachedGoal
        NavigationLink(value: Route.water) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Water", systemImage: "drop.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                        .labelStyle(WaterLabelStyle())
                    Spacer(minLength: 4)
                    Color.clear.frame(width: 1, height: 26)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(water.todayText).wide(.tile)
                    Text(water.unit.label).wide(.row)
                }
                .foregroundStyle(reached ? Sprint.done : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, Space.g2)
                Text("of \(water.goalText) · \(water.percent)%")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Space.g3)
                SegmentBar(fraction: water.progress, fill: reached ? Sprint.done : Sprint.water, empty: Sprint.waterTrack)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .aheadTile(radius: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pressFeel()
        .overlay(alignment: .topTrailing) {
            // Your drink, one tap: the same amount as every other add.
            Button {
                let entry: WaterEntry? = moments.perform { water.addQuick() }
                if let entry { added("Added " + water.unit.drinkLabel(entry.milliliters)) }
            } label: {
                Text(water.quickAddText)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(HealthLook.waterChipInk)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .frame(minHeight: 26)
                    .background(HealthLook.waterChip, in: .capsule)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .padding(.trailing, 12)
            .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
            .accessibilityIdentifier("addWater")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Water")
        .accessibilityIdentifier("homeWater")
    }
}

/// The drop in Water's blue beside a grey word.
private struct WaterLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(Sprint.water)
            configuration.title
        }
    }
}

// MARK: - Body, Supplements, Labs

/// One tile, three rows 52 tall, each opening its page: Body with the
/// rate and the trend (and a + that logs a weigh-in), Supplements with
/// what's next and five dots, Labs with the last panel and what's out of
/// range.
struct HealthRowsTile: View {
    let logWeight: () -> Void
    @State private var body_ = BodyStore.shared
    @State private var stack = SupplementStore.shared
    @State private var labs = LabStore.shared

    var body: some View {
        VStack(spacing: 0) {
            bodyRow
            supplementsRow
            labsRow
        }
        .padding(.vertical, 4)
        .aheadTile(radius: 22)
    }

    private var bodyRow: some View {
        let units = body_.units
        let rate = body_.weeklyRate.map { units.mass($0) }
        let note: String = {
            guard let rate else { return body_.hasWeights ? "Trend weight" : "Log a weigh-in" }
            if abs(rate) < 0.05 { return "Steady" }
            return "\(rate < 0 ? "▼" : "▲") \(BodyFormat.one(abs(rate))) \(units.massSymbol) a week"
        }()
        return HStack(spacing: 0) {
            NavigationLink(value: Route.body) {
                row(icon: "scalemass.fill", title: "Body", note: note) {
                    if let trend = body_.trend {
                        valueText(BodyFormat.one(units.mass(trend)), unit: units.massSymbol)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("healthBody")
            Button(action: logWeight) {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 8)
            .accessibilityLabel("Log weight")
            .accessibilityIdentifier("healthLogWeight")
        }
        .overlay(alignment: .bottom) { TileRule().padding(.leading, 62) }
    }

    private var supplementsRow: some View {
        let items = stack.items
        let taken = stack.takenToday
        let next = items.first { !stack.isTaken($0) }
        let note = items.isEmpty ? "Add what you take" : next.map { "\($0.name) next" } ?? "All taken"
        return NavigationLink(value: Route.supplements) {
            row(icon: "pills.fill", title: "Supplements", note: note, chevron: true) {
                if !items.isEmpty {
                    VStack(alignment: .trailing, spacing: 4) {
                        valueText("\(taken) of \(items.count)", unit: nil)
                        HStack(spacing: 3) {
                            ForEach(Array(items.prefix(8).enumerated()), id: \.offset) { _, item in
                                Circle()
                                    .fill(stack.isTaken(item) ? Sprint.done : Color.white.opacity(0.18))
                                    .frame(width: 7, height: 7)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { TileRule().padding(.leading, 62) }
        .accessibilityIdentifier("healthSupplements")
    }

    private var labsRow: some View {
        let summary = LabSummary.current(labs)
        return NavigationLink(value: Route.labs) {
            row(icon: "testtube.2", title: "Labs",
                note: summary.map { "\($0.dateText) · \($0.rows.count) markers" } ?? "Add a panel", chevron: true) {
                if let summary {
                    let out = summary.rows.filter { $0.band?.flag != nil }
                    let high = out.filter { $0.band?.flag == "High" }.count
                    let low = out.count - high
                    Text(out.isEmpty ? "All in range" : high > 0 ? "\(high) high" : "\(low) low")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(out.isEmpty ? Sprint.muted : Sprint.amber)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("healthLabs")
    }

    private func valueText(_ value: String, unit: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).wide(.row).foregroundStyle(Color.white)
            if let unit {
                Text(unit.uppercased()).font(HealthLook.rowUnit).foregroundStyle(Sprint.muted)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func row<Trailing: View>(icon: String, title: String, note: String, chevron: Bool = false,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: Space.g3) {
            GlyphTile(systemName: icon, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(HealthLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                Text(note).font(HealthLook.rowNote).foregroundStyle(Sprint.muted).lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: Space.g2)
            trailing()
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, chevron ? 16 : 4)
        .frame(minHeight: HealthLook.rowHeight + 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Labs, summed up

/// The latest lab panel as rows: the demo panel under UI tests, else the
/// newest panel you added. Out of range first.
struct LabSummary {
    struct Row: Identifiable {
        let id: String
        let name: String
        let value: String
        let unit: String
        let band: LabBand?
        let detail: String?
        /// The demo marker behind it, for its history.
        let marker: Mock.Marker?
    }

    let dateText: String
    let source: String
    let rows: [Row]
    let panelID: UUID?

    static func current(_ store: LabStore) -> LabSummary? {
        if Motion.uiTesting {
            let rows = Mock.markers.map { m in
                Row(id: m.id, name: m.name, value: m.display, unit: m.unit,
                    band: LabBand(scale: m.scale, ok: m.ok, value: m.value), detail: nil, marker: m)
            }
            return LabSummary(dateText: "Nov 18", source: "Quest", rows: sorted(rows), panelID: nil)
        }
        guard let panel = store.panels.first else { return nil }
        let rows = panel.readings.enumerated().map { i, r in
            let band = LabBand.report(r.range, value: r.value)
            return Row(id: "\(i)-\(r.name)", name: r.name, value: r.value.formatted(), unit: r.unit, band: band,
                       detail: band == nil ? (r.range.map { "Report range \($0)" } ?? "No range on report") : nil,
                       marker: nil)
        }
        return LabSummary(dateText: panel.added.formatted(.dateTime.month(.abbreviated).day()), source: panel.source,
                          rows: sorted(rows), panelID: panel.id)
    }

    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.filter { $0.band?.flag != nil } + rows.filter { $0.band?.flag == nil }
    }

    /// "2 high: CK and creatinine." and the like, for the page's sentence.
    var outOfRange: [Row] { rows.filter { $0.band?.flag != nil } }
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

