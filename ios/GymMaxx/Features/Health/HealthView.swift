import Charts
import SwiftUI

struct HealthView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case today = "Today", body = "Body", stack = "Stack", labs = "Labs"
        var id: Self { self }

        /// Every pane shows only real data. Stack is the supplements you
        /// add yourself (it starts empty), Labs the panels you import.
        static var shown: [Pane] { allCases }
    }
    @State private var pane: Pane = .today
    @State private var marker: Mock.Marker?
    @State private var addingLabs = false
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
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: Day.today, title: "Health")
                PaneBar(selection: $pane)

                Group {
                    switch pane {
                    case .today: today
                    case .body: BodyPane()
                    case .stack: SupplementsPane()
                    case .labs: if Motion.uiTesting { labs } else { realLabs }
                    }
                }
                .transition(.opacity)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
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
        .minimizingTopBar()
        .sheet(item: $marker) { MarkerSheet(marker: $0) }
        .sheet(isPresented: $addingLabs) { LabImportView() }
        .navigationDestination(isPresented: $showsSteps) {
            StepsView().zoomDestination(ZoomID.steps, in: zoom)
        }
        .navigationDestination(isPresented: $showsWater) {
            WaterTrackerView().zoomDestination(ZoomID.water, in: zoom)
        }
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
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
                // The plan card and the legs question are demo content
                // (Mock lifts, a fixed split), so only UI tests show them.
                if Motion.uiTesting {
                    TodayPlanCard(call: call)
                    LegsCheckCard()
                    ReadingsPanel(readings: call.readings)
                } else if !call.readings.isEmpty {
                    ReadingsPanel(readings: call.readings,
                                  note: "Readiness is guidance from your sleep, HRV and resting heart rate against your own normal. It isn't a diagnosis.")
                }
            } else {
                readinessEmpty
            }
            // The same two tiles as Home: steps, and the water card with the
            // bottle, the flood past the goal and the quick add.
            StatCardRow {
                StepsTile(open: { showsSteps = true }, identifier: "stepsCard")
                    .task { if !StepsStore.shared.loaded { await StepsStore.shared.connect() } }
            } trailing: {
                WaterCard(open: { showsWater = true })
            }
            if Motion.uiTesting {
                SleepScoreCard()
                sleepChart
            } else {
                realSleep
            }
            Label("From Apple Health · stays on this phone", systemImage: "lock.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.faint)
                .frame(maxWidth: .infinity)
        }
    }

    /// Two weeks of nights. White bars, amber under 6 hours, against the
    /// dashed 8 hour goal.
    private var sleepChart: some View {
        let nights = Mock.sleepNights
        let avg = nights.reduce(0, +) / Double(nights.count)
        return TrendChart(kind: .sleep, points: TrendPoint.series(nights, dates: TrendPoint.dates(nights.count, every: 1)),
                          caption: "Sleep", context: String(format: "Last night · 2-week average %.1f h", avg),
                          contextTint: Sprint.muted, height: 130, identifier: "sleepChart")
            .panel()
    }

    /// No readiness today: the same dashed ring as Home's empty chip, why,
    /// and the next step. Never a number.
    @ViewBuilder private var readinessEmpty: some View {
        if !recovery.loaded {
            HStack(spacing: Space.g3) {
                ProgressView().tint(Sprint.muted)
                Text("Reading Apple Health").tSub()
            }
            .panel()
        } else {
            let empty = recovery.emptyState
            HealthEmptyPanel(title: empty.title,
                             detail: empty.detail + " Until then, workouts run as written.",
                             actionTitle: recovery.needsAccess ? "Connect Apple Health" : nil,
                             action: { nextStep() }) {
                Circle()
                    .stroke(Sprint.s3, style: StrokeStyle(lineWidth: 3, dash: [3, 4]))
                    .frame(width: 40, height: 40)
            }
            .accessibilityIdentifier("readinessEmpty")
        }
    }

    /// Two weeks of real nights from Apple Health, or how to get them.
    @ViewBuilder private var realSleep: some View {
        let nights = Array(recovery.nights.suffix(14))
        if nights.isEmpty {
            if recovery.loaded {
                HealthEmptyPanel(title: "No sleep in Apple Health yet",
                                 detail: "Wear your Apple Watch to bed, or set up Sleep in the Health app, and your nights show here.",
                                 actionTitle: recovery.needsAccess ? "Connect Apple Health" : "Open the Health app",
                                 action: { nextStep() }) {
                    Image(systemName: "moon.zzz").font(.system(size: 20, weight: .semibold)).foregroundStyle(Sprint.muted)
                        .frame(width: 40, height: 40)
                }
                .accessibilityIdentifier("sleepEmpty")
            }
        } else {
            let avg = Recovery.mean(nights.map(\.sleep)) ?? 0
            let latest = recovery.lastNight != nil
                ? "Last night"
                : "Latest " + (nights.last?.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? "")
            TrendChart(kind: .sleep, points: TrendPoint.series(nights.map(\.sleep), dates: nights.map(\.date)),
                       caption: "Sleep", context: latest + String(format: " · %d-night average %.1f h", nights.count, avg),
                       contextTint: Sprint.muted, height: 130, identifier: "sleepChart")
                .panel()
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

    private var labs: some View {
        let watch = Mock.markers.filter { !$0.inRange }
        let fine = Mock.markers.filter(\.inRange)
        return VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack {
                    Caps(text: "Last panel · Mar 18", color: Sprint.coral)
                    Spacer(minLength: 0)
                    Button("Add labs") { addingLabs = true }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("addLabs")
                }
                HStack(spacing: 0) {
                    labCount(fine.count, "In range", Sprint.green)
                    Rectangle().fill(Sprint.line).frame(width: 1, height: 44)
                    labCount(watch.count, "To watch", Sprint.amber)
                }
                .padding(.vertical, Space.g3)
                .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
                Text("From Quest. The next one is due in June.").tSub()
            }
            .padding(Space.g4)
            .background { HeroBackground(glow: watch.isEmpty ? Sprint.green : Sprint.amber, ghost: .plate) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
            if let latest = LabStore.shared.panels.first {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Added \(latest.added.formatted(.relative(presentation: .named)))").tCap()
                    Text("\(latest.source) · \(latest.readings.count) markers").tTitle()
                    Text(latest.readings.prefix(4).map { "\($0.name) \($0.value.formatted()) \($0.unit)" }.joined(separator: " · ")).tSub()
                }
                .panel()
            }
            Caps(text: "To watch").padding(.leading, Space.g1).padding(.top, Space.g2)
            ListCard {
                ForEach(Array(watch.enumerated()), id: \.element.id) { i, m in
                    Button { marker = m } label: {
                        VStack(spacing: Space.g2) {
                            HStack {
                                TitleSub(title: m.name, sub: "Range \(m.rangeText)")
                                Spacer()
                                HStack(alignment: .firstTextBaseline, spacing: 3) { Text(m.display).nM(); UnitText(m.unit) }
                                Tag(text: m.verdict, tint: Sprint.amber)
                            }
                            RangeBar(lower: m.scale.lowerBound, upper: m.scale.upperBound, okLow: m.ok.lowerBound, okHigh: m.ok.upperBound, value: m.value)
                        }
                        .padding(.vertical, Space.g3)
                        .overlay(alignment: .bottom) { if i < watch.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("marker-\(m.id)")
                }
            }
            Caps(text: "In range").padding(.leading, Space.g1).padding(.top, Space.g2)
            ListCard {
                ForEach(Array(fine.enumerated()), id: \.element.id) { i, m in
                    Button { marker = m } label: {
                        Row(divider: i < fine.count - 1) {
                            Text(m.name).tTitle()
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                HStack(alignment: .firstTextBaseline, spacing: 3) { Text(m.display).nM(); UnitText(m.unit) }
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("marker-\(m.id)")
                }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Before your next draw").tCap()
                Text("Skip hard training for 48 hours and tell the lab you take creatine. Both move CK and creatinine.").font(.subheadline)
            }
            .panel()
            Text("Bruut explains. Your doctor interprets. Lab results stay on this phone.").tSub()
                .padding(.horizontal, Space.g1)
        }
    }

    /// Only the panels you added and checked. Starts empty.
    private var realLabs: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack {
                    Caps(text: "Your labs", color: Sprint.coral)
                    Spacer(minLength: 0)
                    Button("Add labs") { addingLabs = true }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("addLabs")
                }
                if labStore.panels.isEmpty {
                    Text("No lab results yet").tTitle()
                    Text("Add a PDF or a photo of a report. You check every value before it's saved, and results stay on this phone.").tSub()
                } else {
                    Text(labStore.panels.count == 1 ? "1 panel you added. Touch and hold a panel to delete it." : "\(labStore.panels.count) panels you added. Touch and hold a panel to delete it.").tSub()
                }
            }
            .panel()
            ForEach(labStore.panels) { panel in
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Added \(panel.added.formatted(.relative(presentation: .named)))").tCap()
                    Text(panel.source).tTitle()
                    ForEach(Array(panel.readings.enumerated()), id: \.offset) { i, r in
                        Row(divider: i < panel.readings.count - 1) {
                            TitleSub(title: r.name, sub: r.range.map { "Report range \($0)" } ?? "No range on report")
                        } trailing: {
                            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(r.value.formatted()).nM(); UnitText(r.unit) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .panel()
                .contextMenu {
                    Button("Delete this panel", systemImage: "trash", role: .destructive) {
                        labStore.delete(panel.id)
                    }
                }
            }
            Text("Bruut shows what the report says. Your doctor interprets.").tSub()
                .padding(.horizontal, Space.g1)
        }
    }

    private func labCount(_ n: Int, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").bigNumber(40, .black).foregroundStyle(tint)
            Caps(text: label)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// One lab marker across your last three panels.
struct MarkerSheet: View {
    let marker: Mock.Marker
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            let tint = marker.inRange ? Sprint.green : Sprint.amber
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Range \(marker.rangeText) \(marker.unit)", color: tint)
                    Text(marker.name).tL().lineLimit(2).minimumScaleFactor(0.7)
                }
                Spacer(minLength: Space.g2)
                CloseButton { dismiss() }
            }
            VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(marker.display).nXL().foregroundStyle(tint)
                Text(marker.unit).tTitle().foregroundStyle(Sprint.muted)
                Spacer()
                Tag(text: marker.verdict, tint: tint)
            }
            Chart {
                ForEach([marker.ok.lowerBound, marker.ok.upperBound].filter { $0 > marker.scale.lowerBound && $0 < marker.scale.upperBound }, id: \.self) { edge in
                    RuleMark(y: .value("Range edge", edge))
                        .foregroundStyle(Sprint.green.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                ForEach(Array(marker.history.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                        .foregroundStyle(Sprint.faint)
                    PointMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                        .foregroundStyle(marker.ok.contains(p.0) ? Sprint.green : Sprint.amber)
                        .symbolSize(110)
                }
            }
            .chartYScale(domain: marker.scale)
            .chartYAxis(.hidden)
            .frame(height: 130)
            .accessibilityLabel("\(marker.name) across 3 panels")
            }
            .padding(Space.g4)
            .background {
                ZStack {
                    Sprint.s1
                }
            }
            .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
            if let context = Mock.liftingContext(marker.id) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("For a lifter").tCap()
                    Text(context).font(.subheadline)
                }
                .padding(Space.g3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            } else {
                Text(marker.inRange ? "Steady across your last three panels." : "Moving toward range across your last three panels. Bring it up at your next checkup.")
                    .tSub()
            }
            Text("Bruut explains. Your doctor interprets.").tCap()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g5)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Health's four sections as one solid track with a sliding pill: bigger
/// targets and bolder type than the system segmented control, in Sprint's
/// own type. The pill slides; a selection tick plays on each change.
private struct PaneBar: View {
    @Binding var selection: HealthView.Pane
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HealthView.Pane.shown) { p in
                let on = p == selection
                Button {
                    Motion.perform(Motion.snap, reduceMotion: reduceMotion) { selection = p }
                } label: {
                    Text(p.rawValue)
                        .font(.display(17, on ? .heavy : .bold))
                        .textCase(.uppercase)
                        .foregroundStyle(on ? Sprint.coralInk : Sprint.muted)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if on {
                                Capsule().fill(Sprint.coral)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("pane-\(p.rawValue)")
            }
        }
        .padding(4)
        .background(Sprint.s1, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthPane")
    }
}


/// A designed empty state for Health: an icon, what's missing, and the
/// next step when there is one.
private struct HealthEmptyPanel<Icon: View>: View {
    let title: String
    let detail: String
    var actionTitle: String?
    var action: () -> Void = {}
    @ViewBuilder var icon: Icon

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .top, spacing: Space.g3) {
                icon
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(title).tTitle()
                    Text(detail).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.sprint(.secondary, .medium))
            }
        }
        .panel()
    }
}
