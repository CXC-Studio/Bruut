import SwiftUI

// Year in Iron: the year's training as pages, in the Progress pattern
// (design/bruut-ahead/DESIGN.md, "Progress"): a pushed black page with the
// back header, then one page at a time, each a huge number, the word
// beside it and its state in colour, a sentence of maths, and the one
// thing that page is about. The pages are segments along the top with
// "PAGE 2 OF 7" and ‹ › circles, as the monthly recap pages its months;
// tap the right half (or swipe left) for the next, the left for the one
// before. Share is the header's circle, so there's no white button. Every
// number comes from YearInIronModel, which reads only what was saved; a
// page with nothing to show is left out. Records are gold; the year's days
// are the calendar's one green.

/// Pushes the Year in Iron for a year (the Progress tab's last door).
struct YearInIronLink: Hashable {
    let year: Int
}

struct YearInIronPage: View {
    let year: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recap: YearInIron?
    @State private var page = 0
    /// +1 going on, −1 going back, so the page slides the way you went.
    @State private var direction = 1
    @State private var card: Image?

    init(year: Int) {
        self.year = year
        _recap = State(initialValue: YearInIron.current(year: year))
    }

    /// The pages this year has data for. The share card rides in the
    /// header, so it isn't a page of its own.
    private var pages: [YearPage] { (recap?.pages ?? []).filter { $0 != .share } }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Year in Iron") {
                    if let recap { shareCircle(recap) }
                }
                .padding(.bottom, Space.g4)
                if let recap, !pages.isEmpty {
                    let list = pages
                    let current = list[min(page, list.count - 1)]
                    pageRow(count: list.count)
                        .padding(.bottom, Space.g3)
                    segments(count: list.count)
                        .padding(.bottom, Space.g6)
                    ZStack(alignment: .topLeading) {
                        pageView(current, recap)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(page)
                            .transition(pageTransition)
                    }
                    .clipped()
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture().onEnded { e in go(e.location.x < 120 ? -1 : 1) })
                    .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                        let w = v.translation.width, h = v.translation.height
                        guard (abs(w) > abs(h)), (abs(w) > 50) else { return }
                        go(w < 0 ? 1 : -1)
                    })
                    .accessibilityElement(children: .contain)
                    .accessibilityAction(named: "Next page") { go(1) }
                    .accessibilityAction(named: "Previous page") { go(-1) }
                    .accessibilityIdentifier("yearPage-\(page)")
                } else {
                    EmptyState(systemImage: "calendar", title: "No workouts in \(String(year))",
                               message: "Your year fills in as you log workouts.")
                        .padding(.top, Space.g6)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 2)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("yearInIronView")
        .task { renderCard() }
    }

    // MARK: Paging

    /// "2026 · PAGE 1 OF 7" caps, ‹ › as 32 pt circles on the right.
    private func pageRow(count: Int) -> some View {
        HStack {
            Caps(text: "\(String(year)) · Page \(min(page, count - 1) + 1) of \(count)")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("yearPageCount")
            Spacer()
            HStack(spacing: 8) {
                RoundArrow(forward: false, side: 32, enabled: page > 0, label: "Previous page") { go(-1) }
                    .accessibilityIdentifier("yearBack")
                RoundArrow(forward: true, side: 32, enabled: page < count - 1, label: "Next page") { go(1) }
                    .accessibilityIdentifier("yearNext")
            }
        }
    }

    /// The pages as segments, white up to this one.
    private func segments(count: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(i <= page ? Color.white : Color.white.opacity(0.1))
                    .frame(height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private var pageTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: direction > 0 ? .leading : .trailing).combined(with: .opacity))
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard pages.indices.contains(next) else { return }
        direction = delta
        Feel.selection()
        withAnimation(still ? nil : Motion.glide) { page = next }
    }

    // MARK: Pages

    @ViewBuilder private func pageView(_ p: YearPage, _ recap: YearInIron) -> some View {
        switch p {
        case .cover: YearCover(recap: recap)
        case .volume: YearVolume(recap: recap)
        case .topLift: YearTopLift(recap: recap)
        case .records: YearRecords(recap: recap)
        case .streak: YearStreak(recap: recap)
        case .habits: YearHabits(recap: recap)
        case .heatmap: YearDays(recap: recap)
        case .share: EmptyView()
        }
    }

    // MARK: Share

    private func shareText(_ recap: YearInIron) -> String {
        "My \(String(recap.year)) on Bruut: \(countLabel(recap.workouts, "workout")), \(WorkoutText.number(recap.volume)) lb lifted, \(countLabel(recap.records, "record"))."
    }

    /// The header's Share circle: the year as a story card.
    @ViewBuilder private func shareCircle(_ recap: YearInIron) -> some View {
        let label = Image(systemName: "square.and.arrow.up")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(width: 40, height: 40)
            .background(Sprint.s2, in: .circle)
            .contentShape(MinHitShape())
        Group {
            if let card {
                ShareLink(item: card, subject: Text("My \(String(recap.year)) in iron"), message: Text(shareText(recap)),
                          preview: SharePreview("Year in Iron \(String(recap.year))", image: card)) { label }
            } else {
                ShareLink(item: shareText(recap)) { label }
            }
        }
        .accessibilityLabel("Share your \(String(recap.year))")
        .accessibilityIdentifier("yearShare")
    }

    /// The year as a story-size picture (1080 by 1920).
    private func renderCard() {
        guard let recap, card == nil else { return }
        let renderer = ImageRenderer(content: YearShareCard(recap: recap).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }
}

// MARK: - The pages

/// "212 workouts / in 2026", the year in one sentence, and its months.
private struct YearCover: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            BigCount(number: "\(recap.workouts)", noun: recap.workouts == 1 ? "workout" : "workouts",
                     state: "in \(String(recap.year))", stateColor: Sprint.muted)
            MathLine(text: sentence, size: .body.weight(.semibold))
            YearMonthBars(counts: recap.months, highlight: recap.busiestMonth.map { $0 - 1 })
                .padding(.top, Space.g3)
            Text("Tap the right side for the next page.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.faint)
        }
    }

    /// "**94 days** trained, **812k lb** moved and **13 records**." (records gold).
    private var sentence: Text {
        let days = Text(countLabel(recap.daysTrained, "day")).foregroundStyle(Color.white).bold()
        let lb = Text("\(WorkoutText.compact(recap.volume)) lb").foregroundStyle(Color.white).bold()
        guard recap.records > 0 else { return Text("\(days) trained and \(lb) moved.") }
        let records = Text(countLabel(recap.records, "record")).foregroundStyle(Sprint.gold).bold()
        return Text("\(days) trained, \(lb) moved and \(records).")
    }
}

/// "812k lb / moved", what that weighs like, and a workout's share.
private struct YearVolume: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            BigCount(number: WorkoutText.compact(recap.volume), noun: "lb", state: "moved", stateColor: Sprint.muted)
                .accessibilityLabel("\(WorkoutText.number(recap.volume)) pounds moved")
            if let c = recap.comparison {
                MathLine(text: Text("That's about \(Text(c.phrase).foregroundStyle(Color.white).bold())."),
                         size: .body.weight(.semibold))
            }
            StatsRow(stats: [AheadStat(value: WorkoutText.number(recap.volume / max(1, recap.workouts)), word: "lb a workout"),
                             AheadStat(value: "\(recap.workouts)", word: recap.workouts == 1 ? "workout" : "workouts")])
            TileRule()
            VStack(alignment: .leading, spacing: Space.g2) {
                if let c = recap.comparison {
                    Text(c.reference.fact)
                }
                Text("A dumbbell pair counts both bells, and a bodyweight set your body weight.")
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Sprint.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "186 sets / of Bench Press", the lift on a tile.
private struct YearTopLift: View {
    let recap: YearInIron

    var body: some View {
        if let top = recap.topLift {
            VStack(alignment: .leading, spacing: Space.g4) {
                BigCount(number: "\(top.sets)", noun: top.sets == 1 ? "set" : "sets",
                         state: "your most trained", stateColor: Sprint.green)
                MathLine(text: Text("\(Text(top.name).foregroundStyle(Color.white).bold()), across \(countLabel(top.workouts, "workout")). More sets than any other lift."),
                         size: .body.weight(.semibold))
                HStack(spacing: Space.g3) {
                    LiftThumb(name: top.name, glyph: LiftKit.lift(named: top.name)?.glyph ?? .barbell, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(top.name).wide(.name).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.7)
                        Text("\(countLabel(top.sets, "set")) · \(countLabel(top.workouts, "workout"))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Sprint.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .aheadTile()
            }
        }
    }
}

/// "13 records / on 6 lifts" in gold, the best month, the biggest jumps.
private struct YearRecords: View {
    let recap: YearInIron

    var body: some View {
        let lifts = Set(recap.plates.map { $0.lift.lowercased() }).count
        VStack(alignment: .leading, spacing: Space.g4) {
            BigCount(number: "\(recap.records)", noun: recap.records == 1 ? "record" : "records",
                     state: "on \(countLabel(lifts, "lift"))", stateColor: Sprint.muted, numberColor: Sprint.gold)
            if let line = bestMonth {
                MathLine(text: line, size: .body.weight(.semibold))
            }
            if !recap.improvements.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ProgressCaps(text: "Biggest jumps")
                        .padding(.bottom, Space.g2)
                    ForEach(Array(recap.improvements.enumerated()), id: \.offset) { i, item in
                        HStack(spacing: Space.g3) {
                            PlateMark(size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.lift).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white).lineLimit(1)
                                Text("\(item.from) → \(item.to)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Sprint.muted)
                                    .monospacedDigit()
                            }
                            Spacer(minLength: Space.g2)
                            Text(item.gain).wide(.row).foregroundStyle(Sprint.gold).lineLimit(1).fixedSize()
                        }
                        .frame(minHeight: 46)
                        .overlay(alignment: .bottom) { if i < recap.improvements.count - 1 { TileRule() } }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    /// "**November** was your best month for them: 5." (the count gold).
    private var bestMonth: Text? {
        let cal = TrainingLog.calendar
        let byMonth = Dictionary(grouping: recap.plates, by: { cal.component(.month, from: $0.date) })
        guard let best = byMonth.max(by: { a, b in a.value.count == b.value.count ? a.key > b.key : a.value.count < b.value.count }),
              let date = best.value.first?.date else { return nil }
        let month = Text(date.formatted(.dateTime.month(.wide))).foregroundStyle(Color.white).bold()
        let count = Text(countLabel(best.value.count, "record")).foregroundStyle(Sprint.gold).bold()
        return Text("\(month) was your best month, with \(count).")
    }
}

/// "11 weeks / on target", your longest run, and the busiest month.
private struct YearStreak: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if recap.longestStreak > 0 {
                BigCount(number: "\(recap.longestStreak)", noun: recap.longestStreak == 1 ? "week" : "weeks",
                         state: "on target", stateColor: Sprint.green)
            } else if let m = recap.busiestMonth {
                BigCount(number: "\(recap.months[m - 1])", noun: recap.months[m - 1] == 1 ? "workout" : "workouts",
                         state: recap.busiestMonthName ?? "", stateColor: Sprint.muted)
            }
            if let m = recap.busiestMonth, let name = recap.busiestMonthName {
                let lead = recap.longestStreak > 0 ? "Your longest run in a row. " : ""
                MathLine(text: Text("\(lead)\(Text(name).foregroundStyle(Color.white).bold()) was your busiest month, with \(countLabel(recap.months[m - 1], "workout"))."),
                         size: .body.weight(.semibold))
                YearMonthBars(counts: recap.months, highlight: m - 1)
                    .padding(.top, Space.g3)
            }
        }
    }
}

/// "16 Mondays / your day", the time of day, the week as bars.
private struct YearHabits: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if let day = recap.favouriteWeekday, let name = recap.favouriteWeekdayName {
                let n = recap.weekdays.first { $0.weekday == day }?.workouts ?? 0
                BigCount(number: "\(n)", noun: "\(name)s", state: "your day", stateColor: Sprint.green)
            }
            if let slot = recap.favouriteSlot {
                MathLine(text: Text("Mostly \(Text(slot.plural).foregroundStyle(Color.white).bold())\(recap.favouriteHourText.map { ", \($0)" } ?? "")."),
                         size: .body.weight(.semibold))
            }
            if recap.favouriteWeekday != nil {
                YearDayBars(days: recap.weekdays, highlight: recap.favouriteWeekday)
                    .padding(.top, Space.g3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dayLine)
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

/// "94 days / trained", every day of the year as a square.
private struct YearDays: View {
    let recap: YearInIron

    var body: some View {
        let recordDays = recap.heatmap.flatMap { $0 }.filter { $0.level == .record }.count
        VStack(alignment: .leading, spacing: Space.g4) {
            BigCount(number: "\(recap.daysTrained)", noun: recap.daysTrained == 1 ? "day" : "days",
                     state: "trained", stateColor: Sprint.green)
            MathLine(text: Text("Every day of \(String(recap.year)), a row a month. \(Text(countLabel(recordDays, "record day")).foregroundStyle(Sprint.gold).bold()) in gold."),
                     size: .body.weight(.semibold))
            YearHeatmapGrid(months: recap.heatmap)
                .padding(.top, Space.g2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Every day of \(String(recap.year)): \(countLabel(recap.daysTrained, "day")) trained, \(countLabel(recordDays, "record day")).")
        }
    }
}

// MARK: - Pieces

/// Workouts in each month as bars, white 42% with the busiest white, the
/// count over each and its letter under it.
private struct YearMonthBars: View {
    let counts: [Int]
    let highlight: Int?

    var body: some View {
        let peak = max(1, counts.max() ?? 1)
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(counts.indices, id: \.self) { i in
                let on = i == highlight
                VStack(spacing: 5) {
                    if counts[i] > 0 {
                        Text("\(counts[i])")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(on ? Color.white : Sprint.muted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(on ? Color.white : Color.white.opacity(counts[i] > 0 ? 0.42 : 0.06))
                        .frame(height: max(6, 80 * CGFloat(counts[i]) / CGFloat(peak)))
                    Text(letters.indices.contains(i) ? letters[i] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(on ? Color.white : Sprint.muted)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
            }
        }
        .frame(height: 120, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Workouts on each weekday, in the calendar's week order.
private struct YearDayBars: View {
    let days: [YearInIron.DayCount]
    let highlight: Int?

    var body: some View {
        let peak = max(1, days.map(\.workouts).max() ?? 1)
        let symbols = TrainingLog.calendar.veryShortStandaloneWeekdaySymbols
        HStack(alignment: .bottom, spacing: Space.g2) {
            ForEach(days, id: \.weekday) { d in
                let on = d.weekday == highlight
                VStack(spacing: 5) {
                    Text("\(d.workouts)")
                        .font(.wide(.micro))
                        .foregroundStyle(on ? Color.white : Sprint.muted)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(on ? Color.white : Color.white.opacity(d.workouts > 0 ? 0.42 : 0.06))
                        .frame(height: max(6, 90 * CGFloat(d.workouts) / CGFloat(peak)))
                    Text(symbols.indices.contains(d.weekday - 1) ? symbols[d.weekday - 1] : "")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(on ? Color.white : Sprint.muted)
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .frame(height: 140, alignment: .bottom)
    }
}

/// The year as twelve rows of days, a month a row: the calendar's one
/// green for a day trained, gold for a record day, white 4.5% for a rest
/// day, fainter for days to come.
struct YearHeatmapGrid: View {
    let months: [[YearCell]]
    var gap: CGFloat = 2

    var body: some View {
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        VStack(spacing: gap) {
            ForEach(months.indices, id: \.self) { m in
                HStack(spacing: gap) {
                    Text(letters.indices.contains(m) ? letters[m] : "")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.muted)
                        .dynamicTypeSize(...DynamicTypeSize.large)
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
        case .future: Color.white.opacity(0.02)
        case .rest: Color.white.opacity(0.045)
        case .trained: Sprint.green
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
