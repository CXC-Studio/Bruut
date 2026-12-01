import Charts
import SwiftUI

/// History, records and how to for one lift. Opens over the logger too,
/// with the rest countdown in its header so you never lose your place.
struct LiftDetailSheet: View {
    enum Pane: String, CaseIterable, Identifiable { case history = "History", records = "Records", how = "How to"; var id: Self { self } }

    let lift: Lift
    private var yDomain: ClosedRange<Double> {
        let lo = (lift.trend.min() ?? 0) - 3
        let hi = (lift.trend.max() ?? 1) + 2
        return lo...hi
    }
    var footer = "Back to sets"
    var restEndsAt: Date?
    @State private var pane: Pane = .history
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text(lift.name).tL()
                        HStack(spacing: Space.g2) {
                            Text("\(lift.kit) · \(lift.primary.lowercased())").tSub()
                            if let restEndsAt, restEndsAt > .now {
                                Label { Countdown(start: .now, end: restEndsAt).monospacedDigit() } icon: { Image(systemName: "timer") }
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, Space.g2).padding(.vertical, 3)
                                    .foregroundStyle(Sprint.coral)
                                    .background(Sprint.coralSoft, in: .capsule)
                                    .accessibilityLabel("Rest running")
                            }
                        }
                    }
                    Spacer()
                    CloseButton { dismiss() }
                }
                Picker("Section", selection: $pane) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("liftPane")
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g3)

            ScrollView {
                Group {
                    switch pane {
                    case .history: history
                    case .records: records
                    case .how: how
                    }
                }
                .padding(.horizontal, Space.g4)
                .padding(.bottom, Space.g4)
                .transition(.opacity)
            }
            .scrollIndicators(.hidden)
            .animation(Motion.calm, value: pane)

            Button(footer) { dismiss() }
                .buttonStyle(.sprint())
                .padding(.horizontal, Space.g4)
                .padding(.bottom, Space.g2)
        }
        .background(Sprint.bg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    // MARK: History

    private var history: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                    CountUp(value: lift.e1rm, from: lift.trend.first.map { Int($0) }).nL()
                    Text("lb estimated max").tSub()
                }
                Text("Up \(lift.gain) lb in 8 weeks").font(.caption.weight(.semibold)).foregroundStyle(Sprint.green)
                Chart {
                    ForEach(Array(lift.trend.enumerated()), id: \.offset) { i, v in
                        LineMark(x: .value("Week", i), y: .value("Estimated max", v))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(Sprint.coral)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    if let last = lift.trend.last {
                        PointMark(x: .value("Week", lift.trend.count - 1), y: .value("Estimated max", last))
                            .foregroundStyle(Sprint.coral).symbolSize(70)
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: yDomain)
                .frame(height: 80)
                .modifier(DrawIn())
                .accessibilityLabel("Estimated max over 8 weeks, \(Int(lift.trend.first ?? 0)) to \(lift.e1rm) lb")
            }
            .panel()

            VStack(spacing: 0) {
                ForEach(Array(lift.history.enumerated()), id: \.element.id) { i, s in
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text(s.date).font(.footnote.weight(.semibold)).foregroundStyle(i == 0 ? Color.white : Sprint.muted)
                        Grid(horizontalSpacing: Space.g2) {
                            GridRow {
                                ForEach(Array(s.sets.enumerated()), id: \.offset) { j, set in
                                    Text(set.replacingOccurrences(of: "×", with: " × "))
                                        .font(.subheadline.weight(j == s.topIndex ? .bold : .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(j == s.topIndex ? Color.white : Sprint.muted)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                ForEach(s.sets.count..<max(4, s.sets.count), id: \.self) { _ in Color.clear.frame(height: 1) }
                            }
                        }
                    }
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .bottom) { if i < lift.history.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                }
            }
        }
        .padding(.top, Space.g2)
    }

    // MARK: Records

    private var records: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            VStack(spacing: 0) {
                recordRow("Heaviest set", lift.bestWhen, "\(lift.best) × \(lift.bestReps)", kind: "Lifted")
                recordRow("Estimated max", estimateSource, "\(estimate)", kind: "Estimated")
                recordRow("Most volume in a session", "Weight × reps, all sets", lift.volume, kind: "Lifted", divider: false)
            }
            Text("Only sets of 10 reps or fewer count toward the estimate. Rate a set's effort and it counts the reps you had left. Estimated or lifted is always labelled.").tSub()
            if levelsOn, let main = MainLift.allCases.first(where: { $0.exercise == lift.name || ($0 == .press && lift.name.contains("OHP")) }),
               let level = SmartSets.level(lift: main.rawValue, estimated: estimate, bodyweight: Double(Loading.bodyweight)) {
                StrengthLevelRow(lift: main.rawValue, level: level)
            }
            Text("Best weight for reps").tM()
            VStack(spacing: 0) {
                HStack { Text("Reps"); Spacer(); Text("Weight") }.tCap().padding(.bottom, Space.g2)
                ForEach(Array(lift.repBests.enumerated()), id: \.offset) { i, r in
                    HStack {
                        Text("\(r.reps)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Text("\(r.weight) lb").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .padding(.vertical, Space.g3)
                    .overlay(alignment: .top) { Rectangle().fill(Sprint.line).frame(height: 1) }
                }
            }
        }
        .padding(.top, Space.g2)
    }

    @AppStorage("levelsOn") private var levelsOn = true

    /// The best estimate from any logged set of 1 to 10 reps.
    private var bestEstimate: (weight: Int, reps: Int, max: Int)? {
        lift.repBests.compactMap { r -> (weight: Int, reps: Int, max: Int)? in
            guard let m = SmartSets.estimatedMax(weight: r.weight, reps: r.reps) else { return nil }
            return (weight: r.weight, reps: r.reps, max: m)
        }
        .max { $0.max < $1.max }
    }
    private var estimate: Int { max(lift.e1rm, bestEstimate?.max ?? 0) }
    private var estimateSource: String {
        guard let b = bestEstimate, b.max >= lift.e1rm else { return "From your best recent set" }
        return "From \(b.weight) × \(b.reps)"
    }

    private func recordRow(_ title: String, _ sub: String, _ value: String, kind: String, divider: Bool = true) -> some View {
        Row(divider: divider) {
            VStack(alignment: .leading, spacing: Space.g1) {
                HStack(spacing: 6) {
                    Text(title).tTitle()
                    Tag(text: kind, tint: kind == "Estimated" ? Sprint.muted : Sprint.gold)
                }
                Text(sub).tSub()
            }
        } trailing: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).nM()
                UnitText("lb")
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: How to

    private var how: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .fill(Sprint.s1)
                .frame(height: 150)
                .overlay {
                    VStack(spacing: Space.g2) {
                        Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 44, weight: .semibold)).foregroundStyle(Sprint.coral)
                        Text("Demo clip goes here").tCap()
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.g3) {
                ForEach(Array(lift.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Text("\(i + 1)").font(.display(20, .heavy)).foregroundStyle(Sprint.coral).frame(width: 18)
                        Text(step).font(.subheadline)
                    }
                }
            }
            note("Cue.", lift.cue)
            note("Common mistake.", lift.mistake)
            note("Works", "\(lift.primary.lowercased()), plus \(lift.secondary).")
        }
        .padding(.top, Space.g2)
    }

    private func note(_ title: String, _ text: String) -> some View {
        Text("\(Text(title).bold().foregroundStyle(.white)) \(text)")
            .font(.subheadline)
            .foregroundStyle(Sprint.muted)
            .padding(Space.g3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Where a lift sits against competitive raw lifters at your body weight.
struct StrengthLevelRow: View {
    let lift: String
    let level: SmartSets.Level

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Strength level").tCap()
                Spacer()
                Text(level.name).font(.display(22, .heavy)).textCase(.uppercase)
            }
            HStack(spacing: 3) {
                ForEach(SmartSets.levels.indices, id: \.self) { i in
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Sprint.s2)
                            Capsule().fill(Sprint.coral)
                                .frame(width: geo.size.width * (i < level.index ? 1 : i == level.index ? level.progress : 0))
                        }
                    }
                    .frame(height: 6)
                }
            }
            Text(level.index == SmartSets.levels.count - 1
                 ? "At the top of the scale for your body weight."
                 : "\(Int((level.progress * 100).rounded()))% of the way to \(level.next). Compared with competitive raw lifters at your body weight.").tSub()
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("strengthLevel")
    }
}
