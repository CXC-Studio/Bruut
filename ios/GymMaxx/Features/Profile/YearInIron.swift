import SwiftUI

// Year in Iron (design/bruut-ahead/DESIGN.md, "Year in Iron";
// progress-page-year-1.png … -7.png, -year-share.png): a full-screen book
// over the tabs on the page background, × top left, seven page marks, "1 OF 7"
// and Next at the foot. Tap the right half, swipe or Next for the next
// page, the left half for the one before; Reduce Motion cross-fades. Every
// page is the tab's hero under the marks, then tiles. Every number comes
// from YearInIronModel, which reads only what was saved; records are
// gold, the days trained the calendar's one green.

/// Opens the Year in Iron for a year (the Progress tab's tile).
struct YearInIronLink: Hashable, Identifiable {
    let year: Int
    var id: Int { year }
}

/// The book's pages, in order.
enum YearBookPage: Int, CaseIterable {
    case months, pounds, topLift, records, streak, habits, days

    var title: String {
        switch self {
        case .months: "Workouts by month"
        case .pounds: Units.current == .kg ? "Kilograms moved" : "Pounds moved"
        case .topLift: "Most-trained lift"
        case .records: "Records"
        case .streak: "Longest streak"
        case .habits: "Favorite day"
        case .days: "Days trained"
        }
    }
}

struct YearInIronPage: View {
    let year: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("userName") private var name = ""
    @State private var recap: YearInIron?
    @State private var streak: [TrainingWeek]
    @State private var page = 0
    /// +1 going on, −1 going back, so the page slides the way you went.
    @State private var direction = 1
    @State private var card: Image?

    init(year: Int) {
        self.year = year
        let now = HomeDemo.now
        _recap = State(initialValue: YearInIron.current(year: year, now: now))
        let cal = TrainingLog.calendar
        let rest = (TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? []).map { Date(timeIntervalSince1970: $0) }
        let weeks = YearInIron.yearRange(year, calendar: cal).map {
            YearInIron.longestRunWeeks(logs: TrainingLog.logs, restDays: rest, target: TrainingLog.target, range: $0, now: now)
        } ?? []
        _streak = State(initialValue: weeks)
        // The screenshot walk opens a page by number (-yearPage 1 to 7).
        if Motion.uiTesting, let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-yearPage"),
           i + 1 < ProcessInfo.processInfo.arguments.count, let n = Int(ProcessInfo.processInfo.arguments[i + 1]) {
            _page = State(initialValue: min(6, max(0, n - 1)))
        }
    }

    /// The walk's share card stop: the card itself, full screen.
    private var showsCard: Bool { Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-yearShareCard") }

    private var pages: [YearBookPage] { YearBookPage.allCases }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        if showsCard, let recap {
            // The card at the size it's rendered (360 × 640 at 3×).
            YearShareCard(recap: recap, streak: streak.count, name: name)
                .frame(width: 360, height: 640)
                .clipShape(.rect(cornerRadius: 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Sprint.bg.ignoresSafeArea())
                .onAppear { ScreenStage.coverUp = true }
                .accessibilityIdentifier("yearShareCard")
        } else {
            book
        }
    }

    private var book: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            marks
                .padding(.top, 10)
            if let recap {
                GeometryReader { g in
                    ScrollView {
                        pageView(pages[page], recap, short: g.size.height < 560)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 22)
                            .padding(.bottom, 24)
                            .id(page)
                            .transition(pageTransition)
                            .frame(minHeight: g.size.height, alignment: .top)
                            .contentShape(.rect)
                            .onTapGesture(coordinateSpace: .local) { p in go(p.x < g.size.width / 3 ? -1 : 1) }
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                }
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                    let w = v.translation.width, h = v.translation.height
                    guard abs(w) > abs(h), abs(w) > 50 else { return }
                    go(w < 0 ? 1 : -1)
                })
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: "Next page") { go(1) }
                .accessibilityAction(named: "Previous page") { go(-1) }
                .accessibilityIdentifier("yearPage-\(page)")
                foot(recap)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    TrainCaps(text: "No workouts in \(String(year))")
                    Text("Your year fills in as you log workouts.")
                        .font(ProgressLook.line)
                        .foregroundStyle(ProgressLook.quiet)
                }
                .padding(16)
                .aheadTile()
                .padding(.top, 24)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g1)
        .padding(.bottom, Space.g2)
        .background(Sprint.bg.ignoresSafeArea())
        .bruutBackground()
        .statusFade(wash: false, height: 1100)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .accessibilityIdentifier("yearInIronView")
        .onAppear { if Motion.uiTesting { ScreenStage.coverUp = true } }
        .task { renderCard() }
    }

    // MARK: Chrome

    /// × top left, "Sat, Dec 26 · Year in Iron".
    private var header: some View {
        HStack(spacing: Space.g3) {
            HeaderCircle(systemName: "xmark", label: "Close") { dismiss() }
                .accessibilityIdentifier("yearClose")
            Text("\(Day.header(HomeDemo.now)) · Year in Iron")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Space.minHit)
    }

    /// Seven marks, white up to this page.
    private var marks: some View {
        HStack(spacing: 4) {
            ForEach(pages.indices, id: \.self) { i in
                Capsule()
                    .fill(i <= page ? Color.white : Color.white.opacity(0.28))
                    .frame(height: 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(pages.count)")
        .accessibilityIdentifier("yearPageCount")
    }

    /// "1 OF 7" and Next; on the last page the one white button, Share.
    @ViewBuilder
    private func foot(_ recap: YearInIron) -> some View {
        if page == pages.count - 1 {
            shareButton(recap)
                .padding(.top, 8)
        } else {
            HStack {
                TrainCaps(text: "\(page + 1) of \(pages.count)", color: Color.white.opacity(0.55))
                Spacer()
                Button { go(1) } label: {
                    HStack(spacing: 6) {
                        Text("Next")
                        Image(systemName: "chevron.right").font(ProgressLook.actionChevron)
                    }
                    .font(TrainLook.pill)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Sprint.s2, in: .capsule)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("yearNext")
            }
        }
    }

    private var pageTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: direction > 0 ? .leading : .trailing).combined(with: .opacity))
    }

    private func go(_ delta: Int) {
        jump(page + delta)
    }

    private func jump(_ next: Int) {
        guard pages.indices.contains(next), next != page else { return }
        direction = next > page ? 1 : -1
        Feel.selection()
        Motion.perform(Motion.travel, reduceMotion: reduceMotion) { page = next }
    }

    // MARK: Pages

    /// `short`: the page has under 560 pt above the foot (an iPhone SE),
    /// so the last page sets itself tighter to keep "Your year in four"
    /// clear of Share.
    @ViewBuilder private func pageView(_ p: YearBookPage, _ recap: YearInIron, short: Bool) -> some View {
        switch p {
        case .months: YearMonthsPage(recap: recap, streak: streak.count) { jump($0) }
        case .pounds: YearPoundsPage(recap: recap)
        case .topLift: YearTopLiftPage(recap: recap)
        case .records: YearRecordsPage(recap: recap)
        case .streak: YearStreakPage(recap: recap, weeks: streak)
        case .habits: YearHabitsPage(recap: recap)
        case .days: YearDaysPage(recap: recap, streak: streak.count, name: name, short: short)
        }
    }

    // MARK: Share

    private func shareText(_ recap: YearInIron) -> String {
        "My \(String(recap.year)) on Bruut: \(countLabel(recap.workouts, "workout")), \(WorkoutText.number(Units.whole(recap.volume))) \(Units.current.symbol) lifted, \(countLabel(recap.records, "record"))."
    }

    /// The one white button: the year as a story card.
    @ViewBuilder private func shareButton(_ recap: YearInIron) -> some View {
        let label = TrainGoLabel(title: "Share your year", icon: "square.and.arrow.up")
        Group {
            if let card {
                ShareLink(item: card, subject: Text("My \(String(recap.year)) in iron"), message: Text(shareText(recap)),
                          preview: SharePreview("Year in Iron \(String(recap.year))", image: card)) { label }
            } else {
                ShareLink(item: shareText(recap)) { label }
            }
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("Share your \(String(recap.year))")
        .accessibilityIdentifier("yearShare")
    }

    /// The year as a story-size picture (1080 by 1920), like the app's other story cards.
    private func renderCard() {
        guard let recap, card == nil else { return }
        let renderer = ImageRenderer(content: YearShareCard(recap: recap, streak: streak.count, name: name).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }
}

// MARK: - Shared pieces

/// A row on a book tile: the number tile, the name, the value, a chevron.
private struct BookRow: View {
    let lead: String
    let title: String
    let value: String
    var gold = false

    var body: some View {
        HStack(spacing: 12) {
            Text(lead)
                .font(TileType.number(13))
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 34)
                .background(Sprint.s2, in: .rect(cornerRadius: 11, style: .continuous))
            Text(title).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
            Spacer(minLength: 6)
            Text(value)
                .font(ProgressLook.rowValue)
                .tracking(-0.45)
                .foregroundStyle(gold ? Sprint.gold : Color.white)
                .lineLimit(1)
                .fixedSize()
            TileChevron()
        }
        .frame(minHeight: 50)
        .contentShape(.rect)
    }
}

/// A book tile: caps and a right word, then its content.
private struct BookTile<Content: View>: View {
    let caps: String
    var trailing: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgressTileHead(caps: caps, trailing: trailing)
            content
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .aheadTile()
    }
}

extension YearInIron {
    /// The log's calendar in the phone's language, for month and day names.
    static var named: Calendar {
        var c = TrainingLog.calendar
        c.locale = .autoupdatingCurrent
        return c
    }
}

private extension YearInIron {
    /// Weeks from the year's first workout to the end of its last one.
    var weeksTrained: Double {
        guard let first = firstWorkout else { return 1 }
        let end = min(HomeDemo.now, YearInIron.yearRange(year, calendar: TrainingLog.calendar)?.upperBound ?? HomeDemo.now)
        return max(1, end.timeIntervalSince(first) / (7 * 86_400))
    }

    /// "3.4": workouts a week since the first.
    var perWeek: String {
        let v = Double(workouts) / weeksTrained
        return v.formatted(.number.precision(.fractionLength(1)))
    }

    var monthNames: [String] { YearInIron.named.shortStandaloneMonthSymbols }
}

// MARK: - 1 · Workouts by month

private struct YearMonthsPage: View {
    let recap: YearInIron
    let streak: Int
    let open: (Int) -> Void

    var body: some View {
        let cal = TrainingLog.calendar
        let first = recap.firstWorkout.map { cal.component(.month, from: $0) - 1 } ?? 0
        let monthsTrained = recap.months.filter { $0 > 0 }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ProgressHero(number: "\(recap.workouts)", noun: recap.workouts == 1 ? "workout" : "workouts",
                             state: "in \(String(recap.year))")
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                YearPagesMark(width: 23, height: 32)
                    .padding(.top, 40)
            }
            monthBars(first: first)
                .padding(.top, 24)
            ProgressStats(stats: stats(monthsTrained: monthsTrained))
                .padding(.top, 18)
            BookTile(caps: "In this book") {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        Button { open(r.page.rawValue) } label: {
                            BookRow(lead: "\(r.page.rawValue + 1)", title: r.page.title, value: r.value, gold: r.page == .records)
                        }
                        .buttonStyle(BruutPressStyle())
                        .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                    }
                }
            }
            .padding(.top, 18)
        }
    }

    private var rows: [(page: YearBookPage, value: String)] {
        var out: [(page: YearBookPage, value: String)] = [(.pounds, "\(ProgressTileRules.shortPounds(Units.whole(recap.volume))) \(Units.current.symbol)")]
        if let top = recap.topLift { out.append((.topLift, top.name.split(separator: " ").first.map(String.init) ?? top.name)) }
        out.append((.records, "\(recap.plates.count)"))
        out.append((.streak, "\(streak) \(streak == 1 ? "wk" : "wks")"))
        if let day = recap.favouriteWeekday {
            let names = YearInIron.named.shortStandaloneWeekdaySymbols
            let d = names.indices.contains(day - 1) ? names[day - 1] : ""
            out.append((.habits, [d, recap.favouriteHour.map { YearInIron.hourText($0).uppercased() }].compactMap { $0 }.joined(separator: " ")))
        }
        out.append((.days, "\(recap.daysTrained)"))
        return out
    }

    private func stats(monthsTrained: Int) -> [ProgressStat] {
        var out: [ProgressStat] = []
        if let m = recap.busiestMonth {
            out.append(ProgressStat(value: "\(recap.months[m - 1])", word: "in \(recap.busiestMonthName ?? "")"))
        }
        out.append(ProgressStat(value: recap.perWeek, word: "a week"))
        out.append(ProgressStat(value: "\(monthsTrained)", word: monthsTrained == 1 ? "month" : "months"))
        return out
    }

    /// A bar a month, the busiest white, the months before your first
    /// workout a thin line under "BEFORE BRUUT".
    private func monthBars(first: Int) -> some View {
        let peak = max(1, recap.months.max() ?? 1)
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        let busiest = recap.busiestMonth.map { $0 - 1 }
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<12, id: \.self) { (i: Int) in
                let v = recap.months[i]
                VStack(spacing: 6) {
                    if v > 0 {
                        Text("\(v)").font(TileType.number(11)).foregroundStyle(Color.white.opacity(i == busiest ? 1 : 0.75))
                    }
                    RoundedRectangle(cornerRadius: v > 0 ? 5 : 2, style: .continuous)
                        .fill(v > 0 ? YearInk.bar(best: i == busiest) : Color.white.opacity(i < first ? 0.16 : 0.08))
                        .frame(height: v > 0 ? max(6, 92 * CGFloat(v) / CGFloat(peak)) : 3)
                    Text(letters[i]).font(ProgressLook.footCaps).foregroundStyle(Color.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 132, alignment: .bottom)
        .overlay(alignment: .bottomLeading) {
            if first >= 2 {
                GeometryReader { g in
                    TrainCaps(text: "Before Bruut", color: Color.white.opacity(0.45))
                        .frame(width: g.size.width * CGFloat(first) / 12, alignment: .center)
                }
                .frame(height: 12)
                .padding(.bottom, 34)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workouts by month: " + recap.months.enumerated().filter { $0.element > 0 }
            .map { "\(recap.monthNames[$0.offset]) \($0.element)" }.joined(separator: ", "))
    }
}

// MARK: - 2 · Pounds moved

private struct YearPoundsPage: View {
    let recap: YearInIron

    var body: some View {
        // In your unit: the book's totals are pounds or whole kilograms.
        let vols = recap.monthVolumes.map { Units.whole($0) }
        let u = Units.current.symbol
        let shown = vols.indices.filter { vols[$0] > 0 }
        let busiest = shown.max { vols[$0] < vols[$1] }
        VStack(alignment: .leading, spacing: 0) {
            ProgressHero(number: WorkoutText.compact(Units.whole(recap.volume)), noun: u, state: "moved in \(String(recap.year))", size: 72)
                .accessibilityLabel("\(WorkoutText.number(Units.whole(recap.volume))) \(Units.current.spoken) moved")
            if let c = recap.comparison {
                ProgressSentence(words: ProgressWords([.plain("About "), .bold(c.phrase), .plain(".")]))
                    .padding(.top, 22)
            }
            BookTile(caps: "By month", trailing: "a dot is 10,000 \(u)") {
                VStack(spacing: 4) {
                    ForEach(shown.suffix(6), id: \.self) { m in
                        HStack(spacing: 10) {
                            TrainCaps(text: recap.monthNames[m], color: ProgressLook.second)
                                .frame(width: 30, alignment: .leading)
                            dots(vols[m], on: m == busiest)
                            Text(ProgressTileRules.shortPounds(vols[m]))
                                .font(TileType.number(13))
                                .foregroundStyle(m == busiest ? Color.white : ProgressLook.second)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .frame(height: 30)
                    }
                }
            }
            .padding(.top, 18)
            if let b = busiest {
                ProgressStats(stats: [ProgressStat(value: ProgressTileRules.shortPounds(vols[b]), word: "in \(recap.monthNames[b])"),
                                      ProgressStat(value: WorkoutText.number(Units.whole(recap.volume) / max(1, recap.workouts)), word: "\(u) a workout")])
                    .padding(.top, 18)
            }
            if !recap.liftVolumes.isEmpty {
                BookTile(caps: "Where it came from") {
                    VStack(spacing: 0) {
                        ForEach(Array(sources.enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 12) {
                                Text(s.name).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                                    .frame(width: 118, alignment: .leading)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.07))
                                        Capsule().fill(i < sources.count - 1 || sources.count == 1 ? Sprint.primary : Sprint.primary.opacity(0.42))
                                            .frame(width: g.size.width * CGFloat(s.pounds) / CGFloat(max(1, sourcePeak)))
                                    }
                                }
                                .frame(height: 8)
                                Text(ProgressTileRules.shortPounds(Units.whole(s.pounds))).font(TileType.number(13)).foregroundStyle(Color.white)
                                    .frame(width: 46, alignment: .trailing)
                            }
                            .frame(height: 40)
                            .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    /// The top three lifts and everything else.
    private var sources: [YearInIron.LiftVolume] {
        let top = Array(recap.liftVolumes.prefix(3))
        let rest = recap.liftVolumes.dropFirst(3).reduce(0) { $0 + $1.pounds }
        return rest > 0 ? top + [YearInIron.LiftVolume(name: "Everything else", pounds: rest)] : top
    }

    private var sourcePeak: Int { sources.map(\.pounds).max() ?? 1 }

    private func dots(_ lb: Int, on: Bool) -> some View {
        let n = min(30, max(1, Int((Double(lb) / 10_000).rounded())))
        return HStack(spacing: 2.2) {
            ForEach(0..<n, id: \.self) { _ in
                Circle().fill(on ? Sprint.primary : Sprint.primary.opacity(0.5)).frame(width: 6, height: 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

// MARK: - 3 · Most-trained lift

private struct YearTopLiftPage: View {
    let recap: YearInIron

    var body: some View {
        if let top = recap.topLift {
            let now = HomeDemo.now
            let lift = LiftKit.lift(named: top.name) ?? PlateWall.fallback(top.name)
            let range = YearInIron.yearRange(recap.year, calendar: TrainingLog.calendar)
            let sets = PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == top.name.lowercased() && (range?.contains($0.date) ?? false) }
            let series = LiftSeries.build(sets, lift: lift)
            let points = series.plot(.estimate, in: .all, now: now).points
            let first = series.sessions.first?.estimate
            let best = series.sessions.compactMap(\.estimate).max()
            let volume = sets.reduce(0) { $0 + $1.weight * $1.reps }
            VStack(alignment: .leading, spacing: 0) {
                ProgressHero(number: "\(top.sets)", noun: "sets", state: "of \(LiftWords.inSentence(top.name))")
                    .fixedSize(horizontal: true, vertical: false)
                ProgressSentence(words: sentence(top, first: first, best: best))
                    .padding(.top, 22)
                if points.count > 1 {
                    LiftDots(points: points, held: nil, scrubbing: false, gold: Sprint.gold, callout: { _ in [] }) { _, _ in }
                        .frame(height: 130)
                        .allowsHitTesting(false)
                        .padding(.top, 8)
                }
                ProgressStats(stats: stats(series: series, volume: volume, first: first, best: best))
                    .padding(.top, 14)
                BookTile(caps: "The climb") {
                    VStack(spacing: 0) {
                        ForEach(Array(climb(series: series).enumerated()), id: \.offset) { i, c in
                            HStack(spacing: 12) {
                                Text(c.day).font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet)
                                    .frame(width: 58, alignment: .leading)
                                Text(c.title).font(ProgressLook.rowName).foregroundStyle(Color.white)
                                Spacer(minLength: 6)
                                if c.gold { PlateMark(size: 14) }
                                Text(c.set).font(ProgressLook.rowValue).foregroundStyle(c.gold ? Sprint.gold : Color.white)
                            }
                            .frame(height: 44)
                            .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    /// "Your most-trained lift: **19 sessions**. Its estimated max went from 205 to 241."
    private func sentence(_ top: YearInIron.TopLift, first: Int?, best: Int?) -> ProgressWords {
        var runs: [ProgressWords.Run] = [.plain("Your most-trained lift: "), .bold("\(top.workouts) sessions"), .plain(".")]
        if let f = first, let b = best, b > f { runs.append(.plain(" Its estimated max went from \(Units.number(f)) to \(Units.number(b)).")) }
        return ProgressWords(runs)
    }

    private func stats(series: LiftSeries, volume: Int, first: Int?, best: Int?) -> [ProgressStat] {
        var out = [ProgressStat(value: "\(series.sessions.count)", word: "sessions")]
        if volume > 0 { out.append(ProgressStat(value: WorkoutText.compact(Units.whole(volume)), word: Units.current.symbol)) }
        if let f = first, let b = best, b > f { out.append(ProgressStat(value: "▲\(Units.gap(b, f))", word: "\(Units.current.symbol) max")) }
        return out
    }

    /// The first session, the first record, the best estimate, the heaviest set.
    private func climb(series: LiftSeries) -> [(day: String, title: String, set: String, gold: Bool)] {
        let day: (Date) -> String = { $0.formatted(.dateTime.month(.abbreviated).day()) }
        var out: [(day: String, title: String, set: String, gold: Bool)] = []
        if let s = series.sessions.first { out.append((day(s.date), "First session", series.compactSet(s.top), false)) }
        if let r = series.sessions.first(where: \.record) { out.append((day(r.date), "First plate", series.compactSet(r.top), true)) }
        if let b = series.sessions.filter({ $0.estimate != nil }).max(by: { ($0.estimate ?? 0) < ($1.estimate ?? 0) }) {
            out.append((day(b.date), "Your best", series.compactSet(b.estimateFrom ?? b.top), b.record))
        }
        if let h = series.sessions.max(by: { $0.top.weight == $1.top.weight ? $0.top.reps < $1.top.reps : $0.top.weight < $1.top.weight }) {
            out.append((day(h.date), "Heaviest", series.compactSet(h.top), false))
        }
        return out
    }
}

// MARK: - 4 · Records

private struct YearRecordsPage: View {
    let recap: YearInIron

    var body: some View {
        let plates = recap.plates.sorted { $0.date < $1.date }
        let lifts = Dictionary(grouping: plates, by: { $0.lift.lowercased() })
        let heaviest = plates.max { $0.weight < $1.weight }
        let cal = TrainingLog.calendar
        let byMonth = Dictionary(grouping: plates, by: { cal.component(.month, from: $0.date) })
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ProgressHero(number: "\(plates.count)", noun: plates.count == 1 ? "record" : "records",
                             state: "on \(countLabel(lifts.count, "lift"))", numberColor: Sprint.gold, nounColor: Sprint.gold)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                if let h = heaviest {
                    EngravedPlate(set: h.setText, side: 78)
                        .rotationEffect(.degrees(-8))
                        .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 6)
                        .padding(.top, -4)
                        .accessibilityHidden(true)
                }
            }
            if let h = heaviest {
                ProgressSentence(words: ProgressWords([.plain("Your heaviest: "), .bold("\(LiftWords.inSentence(h.lift)) \(h.setText)"),
                                                       .plain(", \(h.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).")]))
                    .padding(.top, 20)
            }
            if !plates.isEmpty {
                BookTile(caps: "The wall, in order") {
                    wall(plates, byMonth: byMonth)
                }
                .padding(.top, 18)
            }
            ProgressStats(stats: stats(byMonth: byMonth, lifts: lifts))
                .padding(.top, 18)
            if !lifts.isEmpty {
                BookTile(caps: "By lift") {
                    VStack(spacing: 0) {
                        ForEach(Array(byLift(lifts).prefix(6).enumerated()), id: \.offset) { i, l in
                            HStack(spacing: 10) {
                                Text(HomeLiftName.shown(l.name)).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                                Spacer(minLength: 6)
                                HStack(spacing: 3) {
                                    ForEach(0..<min(5, l.count), id: \.self) { _ in PlateMark(size: 13) }
                                }
                                Text(l.best).font(TileType.number(14)).foregroundStyle(Sprint.gold)
                                    .frame(minWidth: 70, alignment: .trailing)
                            }
                            .frame(height: 44)
                            .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    /// Every plate of the year on one bar, oldest left, the months under it.
    private func wall(_ plates: [RecordPlate], byMonth: [Int: [RecordPlate]]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.54, green: 0.54, blue: 0.57), Color(red: 0.16, green: 0.16, blue: 0.18)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 7)
                HStack(spacing: 0) {
                    ForEach(Array(plates.prefix(16).enumerated()), id: \.offset) { i, _ in
                        PlateMark(size: 22)
                            .rotationEffect(.degrees(Double((i * 37) % 5) - 2))
                            .padding(.top, 9)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            HStack {
                ForEach(byMonth.keys.sorted(), id: \.self) { m in
                    TrainCaps(text: "\(YearInIron.named.shortStandaloneMonthSymbols[m - 1]) · \(byMonth[m]?.count ?? 0)")
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plates.count) plates on the wall this year")
    }

    private func stats(byMonth: [Int: [RecordPlate]], lifts: [String: [RecordPlate]]) -> [ProgressStat] {
        var out: [ProgressStat] = []
        if let best = byMonth.max(by: { a, b in a.value.count == b.value.count ? a.key > b.key : a.value.count < b.value.count }) {
            out.append(ProgressStat(value: "\(best.value.count)", word: "in \(YearInIron.named.standaloneMonthSymbols[best.key - 1])", gold: true))
        }
        if let most = lifts.max(by: { $0.value.count < $1.value.count }), most.value.count > 1, let name = most.value.first?.lift {
            out.append(ProgressStat(value: "\(most.value.count)", word: "on \(LiftWords.inSentence(name))", gold: true))
        }
        return out
    }

    private func byLift(_ lifts: [String: [RecordPlate]]) -> [(name: String, count: Int, best: String)] {
        lifts.values.compactMap { list -> (name: String, count: Int, best: String)? in
            guard let top = list.max(by: { $0.weight == $1.weight ? $0.reps < $1.reps : $0.weight < $1.weight }) else { return nil }
            return (top.lift, list.count, top.setText)
        }
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }
}

// MARK: - 5 · Longest streak

private struct YearStreakPage: View {
    let recap: YearInIron
    let weeks: [TrainingWeek]

    var body: some View {
        let cal = TrainingLog.calendar
        let current = weeks.last?.state == .current
        let start = weeks.first?.start
        let end = weeks.last.flatMap { cal.date(byAdding: .day, value: 6, to: $0.start) }
        let day: (Date) -> String = { $0.formatted(.dateTime.month(.abbreviated).day()) }
        let workouts = weeks.reduce(0) { $0 + $1.sessions }
        let frozen = weeks.filter { $0.state == .frozen }.count
        let rungs = LiftBadgeRules.runsReached(weeks)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ProgressHero(number: "\(weeks.count)", noun: weeks.count == 1 ? "week" : "weeks",
                             state: weeks.isEmpty ? "on target yet" : "on target", tick: !weeks.isEmpty)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                if let start, let end {
                    ProgressSideLines(first: ProgressWords([.bold("\(day(start)) to \(day(current ? HomeDemo.now : end))")]),
                                      second: ProgressWords([.plain(current ? "Still going" : "Your longest")]))
                        .padding(.top, 8)
                }
            }
            if !weeks.isEmpty {
                WeekBars(weeks: weeks.suffix(20).map { WeekColumn(id: $0.start, done: min($0.sessions, $0.target), target: $0.target,
                                                                   current: $0.state == .current) }, height: 40)
                    .padding(.top, 28)
                ProgressStats(stats: [ProgressStat(value: "\(workouts)", word: "workouts in it"),
                                      ProgressStat(value: "\(frozen)", word: frozen == 1 ? "snowflake" : "snowflakes"),
                                      ProgressStat(value: (Double(workouts) / Double(weeks.count)).formatted(.number.precision(.fractionLength(0...1))), word: "a week")])
                    .padding(.top, 18)
                BookTile(caps: "How it grew") {
                    VStack(spacing: 0) {
                        ForEach(Array(grew(start: start, end: end, current: current, rungs: rungs).enumerated()), id: \.offset) { i, g in
                            HStack(spacing: 12) {
                                if let n = g.rung {
                                    Medal(spec: MedalSpec(family: .flame, metal: .ladder(n.rung, of: 4), state: .earned,
                                                          numeral: "\(n.weeks)", caption: "WEEKS", rung: n.rung, rungs: 4), size: 34)
                                } else {
                                    GreenTick(size: 22).frame(width: 34)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(g.title).font(ProgressLook.rowName).foregroundStyle(Color.white)
                                    Text(g.sub).font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet)
                                }
                                Spacer(minLength: 6)
                                Text(g.day).font(ProgressLook.tileAction).foregroundStyle(ProgressLook.second)
                            }
                            .frame(height: 54)
                            .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    private func grew(start: Date?, end: Date?, current: Bool, rungs: [Int: Date])
        -> [(title: String, sub: String, day: String, rung: (weeks: Int, rung: Int)?)] {
        let day: (Date) -> String = { $0.formatted(.dateTime.month(.abbreviated).day()) }
        var out: [(title: String, sub: String, day: String, rung: (weeks: Int, rung: Int)?)] = []
        if let start { out.append(("Week one", "On target, the run's first", day(start), nil)) }
        for (i, n) in LiftBadgeRules.weekLadder.enumerated() {
            if let d = rungs[n] { out.append(("\(n) weeks", "Badge · \(MedalMetal.ladder(i + 1, of: 4).name.lowercased())", day(d), (n, i + 1))) }
        }
        if let end, weeks.count > 1 { out.append(("\(weeks.count) weeks", current ? "Your longest, and running" : "Your longest", day(current ? HomeDemo.now : end), nil)) }
        return out
    }
}

// MARK: - 6 · Favourite day and time

private struct YearHabitsPage: View {
    let recap: YearInIron

    var body: some View {
        let names = YearInIron.named.standaloneWeekdaySymbols
        let favourite = recap.favouriteWeekday
        let count = recap.weekdays.first { $0.weekday == favourite }?.workouts ?? 0
        let name = favourite.flatMap { names.indices.contains($0 - 1) ? names[$0 - 1] : nil } ?? ""
        let hour = recap.favouriteHour.map { YearInIron.hourText($0).uppercased() }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ProgressHero(number: "\(count)", noun: "\(name)s", state: "your day")
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                ProgressSideLines(first: ProgressWords([.plain("Most often")]),
                                  second: ProgressWords([.bold([name, hour].compactMap { $0 }.joined(separator: ", "))]))
                    .padding(.top, 8)
                    .layoutPriority(-1)
            }
            dayBars
                .padding(.top, 26)
            ProgressStats(stats: [hour.map { ProgressStat(value: $0, word: "most often") },
                                  recap.favouriteSlot.map { ProgressStat(value: $0.name, word: "mostly") }].compactMap { $0 })
                .padding(.top, 18)
            if recap.hours.contains(where: { $0 > 0 }) {
                BookTile(caps: "Time of day", trailing: "workouts by start hour") {
                    hourBars
                }
                .padding(.top, 18)
            }
        }
    }

    private var dayBars: some View {
        let peak = max(1, recap.weekdays.map(\.workouts).max() ?? 1)
        let symbols = YearInIron.named.veryShortStandaloneWeekdaySymbols
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(recap.weekdays, id: \.weekday) { d in
                let on = d.weekday == recap.favouriteWeekday
                VStack(spacing: 6) {
                    Text("\(d.workouts)").font(TileType.number(12)).foregroundStyle(Color.white.opacity(on ? 1 : 0.75))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(YearInk.bar(best: on))
                        .frame(height: max(4, 110 * CGFloat(d.workouts) / CGFloat(peak)))
                    Text(symbols.indices.contains(d.weekday - 1) ? symbols[d.weekday - 1] : "")
                        .font(ProgressLook.footCaps).foregroundStyle(Color.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 150, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var hourBars: some View {
        let hours = Array(5...21)
        let peak = max(1, hours.map { recap.hours.indices.contains($0) ? recap.hours[$0] : 0 }.max() ?? 1)
        return VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(hours, id: \.self) { h in
                    let v = recap.hours.indices.contains(h) ? recap.hours[h] : 0
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(h == recap.favouriteHour ? Sprint.primary : (v > 0 ? Sprint.primary.opacity(0.42) : Color.white.opacity(0.07)))
                        .frame(height: max(3, 92 * CGFloat(v) / CGFloat(peak)))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
            // Each label under its own hour's bar.
            GeometryReader { g in
                let step = g.size.width / CGFloat(hours.count)
                ForEach([(5, "5 AM"), (12, "Noon"), (18, "6 PM"), (21, "9 PM")], id: \.0) { item in
                    let h = item.0
                    Text(item.1)
                        .font(ProgressLook.footWordSmall)
                        .foregroundStyle(ProgressLook.quiet)
                        .fixedSize()
                        .position(x: min(max(step * (CGFloat(h - 5) + 0.5), 16), g.size.width - 16), y: 7)
                }
            }
            .frame(height: 14)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 7 · Days trained

private struct YearDaysPage: View {
    let recap: YearInIron
    let streak: Int
    let name: String
    /// An iPhone SE: a smaller hero, the months' rows closer and the four
    /// numbers tighter, so the tile ends above Share on the first screen.
    var short = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressHero(number: "\(recap.daysTrained)", noun: recap.daysTrained == 1 ? "day" : "days",
                         state: "trained in \(String(recap.year))", size: short ? 64 : ProgressLook.heroSize)
                .fixedSize(horizontal: true, vertical: false)
            YearDots(months: recap.heatmap, before: recap.firstWorkout, rowGap: short ? 2 : 8)
                .padding(.top, short ? 12 : 24)
            HStack(spacing: 14) {
                legend(Sprint.green, "Trained")
                legend(Sprint.gold, "Record day")
                legend(YearInk.rest, "Rest")
            }
            .padding(.top, short ? 8 : 12)
            BookTile(caps: "Your year in four") {
                YearFour(recap: recap, streak: streak, size: short ? 22 : 26, cellPad: short ? 8 : 12)
            }
            .padding(.top, short ? 10 : 18)
            Text(name.isEmpty ? "Thanks for showing up." : "Thanks for showing up, \(name).")
                .font(ProgressLook.sentence)
                .foregroundStyle(Color.white.opacity(0.8))
                .padding(.top, 18)
        }
    }

    private func legend(_ c: Color, _ word: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(c).frame(width: 9, height: 9)
            Text(word).font(ProgressLook.footWordSmall).foregroundStyle(Color.white.opacity(0.66))
        }
    }
}

/// The year in four numbers on a 2 × 2 grid: workouts, pounds, records
/// (gold), the longest run of weeks on target.
private struct YearFour: View {
    let recap: YearInIron
    let streak: Int
    var size: CGFloat = 26
    var cellPad: CGFloat = 12

    var body: some View {
        let items: [(String, String, Bool)] = [("\(recap.workouts)", "workouts", false),
                                               (WorkoutText.compact(Units.whole(recap.volume)), "\(Units.current.symbol) moved", false),
                                               ("\(recap.plates.count)", "records", true),
                                               ("\(streak)", "weeks on target", false)]
        VStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { (r: Int) in
                HStack(spacing: 0) {
                    ForEach(0..<2, id: \.self) { (c: Int) in
                        let item = items[r * 2 + c]
                        VStack(alignment: .leading, spacing: 8) {
                            Text.tight(item.0, -0.04 * size).font(TileType.number(size))
                                .foregroundStyle(item.2 ? Sprint.gold : Color.white)
                            Text(item.1).font(ProgressLook.line).foregroundStyle(item.2 ? ProgressLook.goldWord : ProgressLook.quiet)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, cellPad)
                        .padding(.leading, c == 1 ? 16 : 0)
                        .overlay(alignment: .leading) { if c == 1 { Rectangle().fill(TrainLook.hairline).frame(width: 1) } }
                    }
                }
                .overlay(alignment: .top) { if r == 1 { TrainRule() } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(items.map { "\($0.0) \($0.1)" }.joined(separator: ", "))
    }
}

/// The year's colours, on the app's own page and its shared picture. It was drawn for a red one,
/// where black at 30% was the quiet fill.
enum YearInk {
    /// A month's bar or a weekday's: the best one white.
    static func bar(best: Bool) -> Color { best ? Sprint.primary : BruutColor.key }
    static let rest = BruutColor.track

    /// A day's dot, nil where nothing is drawn: a day still to come, and one
    /// before your first workout, which was never a rest day.
    static func dot(_ level: HeatmapDay.Level, early: Bool) -> Color? {
        switch level {
        case .trained: Sprint.green
        case .record: Sprint.gold
        case .rest: early ? nil : rest
        case .future: nil
        }
    }
}

/// The year as dots, a row a month: green trained, gold a record day, grey a
/// rest day, and nothing before the first workout or after today.
struct YearDots: View {
    let months: [[YearCell]]
    let before: Date?
    var labels = true
    var labelColor: Color = Color.white.opacity(0.6)
    var rowGap: CGFloat = 8

    var body: some View {
        let cal = TrainingLog.calendar
        let firstMonth = before.map { cal.component(.month, from: $0) } ?? 1
        let firstDay = before.map { cal.component(.day, from: $0) } ?? 1
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        VStack(spacing: rowGap) {
            ForEach(months.indices, id: \.self) { m in
                HStack(spacing: 2.2) {
                    if labels {
                        Text(letters[m]).font(ProgressLook.footCaps).foregroundStyle(labelColor).frame(width: 14, alignment: .leading)
                    }
                    ForEach(0..<31, id: \.self) { d in
                        if months[m].indices.contains(d) {
                            let early = (m + 1) < firstMonth || ((m + 1) == firstMonth && (d + 1) < firstDay)
                            Circle().fill(YearInk.dot(months[m][d].level, early: early) ?? Color.clear)
                                .aspectRatio(1, contentMode: .fit)
                                .frame(maxWidth: .infinity)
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

// MARK: - The share card

/// The year as a 9:16 story card (progress-page-year-share.png):
/// BRUUT and "YEAR IN IRON", the year huge, whose year it is, the four
/// numbers on a tile, the days trained, and the foot line. Rendered on the
/// phone at 1080 × 1920; nothing else leaves it.
struct YearShareCard: View {
    let recap: YearInIron
    var streak: Int = 0
    var name: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                // Red, as on the other cards: the picture's page is near black.
                BrandWordmark(height: 26)
                Spacer()
                TrainCaps(text: "Year in Iron", color: Color.white.opacity(0.75))
            }
            Text.tight(String(recap.year), -0.06 * 84)
                .font(TileType.number(84))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 18)
            HStack(spacing: 8) {
                GreenTick(size: 18)
                Text(name.isEmpty ? "My year in iron" : "\(name)'s year in iron")
                    .font(ProgressLook.quietTitle)
                    .foregroundStyle(Color.white)
            }
            .padding(.top, 8)
            YearFour(recap: recap, streak: streak, size: 24)
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .aheadTile(fill: BruutColor.pictureTile)
                .padding(.top, 14)
            VStack(alignment: .leading, spacing: 10) {
                TrainCaps(text: "Days trained")
                YearDots(months: recap.heatmap, before: recap.firstWorkout, labelColor: ProgressLook.quiet, rowGap: 3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .aheadTile(fill: BruutColor.pictureTile)
            .padding(.top, 10)
            Spacer(minLength: 8)
            HStack {
                Text(footLine)
                    .font(ProgressLook.line)
                    .foregroundStyle(Color.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 6)
                TrainCaps(text: "Bruut", color: Color.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 22)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(BruutColor.pictureGround)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    /// "Most often Monday, 6 PM · Bench Press".
    private var footLine: String {
        let names = YearInIron.named.standaloneWeekdaySymbols
        let day = recap.favouriteWeekday.flatMap { names.indices.contains($0 - 1) ? names[$0 - 1] : nil }
        let when = [day, recap.favouriteHour.map { YearInIron.hourText($0).uppercased() }].compactMap { $0 }.joined(separator: ", ")
        return [when.isEmpty ? nil : "Most often \(when)", recap.topLift?.name].compactMap { $0 }.joined(separator: " · ")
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
}
