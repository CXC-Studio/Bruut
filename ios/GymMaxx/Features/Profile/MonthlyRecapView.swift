import SwiftUI

/// One month in the recap, totalled from the workout log and the logged
/// sets. Every change is against your own month before. The screenshot
/// walk shows the demo months.
nonisolated struct MonthRecap: Sendable {
    let name: String
    /// The month before, for "Up 18 from October".
    let previous: String
    /// nil until the log has a strength score to give; the recap then leads with workouts.
    let score: Int?
    let scoreChange: Int?
    let workouts: Int
    let workoutsChange: Int
    /// Thousands of lb moved.
    let volume: Int
    /// Percent change in volume.
    let volumeChange: Int
    /// nil: body weight isn't kept month by month yet.
    let bodyweight: Double?
    let bodyweightChange: Double?
    let records: Int
    let recordsChange: Int
    /// The month's best lift, like "Bench 230 × 5".
    let best: String
    /// Weekly volume through the month, on a 0 to 60 scale for the bars.
    let volumeBars: [Double]
    /// Body weight through the month, for the sparkline.
    let bodyweightTrend: [Double]

    /// Finished months with at least one workout, oldest first. Empty until
    /// a whole month is behind you, and Profile hides the recap until then.
    @MainActor static var months: [MonthRecap] { Motion.uiTesting ? demo : fromLog() }

    @MainActor static var latest: MonthRecap? { months.last }

    /// The figure the recap leads with: the strength score, or workouts.
    var heroValue: Int { score ?? workouts }
    var heroLabel: String { score == nil ? "Workouts" : "Strength score" }
    var heroLine: String {
        let change = score == nil ? workoutsChange : (scoreChange ?? 0)
        if change == 0 { return "Same as \(previous)" }
        return change > 0 ? "Up \(change) from \(previous)" : "Down \(abs(change)) from \(previous)"
    }

    var bodyweightText: String { bodyweight.map { String(format: "%.1f", $0) } ?? "–" }

    @MainActor private static func fromLog(now: Date = .now) -> [MonthRecap] {
        let cal = TrainingLog.calendar
        guard let thisMonth = cal.dateInterval(of: .month, for: now)?.start else { return [] }
        let logs = TrainingLog.logs.filter { $0.date < thisMonth }
        let sets = LiftHistory.all
        let starts = Set(logs.compactMap { cal.dateInterval(of: .month, for: $0.date)?.start }).sorted()
        let nameFormat = Date.FormatStyle().month(.wide)

        func range(_ start: Date) -> Range<Date> {
            start..<(cal.date(byAdding: .month, value: 1, to: start) ?? start)
        }

        return starts.map { start -> MonthRecap in
            let r = range(start)
            let before = cal.date(byAdding: .month, value: -1, to: start) ?? start
            let prior = range(before)
            let mine = logs.filter { r.contains($0.date) }
            let previous = logs.filter { prior.contains($0.date) }
            let volume = mine.reduce(0) { $0 + $1.volume }
            let priorVolume = previous.reduce(0) { $0 + $1.volume }
            let records = mine.reduce(0) { $0 + $1.records.count }
            let priorRecords = previous.reduce(0) { $0 + $1.records.count }
            let top = sets.filter { r.contains($0.date) }
                .max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }

            // Volume a week through the month, scaled so the biggest week is 55.
            var weeks: [Double] = []
            var day = start
            while day < r.upperBound {
                let end = min(r.upperBound, cal.date(byAdding: .day, value: 7, to: day) ?? r.upperBound)
                weeks.append(Double(mine.filter { $0.date >= day && $0.date < end }.reduce(0) { $0 + $1.volume }))
                day = end
            }
            let peak = weeks.max() ?? 0
            let bars = weeks.map { peak > 0 ? $0 / peak * 55 : 0 }

            return MonthRecap(name: start.formatted(nameFormat), previous: before.formatted(nameFormat),
                              score: nil, scoreChange: nil,
                              workouts: mine.count, workoutsChange: mine.count - previous.count,
                              volume: Int((Double(volume) / 1000).rounded()),
                              volumeChange: priorVolume > 0 ? Int((Double(volume - priorVolume) / Double(priorVolume) * 100).rounded()) : 0,
                              bodyweight: nil, bodyweightChange: nil,
                              records: records, recordsChange: records - priorRecords,
                              best: top.map { "\($0.lift) \($0.weight) × \($0.reps)" } ?? "No sets logged",
                              volumeBars: bars, bodyweightTrend: [])
        }
    }

    static let demo: [MonthRecap] = [
        MonthRecap(name: "September", previous: "August", score: 368, scoreChange: 9, workouts: 13, workoutsChange: 1,
                   volume: 151, volumeChange: 4, bodyweight: 186.4, bodyweightChange: -0.6, records: 2, recordsChange: -1,
                   best: "Squat 285 × 5", volumeBars: [30, 34, 33, 38, 36, 41, 40, 44],
                   bodyweightTrend: [187.2, 187, 186.9, 186.7, 186.8, 186.6, 186.5, 186.4]),
        MonthRecap(name: "October", previous: "September", score: 394, scoreChange: 26, workouts: 14, workoutsChange: 1,
                   volume: 166, volumeChange: 10, bodyweight: 185.6, bodyweightChange: -0.8, records: 3, recordsChange: 1,
                   best: "Deadlift 365 × 3", volumeBars: [36, 40, 39, 43, 42, 46, 45, 48],
                   bodyweightTrend: [186.4, 186.2, 186.2, 186, 185.9, 185.8, 185.7, 185.6]),
        MonthRecap(name: "November", previous: "October", score: 412, scoreChange: 18, workouts: 16, workoutsChange: 2,
                   volume: 182, volumeChange: 10, bodyweight: 184.4, bodyweightChange: -1.2, records: 5, recordsChange: 2,
                   best: "Bench 230 × 5", volumeBars: [40, 44, 43, 47, 49, 48, 52, 55],
                   bodyweightTrend: [185.6, 185.4, 185.3, 185, 184.9, 184.7, 184.6, 184.4]),
    ]
}

/// Profile's monthly recap: a strength score and four cards, each against
/// your own month before. The arrows in the glass pill step through the
/// months, and every number rolls to the month you land on.
struct MonthlyRecapView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case overview = "Overview", body = "Body", strength = "Strength"
        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = max(0, MonthRecap.months.count - 1)
    /// +1 when stepping to a later month, −1 to an earlier one, so the
    /// name slides the way you went.
    @State private var direction = 1
    @State private var pane: Pane = .overview
    @State private var shown = Motion.uiTesting

    private let months = MonthRecap.months
    private var month: MonthRecap { months[min(index, months.count - 1)] }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        if months.isEmpty {
            // Profile hides the card until a month is finished; this only
            // shows if the screen is reached some other way.
            VStack(spacing: Space.g3) {
                Text("No finished month yet").tTitle()
                Text("Your first recap comes at the end of a month you trained in.").tSub()
                    .multilineTextAlignment(.center)
            }
            .padding(Space.g5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Sprint.bg)
            .accessibilityIdentifier("monthlyRecapView")
        } else {
            recap
        }
    }

    private var recap: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g3)
            ScrollView {
                VStack(spacing: Space.g4) {
                    score
                    RecapPaneBar(selection: $pane)
                    Group {
                        switch pane {
                        case .overview: grid
                        case .body: placeholder("Waist, body fat and photos by month are on the way. Body weight is on Overview for now.")
                        case .strength: placeholder("Each lift's best by month is on the way. Records are on Overview for now.")
                        }
                    }
                    .transition(.opacity)
                    Text("Compared with your own last month, never with other people.")
                        .tSub()
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, Space.g4)
                        .accessibilityIdentifier("recapNote")
                }
                .sprintScreen()
                .padding(.bottom, Space.g8)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Sprint.bg)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: index)
        // A container of its own, so the screen's identifier doesn't
        // replace its children's (recapBack, recapMonth, recapShare).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyRecapView")
        .task {
            guard !shown else { return }
            try? await Task.sleep(for: .milliseconds(80))
            shown = true
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 0) {
            IconButton(systemName: "chevron.left", label: "Back") { dismiss() }
                .accessibilityIdentifier("recapBack")
            // A clear gap on each side, so the back arrow never reads as
            // part of the month pill.
            Spacer(minLength: Space.g4)
            HStack(spacing: 0) {
                monthArrow(-1)
                ZStack {
                    Text(month.name)
                        .font(.display(19, .black))
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .id(index)
                        .transition(nameTransition)
                }
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(month.name)
                .accessibilityIdentifier("recapMonth")
                monthArrow(1)
            }
            .padding(.horizontal, Space.g1)
            .frame(width: 196, height: 44)
            .glassEffect(.regular, in: .capsule)
            Spacer(minLength: Space.g4)
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Sprint.s2, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share \(month.name)")
            .accessibilityIdentifier("recapShare")
        }
    }

    private func monthArrow(_ step: Int) -> some View {
        let target = index + step
        let enabled = months.indices.contains(target)
        return Button {
            guard enabled else { return }
            direction = step
            withAnimation(still ? nil : .spring(duration: 0.34, bounce: 0.1)) { index = target }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.25)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Last month" : "Next month")
        .accessibilityIdentifier(step < 0 ? "recapMonthPrev" : "recapMonthNext")
    }

    /// The name slides in from the side you're heading to. Reduce Motion fades.
    private var nameTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.push(from: direction > 0 ? .trailing : .leading)
    }

    private var shareText: String {
        let score = month.score.map { "strength score \($0), " } ?? ""
        return "My \(month.name) on Bruut: \(score)\(month.workouts) workouts, \(month.volume)k lb moved, \(month.records) records."
    }

    // MARK: Score

    private var score: some View {
        VStack(spacing: 2) {
            Text(month.heroLabel).font(.subheadline.weight(.medium)).foregroundStyle(Sprint.muted)
            RollNumber("\(month.heroValue)", from: RollNumber.zeroed("\(month.heroValue)"), delay: .milliseconds(120),
                       font: .display(78, .black), tick: { Feel.rollTick() })
                .background {
                    Ellipse()
                        .fill(Sprint.coral.opacity(0.22))
                        .frame(width: 190, height: 110)
                        .blur(radius: 34)
                        .allowsHitTesting(false)
                }
            Text(month.heroLine)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Sprint.coral)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.g2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(month.heroLabel) \(month.heroValue). \(month.heroLine)")
        .accessibilityIdentifier("recapScore")
    }

    // MARK: Cards

    private var grid: some View {
        VStack(spacing: Space.g3) {
            StatCardRow {
                StatCard(icon: .equipment(.dumbbell), label: "Workouts", value: "\(month.workouts)",
                         change: ChangePill.signed(month.workoutsChange), changeGood: month.workoutsChange >= 0,
                         minHeight: 132, rollDelay: .milliseconds(160)) {
                    WorkoutDots(count: month.workouts, lit: shown)
                }
                .staggerIn(0, shown)
                .accessibilityIdentifier("recapWorkouts")
            } trailing: {
                StatCard(icon: .equipment(.plate), label: "Volume", value: "\(month.volume)", unit: "k lb",
                         change: ChangePill.signed(month.volumeChange, "%"), changeGood: month.volumeChange >= 0,
                         minHeight: 132, rollDelay: .milliseconds(230)) {
                    VolumeBars(values: month.volumeBars, grown: shown)
                }
                .staggerIn(1, shown)
                .accessibilityIdentifier("recapVolume")
            }
            StatCardRow {
                // Body weight going down counts as good here: the demo goal is a cut.
                StatCard(icon: .equipment(.bodyweight), label: "Bodyweight", value: month.bodyweightText,
                         unit: month.bodyweight == nil ? nil : "lb",
                         change: month.bodyweightChange.map { ChangePill.signed($0) }, changeGood: (month.bodyweightChange ?? 0) <= 0,
                         minHeight: 124, rollDelay: .milliseconds(300)) {
                    if month.bodyweightTrend.count > 1 {
                        WeightSpark(values: month.bodyweightTrend, drawn: shown)
                            .id(index)
                            .transition(.opacity)
                    } else {
                        Text("Not kept by month yet")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Sprint.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .staggerIn(2, shown)
                .accessibilityIdentifier("recapBodyweight")
            } trailing: {
                StatCard(icon: .record, label: "Records", value: "\(month.records)",
                         change: ChangePill.signed(month.recordsChange), changeGood: month.recordsChange >= 0,
                         gold: true, minHeight: 124, rollDelay: .milliseconds(370)) {
                    Text(month.best)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.opacity)
                }
                .staggerIn(3, shown)
                .accessibilityIdentifier("recapRecords")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapGrid")
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .tSub()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

/// Twenty dots, one per workout, lit coral in order.
private struct WorkoutDots: View {
    let count: Int
    let lit: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { col in
                        let k = row * 5 + col
                        let on = lit && k < count
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(on ? Sprint.coral : Sprint.s3)
                            .frame(width: 9, height: 9)
                            .animation(animation(k), value: on)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func animation(_ k: Int) -> Animation? {
        if Motion.uiTesting || reduceMotion { return nil }
        return .easeOut(duration: 0.3).delay(Double(k) * 0.018)
    }
}

/// Eight weeks of volume as bars that grow up from the bottom. The last
/// one is the latest, in full coral with a soft glow.
private struct VolumeBars: View {
    let values: [Double]
    let grown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(values.enumerated()), id: \.offset) { k, v in
                let last = k == values.count - 1
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(last ? Sprint.coral : Sprint.coral.opacity(0.35) as Color)
                    .frame(height: grown ? max(3, CGFloat(v / 60) * 30) : 3)
                    .frame(maxWidth: .infinity)
                    .shadow(color: last ? Sprint.coral.opacity(0.5) as Color : Color.clear, radius: 5)
                    .animation(animation(k), value: grown)
                    .animation(animation(k), value: v)
            }
        }
        .frame(height: 30, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func animation(_ k: Int) -> Animation? {
        if Motion.uiTesting || reduceMotion { return nil }
        return .spring(duration: 0.5, bounce: 0.1).delay(Double(k) * 0.03)
    }
}

/// Body weight through the month: a coral line that draws on, ending in a dot.
private struct WeightSpark: View {
    let values: [Double]
    let drawn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            SparkLine(values: values)
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Sprint.coral, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            SparkEnd(values: values).fill(Color.white)
                .opacity(drawn ? 1 : 0)
            SparkEnd(values: values).stroke(Sprint.coral, lineWidth: 2)
                .opacity(drawn ? 1 : 0)
        }
        .frame(height: 34)
        .animation(Motion.uiTesting || reduceMotion ? nil : .easeOut(duration: 0.7).delay(0.3), value: drawn)
        .accessibilityHidden(true)
    }
}

nonisolated private struct SparkLine: Shape {
    let values: [Double]

    static func point(_ i: Int, _ values: [Double], in rect: CGRect) -> CGPoint {
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let span = max(hi - lo, 0.0001)
        let x = rect.minX + rect.width * CGFloat(i) / CGFloat(max(1, values.count - 1))
        let y = rect.minY + 4 + (rect.height - 8) * CGFloat(1 - (values[i] - lo) / span)
        return CGPoint(x: x, y: y)
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count > 1 else { return p }
        for i in values.indices {
            let pt = Self.point(i, values, in: rect)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

nonisolated private struct SparkEnd: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        let pt = SparkLine.point(values.count - 1, values, in: rect)
        return Path(ellipseIn: CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6))
    }
}

/// Overview, Body and Strength as one solid track with a sliding coral
/// pill, the same bar Health uses. A selection tick plays on each change.
private struct RecapPaneBar: View {
    @Binding var selection: MonthlyRecapView.Pane
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MonthlyRecapView.Pane.allCases) { p in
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
                .accessibilityIdentifier("recapPane-\(p.rawValue)")
            }
        }
        .padding(4)
        .background(Sprint.s1, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapPane")
    }
}
