import SwiftUI

/// The Volume page (mockups/app-v1 src/c-pages.js P_VOLUME), opened from
/// Progress's Volume card and Home's volume tile: this week's total, the
/// weekly bars (8 weeks or all of them; tap a bar for that week),
/// that week's workouts, and what counts. The weeks come from the same
/// `PrgSummary` as the tab, so the numbers match. Plans and muscle-group
/// targets are left out while programs are on hold.
struct PrgVolumePage: View {
    @State private var all = false
    @State private var selected: Date?
    @State private var m = BruutMetrics.phone
    @State private var chartWidth: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(WorkoutSession.self) private var session

    init() {}

    var body: some View {
        let _ = session.historyRevision
        let now = HomeDemo.now
        let model = PrgVolumeModel.current(now: now)
        let weeks = all ? model.all : model.recent
        let index = weeks.lastIndex { $0.start == selected } ?? max(0, weeks.count - 1)
        let week = weeks.isEmpty ? nil : weeks[index]
        PrgPage(title: "Volume", identifier: "volumeWeeks") {
            PrgPageTitle(title: "Volume", facts: Units.current == .kg ? "Kilograms lifted" : "Pounds lifted", m: m)
            hero(model, weeks: weeks, index: index)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 12 : 16)
            if let week {
                byWorkout(model, week: week)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
            counts
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
        }
        .prgMetrics($m)
    }

    // MARK: The bars

    private func hero(_ model: PrgVolumeModel, weeks: [PrgBucket], index: Int) -> some View {
        let week = weeks.isEmpty ? nil : weeks[index]
        let values = weeks.map { Double(Units.whole($0.volume)) }
        let label = week.map { $0.current ? "This week" : PrgVolumeModel.span($0.start) } ?? "This week"
        let workouts = week?.workouts ?? 0
        return PrgCard(m: m, bottom: m.pad - 2) {
            if model.all.count > 8 {
                PrgSegment(options: [(false, "8 weeks"), (true, "All weeks")], selected: $all,
                           identifier: { $0 ? "volumeAll" : "volumeEight" }, label: "Weeks shown")
                    .padding(.bottom, m.small ? 12 : 16)
                    .onChange(of: all) { selected = nil }
            }
            PrgCardLabel(label: label, note: countLabel(workouts, "workout"))
            PrgNumberRow(value: PrgVolume.short(week?.volume ?? 0), unit: Units.current.symbol, size: m.tileNumber)
            PrgCaption(week.map { model.line(for: $0) } ?? "Finished weeks line up here")
            Group {
                // Bars too thin to read or to tap scroll sideways, and open
                // on this week.
                if let wide = PrgVolumeModel.chartWidth(weeks: weeks.count, in: chartWidth) {
                    ScrollView(.horizontal) {
                        bars(values, weeks: weeks, index: index, width: wide)
                            .frame(width: wide)
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(.trailing)
                } else {
                    bars(values, weeks: weeks, index: index, width: chartWidth)
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chartWidth = $0 }
            .id(all)
            .transition(.opacity)
            .padding(.top, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Weekly volume")
            .accessibilityValue(week.map { spoken($0) } ?? "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: pick(weeks, min(weeks.count - 1, index + 1))
                case .decrement: pick(weeks, max(0, index - 1))
                @unknown default: break
                }
            }
        }
    }

    /// The bars over their dates, `width` wide. Only the picked one is white.
    private func bars(_ values: [Double], weeks: [PrgBucket], index: Int, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            PrgBars(values: values, selected: index)
                .frame(height: m.small ? 96 : 118)
                .contentShape(.rect)
                .onTapGesture(coordinateSpace: .local) { at in
                    // The bars share the width evenly.
                    let n = max(1, weeks.count)
                    let i = Int(at.x / max(1, width / CGFloat(n)))
                    pick(weeks, min(n - 1, max(0, i)))
                }
            BruutAxis(leading: weeks.first.map { $0.current ? "" : $0.start.formatted(.dateTime.month(.abbreviated).day()) } ?? "",
                      trailing: "This week")
                .padding(.top, 4)
        }
    }

    private func pick(_ weeks: [PrgBucket], _ i: Int) {
        guard weeks.indices.contains(i) else { return }
        let start = weeks[i].start
        guard start != (selected ?? weeks.last?.start) else { return }
        Feel.selection()
        withAnimation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion)) { selected = start }
    }

    private func spoken(_ week: PrgBucket) -> String {
        let when = week.current ? "This week" : PrgVolumeModel.span(week.start)
        return "\(when), \(Units.total(week.volume)) \(Units.current.spoken), \(countLabel(week.workouts, "workout"))"
    }

    // MARK: That week's workouts

    private func byWorkout(_ model: PrgVolumeModel, week: PrgBucket) -> some View {
        let list = model.workouts(in: week)
        return VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "By workout", note: week.volume > 0 ? "\(PrgVolume.short(week.volume)) \(Units.current.symbol)" : nil)
            if list.isEmpty {
                PrgCaption(week.current ? "No workouts yet this week" : "No workouts that week")
                    .padding(.top, 6)
                    .padding(.bottom, m.pad - 2)
            } else {
                VStack(spacing: 0) {
                    ForEach(list.indices, id: \.self) { i in
                        workoutRow(list[i], last: i == list.count - 1)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .accessibilityElement(children: .contain)
    }

    private func workoutRow(_ w: CalendarWorkout, last: Bool) -> some View {
        let day = w.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let sub = [day, w.durationText].compactMap { $0 }.joined(separator: " · ")
        return NavigationLink { WorkoutDetailView(workout: w) } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(w.title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    BruutNumber(value: PrgVolume.short(w.volume), unit: Units.current.symbol, size: m.small ? 16 : 17, unitSize: 11)
                    if !w.records.isEmpty {
                        HStack(spacing: 5) {
                            BruutMedal(size: 10)
                            Text("Record")
                                .font(BruutFont.text(11, .semibold, type))
                                .foregroundStyle(BruutColor.gold)
                        }
                    }
                }
                BruutEndChevron()
            }
            .frame(minHeight: m.prgRow2)
            .overlay(alignment: .bottom) {
                if !last { BruutColor.hair.frame(height: 1) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(w.title)
        .accessibilityValue("\(sub), \(Units.total(w.volume)) \(Units.current.spoken)" + (!w.records.isEmpty ? ", record" : ""))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: What counts

    private var counts: some View {
        let rows: [(String, String)] = [
            ("Every ticked set", "weight × reps"),
            ("Dumbbell pairs", "both hands count"),
            ("Body-weight lifts", "your weight × reps"),
            ("Drop sets", "count when ticked"),
        ]
        return PrgCard(m: m, bottom: m.pad - 6) {
            PrgCardLabel(label: "What counts")
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        Text(rows[i].0)
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Spacer(minLength: 4)
                        Text(rows[i].1)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .multilineTextAlignment(.trailing)
                    }
                    .frame(minHeight: 32)
                    .overlay(alignment: .bottom) {
                        if i < rows.count - 1 { BruutColor.hair.frame(height: 1) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - The page's numbers

/// The volume page's weeks: one bar a week, from the same log and start
/// as Progress (`PrgSummary`), and the workouts in each week.
struct PrgVolumeModel {
    /// The last eight weeks, this one last.
    let recent: [PrgBucket]
    /// Every week since the first workout, this one last.
    let all: [PrgBucket]
    /// Verified workouts by start, with their sets.
    let workouts: [CalendarWorkout]
    let now: Date
    let calendar: Calendar

    static func current(now: Date) -> PrgVolumeModel {
        let cal = TrainingLog.calendar
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let sets = PlateWall.currentSets(now: now).filter { $0.date <= now && $0.dropOf == nil }
        return make(now: now, logs: logs, sets: sets, calendar: cal)
    }

    static func make(now: Date, logs: [WorkoutLog], sets: [LoggedSet], calendar cal: Calendar) -> PrgVolumeModel {
        func weekly(_ range: PrgRange) -> [PrgBucket] {
            PrgSummary.make(range: range, now: now, logs: logs, plates: [], calendar: cal, streak: 0, target: 0,
                            maxBars: .max).bars
        }
        let rows = Dictionary(grouping: sets, by: \.date)
        let workouts = logs.filter { $0.date <= now }
            .map { CalendarWorkout(log: $0, sets: rows[$0.date] ?? []) }
            .sorted { $0.start > $1.start }
        return PrgVolumeModel(recent: Array(weekly(.quarter).suffix(8)), all: weekly(.all), workouts: workouts,
                              now: now, calendar: cal)
    }

    /// The least a bar and its gap take, wide enough to see and to tap near.
    static let barPitch: CGFloat = 8

    /// How wide the bars are drawn when a bar each would be thinner than
    /// that in `width`; nil while they all fit. Before the page has been
    /// measured they fit.
    static func chartWidth(weeks: Int, in width: CGFloat) -> CGFloat? {
        let wide = CGFloat(weeks) * barPitch
        return width > 1 && wide > width ? wide : nil
    }

    /// The week's workouts, newest first.
    func workouts(in week: PrgBucket) -> [CalendarWorkout] {
        let end = calendar.date(byAdding: .day, value: 7 * max(1, week.weeks), to: week.start) ?? week.start
        return workouts.filter { $0.start >= week.start && $0.start < end }
    }

    /// The hero's line. This week: against last week up to the same point.
    /// A past week: against the week before it.
    func line(for week: PrgBucket) -> String {
        let weekLength: TimeInterval = 7 * 86_400
        guard let before = calendar.date(byAdding: .day, value: -7, to: week.start) else { return "" }
        let cut = week.current ? before.addingTimeInterval(min(weekLength, now.timeIntervalSince(week.start))) : week.start
        let prior = workouts.filter { $0.start >= before && $0.start < cut }.reduce(0) { $0 + max(0, $1.volume) }
        let hasHistory = workouts.contains { $0.start < week.start }
        guard hasHistory else { return week.current ? "Your first week" : "Your first week on record" }
        let diff = week.volume - prior
        let other = week.current ? "last week by this point" : "the week before"
        guard diff != 0 else { return "Same as \(other)" }
        return "\(PrgVolume.short(abs(diff))) \(Units.current.symbol) \(diff > 0 ? "more" : "less") than \(other)"
    }

    /// "Dec 1 – 7", "Nov 24 – Dec 1".
    static func span(_ start: Date, calendar: Calendar = TrainingLog.calendar) -> String {
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let sameMonth = calendar.component(.month, from: start) == calendar.component(.month, from: end)
        let first = start.formatted(.dateTime.month(.abbreviated).day())
        let last = sameMonth ? end.formatted(.dateTime.day()) : end.formatted(.dateTime.month(.abbreviated).day())
        return "\(first) – \(last)"
    }
}
