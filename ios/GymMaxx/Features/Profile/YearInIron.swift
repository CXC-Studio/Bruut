import SwiftUI

// Year in Iron: the year's training as pages of boards on black. Tap the
// right of the screen (or Next, or swipe left) to go on, the left to go
// back. Every number comes from YearInIronModel, which reads only what
// was saved; a page with nothing to show is left out. Records are said in
// gold; the year's days are the calendar's green squares. The share page
// carries the one primary action.

struct YearInIronView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: YearInIron

    @State private var page = 0
    /// +1 going on, −1 going back, so the page slides the way you went.
    @State private var direction = 1
    @State private var card: Image?

    private var pages: [YearPage] { recap.pages }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let list = pages
        let current = list[min(page, list.count - 1)]
        VStack(alignment: .leading, spacing: Space.g3) {
            YearProgress(count: list.count, page: page)
                .padding(.top, Space.g2)

            HStack(spacing: Space.g3) {
                Text("Your \(String(recap.year))")
                    .boardTag()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                IconButton(systemName: "xmark", label: "Close Year in Iron") { dismiss() }
                    .accessibilityIdentifier("yearClose")
            }

            ScrollView {
                pageView(current, number: page + 1, of: list.count)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.g1)
                    .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .id(page)
            .transition(pageTransition)
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { e in
                go(e.location.x < 110 ? -1 : 1)
            })
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                let w = v.translation.width, h = v.translation.height
                guard (abs(w) > abs(h)), (abs(w) > 50) else { return }
                go(w < 0 ? 1 : -1)
            })
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Next page") { go(1) }
            .accessibilityAction(named: "Previous page") { go(-1) }
            .accessibilityIdentifier("yearPage-\(page)")

            HStack(spacing: Space.g3) {
                if current == .share {
                    shareButton
                } else if page > 0 {
                    Button("Back") { go(-1) }
                        .buttonStyle(.sprint(.secondary, .large))
                        .accessibilityIdentifier("yearBack")
                }
                Button(page == list.count - 1 ? "Done" : "Next") {
                    if page == list.count - 1 { dismiss() } else { go(1) }
                }
                .buttonStyle(.sprint(.secondary, .large))
                .accessibilityIdentifier("yearNext")
            }
            .padding(.bottom, Space.g3)
        }
        .padding(.horizontal, Space.gutter)
        .bruutBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yearInIronView")
        .task { renderCard() }
    }

    private var pageTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: direction > 0 ? .leading : .trailing).combined(with: .opacity))
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0 else { return }
        guard next < pages.count else { dismiss(); return }
        direction = delta
        Feel.selection()
        withAnimation(still ? nil : Motion.glide) { page = next }
    }

    // MARK: Pages

    @ViewBuilder private func pageView(_ p: YearPage, number: Int, of total: Int) -> some View {
        let count = "\(number) of \(total)"
        switch p {
        case .cover: CoverPage(recap: recap, count: count)
        case .volume: VolumePage(recap: recap, count: count)
        case .topLift: TopLiftPage(recap: recap, count: count)
        case .records: RecordsPage(recap: recap, count: count)
        case .streak: StreakPage(recap: recap, count: count)
        case .habits: HabitsPage(recap: recap, count: count)
        case .heatmap: HeatmapPage(recap: recap, count: count)
        case .share: SharePage(recap: recap, count: count, shareText: shareText)
        }
    }

    // MARK: Share

    private var shareText: String {
        "My \(String(recap.year)) on Bruut: \(countLabel(recap.workouts, "workout")), \(WorkoutText.number(recap.volume)) lb lifted, \(countLabel(recap.records, "record"))."
    }

    /// The share page's one action.
    @ViewBuilder private var shareButton: some View {
        Group {
            if let card {
                ShareLink(item: card, subject: Text("My \(String(recap.year)) in iron"), message: Text(shareText),
                          preview: SharePreview("Year in Iron \(String(recap.year))", image: card)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } else {
                ShareLink(item: shareText) { Label("Share", systemImage: "square.and.arrow.up") }
            }
        }
        .buttonStyle(.sprint(.primary, .large))
        .accessibilityIdentifier("yearShare")
    }

    /// The closing card as a story-size picture (1080 by 1920).
    private func renderCard() {
        let renderer = ImageRenderer(content: YearShareCard(recap: recap).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }
}

// MARK: - Page frame

/// The pages as segments across the top: white up to this one.
private struct YearProgress: View {
    let count: Int
    let page: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                Rectangle()
                    .fill(i <= page ? Color.white : Color.white.opacity(0.12))
                    .frame(height: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One page's board: its tag, "2 of 8" on the right, then the content on
/// the 14 pt inset.
private struct YearBoard<Content: View>: View {
    let tag: String
    let count: String
    @ViewBuilder var content: Content

    var body: some View {
        Board(tag) {
            Text(count).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
                .padding(.bottom, 14)
        }
    }
}

/// A plain board with a tag and no count, for a page's second board.
private struct YearSubBoard<Content: View>: View {
    let tag: String
    var trailing: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        Board(tag) {
            if !trailing.isEmpty {
                Text(trailing).boardTag(14).foregroundStyle(Sprint.muted)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A line under a hero number.
private struct YearLine: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Pages

private struct CoverPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        YearBoard(tag: "Year in Iron", count: count) {
            Text("Your year in iron")
                .font(.displayScreen)
                .textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HeroNumber(value: "\(recap.workouts)", unit: recap.workouts == 1 ? "workout" : "workouts")
            YearLine("On \(countLabel(recap.daysTrained, "day")) of the year. Here's what they added up to.")
        }
    }
}

private struct VolumePage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        VStack(spacing: Space.g3) {
            YearBoard(tag: "Lifted", count: count) {
                HeroNumber(value: WorkoutText.compact(recap.volume), unit: "lb")
                    .accessibilityLabel("\(WorkoutText.number(recap.volume)) pounds lifted")
                if let c = recap.comparison {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("That's about \(c.phrase).")
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        YearLine(c.reference.fact)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            YearSubBoard(tag: "A workout") {
                VStack(alignment: .leading, spacing: Space.g1) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(WorkoutText.number(recap.volume / max(1, recap.workouts)))
                            .font(.numeralRow)
                        Text("lb").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                    YearLine("A dumbbell pair counts both bells, and a bodyweight set your body weight.")
                }
                .padding(14)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct TopLiftPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        if let top = recap.topLift {
            YearBoard(tag: "Most trained", count: count) {
                HStack(spacing: Space.g3) {
                    LiftThumb(name: top.name, glyph: LiftKit.lift(named: top.name)?.glyph ?? .barbell, size: 44)
                    Text(top.name)
                        .font(.displaySection)
                        .textCase(.uppercase)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                HeroNumber(value: "\(top.sets)", unit: top.sets == 1 ? "set" : "sets")
                YearLine("Across \(countLabel(top.workouts, "workout")). More sets than any other lift this year.")
            }
        }
    }
}

private struct RecordsPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        VStack(spacing: Space.g3) {
            // The state said in gold, with the year's plates under it.
            if recap.records > 0 {
                Board("Records") {
                    Text(count).boardTag(14).foregroundStyle(Sprint.muted)
                } content: {
                    StateHeadline(kind: .record, title: countLabel(recap.records, "record"), line: bestMonthLine)
                    if !recap.plates.isEmpty {
                        HStack(spacing: -10) {
                            ForEach(recap.plates.prefix(6)) { _ in
                                GoldPlateView(compact: true).frame(width: 44, height: 44)
                            }
                        }
                        .padding(.horizontal, Space.g4)
                        .padding(.bottom, 14)
                        .accessibilityHidden(true)
                    }
                }
            }
            if !recap.improvements.isEmpty {
                YearSubBoard(tag: "Biggest jumps", trailing: recap.records > 0 ? "" : count) {
                    ForEach(Array(recap.improvements.enumerated()), id: \.offset) { i, item in
                        JumpRow(item: item, divider: i < recap.improvements.count - 1)
                    }
                }
            }
        }
    }

    /// "Best month: October, 9 records", from the year's plates.
    private var bestMonthLine: String? {
        let cal = TrainingLog.calendar
        let byMonth = Dictionary(grouping: recap.plates, by: { cal.component(.month, from: $0.date) })
        guard let best = byMonth.max(by: { a, b in a.value.count == b.value.count ? a.key > b.key : a.value.count < b.value.count }),
              let date = best.value.first?.date else { return nil }
        return "Best month: \(date.formatted(.dateTime.month(.wide))), \(countLabel(best.value.count, "record"))"
    }
}

/// One lift's jump this year: from, to, and the gain in gold.
private struct JumpRow: View {
    let item: YearInIron.Improvement
    let divider: Bool

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.lift).font(.subheadline.weight(.semibold))
                Text("\(item.from) → \(item.to)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
            }
            Spacer(minLength: Space.g2)
            Text(item.gain)
                .font(.numeralStat)
                .foregroundStyle(Sprint.gold)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StreakPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        VStack(spacing: Space.g3) {
            if recap.longestStreak > 0 {
                YearBoard(tag: "Consistency", count: count) {
                    HeroNumber(value: "\(recap.longestStreak)", unit: recap.longestStreak == 1 ? "week" : "weeks")
                    YearLine(recap.longestStreak == 1 ? "On target, your longest run." : "On target in a row, your longest run.")
                }
            }
            if let m = recap.busiestMonth, let name = recap.busiestMonthName {
                let line = "\(name) was your busiest month: \(countLabel(recap.months[m - 1], "workout"))."
                if recap.longestStreak > 0 {
                    YearSubBoard(tag: "By month") { months(m, line) }
                } else {
                    YearBoard(tag: "Your busiest month", count: count) {
                        MonthBars(counts: recap.months, highlight: m - 1).frame(height: 96)
                        YearLine(line)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func months(_ m: Int, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            MonthBars(counts: recap.months, highlight: m - 1).frame(height: 96)
            YearLine(line)
        }
        .padding(14)
        .accessibilityElement(children: .combine)
    }
}

private struct HabitsPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        VStack(spacing: Space.g3) {
            YearBoard(tag: "Your rhythm", count: count) {
                Text(recap.favouriteWeekdayName.map { "\($0)s" } ?? "When you train")
                    .font(.displayScreen)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if recap.favouriteWeekday != nil {
                    DayBars(days: recap.weekdays, highlight: recap.favouriteWeekday)
                        .frame(height: 110)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(dayLine)
                }
            }
            if let slot = recap.favouriteSlot {
                YearSubBoard(tag: "Time of day") {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Text("Mostly \(slot.plural)\(recap.favouriteHourText.map { ", \($0)" } ?? "").")
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(recap.slots.filter { $0.workouts > 0 }, id: \.slot) { s in
                            HStack(spacing: Space.g3) {
                                Text(s.slot.name).tSub().frame(width: 84, alignment: .leading)
                                Bar(value: Double(s.workouts) / Double(max(1, recap.workouts)),
                                    tint: s.slot == slot ? Color.white : Color.white.opacity(0.35), height: 6)
                                Text("\(s.workouts)")
                                    .font(.numeralMicro)
                                    .foregroundStyle(Sprint.muted)
                                    .frame(minWidth: 28, alignment: .trailing)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    private var dayLine: String {
        recap.weekdays.filter { $0.workouts > 0 }.map { d in
            let names = TrainingLog.calendar.standaloneWeekdaySymbols
            let name = names.indices.contains(d.weekday - 1) ? names[d.weekday - 1] : ""
            return "\(name) \(d.workouts)"
        }.joined(separator: ", ")
    }
}

private struct HeatmapPage: View {
    let recap: YearInIron
    let count: String

    var body: some View {
        YearBoard(tag: "The year in squares", count: count) {
            HeroNumber(value: "\(recap.daysTrained)", unit: recap.daysTrained == 1 ? "day trained" : "days trained")
            YearHeatmapGrid(months: recap.heatmap)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Every day of \(String(recap.year)): \(countLabel(recap.daysTrained, "day")) trained, \(countLabel(recap.records, "record")).")
            HStack(spacing: Space.g4) {
                legend(BoardPalette.restCell, "Rest")
                legend(BoardPalette.trained(2), "Trained")
                legend(Sprint.gold, "Record")
            }
            .accessibilityHidden(true)
            YearLine("Deeper green is a day that moved more weight.")
        }
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: Space.g1) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(label).tCap()
        }
    }
}

private struct SharePage: View {
    let recap: YearInIron
    let count: String
    let shareText: String

    var body: some View {
        YearBoard(tag: "Share your year", count: count) {
            YearLine("That was \(String(recap.year)). Here it is as a story card.")
            // The card at its export size, shown at 60%.
            YearShareCard(recap: recap)
                .frame(width: 360, height: 640)
                .scaleEffect(0.6)
                .frame(width: 216, height: 384)
                .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
                .sprintStroke(radius: Radius.card)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Share card: \(shareText)")
        }
    }
}

// MARK: - Pieces

/// Workouts in each month as bars, the busiest in white.
private struct MonthBars: View {
    let counts: [Int]
    let highlight: Int?

    var body: some View {
        let peak = max(1, counts.max() ?? 1)
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(counts.indices, id: \.self) { i in
                VStack(spacing: Space.g1) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(i == highlight ? Color.white : Color.white.opacity(0.35))
                        .frame(height: max(3, 70 * CGFloat(counts[i]) / CGFloat(peak)))
                    Text(letters.indices.contains(i) ? letters[i] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(i == highlight ? Color.white : Sprint.muted)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Workouts on each weekday, in the calendar's week order.
private struct DayBars: View {
    let days: [YearInIron.DayCount]
    let highlight: Int?

    var body: some View {
        let peak = max(1, days.map(\.workouts).max() ?? 1)
        let symbols = TrainingLog.calendar.veryShortStandaloneWeekdaySymbols
        HStack(alignment: .bottom, spacing: Space.g2) {
            ForEach(days, id: \.weekday) { d in
                VStack(spacing: Space.g1) {
                    Text("\(d.workouts)")
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(d.weekday == highlight ? Color.white : Sprint.muted)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(d.weekday == highlight ? Color.white : Color.white.opacity(0.35))
                        .frame(height: max(4, 64 * CGFloat(d.workouts) / CGFloat(peak)))
                    Text(symbols.indices.contains(d.weekday - 1) ? symbols[d.weekday - 1] : "")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(d.weekday == highlight ? Color.white : Sprint.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
    }
}

/// The year as twelve rows of days, a month a row: the calendar's green
/// in three strengths for a day trained (deeper for more weight), solid
/// gold for a record day, a faint square for a rest day.
struct YearHeatmapGrid: View {
    let months: [[YearCell]]
    var gap: CGFloat = 2

    var body: some View {
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        VStack(spacing: gap) {
            ForEach(months.indices, id: \.self) { m in
                HStack(spacing: gap) {
                    Text(letters.indices.contains(m) ? letters[m] : "")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: 12, alignment: .leading)
                    ForEach(0..<31, id: \.self) { d in
                        if months[m].indices.contains(d) {
                            YearDayCell(cell: months[m][d])
                        } else {
                            Color.clear.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct YearDayCell: View {
    let cell: YearCell

    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
    }

    private var fill: Color {
        switch cell.level {
        case .future: Color.white.opacity(0.035)
        case .rest: BoardPalette.restCell
        case .trained: BoardPalette.trained(cell.tier)
        case .record: Sprint.gold
        }
    }
}

/// The year as a 9:16 card: the big numbers, the most-trained lift and the
/// days grid. Flat black, a small wordmark.
struct YearShareCard: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                // The brand mark, red on the black card (fixed size).
                BrandWordmark(height: 14)
                Spacer()
                Text("Year in Iron").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Spacer(minLength: 0)
            Text(String(recap.year))
                .font(Self.figures(72))
                .foregroundStyle(Color.white)
            VStack(alignment: .leading, spacing: 8) {
                stat("\(recap.workouts)", recap.workouts == 1 ? "workout" : "workouts")
                stat(WorkoutText.compact(recap.volume), "lb lifted")
                stat("\(recap.daysTrained)", recap.daysTrained == 1 ? "day trained" : "days trained")
                if recap.records > 0 {
                    stat("\(recap.records)", recap.records == 1 ? "record" : "records", gold: true)
                }
                if recap.longestStreak > 0 {
                    stat("\(recap.longestStreak)", recap.longestStreak == 1 ? "week, longest streak" : "weeks, longest streak")
                }
            }
            if let top = recap.topLift {
                Text("Most trained: \(top.name)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            YearHeatmapGrid(months: recap.heatmap, gap: 1.5)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Sprint.bg)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    /// The display face for words (the wordmark, a lift's name) at a fixed
    /// size: the card is a picture, so it doesn't grow with the phone's
    /// text size. Never for numbers; those use `figures`.
    static func face(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .black).width(.condensed).italic()
    }

    /// The card's numbers at a fixed size: compressed, upright, fixed-width
    /// figures, like `Font.numeral` without the Dynamic Type scaling.
    static func figures(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .black).width(.compressed).monospacedDigit()
    }

    private func stat(_ value: String, _ label: String, gold: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value)
                .font(Self.figures(30))
                .foregroundStyle(gold ? Sprint.gold : Color.white)
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
        }
    }
}

// MARK: - Profile's entry

/// Profile's board for the year: open it when it's ready, or a quiet line
/// saying when it will be.
struct YearInIronCard: View {
    let status: YearInIronStatus
    /// Where the Year in Iron cover zooms out of the card, when Profile sets one up.
    var zoom: Namespace.ID? = nil
    let open: () -> Void

    var body: some View {
        switch status {
        case .hidden:
            EmptyView()
        case .ready(let year):
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    BoardHeader {
                        Text("Your \(String(year))").boardTag()
                    } trailing: {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Year in Iron")
                            .font(.displayScreen)
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("Your training year, page by page.").tSub()
                    }
                    .padding(14)
                }
                .boardCard()
                .contentShape(.rect)
                .zoomSource(ProfileZoom.yearInIron, in: zoom)
            }
            .pressFeel()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Year in Iron, your \(String(year)) in training")
            .accessibilityHint("Opens your year as pages")
            .accessibilityIdentifier("yearInIron")
        case .waiting(let year, let workouts, let needed):
            quiet("Year in Iron needs \(YearInIron.minimumWorkouts) workouts in \(String(year)). You've logged \(workouts), so \(needed) to go.")
        case .nextYear:
            quiet("Keep logging. Your first Year in Iron arrives in December.")
        }
    }

    private func quiet(_ text: String) -> some View {
        HStack(spacing: Space.g3) {
            DiscGlyph(kind: .neutral, size: .row)
            Text(text).tSub().fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .boardCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("yearInIronWaiting")
    }
}
