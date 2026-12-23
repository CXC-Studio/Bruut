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
    /// Pounds moved each week of the month, and each week's first day in
    /// the month ("Nov 2"), every week the month touches: they add up to the
    /// month's total. A week with fewer than four of its days in the month
    /// (`weekPartial`) is drawn faint and isn't one of the month's weeks for
    /// the target (`weeksInMonth`).
    var weekVolumes: [Int] = []
    var weekLabels: [String] = []
    var weekPartial: [Bool] = []
    /// Sets logged in the month; nil when unknown.
    var sets: Int? = nil
    /// The weeks that count for the month (the ones with most of their
    /// days in it) and how many of them met the weekly target; nil when
    /// not worked out.
    var weeksInMonth: Int? = nil
    var weeksOnTarget: Int? = nil

    /// The month's own weeks' bars (no partial edge weeks), for the hero
    /// and the Progress tile: real pounds when known, else the scaled bars.
    var weekBars: [Double] {
        guard !weekVolumes.isEmpty else { return volumeBars }
        return weekVolumes.indices.filter { !(weekPartial.indices.contains($0) && weekPartial[$0]) }
            .map { Double(weekVolumes[$0]) }
    }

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
            // In your unit: the recap's "k"s are thousands of pounds or kilograms.
            let volume = Units.whole(mine.reduce(0) { $0 + $1.volume })
            let priorVolume = Units.whole(previous.reduce(0) { $0 + $1.volume })
            let records = mine.reduce(0) { $0 + $1.records.count }
            let priorRecords = previous.reduce(0) { $0 + $1.records.count }
            let top = sets.filter { r.contains($0.date) }
                .max { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }

            // The calendar weeks with most of their days in the month: the
            // month's weeks, for the target and the scaled bars.
            let spans = Self.weeks(of: r, calendar: cal)
            let weeks: [Double] = spans.map { w in
                Double(Units.whole(mine.filter { $0.date >= w.lowerBound && $0.date < w.upperBound }.reduce(0) { $0 + $1.volume }))
            }
            // Volume a week through the month for the board: every week the
            // month touches, so the bars add up to the total, the edge weeks
            // marked partial.
            let board = Self.weekVolumes(of: r, logs: mine, calendar: cal)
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
                              best: top.map { "\($0.lift) \(Units.number($0.weight)) × \($0.reps)" } ?? "No sets logged",
                              volumeBars: bars, bodyweightTrend: [],
                              year: start.formatted(.dateTime.year()), hours: hours, recordList: list,
                              weekVolumes: board.map { $0.volume },
                              weekLabels: board.map { $0.start.formatted(.dateTime.month(.abbreviated).day()) },
                              weekPartial: board.map { $0.partial },
                              sets: setCount > 0 ? setCount : nil,
                              weeksInMonth: spans.isEmpty ? nil : spans.count, weeksOnTarget: spans.isEmpty ? nil : hit)
        }
    }

    /// Pounds as whole thousands that add up to the total's: each rounded
    /// down, then the ones with the largest remainders rounded up until the
    /// sum is the rounded total (the hero's "294k").
    nonisolated static func thousands(_ pounds: [Int]) -> [Int] {
        let total = Int((Double(pounds.reduce(0, +)) / 1000).rounded())
        var out = pounds.map { $0 / 1000 }
        let order = pounds.indices.sorted { pounds[$0] % 1000 > pounds[$1] % 1000 }
        var short = total - out.reduce(0, +)
        for i in order where short > 0 {
            out[i] += 1
            short -= 1
        }
        return out
    }

    /// Each calendar week that `month` touches, in order: the first day of
    /// it inside the month, the pounds moved on its days in the month, and
    /// whether fewer than four of its days are in the month (a partial edge
    /// week). The volumes add up to the month's. An edge week with nothing
    /// logged is left out.
    nonisolated static func weekVolumes(of month: Range<Date>, logs: [WorkoutLog],
                                        calendar cal: Calendar) -> [(start: Date, volume: Int, partial: Bool)] {
        var out: [(start: Date, volume: Int, partial: Bool)] = []
        guard var start = cal.dateInterval(of: .weekOfYear, for: month.lowerBound)?.start else { return [] }
        while start < month.upperBound, out.count < 7 {
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? month.upperBound
            let inside = (0..<7).filter { i in
                guard let d = cal.date(byAdding: .day, value: i, to: start) else { return false }
                return month.contains(d)
            }.count
            let from = max(start, month.lowerBound), to = min(end, month.upperBound)
            let volume = Units.whole(logs.filter { $0.date >= from && $0.date < to }.reduce(0) { $0 + $1.volume })
            let partial = inside < 4
            if !partial || volume > 0 { out.append((start: from, volume: volume, partial: partial)) }
            start = end
        }
        return out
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
                ProgressPageHeader(title: months.isEmpty ? "Monthly recap" : month.name)
                if months.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        TrainCaps(text: "No finished month yet")
                        Text("Your first recap comes at the end of a month you trained in.")
                            .font(ProgressLook.line)
                            .foregroundStyle(ProgressLook.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .aheadTile()
                    .padding(.top, Space.g4)
                } else {
                    recap
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .clearsNav(else: Space.g8)
        }
        .scrollIndicators(.hidden)
        .progressPage()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monthlyRecapView")
        .task {
            guard !shown else { return }
            try? await Task.sleep(for: .milliseconds(80))
            shown = true
        }
    }

    @ViewBuilder private var recap: some View {
        HStack(alignment: .top, spacing: Space.g2) {
            ProgressHero(number: "\(month.workouts)", noun: month.workouts == 1 ? "workout" : "workouts",
                         state: weeksWord, tick: allWeeks)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("recapWorkouts")
            Spacer(minLength: 4)
            heroBars
        }
        .padding(.top, 6)
        monthRow
            .padding(.top, 24)
        ProgressStats(stats: totals)
            .padding(.top, 20)
        switch pane {
        case .overview:
            volume.padding(.top, 18)
            records.padding(.top, ProgressLook.gap)
        case .body:
            BodyweightBoard(month: month, drawn: shown, index: index)
                .accessibilityIdentifier("recapBodyweight")
                .padding(.top, 18)
        case .strength:
            strength.padding(.top, 18)
        }
        SegmentedTrack(options: Pane.allCases, selected: pane, title: { $0.rawValue },
                       identifier: { "recapPane-\($0.rawValue)" }, label: "Recap") { p in
            Motion.perform(Motion.snap, reduceMotion: reduceMotion) { pane = p }
        }
        .accessibilityIdentifier("recapPane")
        .padding(.top, Space.g5)
        Text("Compared with your own last month, never with other people.")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.faint)
            .padding(.top, Space.g4)
            .accessibilityIdentifier("recapNote")
    }

    /// Every week of the month met its target.
    private var allWeeks: Bool {
        guard let n = month.weeksInMonth, let hit = month.weeksOnTarget else { return false }
        return n > 0 && hit >= n
    }

    /// "every week on target", "3 of 4 weeks on target".
    private var weeksWord: String {
        guard let n = month.weeksInMonth, let hit = month.weeksOnTarget, n > 0 else { return "in \(month.name)" }
        return hit >= n ? "every week on target" : "\(hit) of \(n) weeks on target"
    }

    /// The tile's week bars, bigger: the latest white, the rest black 30%.
    private var heroBars: some View {
        let values = Array(month.weekBars.suffix(4))
        let peak = max(values.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(i == values.count - 1 ? Sprint.primary : Color.black.opacity(0.3))
                    .frame(width: 15, height: max(8, CGFloat(v / peak) * 62))
            }
        }
        .frame(height: 62, alignment: .bottom)
        .accessibilityHidden(true)
    }

    // MARK: Month

    /// ‹ › on the wash, the change on the month before, and Share.
    private var monthRow: some View {
        HStack(spacing: 8) {
            washArrow(forward: false, enabled: index > 0, label: "Last month") { move(-1) }
                .accessibilityIdentifier("recapMonthPrev")
            washArrow(forward: true, enabled: index < months.count - 1, label: "Next month") { move(1) }
                .accessibilityIdentifier("recapMonthNext")
            Text(changeWord)
                .font(ProgressLook.sentence)
                .foregroundStyle(Color.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.leading, 6)
                .id(index)
                .transition(nameTransition)
                .accessibilityIdentifier("recapMonth")
            Spacer(minLength: 4)
            ShareLink(item: shareText) {
                WashPill(title: "Share", symbol: "square.and.arrow.up")
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel("Share \(month.name)")
            .accessibilityIdentifier("recapShare")
        }
    }

    private func washArrow(forward: Bool, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(ProgressLook.actionChevron)
                .foregroundStyle(Color.white.opacity(enabled ? 1 : 0.3))
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.26), in: .circle)
                .overlay { Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 1) }
                .contentShape(MinHitShape())
        }
        .buttonStyle(BruutPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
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

    /// "294k lb · 221 sets · 14h 10m".
    private var totals: [ProgressStat] {
        var out: [ProgressStat] = [ProgressStat(value: "\(month.volume)k", word: Units.current.symbol)]
        if let sets = month.sets { out.append(ProgressStat(value: "\(sets)", word: sets == 1 ? "set" : "sets")) }
        if let h = month.hours {
            let minutes = Int((h * 60).rounded())
            out.append(ProgressStat(value: "\(minutes / 60)h \(minutes % 60)m", word: ""))
        }
        return out
    }

    // MARK: Volume

    /// Every week the month touches, so the bars add up to the month's
    /// pounds; a partial week at either edge (Nov 30, a Monday) is a faint
    /// bar, as the mockup draws it, and never the busiest.
    private var volume: some View {
        let values = month.weekVolumes.isEmpty ? month.volumeBars : month.weekVolumes.map { Double($0) }
        let labels = month.weekLabels
        let partial = month.weekPartial
        let isPartial: (Int) -> Bool = { partial.indices.contains($0) && partial[$0] }
        let peak = max(values.max() ?? 1, 1)
        let busiest = values.indices.filter { !isPartial($0) }.max { values[$0] < values[$1] }
        // The weeks' "67k"s, rounded so they add up to the hero's total.
        let thousands = MonthRecap.thousands(month.weekVolumes)
        let up = month.volumeChange
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                TrainCaps(text: "Volume by week")
                Spacer(minLength: Space.g2)
                if up != 0 {
                    Text(up > 0 ? "▲ \(up)% on \(month.previous)" : "\(-up)% under \(month.previous)")
                        .font(ProgressLook.tileAction)
                        .foregroundStyle(up > 0 ? Sprint.green : ProgressLook.quiet)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    let top = i == busiest
                    VStack(spacing: 6) {
                        if !month.weekVolumes.isEmpty {
                            Text("\(thousands.indices.contains(i) ? thousands[i] : Int((v / 1000).rounded()))k")
                                .font(ProgressLook.footNumber(11.5))
                                .foregroundStyle(top ? Color.white : ProgressLook.second)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(top ? Sprint.primary : Sprint.primary.opacity(isPartial(i) ? 0.18 : 0.42))
                            .frame(width: 40, height: shown ? max(8, CGFloat(v / peak) * 58) : 8)
                            .animation(still ? nil : Motion.settle.delay(Double(i) * 0.04), value: shown)
                        Text(i < labels.count ? labels[i] : " ")
                            .font(ProgressLook.footWordSmall)
                            .foregroundStyle(ProgressLook.quiet)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .aheadTile()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume by week. \(month.volume) thousand \(Units.current.spoken) in \(month.name).")
        .accessibilityIdentifier("recapVolume")
    }

    // MARK: Records

    @ViewBuilder private var records: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TrainCaps(text: "Records · \(month.records)")
                Spacer(minLength: Space.g2)
                NavigationLink(value: Route.records) {
                    HStack(spacing: 5) {
                        Text("On the wall")
                        Image(systemName: "chevron.right").font(ProgressLook.actionChevron)
                    }
                    .font(ProgressLook.tileAction)
                    .foregroundStyle(ProgressLook.second)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
            }
            .frame(height: 20)
            if month.recordList.isEmpty {
                Text(month.records == 0 ? "No new records in \(month.name)." : "\(countLabel(month.records, "record")) in \(month.name).")
                    .font(ProgressLook.line)
                    .foregroundStyle(ProgressLook.quiet)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(month.recordList.enumerated()), id: \.offset) { i, r in
                        HStack(spacing: Space.g3) {
                            PlateMark(size: 24)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(HomeLiftName.shown(r.lift)).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                                if !r.day.isEmpty {
                                    Text(r.day).font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet)
                                }
                            }
                            Spacer(minLength: Space.g2)
                            Text(r.set).font(ProgressLook.rowValue).tracking(-0.45).foregroundStyle(Sprint.gold).lineLimit(1).fixedSize()
                        }
                        .frame(minHeight: 48)
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(HomeLiftName.shown(r.lift)), \(r.set)\(r.day.isEmpty ? "" : ", \(r.day)"), a record")
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .aheadTile()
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
        return "My \(month.name) on Bruut: \(score)\(month.workouts) workouts, \(month.volume)k \(Units.current.symbol) moved, \(month.records) records."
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
        Board("Body weight") {
            Text(month.name).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                if month.bodyweight != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        HeroNumber(value: month.bodyweightText, unit: BodyUnits.app.massSymbol)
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
        return "\(c > 0 ? "Up" : "Down") \(String(format: "%.1f", abs(c))) \(BodyUnits.app.massSymbol) from \(month.previous)"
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
