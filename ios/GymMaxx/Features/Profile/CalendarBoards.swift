import SwiftUI

// The calendar's pieces of the board language (the kit itself is in
// DesignSystem/Board.swift and Bands.swift): the day's colours on the
// month grid, the counts strip at the top of a calendar board, the picked
// day in the Ink look, and the day's words.

extension BoardPalette {
    /// The day number on a square: white on the faintest green, dark ink on
    /// the brighter two and on gold, all above 4.5:1.
    static func number(_ level: HeatmapDay.Level, tier: Int, emphasised: Bool) -> Color {
        switch level {
        case .record: goldInk
        case .trained: tier <= 1 ? Color.white.opacity(0.94) : greenInk
        case .rest: emphasised ? Color.white : BruutColor.grey1
        case .future: emphasised ? Color.white : Sprint.faint.opacity(0.6)
        }
    }

    static func band(_ band: HeatmapDay.Band) -> Color {
        switch band {
        case .trained: Sprint.done
        case .record: BruutColor.gold
        case .rest: steel
        case .today, .future: neutral
        }
    }

    static func ink(_ band: HeatmapDay.Band) -> Color {
        switch band {
        case .trained: greenInk
        case .record: goldInk
        case .rest, .today, .future: Color.white
        }
    }
}

// MARK: - The counts strip

/// One count in a `StatStrip`.
struct StripStat: Identifiable {
    /// What sits beside the count: the week's ring (progress that closes)
    /// or the record plate (beside the label).
    enum Mark { case nothing, ring(Double), plate }

    let id: String
    let value: String
    let label: String
    var tint: Color = .white
    var mark: Mark = .nothing
    /// What VoiceOver reads; "value label" when nil.
    var spoken: String? = nil
}

/// The counts at the top of a calendar board (the owner's option A): equal
/// columns split by hairlines, each count centred in its column over its
/// caps label, the Profile header's order. The week's count carries its
/// 18 pt ring, the records count the plate. At accessibility sizes it
/// stacks into one row a count, number then label, left-aligned.
struct StatStrip: View {
    let stats: [StripStat]
    var valueSize: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            stacked
        } else {
            columns
        }
    }

    private var columns: some View {
        HStack(alignment: .center, spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 {
                    Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                }
                cell(stats[i])
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 12)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func cell(_ s: StripStat) -> some View {
        VStack(alignment: .center, spacing: 3) {
            HStack(alignment: .center, spacing: 5) {
                Text(s.value)
                    .bigNumber(valueSize, .heavy)
                    .foregroundStyle(s.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                ring(s.mark)
            }
            HStack(spacing: 4) {
                plate(s)
                Text(s.label)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .textCase(.uppercase)
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.spoken ?? "\(s.value) \(s.label)")
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 { BoardRule() }
                row(stats[i])
            }
        }
    }

    private func row(_ s: StripStat) -> some View {
        HStack(alignment: .center, spacing: Space.g2) {
            Text(s.value)
                .bigNumber(valueSize, .heavy)
                .foregroundStyle(s.tint)
                .lineLimit(1)
            ring(s.mark)
            plate(s)
            Text(s.label)
                .font(.subheadline.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.spoken ?? "\(s.value) \(s.label)")
    }

    @ViewBuilder
    private func ring(_ mark: StripStat.Mark) -> some View {
        switch mark {
        case .ring(let progress): ProgressRing(progress: progress, size: .inline)
        case .nothing, .plate: EmptyView()
        }
    }

    @ViewBuilder
    private func plate(_ s: StripStat) -> some View {
        switch s.mark {
        case .plate: BoardPlate(size: 10, color: s.tint)
        case .nothing, .ring: EmptyView()
        }
    }
}

// MARK: - The picked day

/// The picked day in the Ink look (never a fill): the date and its
/// workouts as the header tag, the state as a word in its colour with an
/// 18 pt mark on the right (a closed ring for trained, the plate for a
/// record, the moon for rest), then what the day held: a trained day's
/// sets, pounds and minutes as a strip, a record day's record set in gold,
/// a rest day's week against the target.
struct DayBand: View {
    let day: HeatmapDay
    /// The line under the header on a day with no strip; what VoiceOver
    /// reads after the state.
    let line: String
    /// "2 workouts" on a trained day, "Week 50" otherwise.
    let tag: String

    var body: some View {
        let kind = Self.kind(day.band)
        VStack(spacing: 0) {
            BoardHeader {
                Text(headerTag)
                    .boardTag()
                    .minimumScaleFactor(0.7)
            } trailing: {
                HStack(spacing: 6) {
                    MarkView(mark: Self.mark(kind), size: .inline)
                    Text(day.bandTitle)
                        .boardTag(14)
                        .foregroundStyle(StateTone.tint(kind))
                }
                .fixedSize()
            }
            content(kind)
        }
        .boardCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.spokenDate). \(day.bandTitle). \(line)")
        .accessibilityIdentifier("dayBand")
    }

    /// "Wed 16 Dec · 2 workouts"; the date alone on a day off.
    private var headerTag: String {
        let date = day.isToday ? "Today · \(day.tagDate)" : day.tagDate
        return day.trained ? "\(date) · \(tag)" : date
    }

    @ViewBuilder
    private func content(_ kind: StateKind) -> some View {
        switch day.band {
        case .trained:
            StatStrip(stats: trainedStats)
        case .record:
            recordRow
        case .rest, .today, .future:
            Text(line)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(day.band == .rest ? Color.white : StateTone.line)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
        }
    }

    /// Sets, pounds lifted and minutes; a dash for what wasn't kept.
    private var trainedStats: [StripStat] {
        let minutes = day.duration.map { Int(($0 / 60).rounded()) }
        return [
            StripStat(id: "sets", value: day.sets > 0 ? "\(day.sets)" : "–",
                      label: day.sets == 1 ? "Set" : "Sets",
                      spoken: day.sets > 0 ? countLabel(day.sets, "set") : "Sets not kept"),
            StripStat(id: "volume", value: day.volume > 0 ? Units.whole(day.volume).grouped : "–", label: Units.current == .kg ? "Kg lifted" : "Lb lifted",
                      spoken: day.volume > 0 ? "\(Units.whole(day.volume).grouped) \(Units.current.spoken) lifted" : (Units.current == .kg ? "Weight not kept" : "Pounds not kept")),
            StripStat(id: "minutes", value: minutes.map { "\($0)" } ?? "–", label: "Min",
                      spoken: day.duration.map { WorkoutText.spokenDuration($0) } ?? "Time not kept")
        ]
    }

    /// The record set as the number, in gold, beside the plate.
    private var recordRow: some View {
        let record = Self.recordSet(day)
        return HStack(spacing: Space.g3) {
            MarkView(mark: .plate, size: .row)
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeLiftName.shown(record.lift))
                    .tTitle()
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                if let best = record.best {
                    Text(best)
                        .font(.numeralRow)
                        .foregroundStyle(BruutColor.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                if record.more > 0 {
                    Text("+ \(countLabel(record.more, "more record"))")
                        .tSub()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
    }

    /// The first record lift, its record set ("235 lb × 5") and how many
    /// other lifts set one. Older logs with no saved sets fall back to the
    /// day's record line.
    private static func recordSet(_ day: HeatmapDay) -> (lift: String, best: String?, more: Int) {
        let lifts = day.recordLifts
        guard let first = lifts.first else { return (day.recordLine(), nil, 0) }
        let summary = LiftSummary(first, style: day.styles[first.id] ?? .load, record: true)
        let best = (summary.recordSet ?? summary.top).map { summary.setText($0) }
        return (first.name, best, lifts.count - 1)
    }

    /// The kit's state for the day: today and days to come are neutral.
    static func kind(_ band: HeatmapDay.Band) -> StateKind {
        switch band {
        case .trained: .trained
        case .record: .record
        case .rest: .rest
        case .today, .future: .neutral
        }
    }

    /// A trained day closes its ring; a record shows the plate; the rest
    /// their disc.
    static func mark(_ kind: StateKind) -> StateMark {
        kind == .trained ? .ring(progress: 1) : .standard(kind)
    }
}

extension HeatmapDay {
    /// "Wed 16 Dec", the header tag's date.
    var tagDate: String { date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// "Wednesday, December 16", or "Today, Wednesday, December 16".
    var spokenDate: String {
        let when = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return isToday ? "Today, \(when)" : when
    }

    /// How each of the day's lifts reads its weight, by lowercased name.
    var styles: [String: SetStyle] {
        var out: [String: SetStyle] = [:]
        for name in liftNames { out[name.lowercased()] = SetStyle.of(name) }
        for g in recordLifts where out[g.id] == nil { out[g.id] = SetStyle.of(g.name) }
        return out
    }
}
