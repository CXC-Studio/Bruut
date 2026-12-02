import Charts
import SwiftUI

struct HealthView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case today = "Today", body = "Body", stack = "Stack", labs = "Labs"
        var id: Self { self }

        /// Health shows only real data. Stack (and its protocols) has no
        /// way to add your own yet, so only UI tests (-uiTesting) see it,
        /// with the demo. Labs stays: a lab import is yours and is saved.
        static var shown: [Pane] { Motion.uiTesting ? allCases : [.today, .body, .labs] }
    }
    @State private var pane: Pane = .today
    @State private var marker: Mock.Marker?
    @State private var addingLabs = false
    @State private var slots = Mock.slots
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var recovery = Recovery.shared
    @State private var weights = BodyWeights.shared
    @State private var labStore = LabStore.shared
    @Environment(\.openURL) private var openURL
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
                    case .body: if Motion.uiTesting { bodyPane } else { realBody }
                    case .stack: stack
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
        .plateRefresh {
            await Recovery.shared.refresh()
            await BodyWeights.shared.refresh()
        }
        .task { await BodyWeights.shared.refresh() }
        .background(Sprint.bg)
        .sheet(item: $marker) { MarkerSheet(marker: $0) }
        .sheet(isPresented: $addingLabs) { LabImportView() }
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if deload {
                HealthDeloadCard {
                    Feel.entered()
                    UserDefaults.standard.set(3, forKey: "waveWeek")
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    withAnimation(Motion.calm) { deload = false }
                } snooze: {
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    withAnimation(Motion.calm) { deload = false }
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
            StatCardRow {
                HealthStepsTile()
            } trailing: {
                HealthWaterTile()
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
                await BodyWeights.shared.refresh()
            }
        } else if let url = URL(string: "x-apple-health://") {
            openURL(url)
        }
    }

    // MARK: Body

    /// Weigh-ins and body fat from Apple Health, or how to add them.
    private var realBody: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if weights.weighIns.isEmpty {
                if weights.loaded {
                    HealthEmptyPanel(title: "No weigh-ins yet",
                                     detail: "Log a weight in the Health app, or weigh in on a scale that saves to it, and your trend shows here.",
                                     actionTitle: recovery.needsAccess ? "Connect Apple Health" : "Log a weight in Health",
                                     action: { nextStep() }) {
                        Image(systemName: "scalemass").font(.system(size: 20, weight: .semibold)).foregroundStyle(Sprint.muted)
                            .frame(width: 40, height: 40)
                    }
                    .accessibilityIdentifier("weightEmpty")
                } else {
                    HStack(spacing: Space.g3) {
                        ProgressView().tint(Sprint.muted)
                        Text("Reading Apple Health").tSub()
                    }
                    .panel()
                }
            } else {
                let pts = weights.weighIns
                let points = TrendPoint.series(pts.map(\.lb), dates: pts.map(\.date))
                let since = pts.first?.date.formatted(.dateTime.month(.abbreviated).day()) ?? ""
                VStack(alignment: .leading, spacing: Space.g3) {
                    TrendChart(kind: .bodyweight, points: points, caption: "Scale weight",
                               context: "\(pts.count) weigh-ins since \(since)",
                               contextTint: Sprint.muted, identifier: "bodyweightChart")
                    if let trend = weights.trend {
                        Text(String(format: "Your 7-day average is %.1f lb.", trend)).font(.subheadline.weight(.semibold))
                    }
                    Text("Dots are weigh-ins. The line is your 7-day average, so one salty day won't move it.").tSub()
                    Button("Log a weight in Health") { nextStep() }.buttonStyle(.sprint(.secondary, .medium))
                }
                .panel()
            }
            if let fat = weights.bodyFat {
                ListCard {
                    Row(divider: false) {
                        Text("Body fat").tTitle()
                    } trailing: {
                        HStack(alignment: .firstTextBaseline, spacing: 3) { Text(String(format: "%.1f", fat)).nM(); UnitText("%") }
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Smart-scale body fat swings with water. Judge the month, not the morning.").tSub()
                    .padding(.horizontal, Space.g1)
            }
        }
    }

    private var bodyPane: some View {
        let pts = Mock.weighIns
        let change = (pts.first ?? 0) - (pts.last ?? 0)
        let points = TrendPoint.series(pts, dates: TrendPoint.dates(pts.count, every: 2))
        return VStack(alignment: .leading, spacing: Space.g4) {
            TrendWeightCard()
            VStack(alignment: .leading, spacing: Space.g3) {
                TrendChart(kind: .bodyweight, points: points, caption: "Scale weight",
                           context: String(format: "Latest · down %.1f lb in %d days", change, (pts.count - 1) * 2),
                           contextTint: Sprint.muted, identifier: "bodyweightChart")
                Text("Dots are weigh-ins. The line is your 7-day average, so one salty day won't move it.").tSub()
                Button("Log weight") {}.buttonStyle(.sprint(.secondary, .medium))
            }
            .panel()
            Caps(text: "Measurements").padding(.leading, Space.g1).padding(.top, Space.g2)
            ListCard {
                ForEach(Array(Mock.measures.enumerated()), id: \.element.id) { i, m in
                    Row(divider: i < Mock.measures.count - 1) {
                        Text(m.name).tTitle()
                    } trailing: {
                        HStack(spacing: Space.g3) {
                            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(m.value).nM(); UnitText(m.unit) }
                            Text(m.change).font(.caption.weight(.semibold)).foregroundStyle(Sprint.green).frame(minWidth: 34, alignment: .trailing)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Smart-scale body fat swings with water. Judge the month, not the morning.").tSub()
                .padding(.horizontal, Space.g1)
        }
    }

    // MARK: Stack

    private var stack: some View {
        let taken = slots.flatMap(\.items).filter(\.taken).count
        let total = slots.flatMap(\.items).count
        return VStack(alignment: .leading, spacing: Space.g4) {
            VStack(alignment: .leading, spacing: Space.g3) {
                Caps(text: "Today", color: Sprint.coral)
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(taken)").font(.display(52, .black)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(taken)))
                    Text("of \(total) taken").font(.title3.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
                HStack(spacing: Space.g3) {
                    Bar(value: Double(taken) / Double(max(total, 1)), height: 6)
                    Text("\(total - taken) left").tCap()
                }
            }
            .padding(Space.g4)
            .background { HeroBackground(glow: Sprint.coral, ghost: .plate) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
            .sensoryFeedback(.selection, trigger: taken)
            ForEach(slots.indices, id: \.self) { s in
                ListCard {
                    HStack {
                        Text(slots[s].name).font(.display(19, .heavy)).textCase(.uppercase)
                        Spacer()
                        Button("Log all") {
                            withAnimation(Motion.brisk) { for i in slots[s].items.indices { slots[s].items[i].taken = true } }
                        }
                        .buttonStyle(.sprint(.secondary, .small))
                    }
                    .padding(.vertical, Space.g3)
                    Rectangle().fill(Sprint.line).frame(height: 1)
                    ForEach(slots[s].items.indices, id: \.self) { i in
                        let item = slots[s].items[i]
                        Row(divider: i < slots[s].items.count - 1) {
                            VStack(alignment: .leading, spacing: 4) {
                                TitleSub(title: item.name, sub: item.dose)
                                EvidenceChip(name: item.name)
                            }
                        } trailing: {
                            Button {
                                withAnimation(Motion.brisk) { slots[s].items[i].taken.toggle() }
                            } label: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .heavy))
                                    .frame(width: 32, height: 32)
                                    .foregroundStyle(item.taken ? Sprint.coralInk : Sprint.faint)
                                    .background(item.taken ? Sprint.coral : Sprint.s2, in: .circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Taken: \(item.name)")
                            .accessibilityAddTraits(item.taken ? .isSelected : [])
                        }
                    }
                }
            }
            Text("Evidence ratings are Bruut's own read of the research, by outcome. Bruut never sells supplements.").tSub()
                .padding(.horizontal, Space.g1)
            Caps(text: "Protocols").padding(.leading, Space.g1).padding(.top, Space.g2)
            ListCard {
                ForEach(Array(Mock.protocols.enumerated()), id: \.element.id) { i, p in
                    VStack(spacing: Space.g2) {
                        HStack {
                            TitleSub(title: p.name, sub: p.detail)
                            Spacer()
                            Text("Week \(p.week) of \(p.of)").tCap()
                        }
                        Bar(value: Double(p.week) / Double(p.of), height: 4)
                    }
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < Mock.protocols.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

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
                    .buttonStyle(.plain)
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
                    .buttonStyle(.plain)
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
            Text("\(n)").font(.display(40, .black)).monospacedDigit().foregroundStyle(tint)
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

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HealthView.Pane.shown) { p in
                let on = p == selection
                Button {
                    withAnimation(.spring(duration: 0.32, bounce: 0.18)) { selection = p }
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


/// Steps as a half tile beside water: the count, a bar to the goal, and a
/// way into the steps screen.
private struct HealthStepsTile: View {
    @State private var store = StepsStore.shared

    var body: some View {
        let goal = store.goal.goal
        NavigationLink(value: Route.steps) {
            StatCard(icon: .symbol("figure.walk"), label: "Steps", value: store.count.grouped,
                     gold: store.isNewBest, minHeight: 118) {
                VStack(alignment: .leading, spacing: 6) {
                    Bar(value: goal > 0 ? Double(store.count) / Double(goal) : 0,
                        tint: store.isNewBest ? Sprint.gold : Sprint.coral, height: 4)
                    Text(goal > 0 ? "Goal \(goal.grouped)" : "Goal paused")
                        .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
                        .lineLimit(1)
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.faint)
                    .padding(.top, 15).padding(.trailing, 12)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stepsCard")
        .task { if !store.loaded { await store.connect() } }
    }
}

/// Water as a half tile from the one water store: today against the goal.
/// Tap it for the tracker; the plus logs the quick add.
private struct HealthWaterTile: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared

    var body: some View {
        NavigationLink(value: Route.water) {
            StatCard(icon: .symbol("drop"), label: "Water", value: water.todayText, unit: water.unit.label, minHeight: 118) {
                VStack(alignment: .leading, spacing: 6) {
                    Bar(value: water.fillFraction, tint: Sprint.info, height: 4)
                    Text(water.reachedGoal ? "Goal reached · \(water.percentText)" : "of \(water.goalText)")
                        .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(water.accessibilitySummary)
        .accessibilityHint("Opens the water tracker")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("waterTile")
        .overlay(alignment: .topTrailing) {
            Button {
                _ = moments.perform { water.addQuick() }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Sprint.coral)
                    .frame(width: 32, height: 32)
                    .background(Sprint.coralSoft, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .hitSlop44()
            .padding(.top, 8).padding(.trailing, 8)
            .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset)) of water")
            .accessibilityIdentifier("addWater")
        }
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
