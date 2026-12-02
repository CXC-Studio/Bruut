import SwiftUI

/// One record in a month's recap: the lift, the set and the day.
nonisolated struct MonthRecord: Hashable, Sendable {
    let lift: String
    /// "235 × 5", as the plate is engraved.
    let set: String
    /// "Nov 14"; empty when the day isn't known.
    let day: String
}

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
    /// "2026", for the board's tag.
    var year: String = ""
    /// Hours trained, from the workouts that saved a finish time; nil when
    /// none did (logs saved before 3 Dec 2026).
    var hours: Double? = nil
    /// The month's records, newest first.
    var recordList: [MonthRecord] = []

    /// Finished months with at least one workout, oldest first. Empty until
    /// a whole month is behind you, and Profile hides the recap until then.
    @MainActor static var months: [MonthRecap] { Motion.uiTesting ? demo : fromLog() }

    @MainActor static var latest: MonthRecap? { months.last }

    /// The figure the recap leads with: the strength score, or workouts.
    var heroValue: Int { score ?? workouts }
    var heroLabel: String { score == nil ? "Workouts" : "Strength score" }
    /// The hero's change on the month before.
    var heroChange: Int { score == nil ? workoutsChange : (scoreChange ?? 0) }
    var heroLine: String {
        let change = heroChange
        if change == 0 { return "Same as \(previous)" }
        return change > 0 ? "Up \(change) from \(previous)" : "Down \(abs(change)) from \(previous)"
    }

    var bodyweightText: String { bodyweight.map { String(format: "%.1f", $0) } ?? "–" }

    @MainActor private static func fromLog(now: Date = .now) -> [MonthRecap] {
        let cal = TrainingLog.calendar
        guard let thisMonth = cal.dateInterval(of: .month, for: now)?.start else { return [] }
        let logs = TrainingLog.logs.filter { $0.date < thisMonth }
        let sets = LiftHistory.all
        let plates = PlateWall.current(now: now)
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

            // Time only from workouts that saved when they finished.
            let timed = mine.compactMap { log -> TimeInterval? in
                guard let end = log.finished, end > log.date else { return nil }
                return end.timeIntervalSince(log.date)
            }
            let hours: Double? = timed.isEmpty ? nil : timed.reduce(0, +) / 3600

            let list = plates.filter { r.contains($0.date) }
                .map { MonthRecord(lift: $0.lift, set: $0.setText, day: PlateWall.dayText($0.date)) }

            return MonthRecap(name: start.formatted(nameFormat), previous: before.formatted(nameFormat),
                              score: nil, scoreChange: nil,
                              workouts: mine.count, workoutsChange: mine.count - previous.count,
                              volume: Int((Double(volume) / 1000).rounded()),
                              volumeChange: priorVolume > 0 ? Int((Double(volume - priorVolume) / Double(priorVolume) * 100).rounded()) : 0,
                              bodyweight: nil, bodyweightChange: nil,
                              records: records, recordsChange: records - priorRecords,
                              best: top.map { "\($0.lift) \($0.weight) × \($0.reps)" } ?? "No sets logged",
                              volumeBars: bars, bodyweightTrend: [],
                              year: start.formatted(.dateTime.year()), hours: hours, recordList: list)
        }
    }

    static let demo: [MonthRecap] = [
        MonthRecap(name: "September", previous: "August", score: 368, scoreChange: 9, workouts: 13, workoutsChange: 1,
                   volume: 151, volumeChange: 4, bodyweight: 186.4, bodyweightChange: -0.6, records: 2, recordsChange: -1,
                   best: "Squat 285 × 5", volumeBars: [30, 34, 33, 38, 36, 41, 40, 44],
                   bodyweightTrend: [187.2, 187, 186.9, 186.7, 186.8, 186.6, 186.5, 186.4],
                   year: "2026", hours: 11.3,
                   recordList: [MonthRecord(lift: "Back Squat", set: "285 × 5", day: "Sep 24"),
                                MonthRecord(lift: "Bench Press", set: "215 × 5", day: "Sep 10")]),
        MonthRecap(name: "October", previous: "September", score: 394, scoreChange: 26, workouts: 14, workoutsChange: 1,
                   volume: 166, volumeChange: 10, bodyweight: 185.6, bodyweightChange: -0.8, records: 3, recordsChange: 1,
                   best: "Deadlift 365 × 3", volumeBars: [36, 40, 39, 43, 42, 46, 45, 48],
                   bodyweightTrend: [186.4, 186.2, 186.2, 186, 185.9, 185.8, 185.7, 185.6],
                   year: "2026", hours: 12.2,
                   recordList: [MonthRecord(lift: "Deadlift", set: "365 × 3", day: "Oct 29"),
                                MonthRecord(lift: "Back Squat", set: "290 × 5", day: "Oct 15"),
                                MonthRecord(lift: "Bench Press", set: "225 × 5", day: "Oct 8")]),
        MonthRecap(name: "November", previous: "October", score: 412, scoreChange: 18, workouts: 16, workoutsChange: 2,
                   volume: 182, volumeChange: 10, bodyweight: 184.4, bodyweightChange: -1.2, records: 5, recordsChange: 2,
                   best: "Bench 230 × 5", volumeBars: [40, 44, 43, 47, 49, 48, 52, 55],
                   bodyweightTrend: [185.6, 185.4, 185.3, 185, 184.9, 184.7, 184.6, 184.4],
                   year: "2026", hours: 14.1,
                   recordList: [MonthRecord(lift: "Bench Press", set: "230 × 5", day: "Nov 26"),
                                MonthRecord(lift: "Back Squat", set: "295 × 5", day: "Nov 21"),
                                MonthRecord(lift: "Deadlift", set: "375 × 3", day: "Nov 17"),
                                MonthRecord(lift: "Incline DB Press", set: "70 × 9", day: "Nov 12"),
                                MonthRecord(lift: "Overhead Press", set: "140 × 5", day: "Nov 5")]),
    ]
}

/// Profile's monthly recap: the month's hero board (workouts, or the
/// strength score once there is one, against your own month before), the
/// volume by week and the month's records, as boards on black. ‹ › in the
/// hero board's header step through the months; Overview, Body and
/// Strength are page tabs pinned under the bar. "Share recap" is the one
/// action.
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
        Group {
            if months.isEmpty {
                // Profile hides the card until a month is finished; this only
                // shows if the screen is reached some other way.
                EmptyState(systemImage: "calendar",
                           title: "No finished month yet",
                           message: "Your first recap comes at the end of a month you trained in.")
                    .padding(Space.g5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .bruutBackground()
                    .accessibilityIdentifier("monthlyRecapView")
            } else {
                recap
            }
        }
        .navigationTitle(months.isEmpty ? "Monthly recap" : month.name)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        // Its own back button, so keep the edge swipe back too.
        .keepsSwipeBack()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("recapBack")
            }
        }
    }

    private var recap: some View {
        VStack(spacing: 0) {
            PageTabs(options: Pane.allCases, selected: pane, title: { $0.rawValue },
                     identifier: { "recapPane-\($0.rawValue)" }) { p in
                Feel.selection()
                Motion.perform(Motion.snap, reduceMotion: reduceMotion) { pane = p }
            }
            .accessibilityIdentifier("recapPane")
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    switch pane {
                    case .overview: overview
                    case .body: bodyPane
                    case .strength: strengthPane
                    }
                    Text("Compared with your own last month, never with other people.")
                        .tSub()
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, Space.g4)
                        .padding(.top, Space.g2)
                        .accessibilityIdentifier("recapNote")
                }
                .sprintScreen()
                .padding(.top, Space.g3)
                .padding(.bottom, Space.g8)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .bruutBackground()
        .safeAreaInset(edge: .bottom) { shareButton }
        // A container of its own, so the screen's identifier doesn't
        // replace its children's (recapMonth, recapShare, the panes).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyRecapView")
        .task {
            guard !shown else { return }
            try? await Task.sleep(for: .milliseconds(80))
            shown = true
        }
    }

    // MARK: Panes

    @ViewBuilder private var overview: some View {
        heroBoard
        VolumeBoard(month: month, grown: shown)
            .accessibilityIdentifier("recapVolume")
        RecordsBoard(month: month)
            .accessibilityIdentifier("recapRecords")
    }

    private var bodyPane: some View {
        BodyweightBoard(month: month, drawn: shown, index: index)
            .accessibilityIdentifier("recapBodyweight")
    }

    private var strengthPane: some View {
        Board("Best lift") {
            Text(month.name).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                Text(month.best)
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.opacity)
                Text("Each lift's best by month is on the way. Records are on Overview for now.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recapStrength")
    }

    // MARK: Hero board

    /// The month's tag with ‹ › on the right, the hero number with its
    /// change on the month before, and the month's other totals beside it.
    private var heroBoard: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                monthTag
            } trailing: {
                HStack(spacing: Space.g1) {
                    monthArrow(-1)
                    monthArrow(1)
                }
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    HeroNumber(value: "\(month.heroValue)", unit: month.heroLabel.lowercased(),
                               change: month.heroChange == 0 ? nil : "\(abs(month.heroChange)) from \(month.previous)",
                               changeIsUp: month.heroChange > 0)
                        .accessibilityIdentifier("recapWorkouts")
                    if month.heroChange == 0 {
                        Text(month.heroLine).tSub()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(month.heroLabel) \(month.heroValue). \(month.heroLine)")
                .accessibilityIdentifier("recapScore")
                stats
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, 14)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapGrid")
    }

    private var monthTag: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 5) {
                Text(month.name).boardTag()
                if !month.year.isEmpty {
                    Text(month.year).boardTag().foregroundStyle(Sprint.muted)
                }
            }
            .id(index)
            .transition(nameTransition)
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(month.year.isEmpty ? month.name : "\(month.name) \(month.year)")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("recapMonth")
    }

    /// Volume, time and records as icon stats in a row; records in gold.
    private var stats: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.g4) { statItems }
            VStack(alignment: .leading, spacing: Space.g2) { statItems }
        }
    }

    @ViewBuilder private var statItems: some View {
        IconStat(mark: .symbol("chart.bar.fill"), value: "\(month.volume)k", label: "lb", size: 20)
        if let hours = month.hours {
            IconStat(mark: .symbol("clock"), value: hoursText(hours), label: "trained", size: 20)
        }
        IconStat(mark: .plate, value: "\(month.records)", label: month.records == 1 ? "record" : "records",
                 gold: month.records > 0, size: 20)
    }

    private func hoursText(_ h: Double) -> String {
        h < 10 ? String(format: "%.1f h", h) : "\(Int(h.rounded())) h"
    }

    private func monthArrow(_ step: Int) -> some View {
        let target = index + step
        let enabled = months.indices.contains(target)
        return Button {
            guard enabled else { return }
            direction = step
            Feel.selection()
            withAnimation(still ? nil : Motion.glide) { index = target }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.09), in: .circle)
                .hitArea44()
        }
        .pressFeel()
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Last month" : "Next month")
        .accessibilityIdentifier(step < 0 ? "recapMonthPrev" : "recapMonthNext")
    }

    /// The name slides in from the side you're heading to. Reduce Motion fades.
    private var nameTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.push(from: direction > 0 ? .trailing : .leading)
    }

    // MARK: Share

    private var shareText: String {
        let score = month.score.map { "strength score \($0), " } ?? ""
        return "My \(month.name) on Bruut: \(score)\(month.workouts) workouts, \(month.volume)k lb moved, \(month.records) records."
    }

    /// The screen's one action.
    private var shareButton: some View {
        ShareLink(item: shareText) {
            Label("Share recap", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.sprint(.primary, .large))
        .accessibilityLabel("Share \(month.name)")
        .accessibilityIdentifier("recapShare")
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g2)
        .background(Sprint.bg)
    }
}

// MARK: - Boards

/// The month's volume a week at a time: white bars, the latest solid.
private struct VolumeBoard: View {
    let month: MonthRecap
    let grown: Bool

    var body: some View {
        Board("Volume by week") {
            Text(month.volumeChange == 0 ? "\(month.volume)k lb"
                 : "\(month.volumeChange > 0 ? "+" : "−")\(abs(month.volumeChange))%")
                .boardTag(14)
                .foregroundStyle(month.volumeChange > 0 ? Sprint.done : Sprint.muted)
        } content: {
            VolumeBars(values: month.volumeBars, grown: grown)
                .padding(.horizontal, 14)
                .padding(.top, Space.g4)
                .padding(.bottom, 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let change = month.volumeChange == 0 ? "the same as \(month.previous)"
            : "\(month.volumeChange > 0 ? "up" : "down") \(abs(month.volumeChange)) percent on \(month.previous)"
        return "Volume by week. \(month.volume) thousand pounds in \(month.name), \(change)."
    }
}

/// The month's records as gold lift rows, newest first.
private struct RecordsBoard: View {
    let month: MonthRecap

    var body: some View {
        Board("Records") {
            Text("\(month.records)")
                .font(.numeralMicro)
                .foregroundStyle(month.records > 0 ? Sprint.gold : Sprint.muted)
        } content: {
            if month.recordList.isEmpty {
                Text(month.records == 0 ? "No new records in \(month.name)." : "\(countLabel(month.records, "record")) in \(month.name).")
                    .tSub()
                    .padding(14)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(month.recordList.enumerated()), id: \.offset) { i, r in
                        LiftRow(name: r.lift, glyph: LiftKit.lift(named: r.lift)?.glyph ?? .barbell,
                                scheme: r.day, weight: r.set, record: true, markSlot: true,
                                divider: i < month.recordList.count - 1,
                                spoken: "\(r.lift), \(r.set)\(r.day.isEmpty ? "" : ", \(r.day)"), a record")
                    }
                }
                .padding(.vertical, Space.g1)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// Body weight for the month, with its line, or a note that it isn't kept
/// by month yet.
private struct BodyweightBoard: View {
    let month: MonthRecap
    let drawn: Bool
    let index: Int

    var body: some View {
        Board("Bodyweight") {
            Text(month.name).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                if month.bodyweight != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        HeroNumber(value: month.bodyweightText, unit: "lb")
                        if let line = changeLine {
                            Text(line).tSub()
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if month.bodyweightTrend.count > 1 {
                        WeightSpark(values: month.bodyweightTrend, drawn: drawn)
                            .id(index)
                            .transition(.opacity)
                    }
                } else {
                    Text("Body weight, waist, body fat and photos by month are on the way.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
        }
    }

    /// "Down 1.2 lb from October". Said plainly: the screen doesn't judge
    /// which way body weight should go.
    private var changeLine: String? {
        guard let c = month.bodyweightChange else { return nil }
        if abs(c) < 0.05 { return "Same as \(month.previous)" }
        return "\(c > 0 ? "Up" : "Down") \(String(format: "%.1f", abs(c))) lb from \(month.previous)"
    }
}

// MARK: - Pieces

/// A week of volume a bar, growing up from the bottom. The latest is solid
/// white, the others white at 35%.
private struct VolumeBars: View {
    let values: [Double]
    let grown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { k, v in
                let last = k == values.count - 1
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(last ? Color.white : Color.white.opacity(0.35))
                    .frame(height: grown ? max(4, CGFloat(v / 60) * 72) : 4)
                    .frame(maxWidth: .infinity)
                    .animation(animation(k), value: grown)
                    .animation(animation(k), value: v)
            }
        }
        .frame(height: 72, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func animation(_ k: Int) -> Animation? {
        if Motion.uiTesting || reduceMotion { return nil }
        return Motion.settle.delay(Double(k) * 0.03)
    }
}

/// Body weight through the month: a white line that draws on, ending in a dot.
private struct WeightSpark: View {
    let values: [Double]
    let drawn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            SparkLine(values: values)
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            SparkEnd(values: values).fill(Color.white)
                .opacity(drawn ? 1 : 0)
        }
        .frame(height: 44)
        .animation(Motion.uiTesting || reduceMotion ? nil : Motion.reveal.delay(0.3), value: drawn)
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
