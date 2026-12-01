import Charts
import SwiftUI

struct HealthView: View {
    enum Pane: String, CaseIterable, Identifiable { case today = "Today", body = "Body", stack = "Stack", labs = "Labs"; var id: Self { self } }
    @State private var pane: Pane = .today
    @State private var marker: Mock.Marker?
    @State private var addingLabs = false
    @State private var slots = Mock.slots
    @State private var ring: Double = Motion.uiTesting ? 1 : 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: "Mon, Nov 30", title: "Health")
                Picker("Section", selection: $pane.animation(Motion.calm)) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("healthPane")

                Group {
                    switch pane {
                    case .today: today
                    case .body: bodyPane
                    case .stack: stack
                    case .labs: labs
                    }
                }
                .transition(.opacity)
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .refreshable { try? await Task.sleep(for: .seconds(0.6)) }
        .background(Sprint.bg)
        .sheet(item: $marker) { MarkerSheet(marker: $0) }
        .sheet(isPresented: $addingLabs) { LabImportView() }
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            HStack(spacing: Space.g4) {
                ZStack {
                    Circle().stroke(Sprint.s2, lineWidth: 8)
                    Circle().trim(from: 0, to: ring * Double(Mock.readiness) / 100)
                        .stroke(Sprint.green, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Mock.readiness)").nL()
                }
                .frame(width: 96, height: 96)
                .task {
                    guard ring == 0 else { return }
                    withAnimation(.spring(duration: 0.9, bounce: 0)) { ring = 1 }
                }
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Ready").font(.display(30, .heavy)).textCase(.uppercase).foregroundStyle(Sprint.green)
                    Text("HRV and sleep are above your normal. Fine to push today.").tSub()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Readiness \(Mock.readiness), ready. HRV and sleep are above your normal.")

            VStack(spacing: 0) {
                ForEach(Array(Mock.vitals.enumerated()), id: \.element.id) { i, v in
                    Row(divider: i < Mock.vitals.count - 1) {
                        TitleSub(title: v.name, sub: "Your normal \(v.normal)")
                    } trailing: {
                        HStack(spacing: Space.g2) {
                            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(v.value).nM(); UnitText(v.unit) }
                            Image(systemName: v.ok ? "checkmark" : "exclamationmark")
                                .font(.system(size: 10, weight: .black))
                                .frame(width: 20, height: 20)
                                .foregroundStyle(v.ok ? Sprint.green : Sprint.amber)
                                .background((v.ok ? Sprint.green : Sprint.amber).opacity(0.16) as Color, in: .circle)
                                .accessibilityLabel(v.ok ? "Normal" : "Above your normal")
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(spacing: 0) {
                WaterRow(sub: "of 96 oz · lowest today")
                StatRow(title: "Steps", sub: "Goal 10,000", value: "8,421", divider: false)
            }
            Text("From Apple Health · synced 2 min ago").tCap()
        }
    }

    // MARK: Body

    private var bodyPane: some View {
        let pts = Mock.weighIns
        let avg = pts.indices.map { i -> Double in
            let a = pts[max(0, i - 3)...i]; return a.reduce(0, +) / Double(a.count)
        }
        return VStack(alignment: .leading, spacing: Space.g6) {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("184.2").nXL()
                    Text("lb").tTitle().foregroundStyle(Sprint.muted)
                }
                Text("Trend down 1.9 lb in 30 days").font(.caption.weight(.semibold)).foregroundStyle(Sprint.green)
                Chart {
                    ForEach(Array(pts.enumerated()), id: \.offset) { i, v in
                        PointMark(x: .value("Day", i), y: .value("Weigh-in", v))
                            .foregroundStyle(Sprint.faint).symbolSize(24)
                    }
                    ForEach(Array(avg.enumerated()), id: \.offset) { i, v in
                        LineMark(x: .value("Day", i), y: .value("Trend", v))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(Sprint.coral)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: 183.6...186.5)
                .frame(height: 96)
                .accessibilityLabel("Weight, last 30 days, trend down 1.9 lb")
                Text("Dots are weigh-ins. The line is the trend, so one salty day won't move it.").tSub()
                Button("Log weight") {}.buttonStyle(.sprint(.secondary, .medium))
            }
            VStack(spacing: 0) {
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
        }
    }

    // MARK: Stack

    private var stack: some View {
        let taken = slots.flatMap(\.items).filter(\.taken).count
        let total = slots.flatMap(\.items).count
        return VStack(alignment: .leading, spacing: Space.g6) {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    Text("\(taken)").nL().contentTransition(.numericText(value: Double(taken)))
                    Text("of \(total) taken today").tTitle()
                }
                Bar(value: Double(taken) / Double(max(total, 1)))
            }
            .sensoryFeedback(.selection, trigger: taken)
            ForEach(slots.indices, id: \.self) { s in
                VStack(alignment: .leading, spacing: Space.g1) {
                    HStack {
                        Text(slots[s].name).tM()
                        Spacer()
                        Button("Log all") {
                            withAnimation(Motion.brisk) { for i in slots[s].items.indices { slots[s].items[i].taken = true } }
                        }
                        .buttonStyle(.sprint(.secondary, .small))
                    }
                    ForEach(slots[s].items.indices, id: \.self) { i in
                        let item = slots[s].items[i]
                        Row(divider: i < slots[s].items.count - 1) {
                            TitleSub(title: item.name, sub: item.dose)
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
            SectionHead(title: "Protocols")
            VStack(spacing: 0) {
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
        return VStack(alignment: .leading, spacing: Space.g6) {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g5) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.g2) { Text("\(fine.count)").nL().foregroundStyle(Sprint.green); Text("in range").tTitle() }
                    HStack(alignment: .firstTextBaseline, spacing: Space.g2) { Text("\(watch.count)").nL().foregroundStyle(Sprint.amber); Text("to watch").tTitle() }
                }
                Text("Panel from Mar 18 · Quest · next one due in June").tSub()
                Button("Add labs") { addingLabs = true }
                    .buttonStyle(.sprint(.tint, .small))
                    .accessibilityIdentifier("addLabs")
            }
            if let latest = LabStore.shared.panels.first {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Added \(latest.added.formatted(.relative(presentation: .named)))").tCap()
                    Text("\(latest.source) · \(latest.readings.count) markers").tTitle()
                    Text(latest.readings.prefix(4).map { "\($0.name) \($0.value.formatted()) \($0.unit)" }.joined(separator: " · ")).tSub()
                }
                .panel()
            }
            VStack(alignment: .leading, spacing: Space.g1) {
                SectionHead(title: "To watch")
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
            VStack(alignment: .leading, spacing: Space.g1) {
                SectionHead(title: "In range")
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
        }
    }
}

/// One lab marker across your last three panels.
struct MarkerSheet: View {
    let marker: Mock.Marker
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                TitleSub(title: marker.name, sub: "Range \(marker.rangeText) \(marker.unit)")
                Spacer()
                CloseButton { dismiss() }
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(marker.display).nXL()
                Text(marker.unit).tTitle().foregroundStyle(Sprint.muted)
                Spacer()
                Tag(text: marker.verdict, tint: marker.inRange ? Sprint.green : Sprint.amber)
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
            Text(marker.inRange ? "Steady across your last three panels." : "Moving toward range across your last three panels. Bring it up at your next checkup.")
                .tSub()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g5)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
