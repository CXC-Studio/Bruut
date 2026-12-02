import SwiftUI

// The Profile's last five weeks as a small GitHub-style grid: one column a
// week, one row a weekday, a square a day. The grid is one touch surface
// (tap or drag picks the nearest day) because the squares are far smaller
// than a finger; the row beside it says what that day held and opens the
// full calendar.

/// The calendar's colours. Three looks only: rest, trained, and trained
/// with a record (a gold dot inside, never a different fill).
enum HeatmapPalette {
    /// A day with nothing logged: the control grey, quiet on the card.
    static let rest = Sprint.s2
    /// A trained day: the "done" green at 55% over the card (s1), made opaque
    /// so it reads the same on any surface. About 3.7:1 against the card,
    /// 4.9:1 under a white day number, and the gold dot on it about 3.1:1.
    static let trained = Color(red: 0.231, green: 0.492, blue: 0.332)
    /// Days still to come: an outline, no fill.
    static let future = Color.white.opacity(0.08)
    /// Today's outline: 6.5:1 on the card, 5.9:1 on a rest day.
    static let today = Sprint.muted
    /// The picked day's ring.
    static let selected = Color.white
}

/// One day's square. With a label (the month calendar) the day number sits
/// inside and the record dot drops under it.
struct HeatmapCell: View {
    let level: HeatmapDay.Level
    var isToday = false
    var isSelected = false
    var size: CGFloat = 14
    var label: String? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.micro, style: .continuous)
        ZStack {
            if level == .future {
                shape.strokeBorder(HeatmapPalette.future, lineWidth: 1)
            } else {
                shape.fill(level == .rest ? HeatmapPalette.rest : HeatmapPalette.trained)
            }
            if let label {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(level == .rest || level == .future ? Sprint.faint : Color.white)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            if level == .record {
                Circle()
                    .fill(Sprint.gold)
                    .frame(width: dot, height: dot)
                    .frame(maxHeight: .infinity, alignment: label == nil ? .center : .bottom)
                    .padding(.bottom, label == nil ? 0 : 4)
            }
            if isToday {
                shape.strokeBorder(HeatmapPalette.today, lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.micro + 2.5, style: .continuous)
                    .strokeBorder(HeatmapPalette.selected, lineWidth: 1.5)
                    .padding(-2.5)
            }
        }
        .accessibilityHidden(true)
    }

    private var dot: CGFloat { label == nil ? max(4, (size * 0.36).rounded()) : 5 }
}

/// Narrow weekday initials in the calendar's week order, like M T W T F S S.
func weekdayInitials(_ calendar: Calendar, now: Date = .now) -> [String] {
    guard let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
    return (0..<7).map { i in
        let day = calendar.date(byAdding: .day, value: i, to: start) ?? start
        return day.formatted(.dateTime.weekday(.narrow))
    }
}

/// The Profile card: the five-week grid, a one-line summary and the
/// picked day's details, about 150 pt tall in all.
struct WorkoutHeatmapCard: View {
    let heatmap: WorkoutHeatmap
    /// The picked day; nil means the latest day trained, else today.
    @State private var selected: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    static let cell: CGFloat = 14
    static let gap: CGFloat = 4

    private var current: HeatmapDay? {
        if let selected, let day = heatmap.days.first(where: { $0.date == selected }) { return day }
        return heatmap.latestTrained ?? heatmap.today
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.g3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.g4))
        layout {
            grid
            info
        }
        // Both sides as tall as the taller one, so the day's row sits on
        // the grid's baseline.
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }

    // MARK: Grid

    private var grid: some View {
        // The first week's own days, so the letters follow the grid's week order.
        let initials = heatmap.weeks.first?.map { $0.date.formatted(.dateTime.weekday(.narrow)) } ?? []
        let chosen = current?.date
        return HStack(alignment: .top, spacing: Space.g1) {
            // Weekday initials: decoration only, the spoken value says the day.
            VStack(spacing: Self.gap) {
                ForEach(0..<7, id: \.self) { r in
                    Text(r < initials.count ? initials[r] : "")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Sprint.faint)
                        .frame(width: 10, height: Self.cell)
                }
            }
            .accessibilityHidden(true)

            HStack(spacing: Self.gap) {
                ForEach(heatmap.weeks.indices, id: \.self) { w in
                    VStack(spacing: Self.gap) {
                        ForEach(heatmap.weeks[w]) { day in
                            HeatmapCell(level: day.level, isToday: day.isToday,
                                        isSelected: day.date == chosen, size: Self.cell)
                        }
                    }
                }
            }
            // One surface for the whole grid, reaching a little past its
            // edges: a tap or a drag picks the nearest day.
            .contentShape(Rectangle().inset(by: -Space.g2))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in pick(at: value.location) }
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
    }

    /// The day under a point in the grid, or the nearest one to it.
    private func pick(at point: CGPoint) {
        guard !heatmap.weeks.isEmpty else { return }
        let step = Self.cell + Self.gap
        let column = min(max(Int((point.x + Self.gap / 2) / step), 0), heatmap.weeks.count - 1)
        let days = heatmap.weeks[column]
        guard !days.isEmpty else { return }
        let row = min(max(Int((point.y + Self.gap / 2) / step), 0), days.count - 1)
        let day = days[row]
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

    // MARK: Summary and the picked day

    private var info: some View {
        VStack(alignment: .leading, spacing: Space.g1) {
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Caps(text: "Last \(heatmap.weeks.count) weeks")
                Spacer(minLength: 0)
                NavigationLink { WorkoutCalendarView() } label: {
                    HStack(spacing: 2) {
                        Text("Calendar")
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
                }
                .buttonStyle(.plain)
                .hitSlop44()
                .accessibilityLabel("Calendar")
                .accessibilityHint("Shows every month you've trained.")
                .accessibilityIdentifier("openCalendar")
            }
            // The grid's spoken label already says this.
            Text(heatmap.summary)
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: Space.g2)
            if let day = current { detail(day) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func detail(_ day: HeatmapDay) -> some View {
        NavigationLink { WorkoutCalendarView(focus: day.date) } label: {
            HStack(spacing: Space.g2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.dateLine).tCap()
                    Text(day.title)
                        .tTitle()
                        .foregroundStyle(day.trained ? Color.white : Sprint.muted)
                        .lineLimit(1)
                    if day.facts != nil || day.hasRecord {
                        HStack(spacing: Space.tile) {
                            if let facts = day.facts { Text(facts).tSub().lineLimit(1) }
                            if day.hasRecord {
                                HStack(spacing: 3) {
                                    Circle().fill(Sprint.gold).frame(width: 5, height: 5)
                                    Text(countLabel(day.records, "record"))
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Sprint.gold)
                                .lineLimit(1)
                                .fixedSize()
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.spoken)
        .accessibilityHint("Opens the calendar.")
        .accessibilityIdentifier("heatmapDetail")
    }
}

// MARK: - Words for a day

extension HeatmapDay {
    /// "Today · Wed, Dec 2" or "Tue, Nov 24".
    var dateLine: String { isToday ? "Today · \(Day.header(date))" : Day.header(date) }

    /// "6 lifts · 18 sets · 52 min". The volume when no sets were saved.
    /// nil on a day off.
    var facts: String? {
        guard trained else { return nil }
        var parts: [String] = []
        if lifts > 0 { parts.append(countLabel(lifts, "lift")) }
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if let d = duration { parts.append("\(Int((d / 60).rounded())) min") }
        if parts.isEmpty, volume > 0 { parts.append("\(volume.grouped) lb") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// What VoiceOver reads: "Tuesday, November 24, Bench Press and 5 more,
    /// 6 lifts, 18 sets, 52 minutes, 1 record".
    var spoken: String {
        let when = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        var parts = [isToday ? "Today, \(when)" : when]
        guard trained else {
            parts.append(isToday ? "nothing logged yet" : "rest day")
            return parts.joined(separator: ", ")
        }
        if workouts.count == 1, let first = workouts[0].lifts.first, workouts[0].lifts.count > 1 {
            parts.append("\(first) and \(workouts[0].lifts.count - 1) more")
        } else {
            parts.append(title)
        }
        if lifts > 0 { parts.append(countLabel(lifts, "lift")) }
        if sets > 0 { parts.append(countLabel(sets, "set")) }
        if let d = duration { parts.append(countLabel(Int((d / 60).rounded()), "minute")) }
        if lifts == 0, sets == 0, volume > 0 { parts.append("\(volume.grouped) pounds") }
        if records > 0 { parts.append(countLabel(records, "record")) }
        return parts.joined(separator: ", ")
    }
}
