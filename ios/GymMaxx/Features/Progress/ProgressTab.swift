import SwiftUI

/// The dashboard reads one snapshot of workouts. Record eligibility, set
/// filtering, strength estimates and awards stay with their original models.
struct ProgressTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.zoomNamespace) private var stackZoom
    @State private var rest: CGFloat?
    @State private var reloads = 0
    @State private var steps = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    @State private var book: YearInIronLink?
    @AppStorage(LiftGoal.key) private var goalData = Data()

    var body: some View {
        let _ = reloads
        let now = HomeDemo.now
        let board = Dashboard(now: now)
        let badges = LiftBadge.all.map(\.info)
        let awards = StepAwards.all(store: steps, history: history, remembered: inbox.remembered).map(\.info)
        let summary = ProgressTileRules.badges(badges + awards, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BruutTabHeader(title: board.title, date: now, streak: board.log.streak, trained: board.log.trainedThisWeek)
                    .padding(.bottom, 8 + (rest ?? 0))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("progressHero")
                if TrainingMode.featuresOn, let goal = LiftGoal.read(goalData),
                   let main = board.main.first(where: { $0.name == goal.name }),
                   let value = main.best?.e1rm {
                    NavigationLink(value: Route.lift(goal.name)) {
                        LiftGoalCard(goal: goal, current: value)
                    }
                }
                mainLifts(board)
                NavigationLink { TrainingWeeksPage(board: board, time: false) } label: {
                    volume(board)
                }
                .accessibilityIdentifier("progressVolume")
                NavigationLink(value: CalendarLink()) { calendarCard(board) }
                    .accessibilityIdentifier("progressCalendar")
                NavigationLink(value: Route.records) {
                    ProgressRecordsCard(plates: board.plates, since: board.since)
                }
                .accessibilityIdentifier("plateWall")
                NavigationLink { TrainingWeeksPage(board: board, time: true) } label: {
                    trainingTime(board)
                }
                .accessibilityIdentifier("progressTime")
                more(board, summary: summary)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .buttonStyle(.plain)
            .foregroundStyle(.white)
        }
        .progressRest($rest, gap: 24)
        .statusFade(ProgressInk.page)
        .scrollIndicators(.hidden)
        .tabTop(.progress)
        .defaultScrollAnchor(Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "progressDoors" ? .bottom : .top)
        .bruutRefresh {
            await StepsStore.shared.refresh()
            if history.loaded { await history.load(force: true) }
            await BodyStore.shared.refresh()
            SupplementStore.shared.reload()
            reloads += 1
        }
        .background(ProgressInk.page.ignoresSafeArea())
        .badgeMoments(badges)
        .task(id: steps.loaded) {
            if steps.loaded { await history.load() }
        }
        .fullScreenCover(item: $book) { link in
            YearInIronPage(year: link.year).environment(session)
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

    private func mainLifts(_ board: Dashboard) -> some View {
        VStack(spacing: 0) {
            ProgressHeading(text: "Main lifts" + board.since, detail: "Est. max")
            ForEach(board.main) { main in
                NavigationLink(value: Route.lift(main.name)) {
                    HStack(spacing: 10) {
                        ProgressFigure(lift: main.name)
                        VStack(alignment: .leading, spacing: 3) {
                            // One line each on every phone (round 07's SE): the name and
                            // the detail shrink a little before anything wraps.
                            Text(ProgressInk.name(main.name)).font(ProgressLook.sentence)
                                .lineLimit(1).minimumScaleFactor(0.8).progressLine()
                            if let best = main.best {
                                HStack(spacing: 3) {
                                    Text("\(Units.text(best.weight)) × \(best.reps)")
                                    if let first = main.line.first, best.e1rm > Int(first) {
                                        Text("· +\(Units.gap(best.e1rm, Int(first))) \(Units.current.symbol)")
                                            .foregroundStyle(Sprint.green)
                                    }
                                }
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .progressCaption()
                            }
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 0)
                        if let best = main.best {
                            if main.line.count > 1 {
                                MaxSpark(values: main.line).frame(minWidth: 28, maxWidth: 62).frame(height: 20)
                                    .accessibilityHidden(true)
                            }
                            Text(Units.text(best.e1rm)).font(TileType.number(15)).fixedSize()
                        } else {
                            Text("Not yet").progressCaption()
                        }
                        TileChevron()
                    }
                    .frame(minHeight: 62).contentShape(.rect)
                }
                .accessibilityIdentifier("max-\(main.id)")
                TileRule()
            }
            NavigationLink(value: Route.allLifts) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All lifts").font(ProgressLook.sentence).progressLine()
                        Text(board.liftCount == 0 ? "Your logged exercises" : "\(countLabel(board.liftCount, "lift")) · last trained first")
                            .progressCaption()
                    }.padding(.leading, 50)
                    Spacer()
                    TileChevron()
                }.frame(minHeight: 52).contentShape(.rect)
            }
            .accessibilityIdentifier("allLifts")
        }
        .padding(.top, 8)
        .progressCard(vertical: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("maxesBoard")
    }

    private func volume(_ board: Dashboard) -> some View {
        let values = board.recent.map(\.volume)
        let index = board.recent[6].workouts.isEmpty && !board.recent[7].workouts.isEmpty ? 7 : 6
        let highlighted = board.recent[index]
        let peak = max(1, values.max() ?? 0)
        return VStack(alignment: .leading, spacing: 8) {
            ProgressHeading(text: "Volume · 8 weeks", opens: true)
            if board.logs.isEmpty {
                Text("No volume yet")
                Text("Each set adds weight × reps. Each bar shows a week.").progressCaption()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Units.total(highlighted.volume)).font(TileType.number(24)).progressLine()
                    Text("\(Units.current.symbol) \(index == 7 ? "this week" : "last week")").progressCaption()
                }
                Text(highlighted.range + highlighted.comparison(to: values[index - 1])).progressCaption()
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(board.recent) { week in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 4).fill(week.id == highlighted.id ? .white : .white.opacity(0.4))
                            .frame(height: 40 * CGFloat(week.volume) / CGFloat(peak))
                            .frame(height: 40, alignment: .bottom)
                            .background(.white.opacity(0.04), in: .rect(cornerRadius: 4))
                            .overlay {
                                if week.id == board.log.week { RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.8)) }
                            }
                        Text(String(format: "%.1f", Double(Units.whole(week.volume)) / 1000))
                            .progressLine().font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(week.range), \(Units.total(week.volume)) \(Units.current.symbol)")
                }
            }
            HStack {
                Text(board.recent[0].id.formatted(.dateTime.month(.abbreviated).day()))
                Spacer()
                Text("This week so far")
            }.progressCaption()
            Text("Thousands of \(Units.current.symbol) a week · bars start at zero").progressCaption()
        }.progressCard()
    }

    private func calendarCard(_ board: Dashboard) -> some View {
        VStack(spacing: 10) {
            ProgressHeading(text: "Calendar · 14 weeks", opens: true)
            HStack(spacing: 10) {
                VStack {
                    ForEach(0..<7, id: \.self) { i in
                        Text(i.isMultiple(of: 2) ? HomeGlance.letters[i] : " ")
                            .font(ProgressLook.actionChevron).frame(maxHeight: .infinity)
                    }
                }
                ProgressHeatmap(log: board.log, gold: board.gold)
            }
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(Sprint.green).frame(width: 10, height: 10)
                Text("Trained")
                Spacer()
                RoundedRectangle(cornerRadius: 2).fill(ProgressInk.gold).frame(width: 10, height: 10)
                Text("New heaviest")
                Spacer()
                RoundedRectangle(cornerRadius: 2).strokeBorder(.white).frame(width: 10, height: 10)
                Text("Today")
            }.font(ProgressLook.cellName)
        }.progressCard()
    }

    private func trainingTime(_ board: Dashboard) -> some View {
        let current = board.recent[7]
        let last = board.recent[6]
        let times = current.dailyMinutes(calendar: board.log.calendar)
        let peak = max(1, times.max() ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            ProgressHeading(text: "Time training · this week", opens: true)
            Text(current.duration).font(TileType.number(24)).progressLine()
            Text(current.timeSummary).progressCaption()
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    VStack(spacing: 6) {
                        VStack(spacing: 3) {
                            if times[index] > 0 { Text("\(times[index])").font(.caption2.weight(.semibold)) }
                            RoundedRectangle(cornerRadius: 4).fill(Sprint.green)
                                .frame(height: CGFloat(times[index]) * 30 / CGFloat(peak))
                        }
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .bottom)
                        .background(.white.opacity(0.05), in: .rect(cornerRadius: 5))
                        .overlay {
                            if board.log.add(.day, index, to: current.id) == board.log.today {
                                RoundedRectangle(cornerRadius: 5).strokeBorder(.white)
                            }
                        }
                        Text(HomeGlance.letters[index]).progressCaption()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(ProgressInk.day(board.log.add(.day, index, to: current.id))), \(times[index]) min recorded")
                }
            }
            if last.timedCount > 0 { Text("Last week · \(last.duration) recorded").progressCaption() }
        }.progressCard()
    }

    private func more(_ board: Dashboard, summary: BadgesTileWords) -> some View {
        let year = YearInIron.currentStatus(now: board.now)
        return VStack(spacing: 0) {
            ProgressHeading(text: "More").padding(.top, 8)
            NavigationLink(value: Route.badges) {
                HealthRow(icon: "medal", title: "Badges", sub: "\(summary.earned) of \(summary.total) earned")
            }.accessibilityIdentifier("progressBadges")
            TileRule()
            NavigationLink(value: Route.muscles) {
                HealthRow(icon: "figure.strengthtraining.traditional", title: "Muscles", sub: "Sets by muscle group")
                    .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: 22)
            }.accessibilityIdentifier("progressMuscles")
            TileRule()
            NavigationLink(value: Route.body) {
                HealthRow(icon: "scalemass", title: "Body weight", sub: board.bodySummary)
            }.accessibilityIdentifier("progressBody")
            TileRule()
            NavigationLink(value: Route.steps) {
                HealthRow(icon: "figure.walk", title: "Step history", sub: "Trends, goals and streaks")
                    .zoomSource(ZoomID.steps, in: stackZoom, cornerRadius: 22)
            }.accessibilityIdentifier("progressSteps")
            TileRule()
            NavigationLink(value: Route.supplements) {
                HealthRow(icon: "pill", title: "Supplements", sub: "Personal log")
            }.accessibilityIdentifier("progressSupplements")
            TileRule()
            if let recap = MonthRecap.latest {
                NavigationLink(value: Route.monthlyRecap) {
                    HealthRow(icon: "calendar", title: recap.name, sub: countLabel(recap.workouts, "workout"))
                        .zoomSource(ZoomID.monthlyRecap, in: stackZoom, cornerRadius: 22)
                }.accessibilityIdentifier("monthlyRecap")
                TileRule()
            }
            if case .ready(let y) = year {
                Button { book = YearInIronLink(year: y) } label: {
                    HealthRow(icon: "book", title: "Year in Iron", sub: String(y))
                }.accessibilityIdentifier("yearInIron")
            } else {
                HealthRow(icon: "book", title: "Year in Iron", sub: ProgressTileRules.yearLine(year), chevron: false)
                    .accessibilityIdentifier("yearInIron")
            }
        }.progressCard(vertical: 8)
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

    /// "Bench Press", "Overhead Press".
    var name: String { lift == .press ? "Overhead Press" : lift.exercise }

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

    /// Change in logged bests over up to 90 days, as one percent:
    /// the summed estimates now against their baselines.
    static func stronger(now: Date = .now) -> Int? {
        var before = 0, after = 0
        for lift in MainLift.allCases {
            let sets = sets(lift, now: now)
            guard let old = baseline(sets, now: now), let new = StrengthTrend.best(sets, through: now) else { continue }
            before += old
            after += new.e1rm
        }
        guard before > 0 else { return nil }
        return Int((Double(after - before) / Double(before) * 100).rounded())
    }
}

