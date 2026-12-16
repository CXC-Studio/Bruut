import SwiftUI

// The Profile's last five weeks, in the widget language (the owner's
// option A, "strip + calendar"): a tag header with the Calendar link, a
// centred strip of counts (workouts, the week's ring, records), and the
// five weeks as real calendar rows at full width, Monday first, each
// square about 45 pt with its day number. The grid is one touch surface
// (a tap or a sideways drag picks the day under it); the row under it
// says what that day held, its state as a word in its colour, and opens
// the calendar on it.

/// The opaque calendar greens other screens (Year in Iron) draw on a card.
/// The calendar and this card draw on the board with `BoardPalette`.
enum HeatmapPalette {
    /// A day with nothing logged: the control grey.
    static let rest = Sprint.s2
    /// The "done" green at 30%, 45% and 60% over the card (s1), made opaque
    /// so each reads the same on any surface.
    static let trainedLight = Color(red: 0.166, green: 0.304, blue: 0.216)
    static let trainedMid = Color(red: 0.209, green: 0.416, blue: 0.286)
    static let trainedDeep = Color(red: 0.253, green: 0.529, blue: 0.355)
    /// Days still to come: a faint square.
    static let future = Color.white.opacity(0.035)
    /// Today's outline.
    static let today = BruutColor.grey1
    /// The picked day's ring.
    static let selected = Color.white

    static func trained(_ tier: Int) -> Color {
        switch tier {
        case ...1: trainedLight
        case 2: trainedMid
        default: trainedDeep
        }
    }
}

/// One day's square on the board. Green in three strengths by the day's
/// volume, solid gold on a record day, a faint square on a rest day,
/// today ringed inside, the picked day ringed outside in white. With a
/// label (Profile's five weeks and the month calendar, about 45 pt) the
/// day number sits inside and the corners are `Radius.tag`.
struct HeatmapCell: View {
    let level: HeatmapDay.Level
    /// 1 to 3 for a trained day: how strong its green is.
    var tier = 2
    var isToday = false
    var isSelected = false
    var size: CGFloat = 15
    var label: String? = nil

    var body: some View {
        let small = label == nil
        let radius: CGFloat = small ? 4 : Radius.tag
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(fill)
            if let label {
                Text(label)
                    .font(.footnote.weight(isToday || isSelected || level == .trained || level == .record ? .bold : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(BoardPalette.number(level, tier: tier, emphasised: isToday || isSelected))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            if isToday {
                shape.strokeBorder(Color.white.opacity(0.78), lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                    .strokeBorder(HeatmapPalette.selected, lineWidth: small ? 1.5 : 2)
                    .padding(small ? -3 : -3.5)
            }
        }
        .accessibilityHidden(true)
    }

    private var fill: Color {
        switch level {
        case .future: label == nil ? Color.white.opacity(0.03) : Color.clear
        case .rest: label == nil ? Color.white.opacity(0.08) : BoardPalette.restCell
        case .trained: BoardPalette.trained(tier)
        case .record: BruutColor.gold
        }
    }
}

/// Narrow weekday initials in the calendar's week order, like M T W T F S S.
func weekdayInitials(_ calendar: Calendar, now: Date = .now) -> [String] {
    guard let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
    return (0..<7).map { i in
        let day = calendar.date(byAdding: .day, value: i, to: start) ?? start
        return day.formatted(.dateTime.weekday(.narrow))
    }
}

/// The Profile card: tag header, the strip of counts, the five weeks as
/// rows, and the picked day's row.
struct WorkoutHeatmapCard: View {
    let heatmap: WorkoutHeatmap
    /// The picked day; nil means the latest day trained, else today.
    @State private var selected: Date?
    /// A square's side, from the grid's width: about 45 pt on a 402 pt
    /// phone, each square its own 44 pt target.
    @State private var side: CGFloat = 42
    /// Days a week you mean to train, for the week's ring.
    @State private var target = TrainingLog.target
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The calendar grows out of the card.
    @Namespace private var zoom
    private static let zoomID = "zoom.calendar"

    static let gap: CGFloat = 4

    private var current: HeatmapDay? {
        if let selected, let day = heatmap.days.first(where: { $0.date == selected }) { return day }
        return heatmap.latestTrained ?? heatmap.today
    }

    var body: some View {
        VStack(spacing: 0) {
            BoardHeader {
                Text("Last \(heatmap.weeks.count) weeks").boardTag()
            } trailing: {
                calendarLink
            }
            StatStrip(stats: stats)
            BoardRule()
            grid
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 14)
            if let day = current {
                BoardRule()
                detail(day)
            }
        }
        .boardCard()
        .zoomSource(Self.zoomID, in: zoom)
        .onAppear {
            target = TrainingLog.summary().current?.target ?? TrainingLog.target
        }
    }

    private var calendarLink: some View {
        NavigationLink {
            WorkoutCalendarView()
                .zoomDestination(Self.zoomID, in: zoom)
        } label: {
            HStack(spacing: 3) {
                Text("Calendar").boardTag(14)
                Image(systemName: "chevron.right").font(.caption.weight(.heavy))
            }
            .foregroundStyle(BruutColor.grey1)
        }
        .buttonStyle(.plain)
        .hitSlop44()
        .accessibilityLabel("Calendar")
        .accessibilityHint("Shows every month you've trained.")
        .accessibilityIdentifier("openCalendar")
    }

    // MARK: The counts

    /// Workouts, the week's days against the target as the Profile week
    /// ring (it closes on its check and the number turns green at the
    /// target), and records in gold.
    private var stats: [StripStat] {
        let days = heatmap.daysThisWeek
        let goal = max(1, target)
        let met = days >= goal
        let records = heatmap.records
        return [
            StripStat(id: "workouts", value: "\(heatmap.workouts)",
                      label: heatmap.workouts == 1 ? "Workout" : "Workouts",
                      spoken: "\(countLabel(heatmap.workouts, "workout")) in \(heatmap.weeks.count) weeks"),
            StripStat(id: "week", value: "\(days)", label: "of \(goal) this week",
                      tint: met ? Sprint.done : Color.white,
                      mark: .ring(min(1, Double(days) / Double(goal))),
                      spoken: "\(days) of \(countLabel(goal, "day")) trained this week"),
            StripStat(id: "records", value: "\(records)", label: records == 1 ? "Record" : "Records",
                      tint: records > 0 ? BruutColor.gold : Color.white,
                      mark: records > 0 ? .plate : .nothing,
                      spoken: countLabel(records, "record"))
        ]
    }

    // MARK: Grid

    private var grid: some View {
        // The first week's own days, so the letters follow the grid's week order.
        let initials = heatmap.weeks.first?.map { $0.date.formatted(.dateTime.weekday(.narrow)) } ?? []
        let s = side
        return VStack(spacing: Self.gap) {
            // Weekday initials: decoration only, the spoken value says the day.
            HStack(spacing: Self.gap) {
                ForEach(0..<7, id: \.self) { c in
                    Text(c < initials.count ? initials[c] : "")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(BruutColor.grey1)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .frame(width: s)
                }
            }
            .accessibilityHidden(true)
            weeks
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            side = max(30, min(46, ((width - Self.gap * 6) / 7).rounded(.down)))
        }
    }

    /// The five weeks as rows, oldest first, the current week last.
    private var weeks: some View {
        let chosen = current?.date
        let peak = heatmap.peakVolume
        let cal = TrainingLog.calendar
        return VStack(spacing: Self.gap) {
            ForEach(heatmap.weeks.indices, id: \.self) { w in
                HStack(spacing: Self.gap) {
                    ForEach(heatmap.weeks[w]) { day in
                        HeatmapCell(level: day.level, tier: day.tier(peak: peak), isToday: day.isToday,
                                    isSelected: day.date == chosen, size: side,
                                    label: "\(cal.component(.day, from: day.date))")
                    }
                }
            }
        }
        // One surface for the whole grid: a tap picks the day under it, a
        // sideways drag runs along the days (an up or down drag scrolls).
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { point in pick(at: point) }
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    pick(at: value.location)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(heatmap.spokenSummary)
        .accessibilityValue(current?.spoken ?? "")
        .accessibilityHint("Swipe up or down to move a day.")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(1)
            case .decrement: move(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("heatmap")
    }

    /// The day under a point in the grid, or the nearest one to it.
    private func pick(at point: CGPoint) {
        guard !heatmap.weeks.isEmpty else { return }
        let step = side + Self.gap
        let row = min(max(Int((point.y + Self.gap / 2) / step), 0), heatmap.weeks.count - 1)
        let days = heatmap.weeks[row]
        guard !days.isEmpty else { return }
        let column = min(max(Int((point.x + Self.gap / 2) / step), 0), days.count - 1)
        let day = days[column]
        // Days to come have nothing to show.
        guard !day.isFuture, day.date != current?.date else { return }
        selected = day.date
        Feel.selection()
    }

    /// VoiceOver's swipe up and down: the next or previous day, today at most.
    private func move(_ by: Int) {
        let days = heatmap.days.filter { !$0.isFuture }
        guard let now = current, let i = days.firstIndex(where: { $0.date == now.date }) else { return }
        let j = min(max(i + by, 0), days.count - 1)
        guard j != i else { return }
        selected = days[j].date
    }

    // MARK: The picked day

    /// The day's state in the Ink look: the word in its colour with an
    /// 18 pt mark (a closed ring for trained, the plate for a record, the
    /// moon for rest), the date, what it held, and the way into the day.
    private func detail(_ day: HeatmapDay) -> some View {
        let kind = DayBand.kind(day.band)
        return NavigationLink {
            WorkoutCalendarView(focus: day.date)
                .zoomDestination(Self.zoomID, in: zoom)
        } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        MarkView(mark: DayBand.mark(kind), size: .inline)
                        Text(day.bandTitle)
                            .boardTag(14)
                            .foregroundStyle(StateTone.tint(kind))
                            .fixedSize()
                        Text(day.caption)
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.6)
                            .textCase(.uppercase)
                            .foregroundStyle(BruutColor.grey1)
                            .lineLimit(1)
                    }
                    Text(day.title)
                        .tTitle()
                        .foregroundStyle(day.trained ? Color.white : BruutColor.grey1)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    if day.detailFacts != nil || day.hasRecord {
                        facts(day)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel(day.spoken)
        .accessibilityHint("Opens the calendar on this day.")
        .accessibilityIdentifier("heatmapDetail")
    }

    /// "27 sets · 37,150 lb · 89 min", then the records in gold.
    private func facts(_ day: HeatmapDay) -> some View {
        HStack(spacing: Space.tile) {
            if let facts = day.detailFacts {
                Text(facts)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            }
            if day.hasRecord {
                HStack(spacing: 4) {
                    BoardPlate(size: 11)
                    Text(countLabel(day.records, "record"))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(BruutColor.gold)
                .lineLimit(1)
                .fixedSize()
            }
        }
    }
}

// MARK: - Words for a day

extension HeatmapDay {
    /// "Today · Wed, Dec 2" or "Tue, Nov 24".
    var dateLine: String { isToday ? "Today · \(Day.header(date))" : Day.header(date) }

    /// The tiny caps line over a day's title: "Wed, Dec 16", "Today ·
    /// Wed, Dec 2". The title already says how many workouts.
    var caption: String { isToday ? "Today · \(tagDate)" : tagDate }

    /// "Today · Wednesday, December 2" or "Tuesday, November 24".
    var longDate: String {
        let when = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return isToday ? "Today · \(when)" : when
    }

    /// "18 sets · 52 min". The volume when no sets were saved. nil on a
    /// day off. The lifts have a line of their own.
    var facts: String? {
        guard trained else { return nil }
        var parts: [String] = []
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if let d = duration { parts.append(WorkoutText.duration(d)) }
        if sets == 0, volume > 0 { parts.append("\(Units.whole(volume).grouped) \(Units.current.symbol)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "27 sets · 37,150 lb · 89 min": the picked day's row on Profile.
    /// Nil on a day off or when nothing was kept.
    var detailFacts: String? {
        guard trained else { return nil }
        var parts: [String] = []
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if volume > 0 { parts.append("\(Units.whole(volume).grouped) \(Units.current.symbol)") }
        if let d = duration { parts.append(WorkoutText.duration(d)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "5 workouts · 23 sets · 31,020 lb". Nil for one workout or none.
    var totalsLine: String? {
        guard workouts.count > 1 else { return nil }
        var parts = [countLabel(workouts.count, "workout")]
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if volume > 0 { parts.append("\(Units.whole(volume).grouped) \(Units.current.symbol)") }
        return parts.joined(separator: " · ")
    }

    /// What VoiceOver reads: "Tuesday, November 24, Bench Press and 5 more,
    /// 6 lifts, 18 sets, 52 minutes, 1 record".
    var spoken: String {
        let when = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        var parts = [isToday ? "Today, \(when)" : when]
        guard trained else {
            parts.append(isFuture ? "still to come" : isToday ? "nothing logged yet" : "rest day")
            return parts.joined(separator: ", ")
        }
        if workouts.count == 1, workouts[0].isNamedByLifts, let first = workouts[0].lifts.first, workouts[0].lifts.count > 1 {
            parts.append("\(first) and \(workouts[0].lifts.count - 1) more")
        } else {
            parts.append(title)
        }
        if lifts > 0 { parts.append(countLabel(lifts, "lift")) }
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if let d = duration { parts.append(WorkoutText.spokenDuration(d)) }
        if lifts == 0, sets == 0, volume > 0 { parts.append("\(Units.whole(volume).grouped) \(Units.current.spoken)") }
        if records > 0 { parts.append(countLabel(records, "record")) }
        return parts.joined(separator: ", ")
    }
}
