import SwiftUI
import WidgetKit

// The training heatmap on the Home Screen, in the widgets' language: the
// BRUUT header, the count as the hero, one green for a day trained, gold
// for a record day, today ringed. Small shows ten weeks, medium 22, large
// the last 52 weeks in two bands, and iOS 27's extra-large portrait size
// the last twelve months. A tap opens the workout calendar. On a tinted or
// clear Home Screen the days become steps of opacity (deeper for bigger
// days, as the Profile heatmap grades them) and a record keeps its dot.

private enum HeatColors {
    static let rest = Color.white.opacity(0.1)
    static let trained = WidgetStyle.green
    static let record = WidgetStyle.gold
    static let today = Color.white
    static let muted = WidgetStyle.muted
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
        HeatmapEntry(date: .now, snap: TrainingMode.featuresOn ? HeatmapSnapshot.sample(now: .now) : nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeatmapEntry) -> Void) {
        let now = Date.now
        completion(HeatmapEntry(date: now, snap: context.isPreview && TrainingMode.featuresOn ? HeatmapSnapshot.sample(now: now) : HeatmapSnapshot.load()))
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
        // Xcode 26's SDK explicitly marks this family unavailable on iOS.
        #if compiler(>=6.4)
        if #available(iOS 27, *) { list.append(.systemExtraLargePortrait) }
        #endif
        return list
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: HeatmapSnapshot.widgetKind, provider: HeatmapProvider()) { entry in
            HeatmapWidgetView(entry: entry)
                .containerBackground(for: .widget) { CardBackground() }
                .widgetURL(BruutScreen.calendar.url)
        }
        .configurationDisplayName("Heatmap")
        .description("Every day you trained in green, record days in gold, and the count.")
        .supportedFamilies(Self.families)
        .contentMarginsDisabled()
    }
}

struct HeatmapWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: HeatmapEntry

    private var fullColor: Bool { renderingMode == .fullColor }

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
            #if compiler(>=6.4)
            if #available(iOS 27, *), family == .systemExtraLargePortrait {
                year
            } else {
                standard
            }
            #else
            standard
            #endif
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

    /// Workouts and record days across the squares shown.
    private func totals(_ columns: [[HeatCell]]) -> (workouts: Int, records: Int) {
        let cells = columns.flatMap { $0 }
        return (HeatmapGrid.workouts(in: cells), cells.filter { $0.level == .record }.count)
    }

    private var monthTag: String { entry.date.formatted(.dateTime.month(.abbreviated)) }

    // MARK: Small (22): twelve weeks, the count under them

    private var small: some View {
        let columns = HeatmapGrid.weeks(12, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let count = totals(columns).workouts
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "12 weeks") }
            VStack(alignment: .leading, spacing: 0) {
                HeatGridBody(rows: HeatmapGrid.rows(columns), step: 8.5)
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    NumberText("\(count)", size: WS.numberStat)
                    BodyText(entry.snap == nil ? "Open Bruut" : (count == 1 ? "workout" : "workouts"), color: HeatColors.muted)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
    }

    // MARK: Medium (16): the year's count as the hero, the last 20 weeks beside it

    private var medium: some View {
        let year = HeatmapGrid.weeks(52, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let columns = Array(year.suffix(20))
        let t = totals(year)
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "52 weeks") }
            HStack(alignment: .bottom, spacing: 12) {
                hero(t.workouts, records: t.records, size: WS.numberHero)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    LabelText("Last 20 weeks")
                    HeatGridBody(rows: HeatmapGrid.rows(columns), step: 8)
                }
            }
            .padding(.horizontal, WS.margin)
            .padding(.bottom, WS.margin)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    // MARK: Large: the last 52 weeks in two bands of 26, months named

    private var large: some View {
        let columns = HeatmapGrid.weeks(52, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let older = Array(columns.prefix(26))
        let recent = Array(columns.suffix(columns.count - older.count))
        let t = totals(columns)
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "52 weeks") }
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .bottom) {
                    hero(t.workouts, records: t.records, size: WS.numberHero)
                    Spacer(minLength: 0)
                    Legend()
                }
                YearBands(older: older, recent: recent, calendar: calendar)
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 14)
            .padding(.bottom, WS.margin)
        }
    }

    // MARK: Extra large portrait (iOS 27): twelve months

    private var year: some View {
        let months = HeatmapGrid.months(12, snapshot: entry.snap, calendar: calendar, now: entry.date)
        let cells = months.flatMap(\.cells)
        let total = HeatmapGrid.workouts(in: cells)
        let records = cells.filter { $0.level == .record }.count
        let rows = stride(from: 0, to: months.count, by: 3).map { Array(months[$0..<min($0 + 3, months.count)]) }
        return VStack(spacing: 0) {
            CardHeader { TagText(text: "12 months") }
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .bottom) {
                    hero(total, records: records, size: WS.numberHero)
                    Spacer(minLength: 0)
                    Legend()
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
            }
            .padding(.horizontal, WS.margin)
            .padding(.top, 14)
            .padding(.bottom, WS.margin)
        }
    }

    // MARK: Pieces

    /// "131 workouts · 9 record days", the count big.
    private func hero(_ count: Int, records: Int, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NumberText("\(count)", size: size)
            Text(entry.snap == nil ? "Open Bruut" : (count == 1 ? "workout" : "workouts"))
                .font(WS.text(WS.t13))
                .foregroundStyle(HeatColors.muted)
                .lineLimit(1)
            if records > 0 {
                HStack(spacing: 5) {
                    PlateGlyph(size: 13, color: fullColor ? HeatColors.record : .white)
                        .widgetAccentable()
                    Text("\(records) record \(records == 1 ? "day" : "days")")
                        .font(WS.text(WS.t13, .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.top, 2)
            }
        }
        .fixedSize()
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

    private static let labelHeight: CGFloat = 13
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
                // The last two columns have no room for a name.
                ForEach(HeatmapGrid.monthStarts(columns, calendar: calendar).filter { $0.column < columns.count - 2 }) { mark in
                    Text(mark.date.formatted(.dateTime.month(.abbreviated)).uppercased())
                        .font(.system(size: 11, weight: .bold))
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

/// Trained and record, small, for the bigger sizes.
private struct Legend: View {
    var body: some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(HeatColors.trained).frame(width: 8, height: 8)
            Text("Trained").font(.caption2.weight(.semibold)).foregroundStyle(HeatColors.muted)
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(HeatColors.record).frame(width: 8, height: 8)
                .padding(.leading, 4)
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
            if cell.level == .record, !fullColor {
                Circle()
                    .fill(Color.white)
                    .frame(width: max(3, side * 0.36), height: max(3, side * 0.36))
                    .widgetAccentable()
            }
            if cell.isToday {
                shape.strokeBorder(HeatColors.today, lineWidth: max(1, side * 0.16))
            }
        }
        .frame(width: side, height: side)
    }

    private var fill: Color {
        switch cell.level {
        case .future:
            return .clear
        case .rest:
            return fullColor ? HeatColors.rest : Color.white.opacity(0.12)
        case .record where fullColor:
            return HeatColors.record
        case .trained, .record:
            if fullColor { return HeatColors.trained }
            switch cell.tier {
            case ...1: return Color.white.opacity(0.35)
            case 2: return Color.white.opacity(0.6)
            default: return Color.white.opacity(0.85)
            }
        }
    }
}
