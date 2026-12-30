import SwiftUI

/// The Progress tab (mockups/app-v1 src/t-progress.js): its name and the
/// date, the range (1M / 3M / All) that drives every card, strength across
/// the four main lifts (90 days) over their estimated maxes, the newest
/// records, Workouts and Volume as weekly bars, then History, Muscles and
/// Body weight. Home shows this week, Progress shows the range; where a card
/// names this week it uses Home's goal and words. Every number comes from `PrgSummary` and `PrgLift`: one
/// log, one start date.
struct ProgressTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @State private var range: PrgRange = PrgRange.launch ?? .quarter
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var reloads = 0
    @State private var bodyStore = BodyStore.shared
    @State private var book: YearInIronLink?
    /// Build 29: last week's recap, moved here from Home.
    @State private var showsRecap = false
    @State private var m = BruutMetrics.phone
    /// How tall the page shows: `foldTop` is read again when it changes.
    @State private var pageHeight: CGFloat = 0
    @Environment(\.navRoom) private var navRoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.zoomNamespace) private var stackZoom

    var body: some View {
        let _ = reloads
        let _ = session.historyRevision
        let now = HomeDemo.now
        let summary = PrgSummary.current(range: range, now: now, program: program)
        ScrollView {
            NavFoldStack(navTop: foldTop, solid: NavEdgeFade.solid) {
                PrgTabHeader(title: "Progress", sub: now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                             m: m, identifier: "progressHero", subAlways: true)
                if summary.hasHistory {
                    filled(summary, now: now)
                } else {
                    firstUse(summary)
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, Self.pageTop)
            .clearsNav()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pageHeight = $0 }
        .scrollIndicators(.hidden)
        .tabTop(.progress)
        .defaultScrollAnchor(Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "progressDoors" ? .bottom : .top)
        .bruutRefresh {
            await BodyStore.shared.refresh()
            reloads += 1
        }
        .prgMetrics($m)
        .statusFade(BruutColor.page, tab: true)
        .bruutBackground(BruutColor.page)
        .fullScreenCover(item: $book) { link in
            YearInIronPage(year: link.year).environment(session)
        }
        .fullScreenCover(isPresented: $showsRecap) {
            RecapView(recap: TrainingLog.recap(now: now))
        }
        .task {
            guard Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "yearInIron",
                  case .ready(let y) = YearInIron.currentStatus(now: HomeDemo.now) else { return }
            for _ in 0..<5 {
                try? await Task.sleep(for: .milliseconds(1500))
                if ScreenStage.coverUp { return }
                book = nil
                try? await Task.sleep(for: .milliseconds(250))
                book = YearInIronLink(year: y)
            }
        }
    }

    // MARK: With history

    /// The page's own space above its header.
    private static let pageTop: CGFloat = 4

    /// The nav's top edge in the page's column; nil with no nav. Read from
    /// the window again whenever the page's size changes.
    private var foldTop: CGFloat? {
        let shown = pageHeight
        guard navRoom > 0 else { return nil }
        if let top = NavFold.windowNavTop() { return top - Self.pageTop }
        return shown > 0 ? shown - BottomNav.floating(workout: false) - Self.pageTop : nil
    }

    /// Training rests with its head and the first card's number above the
    /// nav, or wholly under it: two records would leave the head half behind
    /// the pill.
    private var trainingRest: NavFoldRest {
        NavFoldRest(lead: m.prgSectionTop, height: 8 + (m.pad - 2) + 4 + (22 + 16 + 32) * HomeType.factor(type), clear: 8)
    }

    /// More, with its first row.
    private var moreRest: NavFoldRest {
        NavFoldRest(lead: m.prgSectionTop, height: 4 + (22 + m.prgRow1) * HomeType.factor(type), clear: 8)
    }

    @ViewBuilder
    private func filled(_ s: PrgSummary, now: Date) -> some View {
        PrgSegment(options: PrgRange.allCases.map { ($0, $0.label) }, selected: $range,
                   identifier: { "progressRange-\($0.rawValue)" }, label: "Range", spokenTitle: { $0.spoken })
            .padding(.top, m.small ? 12 : 16)
        // Said once, for every card under it.
        PrgNote(text: "Since \(s.fromText)")
            .contentTransition(.numericText())
            .padding(.top, 2)
            .accessibilityIdentifier("progressSince")
        // Strength first: "am I getting stronger?" before how much you did.
        PrgSection(title: "Strength", link: "All lifts", linkIdentifier: "allLifts") { path.append(Route.allLifts) }
            .padding(.top, m.small ? 14 : 18)
        // Timing stays explicit even when the selected period is close to 90 days.
        liftsCard(PrgLift.current(from: s.from, now: now), strength: ProgressMax.strengthWords(ProgressMax.stronger(now: now)))
            .padding(.top, 8)
        PrgSection(title: "Records", link: "All \(s.records.count)", linkIdentifier: "progressRecordsAll") { path.append(Route.records) }
            .padding(.top, m.prgSectionTop)
        recordsCard(s)
            .padding(.top, 8)
        PrgSection(title: "Training")
            .padding(.top, m.prgSectionTop)
            .navFold(trainingRest)
        workoutsCard(s)
            .padding(.top, 8)
        volumeCard(s)
            .padding(.top, m.gap)
        PrgSection(title: "More")
            .padding(.top, m.prgSectionTop)
            .navFold(moreRest)
        more(s, now: now)
            .padding(.top, 4)
    }

    private func volumeCard(_ s: PrgSummary) -> some View {
        let unit = Units.current.symbol
        let values = s.bars.map { Double(Units.whole(Int($0.volumePerWeek.rounded()))) }
        return Button { path.append(Route.volume) } label: {
            PrgCard(m: m, bottom: m.pad - 1) {
                PrgCardLabel(label: "Volume", chevron: true)
                PrgNumberRow(value: PrgVolume.short(s.volume), unit: unit, size: m.tileNumber)
                PrgCaption(s.volumeText)
                VStack(spacing: 0) {
                    PrgBars(values: values, current: values.count - 1)
                        .frame(height: m.small ? 48 : 56)
                        .id(s.range)
                        .transition(.opacity)
                    BruutAxis(leading: barDate(s.bars.first), trailing: "This week")
                }
                .padding(.top, 12)
            }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle(scale: 0.985))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume, \(s.range.spoken.lowercased())")
        .accessibilityValue("\(Units.total(s.volume)) \(Units.current.spoken) since \(s.fromText), \(s.volumeSpoken)")
        .accessibilityHint("Opens volume")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("progressVolume")
    }

    private func workoutsCard(_ s: PrgSummary) -> some View {
        let values = s.bars.map(\.workoutsPerWeek)
        let top = max(Double(s.target) * 1.5, (values.max() ?? 0) * 1.06, 1)
        return Button { path.append(CalendarLink()) } label: {
            PrgCard(m: m, bottom: m.pad - 1) {
                PrgCardLabel(label: "Workouts", note: type.isAccessibilitySize ? s.weekText : s.weekText + " this week", chevron: true)
                PrgNumberRow(value: "\(s.workouts)", unit: s.workouts == 1 ? "workout" : "workouts", size: m.tileNumber) {
                    if s.streak > 0 {
                        Text("\(s.streak)-week streak")
                            .font(BruutFont.text(13, .semibold, type))
                            // Grey: a run of weeks is neither done nor up.
                            .foregroundStyle(BruutColor.grey1)
                            .monospacedDigit()
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                }
                PrgCaption(s.workoutsText)
                VStack(spacing: 0) {
                    PrgBars(values: values, current: values.count - 1, target: Double(s.target), top: top)
                        .frame(height: m.small ? 40 : 44)
                        .id(s.range)
                        .transition(.opacity)
                    BruutAxis(leading: barDate(s.bars.first), trailing: "This week")
                }
                .padding(.top, 12)
            }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle(scale: 0.985))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workouts, \(s.range.spoken.lowercased())")
        .accessibilityValue("\(s.workouts) since \(s.fromText), \(s.workoutsText.lowercased()), \(s.weekText) this week" + (s.streak > 0 ? ", \(s.streak) week streak" : ""))
        .accessibilityHint("Opens history")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("progressWorkouts")
    }

    private func barDate(_ bar: PrgBucket?) -> String {
        guard let bar, !bar.current else { return "" }
        return bar.start.formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: Strength

    /// The four main lifts' change as one number, always over 90 days
    /// whatever the range, then each lift over the range.
    private func liftsCard(_ lifts: [PrgLift], strength: (value: String, up: Bool)?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let strength {
                VStack(alignment: .leading, spacing: 0) {
                    let layout = type.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                    layout {
                        BruutNumber(value: strength.value, size: m.small ? 28 : 32,
                                    color: strength.up ? BruutColor.green : BruutColor.text)
                            .contentTransition(.numericText())
                        Text(Self.strengthCaption(range))
                            .font(BruutFont.text(14, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.bottom, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Strength, last 90 days")
                .accessibilityValue("\(strength.value) across your main lifts")
                .accessibilityIdentifier("progressStrength")
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Lift & best set")
                Spacer(minLength: 4)
                if lifts.contains(where: { $0.value != nil }) {
                    Text("Est. max (\(Units.current.symbol))")
                        .multilineTextAlignment(.trailing)
                }
            }
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey1)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) { BruutColor.hair.frame(height: 1) }
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(lifts.indices, id: \.self) { i in
                    liftRow(lifts[i], last: i == lifts.count - 1)
                }
            }
            .padding(.top, 2)
        }
        .padding(.top, m.pad - 2)
        .padding(.horizontal, m.pad)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("maxesBoard")
    }

    /// The headline uses a fixed window, even when the chart range changes.
    nonisolated static func strengthCaption(_ range: PrgRange) -> String {
        "Estimated max\nLast 90 days"
    }

    private func liftRow(_ l: PrgLift, last: Bool) -> some View {
        let icon: CGFloat = 20
        let text = m.textColumn
        let change = l.changeText
        return Button { path.append(Route.lift(l.lift.exercise)) } label: {
            HStack(spacing: 0) {
                BruutLiftIcon(key: BruutIcons.key(lift: l.lift.exercise), size: icon, color: BruutColor.grey1)
                    .frame(width: text, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Text(l.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(l.value == nil ? BruutColor.grey1 : BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(l.line)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(type.isAccessibilitySize ? nil : 1)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                if l.points.count >= 2, type <= .large, !m.small {
                    PrgSpark(points: l.points, best: true, from: l.from, rose: l.rose)
                        .frame(width: m.small ? 44 : 56, height: 24)
                        .id(range)
                        .transition(.opacity)
                }
                if let value = l.value {
                    VStack(alignment: .trailing, spacing: 2) {
                        BruutNumber(value: Units.number(value), size: 17)
                            .contentTransition(.numericText())
                        if let change {
                            Text(change)
                                .font(BruutFont.text(13, .semibold, type))
                                .foregroundStyle(l.rose ? BruutColor.green : BruutColor.grey1)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                    .fixedSize()
                    .frame(minWidth: m.small ? 48 : 54, alignment: .trailing)
                }
            }
            .padding(.vertical, 6)
            .frame(minHeight: max(50, m.row + (m.small ? 6 : 8)))
            .overlay(alignment: .bottom) {
                if !last { BruutColor.hair.frame(height: 1).padding(.leading, text) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(l.name)
        .accessibilityValue(liftSpoken(l))
        .accessibilityHint("Opens the lift")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("max-\(l.lift.rawValue.lowercased())")
    }

    private func liftSpoken(_ l: PrgLift) -> String {
        let set = l.set?.replacingOccurrences(of: " · ", with: ", ")
        guard let value = l.value else { return set.map { "Best set \($0), no estimate yet" } ?? "No set yet" }
        var parts = ["\(Units.spoken(value)) estimated max"]
        if let set { parts.append("best set \(set)") }
        if l.fromSetup { parts.append("from your setup answer") }
        if let change = l.changeText, change != "0" { parts.append("\(change) \(Units.current.spoken) in this range") }
        return parts.joined(separator: ", ")
    }

    // MARK: Records

    private func recordsCard(_ s: PrgSummary) -> some View {
        let shown = Array(s.records.prefix(3))
        let beaten = PlateWall.beaten(s.records)
        return Button { path.append(Route.records) } label: {
            VStack(alignment: .leading, spacing: 0) {
                // The section's "All" is the one arrow to the page; the
                // card still opens it.
                if shown.isEmpty {
                    PrgCaption("None in this range")
                        .padding(.top, 6)
                } else {
                    VStack(spacing: 0) {
                        ForEach(shown.indices, id: \.self) { i in
                            recordRow(shown[i], beaten: beaten[shown[i].id], last: i == shown.count - 1)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.top, m.pad - 2)
            .padding(.horizontal, m.pad)
            .padding(.bottom, shown.isEmpty ? m.pad : 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bruutSurface()
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle(scale: 0.985))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Records")
        .accessibilityValue(recordsSpoken(s, shown: shown, beaten: beaten))
        .accessibilityHint("Opens records")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("plateWall")
    }

    /// "5 since Sep 23, Bench Press 225 lb × 5, Dec 9, …": every row the card
    /// shows, in its order.
    private func recordsSpoken(_ s: PrgSummary, shown: [RecordPlate], beaten: [String: Date]) -> String {
        let rows = shown.map { p in
            "\(ProgressInk.name(p.lift)) \(p.fullText), "
                + (beaten[p.id].map { RecordStanding.beatenText($0) } ?? p.date.formatted(.dateTime.month(.wide).day()))
        }
        return (["\(s.records.count) since \(s.fromText)"] + rows).joined(separator: ". ")
    }

    private func recordLine(_ p: RecordPlate, name: String, beaten: Date?) -> some View {
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(beaten.map { RecordStanding.beatenText($0) } ?? p.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
            }
            if !type.isAccessibilitySize { Spacer(minLength: 4) }
            Text(p.setText)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(beaten == nil ? BruutColor.gold : BruutColor.text)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
        }
        .padding(.vertical, 7)
    }

    /// Gold only while the record stands (build 29); a beaten one is white.
    private func recordRow(_ p: RecordPlate, beaten: Date?, last: Bool) -> some View {
        HStack(spacing: 0) {
            Group {
                if beaten == nil {
                    BruutMedal(size: 16)
                } else {
                    BruutLiftIcon(key: BruutIcons.key(lift: p.lift), size: 16, color: BruutColor.grey2)
                }
            }
            .frame(width: m.textColumn, alignment: .leading)
            recordLine(p, name: ProgressInk.name(p.lift), beaten: beaten)
        }
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1).padding(.leading, m.textColumn) }
        }
    }

    // MARK: More

    private func more(_ s: PrgSummary, now: Date) -> some View {
        let year = YearInIron.currentStatus(now: now)
        var ready: Int?
        if case .ready(let y) = year { ready = y }
        let recap = TrainingLog.recap(now: now)
        return VStack(spacing: 0) {
            Button { path.append(CalendarLink()) } label: {
                PrgRow(glyph: .calendar, title: "History", value: "\(s.allWorkouts)", m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressCalendar")
            Button { path.append(Route.muscles) } label: {
                PrgRow(glyph: .muscle, title: "Muscles", m: m)
                    .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: 0)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressMuscles")
            Button { path.append(Route.body) } label: {
                PrgRow(glyph: .scale, title: "Body weight", value: bodyValue, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressBody")
            Button { path.append(Route.trainingTime) } label: {
                PrgRow(glyph: .clock, title: "Time training", last: ready == nil && recap.sessions == 0, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressTime")
            // Build 29: Home's weekly recap card lives here now.
            if recap.sessions > 0 {
                Button {
                    Feel.selection()
                    showsRecap = true
                } label: {
                    PrgRow(glyph: .podium, title: "Last week", value: "\(recap.sessions) of \(recap.target)",
                           last: ready == nil, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("progressRecap")
            }
            if let ready {
                Button { book = YearInIronLink(year: ready) } label: {
                    PrgRow(glyph: .bar, title: "Year in Iron", value: String(ready), last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("yearInIron")
            }
        }
    }

    private var bodyValue: String {
        guard let kg = bodyStore.latest?.value else { return "No weigh-ins" }
        let units = bodyStore.units
        return "\(BodyFormat.one(units.mass(kg))) \(units.massSymbol)"
    }

    // MARK: Day one

    /// Before the first workout: one card that says how this page fills, and
    /// the way to the workout that fills it. No zeros standing in for cards.
    @ViewBuilder
    private func firstUse(_ s: PrgSummary) -> some View {
        PrgCard(m: m) {
            Text("No workouts yet")
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            PrgNote(text: "After your first workout, check your lifts, records and weekly volume here.", size: 15, color: BruutColor.grey1)
                .padding(.top, 4)
            Button {
                AppNavigator.shared.request = .plan
            } label: {
                Text("See today’s workout").frame(maxWidth: .infinity)
            }
            .buttonStyle(BruutSecondaryStyle(height: m.key))
            .accessibilityIdentifier("progressFirstWorkout")
            .padding(.top, 16)
        }
        .padding(.top, m.small ? 12 : 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progressFirst")
        PrgSection(title: "More")
            .padding(.top, m.prgSectionTop)
            .navFold(moreRest)
        VStack(spacing: 0) {
            Button { path.append(CalendarLink()) } label: {
                PrgRow(glyph: .calendar, title: "History", value: "0", m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressCalendar")
            Button { path.append(Route.body) } label: {
                PrgRow(glyph: .scale, title: "Body weight", value: bodyValue, last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("progressBody")
        }
        .padding(.top, 4)
    }
}

// MARK: - Estimated maxes

/// One main lift's max over 90 days: the estimate now, its rise, the
/// sessions it was in, and a line of the estimate as it stood each week.
struct ProgressMax: Identifiable {
    let lift: MainLift
    let value: Int?
    let gain: Int?
    let line: [Double]
    var sessions: Int = 0
    var id: String { lift.rawValue }

    /// "Bench Press", "Standing Overhead Press".
    var name: String { HomeLiftName.shown(lift.exercise) }

    var words: MaxCellWords {
        // Whole kilograms in kilograms; the gain as the gap between them.
        ProgressTileRules.maxCell(value: value.map { Units.whole($0) },
                                  gain: value.flatMap { v in gain.map { Units.whole(v) - Units.whole(v - $0) } },
                                  sessions: sessions, points: line.count)
    }

    static func sets(_ lift: MainLift, now: Date) -> [LoggedSet] {
        let all = Motion.uiTesting
            ? PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == lift.exercise.lowercased() }
            : LiftHistory.sets(for: lift.exercise)
        return all.filter { $0.date <= now }
    }

    /// The tile's order: Bench Press, Back Squat, Deadlift, Overhead Press.
    static let order: [MainLift] = [.bench, .squat, .deadlift, .press]

    static func current(now: Date = .now) -> [ProgressMax] {
        let cal = TrainingLog.calendar
        return order.map { lift in
            let sets = sets(lift, now: now)
            let best = StrengthTrend.best(sets, through: now)
            var line: [Double] = []
            for back in stride(from: 91, through: 0, by: -7) {
                guard let day = cal.date(byAdding: .day, value: -back, to: now),
                      let b = StrengthTrend.best(sets, through: day) else { continue }
                line.append(Double(b.e1rm))
            }
            if let b = best, line.last != Double(b.e1rm) { line.append(Double(b.e1rm)) }
            let gain = best.flatMap { b in baseline(sets, now: now).map { b.e1rm - $0 } }
            let sessions = Set(sets.map { cal.startOfDay(for: $0.date) }).count
            return ProgressMax(lift: lift, value: best?.e1rm, gain: gain, line: line, sessions: sessions)
        }
    }

    /// The estimate the 90 days are measured from: the best as of 90 days
    /// ago, or, when the log is younger than that, the first workout's.
    static func baseline(_ sets: [LoggedSet], now: Date) -> Int? {
        let cal = TrainingLog.calendar
        guard let then = cal.date(byAdding: .day, value: -90, to: now) else { return nil }
        if let old = StrengthTrend.best(sets, through: then) { return old.e1rm }
        guard let first = sets.map(\.date).filter({ $0 <= now }).min() else { return nil }
        return StrengthTrend.best(sets, through: first)?.e1rm
    }

    /// "+5%" when it's up; "Holding" when it's flat or down, never red; nil
    /// with nothing to compare.
    static func strengthWords(_ percent: Int?) -> (value: String, up: Bool)? {
        guard let percent else { return nil }
        return percent > 0 ? (value: "+\(percent)%", up: true) : (value: "Holding", up: false)
    }

    /// Change in logged bests over up to 90 days, as one percent:
    /// the summed estimates now against their baselines. A lift done in one
    /// workout only has nothing to be compared with and is left out.
    static func stronger(now: Date = .now) -> Int? {
        stronger(MainLift.allCases.map { sets($0, now: now) }, now: now)
    }

    /// The same from each lift's own sets.
    static func stronger(_ lifts: [[LoggedSet]], now: Date) -> Int? {
        var before = 0, after = 0
        for sets in lifts {
            let counted = sets.filter { $0.date <= now && SmartSets.estimatedMax(weight: $0.weight, reps: $0.reps) != nil }
            guard Set(counted.map(\.date)).count > 1, let old = baseline(sets, now: now),
                  let new = StrengthTrend.best(sets, through: now) else { continue }
            before += old
            after += new.e1rm
        }
        guard before > 0 else { return nil }
        return Int((Double(after - before) / Double(before) * 100).rounded())
    }
}

