import SwiftUI
import WidgetKit

// The training heatmap on the Home Screen: the Profile heatmap's greens
// (three depths by the day's volume against the busiest day on show), a
// gold dot on a record day, today ringed. Small shows five weeks, medium
// about seventeen, large the last 52 weeks in two bands, and iOS 27's
// extra-large portrait size the last twelve months. A tap opens the
// workout calendar.

/// The Profile heatmap's colours (HeatmapPalette, WorkoutHeatmapCard.swift).
private enum HeatColors {
    static let rest = Color(red: 0.118, green: 0.118, blue: 0.118)
    static let trainedLight = Color(red: 0.166, green: 0.304, blue: 0.216)
    static let trainedMid = Color(red: 0.209, green: 0.416, blue: 0.286)
    static let trainedDeep = Color(red: 0.253, green: 0.529, blue: 0.355)
    static let future = Color.white.opacity(0.035)
    static let today = Color(red: 0.604, green: 0.604, blue: 0.604)
    static let gold = Color(red: 1.0, green: 0.79, blue: 0.30)
    static let muted = Color(white: 0.6)

    static func trained(_ tier: Int) -> Color {
        switch tier {
        case ...1: trainedLight
        case 2: trainedMid
        default: trainedDeep
        }
    }
}

struct HeatmapEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one: the grid shows no workouts and
    /// says to open Bruut.
    let snap: HeatmapSnapshot?
}

/// The saved grid now, then again at each of the next two midnights so
/// today's ring moves on without the app.
struct HeatmapProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeatmapEntry {
        HeatmapEntry(date: .now, snap: HeatmapSnapshot.sample(now: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (HeatmapEntry) -> Void) {
        let now = Date.now
        completion(HeatmapEntry(date: now, snap: context.isPreview ? HeatmapSnapshot.sample(now: now) : HeatmapSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeatmapEntry>) -> Void) {
        let snap = HeatmapSnapshot.load()
        let now = Date.now
        let cal = snap?.calendar ?? HeatmapSnapshot.calendar(firstWeekday: 2)
        var entries = [HeatmapEntry(date: now, snap: snap)]
        var day = cal.startOfDay(for: now)
        for _ in 0..<2 {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = cal.startOfDay(for: next)
            entries.append(HeatmapEntry(date: day, snap: snap))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct HeatmapWidget: Widget {
    /// Large is the biggest before iOS 27; iOS 27 adds the extra-large
    /// portrait size on iPhone.
    static var families: [WidgetFamily] {
        var list: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
        if #available(iOS 27, *) { list.append(.systemExtraLargePortrait) }
        return list
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: HeatmapSnapshot.widgetKind, provider: HeatmapProvider()) { entry in
            HeatmapWidgetView(entry: entry)
                .containerBackground(Color.black, for: .widget)
                .widgetURL(BruutScreen.calendar.url)
        }
        .configurationDisplayName("Training")
        .description("Every day you trained, deeper green for bigger days, a gold dot for a record.")
        .supportedFamilies(Self.families)
    }
}

struct HeatmapWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HeatmapEntry

    private var calendar: Calendar { entry.snap?.calendar ?? HeatmapSnapshot.calendar(firstWeekday: 2) }

    private var monthCount: Int {
        HeatmapGrid.workouts(inMonthOf: entry.date, snapshot: entry.snap, calendar: calendar)
    }

    /// "12 workouts this month", or what to do before there's a grid.
    private var monthLine: String {
        entry.snap == nil ? "Open Bruut to fill this in" : HeatmapGrid.monthLine(monthCount)
    }

    var body: some View {
        Group {
            if #available(iOS 27, *) {
                if family == .systemExtraLargePortrait {
                    year
                } else {
                    standard
                }
            } else {
                standard
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Training heatmap. \(monthLine).")
    }

    @ViewBuilder private var standard: some View {
        switch family {
        case .systemSmall: small
        case .systemLarge: large
        default: medium
        }
    }

    // MARK: Small: five weeks as a little calendar, a week a row

    private var small: some View {
        let weeks = HeatmapGrid.weeks(5, snapshot: entry.snap, calendar: calendar, now: entry.date)
        return VStack(alignment: .leading, spacing: 8) {
            title("Training")
            HeatGrid(rows: weeks.map { week in week.map { Optional($0) } })
            footer(monthLine)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Medium: about seventeen weeks, a week a column

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            WeeksGrid(snapshot: entry.snap, calendar: calendar, now: entry.date, fewest: 17, most: 22)
            HStack(spacing: 6) {
                title("Training")
                footer(monthLine)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Large: the last 52 weeks in two bands of 26, months named

    private var large: some View {
        let columns = HeatmapGrid.weeks(52, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let older = Array(columns.prefix(26))
        let recent = Array(columns.suffix(columns.count - older.count))
        let yearCount = HeatmapGrid.workouts(in: columns.flatMap { $0 })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                title("Training")
                Spacer(minLength: 0)
                footer("Last 52 weeks")
            }
            YearBands(older: older, recent: recent, calendar: calendar)
            HStack(alignment: .firstTextBaseline) {
                yearTotal(yearCount, entry.snap == nil ? nil : "in 52 weeks")
                Spacer(minLength: 0)
                Legend()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Extra large portrait (iOS 27): twelve months

    private var year: some View {
        let months = HeatmapGrid.months(12, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let total = HeatmapGrid.workouts(in: months.flatMap(\.cells))
        let rows = stride(from: 0, to: months.count, by: 3).map { Array(months[$0..<min($0 + 3, months.count)]) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                title("Training")
                Spacer(minLength: 0)
                footer("Last 12 months")
            }
            VStack(spacing: 12) {
                ForEach(rows.indices, id: \.self) { r in
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(rows[r]) { month in
                            MonthBlock(month: month, isCurrent: month.id == months.last?.id)
                        }
                    }
                }
            }
            HStack(alignment: .firstTextBaseline) {
                yearTotal(total, entry.snap == nil ? nil : "in 12 months")
                Spacer(minLength: 0)
                Legend()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Pieces

    private func title(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(HeatColors.muted)
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(HeatColors.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    /// "12 workouts this month · 143 in 52 weeks".
    private func yearTotal(_ count: Int, _ span: String?) -> some View {
        let text = span.map { "\(monthLine) · \(count) \($0)" } ?? monthLine
        return footer(text)
    }
}

/// A grid of day squares, rows top to bottom, sized to fit the space it's
/// given. Nil leaves a gap (outside a month).
private struct HeatGrid: View {
    let rows: [[HeatCell?]]
    var alignment: Alignment = .center

    var body: some View {
        GeometryReader { g in
            let rowCount = max(1, rows.count)
            let columnCount = max(1, rows.map(\.count).max() ?? 1)
            let step = max(2, min(g.size.width / CGFloat(columnCount), g.size.height / CGFloat(rowCount)))
            HeatGridBody(rows: rows, step: step)
                .frame(width: g.size.width, height: g.size.height, alignment: alignment)
        }
    }
}

/// The squares at a given step (square plus gap).
private struct HeatGridBody: View {
    let rows: [[HeatCell?]]
    let step: CGFloat

    var body: some View {
        let gap = max(1, step * 0.2)
        let side = step - gap
        VStack(spacing: gap) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(rows[r].indices, id: \.self) { c in
                        if let cell = rows[r][c] {
                            HeatSquare(cell: cell, side: side)
                        } else {
                            Color.clear.frame(width: side, height: side)
                        }
                    }
                }
            }
        }
    }
}

/// The large widget's year: two bands of 26 weeks, each with the month
/// names over the weeks they begin in. Sized to the width and centred as
/// one block in the height left, so the bands don't float apart.
private struct YearBands: View {
    let older: [[HeatCell]]
    let recent: [[HeatCell]]
    let calendar: Calendar

    private static let labelHeight: CGFloat = 11
    private static let labelGap: CGFloat = 3
    private static let bandGap: CGFloat = 12

    var body: some View {
        GeometryReader { g in
            let columns = CGFloat(max(1, older.count, recent.count))
            let byHeight = (g.size.height - Self.bandGap - 2 * (Self.labelHeight + Self.labelGap)) / 14
            let step = max(2, min(g.size.width / columns, byHeight))
            VStack(alignment: .leading, spacing: Self.bandGap) {
                band(older, step: step)
                band(recent, step: step)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
        }
    }

    private func band(_ columns: [[HeatCell]], step: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Self.labelGap) {
            ZStack(alignment: .topLeading) {
                // The last column has no room for a name.
                ForEach(HeatmapGrid.monthStarts(columns, calendar: calendar).filter { $0.column < columns.count - 1 }) { mark in
                    Text(mark.date.formatted(.dateTime.month(.abbreviated)).uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(HeatColors.muted)
                        .fixedSize()
                        .offset(x: CGFloat(mark.column) * step)
                }
            }
            .frame(height: Self.labelHeight, alignment: .topLeading)
            HeatGridBody(rows: HeatmapGrid.rows(columns), step: step)
        }
    }
}

/// As many weeks as fill the width at the height given (between `fewest`
/// and `most`), a week a column.
private struct WeeksGrid: View {
    let snapshot: HeatmapSnapshot?
    let calendar: Calendar
    let now: Date
    let fewest: Int
    let most: Int

    var body: some View {
        GeometryReader { g in
            let step = max(2, g.size.height / 7)
            let fit = Int(g.size.width / step)
            let count = min(most, max(fewest, fit))
            let columns = HeatmapGrid.weeks(count, snapshot: snapshot, calendar: calendar, now: now)
            HeatGrid(rows: HeatmapGrid.rows(columns), alignment: .leading)
                .frame(width: g.size.width, height: g.size.height)
        }
    }
}

/// One month in the twelve months view: its short name over its grid,
/// always six rows tall so the months line up.
private struct MonthBlock: View {
    let month: HeatMonth
    let isCurrent: Bool

    var body: some View {
        let padded = month.rows + Array(repeating: Array(repeating: HeatCell?.none, count: 7), count: max(0, 6 - month.rows.count))
        VStack(alignment: .leading, spacing: 4) {
            Text(month.start.formatted(.dateTime.month(.abbreviated)).uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(isCurrent ? Color.white : HeatColors.muted)
            HeatGrid(rows: padded, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The three greens and the record dot, small, for the bigger sizes.
private struct Legend: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { tier in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(HeatColors.trained(tier))
                    .frame(width: 8, height: 8)
            }
            Circle().fill(HeatColors.gold).frame(width: 5, height: 5).padding(.leading, 4)
            Text("Record").font(.caption2.weight(.semibold)).foregroundStyle(HeatColors.muted)
        }
        .accessibilityHidden(true)
    }
}

/// One day. On a tinted or clear Home Screen the greens become steps of
/// opacity, so the depth still reads, and the record dot takes the accent.
private struct HeatSquare: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let cell: HeatCell
    let side: CGFloat

    private var fullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(1.5, side * 0.22), style: .continuous)
        ZStack {
            shape.fill(fill)
            if cell.level == .record {
                Circle()
                    .fill(fullColor ? HeatColors.gold : Color.white)
                    .frame(width: max(3, side * 0.36), height: max(3, side * 0.36))
                    .widgetAccentable()
            }
            if cell.isToday {
                shape.strokeBorder(fullColor ? HeatColors.today : Color.white, lineWidth: max(1, side * 0.1))
            }
        }
        .frame(width: side, height: side)
    }

    private var fill: Color {
        switch cell.level {
        case .future:
            return fullColor ? HeatColors.future : Color.white.opacity(0.04)
        case .rest:
            return fullColor ? HeatColors.rest : Color.white.opacity(0.12)
        case .trained, .record:
            if fullColor { return HeatColors.trained(cell.tier) }
            switch cell.tier {
            case ...1: return Color.white.opacity(0.35)
            case 2: return Color.white.opacity(0.6)
            default: return Color.white.opacity(0.85)
            }
        }
    }
}
