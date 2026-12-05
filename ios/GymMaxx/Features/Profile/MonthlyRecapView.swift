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
    /// Pounds moved each week of the month, and each week's first day ("Nov 2").
    var weekVolumes: [Int] = []
    var weekLabels: [String] = []
    /// Sets logged in the month; nil when unknown.
    var sets: Int? = nil
    /// The weeks that count for the month (the ones with most of their
    /// days in it) and how many of them met the weekly target; nil when
    /// not worked out.
    var weeksInMonth: Int? = nil
    var weeksOnTarget: Int? = nil

    /// The weeks' bars: real pounds when known, else the scaled bars.
    var weekBars: [Double] { weekVolumes.isEmpty ? volumeBars : weekVolumes.map { Double($0) } }

    /// Finished months with at least one workout, oldest first. Empty until
    /// a whole month is behind you, and Profile hides the recap until then.
    /// The screenshot walk reads the demo log (`DemoLog`), the same one the
    /// calendar reads, so the two agree.
    @MainActor static var months: [MonthRecap] { fromLog() }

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
        let sets = PlateWall.currentSets(now: now)
        let plates = PlateWall.current(now: now)
        let target = TrainingLog.target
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

            // Volume a week through the month, a bar per calendar week with
            // most of its days in the month, labelled by its first day ("Nov
            // 2"). The odd days at either end join the week beside them, so
            // the bars add up to the month.
            let spans = Self.weeks(of: r, calendar: cal)
            var weeks: [Double] = spans.map { w in
                Double(mine.filter { $0.date >= w.lowerBound && $0.date < w.upperBound }.reduce(0) { $0 + $1.volume })
            }
            if let first = spans.first, let last = spans.last, !weeks.isEmpty {
                let before = mine.filter { $0.date < first.lowerBound }.reduce(0) { $0 + $1.volume }
                let after = mine.filter { $0.date >= last.upperBound }.reduce(0) { $0 + $1.volume }
                weeks[0] += Double(before)
                weeks[weeks.count - 1] += Double(after)
            }
            let labels = spans.map { $0.lowerBound.formatted(.dateTime.month(.abbreviated).day()) }
            // Those weeks against the weekly target, counted by days trained
            // (the whole week, as the streak counts it).
            let hit = spans.filter { w in
                let days = Set(TrainingLog.logs.filter { $0.date >= w.lowerBound && $0.date < w.upperBound }
                    .map { cal.startOfDay(for: $0.date) })
                return days.count >= target
            }.count
            let setCount = sets.filter { r.contains($0.date) }.count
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
                              year: start.formatted(.dateTime.year()), hours: hours, recordList: list,
                              weekVolumes: weeks.map { Int($0) }, weekLabels: labels,
                              sets: setCount > 0 ? setCount : nil,
                              weeksInMonth: spans.isEmpty ? nil : spans.count, weeksOnTarget: spans.isEmpty ? nil : hit)
        }
    }

    /// The calendar weeks with at least four of their days in `month`,
    /// each as its own range.
    nonisolated static func weeks(of month: Range<Date>, calendar cal: Calendar) -> [Range<Date>] {
        var out: [Range<Date>] = []
        guard var start = cal.dateInterval(of: .weekOfYear, for: month.lowerBound)?.start else { return [] }
        while start < month.upperBound, out.count < 7 {
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? month.upperBound
            let inside = (0..<7).filter { i in
                guard let d = cal.date(byAdding: .day, value: i, to: start) else { return false }
                return month.contains(d)
            }.count
            if inside >= 4 { out.append(start..<end) }
            start = end
        }
        return out
    }

    static let demo: [MonthRecap] = [
        MonthRecap(name: "September", previous: "August", score: 368, scoreChange: 9, workouts: 13, workoutsChange: 1,
                   volume: 151, volumeChange: 4, bodyweight: 186.4, bodyweightChange: -0.6, records: 2, recordsChange: -1,
                   best: "Squat 285 × 5", volumeBars: [30, 34, 33, 38, 36, 41, 40, 44],
                   bodyweightTrend: [187.2, 187, 186.9, 186.7, 186.8, 186.6, 186.5, 186.4],
                   year: "2026", hours: 11.3,
                   recordList: [MonthRecord(lift: "Back Squat", set: "285 × 5", day: "Sep 24"),
                                MonthRecord(lift: "Bench Press", set: "215 × 5", day: "Sep 10")],
                   weekVolumes: [34_000, 37_000, 39_000, 41_000], weekLabels: ["Sep 1", "Sep 8", "Sep 15", "Sep 22"], sets: 288),
        MonthRecap(name: "October", previous: "September", score: 394, scoreChange: 26, workouts: 14, workoutsChange: 1,
                   volume: 166, volumeChange: 10, bodyweight: 185.6, bodyweightChange: -0.8, records: 3, recordsChange: 1,
                   best: "Deadlift 365 × 3", volumeBars: [36, 40, 39, 43, 42, 46, 45, 48],
                   bodyweightTrend: [186.4, 186.2, 186.2, 186, 185.9, 185.8, 185.7, 185.6],
                   year: "2026", hours: 12.2,
                   recordList: [MonthRecord(lift: "Deadlift", set: "365 × 3", day: "Oct 29"),
                                MonthRecord(lift: "Back Squat", set: "290 × 5", day: "Oct 15"),
                                MonthRecord(lift: "Bench Press", set: "225 × 5", day: "Oct 8")],
                   weekVolumes: [38_000, 41_000, 42_000, 45_000], weekLabels: ["Oct 6", "Oct 13", "Oct 20", "Oct 27"], sets: 321),
        MonthRecap(name: "November", previous: "October", score: 412, scoreChange: 18, workouts: 16, workoutsChange: 2,
                   volume: 182, volumeChange: 10, bodyweight: 184.4, bodyweightChange: -1.2, records: 5, recordsChange: 2,
                   best: "Bench 230 × 5", volumeBars: [40, 44, 43, 47, 49, 48, 52, 55],
                   bodyweightTrend: [185.6, 185.4, 185.3, 185, 184.9, 184.7, 184.6, 184.4],
                   year: "2026", hours: 14.1,
                   recordList: [MonthRecord(lift: "Bench Press", set: "230 × 5", day: "Nov 26"),
                                MonthRecord(lift: "Back Squat", set: "295 × 5", day: "Nov 21"),
                                MonthRecord(lift: "Deadlift", set: "375 × 3", day: "Nov 17"),
                                MonthRecord(lift: "Incline DB Press", set: "70 × 9", day: "Nov 12"),
                                MonthRecord(lift: "Overhead Press", set: "140 × 5", day: "Nov 5")],
                   weekVolumes: [41_000, 44_000, 46_000, 51_000], weekLabels: ["Nov 2", "Nov 9", "Nov 16", "Nov 23"], sets: 356),
    ]
}

/// The monthly recap (design/bruut-ahead/DESIGN.md, "Monthly recap"): on
/// black, the month in caps with ‹ › (the next month greyed until it's
/// over), the hero (workouts against your own month before), one sentence,
/// the month's totals, volume by week and its records in gold. Overview,
/// Body and Strength are a switch further down. Share is the header's
/// circle, so there is no white button on the page.
struct MonthlyRecapView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case overview = "Overview", body = "Body", strength = "Strength"
        var id: Self { self }
    }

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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Monthly recap") {
                    if !months.isEmpty {
                        ShareLink(item: shareText) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.white)
                                .frame(width: 40, height: 40)
                                .background(Sprint.s2, in: .circle)
                                .contentShape(MinHitShape())
                        }
                        .accessibilityLabel("Share \(month.name)")
                        .accessibilityIdentifier("recapShare")
                    }
                }
                .padding(.bottom, Space.g4)
                if months.isEmpty {
                    EmptyState(systemImage: "calendar",
                               title: "No finished month yet",
                               message: "Your first recap comes at the end of a month you trained in.")
                        .padding(.top, Space.g6)
                } else {
                    recap
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyRecapView")
        .task {
            guard !shown else { return }
            try? await Task.sleep(for: .milliseconds(80))
            shown = true
        }
    }

    @ViewBuilder private var recap: some View {
        monthRow
            .padding(.bottom, Space.g2)
        BigCount(number: "\(month.workouts)", noun: month.workouts == 1 ? "workout" : "workouts",
                 state: changeWord, stateColor: month.workoutsChange > 0 ? Sprint.green : Sprint.muted,
                 up: month.workoutsChange > 0)
            .accessibilityIdentifier("recapWorkouts")
            .padding(.bottom, Space.g4)
        MathLine(text: sentence, size: .body.weight(.semibold))
            .padding(.bottom, Space.g3)
        StatsRow(stats: totals)
            .padding(.bottom, Space.g6)
        switch pane {
        case .overview:
            volume.padding(.bottom, Space.g6)
            records.padding(.bottom, Space.g6)
        case .body:
            BodyweightBoard(month: month, drawn: shown, index: index)
                .accessibilityIdentifier("recapBodyweight")
                .padding(.bottom, Space.g4)
        case .strength:
            strength.padding(.bottom, Space.g4)
        }
        SegmentedTrack(options: Pane.allCases, selected: pane, title: { $0.rawValue },
                       identifier: { "recapPane-\($0.rawValue)" }, label: "Recap") { p in
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) { pane = p }
        }
        .accessibilityIdentifier("recapPane")
        Text("Compared with your own last month, never with other people.")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.faint)
            .padding(.top, Space.g4)
            .accessibilityIdentifier("recapNote")
    }

    // MARK: Month

    private var monthRow: some View {
        HStack {
            ZStack(alignment: .leading) {
                Caps(text: month.year.isEmpty ? month.name : "\(month.name) \(month.year)")
                    .id(index)
                    .transition(nameTransition)
            }
            .clipped()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("recapMonth")
            Spacer()
            HStack(spacing: 8) {
                RoundArrow(forward: false, side: 32, enabled: index > 0, label: "Last month") { move(-1) }
                    .accessibilityIdentifier("recapMonthPrev")
                RoundArrow(forward: true, side: 32, enabled: index < months.count - 1, label: "Next month") { move(1) }
                    .accessibilityIdentifier("recapMonthNext")
            }
        }
    }

    private func move(_ step: Int) {
        let target = index + step
        guard months.indices.contains(target) else { return }
        direction = step
        withAnimation(still ? nil : Motion.glide) { index = target }
    }

    /// The name slides in from the side you're heading to. Reduce Motion fades.
    private var nameTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.push(from: direction > 0 ? .trailing : .leading)
    }

    // MARK: Words

    /// "1 on October", "Same as October", "2 fewer than October".
    private var changeWord: String {
        let c = month.workoutsChange
        if c > 0 { return "\(c) on \(month.previous)" }
        if c < 0 { return "\(-c) fewer than \(month.previous)" }
        return "Same as \(month.previous)"
    }

    /// "Every week on target, and **4 records**." (records gold), or "3 of
    /// 4 weeks on target"; the month's best lift when the weeks aren't known.
    private var sentence: Text {
        let lead: Text
        if let n = month.weeksInMonth, let hit = month.weeksOnTarget {
            lead = hit >= n ? Text("Every week on target") : Text("\(hit) of \(n) weeks on target")
        } else {
            lead = Text("Best lift: \(month.best)")
        }
        guard month.records > 0 else { return Text("\(lead). No new records this month.") }
        let gold = Text("\(month.records) \(month.records == 1 ? "record" : "records")").foregroundStyle(Sprint.gold)
        return Text("\(lead), and \(gold).")
    }

    /// "14h 10m · 182k lb · 356 sets".
    private var totals: [AheadStat] {
        var out: [AheadStat] = []
        if let h = month.hours {
            let minutes = Int((h * 60).rounded())
            out.append(AheadStat(value: "\(minutes / 60)h \(minutes % 60)m", word: ""))
        }
        out.append(AheadStat(value: "\(month.volume)k", word: "lb"))
        if let sets = month.sets { out.append(AheadStat(value: "\(sets)", word: sets == 1 ? "set" : "sets")) }
        return out
    }

    // MARK: Volume

    private var volume: some View {
        let values = month.weekBars
        let labels = month.weekLabels
        let peak = max(values.max() ?? 1, 1)
        let up = month.volumeChange
        return VStack(alignment: .leading, spacing: Space.g3) {
            ProgressCaps(text: "Volume by week",
                         trailing: up == 0 ? nil : (up > 0 ? "▲ \(up)% on \(month.previous)" : "\(-up)% under \(month.previous)"),
                         trailingColor: up > 0 ? Sprint.green : Sprint.muted)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    let last = i == values.count - 1
                    VStack(spacing: 6) {
                        if !month.weekVolumes.isEmpty {
                            Text("\(Int((v / 1000).rounded()))k")
                                .wide(.micro)
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(last ? Color.white : Color.white.opacity(0.42))
                            .frame(width: 44, height: shown ? max(10, CGFloat(v / peak) * 72) : 10)
                            .animation(still ? nil : Motion.settle.delay(Double(i) * 0.04), value: shown)
                        Text(i < labels.count ? labels[i] : " ")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume by week. \(month.volume) thousand pounds in \(month.name).")
        .accessibilityIdentifier("recapVolume")
    }

    // MARK: Records

    @ViewBuilder private var records: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            ProgressCaps(text: "Records")
            if month.recordList.isEmpty {
                Text(month.records == 0 ? "No new records in \(month.name)." : "\(countLabel(month.records, "record")) in \(month.name).")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Sprint.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(month.recordList.enumerated()), id: \.offset) { _, r in
                        HStack(spacing: Space.g3) {
                            PlateMark(size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.lift).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white).lineLimit(1)
                                if !r.day.isEmpty {
                                    Text(r.day).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                                }
                            }
                            Spacer(minLength: Space.g2)
                            Text(r.set).wide(.row).foregroundStyle(Sprint.gold).lineLimit(1).fixedSize()
                        }
                        .frame(minHeight: 46)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(r.lift), \(r.set)\(r.day.isEmpty ? "" : ", \(r.day)"), a record")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recapRecords")
    }

    private var strength: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            ProgressCaps(text: "Best lift", trailing: month.name)
            Text(month.best)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.white)
            Text("Each lift's best by month is on the way. Records are on Overview for now.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recapStrength")
    }

    // MARK: Share

    private var shareText: String {
        let score = month.score.map { "strength score \($0), " } ?? ""
        return "My \(month.name) on Bruut: \(score)\(month.workouts) workouts, \(month.volume)k lb moved, \(month.records) records."
    }
}


// MARK: - Boards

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
