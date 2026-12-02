import SwiftUI

struct TrainView: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fixAdded = false
    @AppStorage("program") private var program = "Training Max Waves"
    @State private var browsing = false
    @State private var waveDone = ProcessInfo.processInfo.arguments.contains("-waveDone") || UserDefaults.standard.bool(forKey: "waveDonePending")
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var welcomeDays: Int? = {
        guard let d = TrainingLog.daysSinceLast(), d >= 7 else { return nil }
        return d
    }()
    /// Whether the banner above the hero is open to its full card.
    @State private var bannerOpen = false
    /// Bumped by pull to refresh, so the log, records and program are read again.
    @State private var reloads = 0
    /// The library sheet zooms out of its tile.
    @Namespace private var zoom
    /// The tab stack's namespace: the program tile zooms into Programs.
    @Environment(\.zoomNamespace) private var stackZoom

    private var onWaves: Bool { TrainingProgram.named(program)?.kind == .waves }
    /// Reduce Motion: cards swap and fold without the spring.
    private var calm: Animation? { reduceMotion ? nil : Motion.glide }

    /// What sits above the hero. One at a time, most urgent first: Welcome
    /// back changes today's weights, a lighter week changes this week's,
    /// and a finished wave only reports maxes that already went up.
    private enum Interstitial { case welcomeBack(Int), deload, waveDone }

    private var interstitial: Interstitial? {
        if let d = welcomeDays, onWaves { return .welcomeBack(d) }
        if deload { return .deload }
        if waveDone { return .waveDone }
        return nil
    }

    /// Pull to refresh: readiness again (it shapes today's top set), the
    /// banners' saved flags, then the log, records and program, which the
    /// body reads from storage on the redraw this causes.
    private func reload() async {
        await Recovery.shared.refresh()
        let args = ProcessInfo.processInfo.arguments
        let wave: Bool = args.contains("-waveDone") || UserDefaults.standard.bool(forKey: "waveDonePending")
        let lighter: Bool = args.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
        withAnimation(calm) {
            waveDone = wave
            deload = lighter
        }
        reloads += 1
    }

    var body: some View {
        let _ = reloads
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: program, title: "Train")

                if let interstitial { banner(interstitial) }

                todayCard
                weekStrip
                StatCardRow {
                    programTile
                } trailing: {
                    libraryTile
                }

                // Sets per muscle are the demo week's until they're counted
                // from the log, so only the screenshot walk shows them.
                if Motion.uiTesting { muscleSets }

                if TrainingLog.logs.contains(where: { $0.volume > 0 }) { volumeChart }

                VStack(alignment: .leading, spacing: Space.g2) {
                    SectionHead(title: "Records")
                    let records = LiftRecord.current
                    if records.isEmpty {
                        Text("Your heaviest set of each lift shows here once you've logged a workout.")
                            .tSub()
                            .padding(Space.g4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                            .accessibilityIdentifier("recordsEmpty")
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(records.enumerated()), id: \.element.id) { i, r in
                                Row(divider: i < records.count - 1) {
                                    TitleSub(title: r.lift, sub: r.detail)
                                } trailing: {
                                    VStack(alignment: .trailing, spacing: 2) {
                                        HStack(alignment: .firstTextBaseline, spacing: 3) { Text("\(r.weight)").nM(); UnitText("lb") }
                                        if let gain = r.gain, gain > 0 {
                                            Text("+\(gain) lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.green)
                                        }
                                    }
                                }
                                .accessibilityElement(children: .combine)
                                .scrollTilt()
                            }
                        }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh { await reload() }
        .bruutBackground()
        .sheet(isPresented: $browsing) {
            ExerciseLibraryView()
                .navigationTransition(.zoom(sourceID: "library", in: zoom))
        }
    }

    /// The one interstitial, folded to a row until tapped. Its buttons are
    /// all secondary, so the hero's Start stays the only coral fill here.
    @ViewBuilder private func banner(_ kind: Interstitial) -> some View {
        switch kind {
        case .welcomeBack(let days):
            TrainBanner(id: "welcomeBack", icon: "calendar", tint: Sprint.coral, title: "Welcome back",
                        detail: "\(days) days off. Day \(ProgramState.day + 1) is waiting.", open: $bannerOpen) {
                WelcomeBackCard(daysOff: days) { percent in
                    UserDefaults.standard.set(percent, forKey: "comebackPercent")
                    dismissBanner { welcomeDays = nil }
                    path.append(Route.programDay)
                }
            }
            .transition(.blurReplace)
        case .deload:
            TrainBanner(id: "deloadCard", icon: "leaf.fill", tint: Sprint.green, title: "A lighter week",
                        detail: "Lifts stalled, readiness low", open: $bannerOpen) {
                DeloadCard {
                    Feel.entered()
                    UserDefaults.standard.set(3, forKey: "waveWeek")
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    dismissBanner { deload = false }
                } notYet: {
                    UserDefaults.standard.set(false, forKey: "deloadSuggested")
                    dismissBanner { deload = false }
                }
            }
            .transition(.blurReplace)
        case .waveDone:
            TrainBanner(id: "waveDone", icon: "arrow.up.right", tint: Sprint.green,
                        title: "Wave \(max(1, ProgramState.wave - 1)) done",
                        detail: WaveDoneCard.summary, open: $bannerOpen) {
                WaveDoneCard {
                    UserDefaults.standard.set(false, forKey: "waveDonePending")
                    dismissBanner { waveDone = false }
                }
            }
            .transition(.blurReplace)
        }
    }

    /// Takes the banner away; the next one, if any, comes in folded.
    private func dismissBanner(_ change: () -> Void) {
        withAnimation(calm) {
            change()
            bannerOpen = false
        }
    }

    /// Today is the hero, built like Home's: the day in caps, the lift
    /// big, a tray of the numbers that matter and Start at the bottom.
    /// Start opens the logger straight away with today's sets, readiness
    /// applied; Plan, top right, shows the whole day first.
    @ViewBuilder private var todayCard: some View {
        if onWaves {
            let lift = ProgramState.lift
            let readiness = ProgramToday.readiness
            let comeback = ProgramToday.comeback
            let top = ProgramToday.sets(readiness: readiness, comeback: comeback).last
            hero {
                HStack {
                    Caps(text: "Today · Day \(ProgramState.day + 1)", color: Sprint.coral)
                    Spacer(minLength: Space.g2)
                    planLink(Route.programDay, id: "programToday")
                }
                Text(lift.rawValue).font(.display(60, .black)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, Space.g2)
                if let top {
                    Text(topLine(top, readiness: readiness, comeback: comeback)).tSub()
                        .padding(.top, Space.g1)
                }

                HeroStatTray(stats: [(top.map { "\($0.weight)" } ?? "–", "Top set, lb"),
                                     ("\(lift.trainingMax)", "Training max"),
                                     ("\(ProgramState.week + 1) of 4", "Week")])
                    .padding(.top, Space.g4)

                Button(session.isActive ? "Back to workout" : "Start \(lift.rawValue.lowercased()) day") {
                    ProgramToday.start(session, readiness: readiness, comeback: comeback)
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("waveStart")
                .padding(.top, Space.g4)
            }
        } else if !Motion.uiTesting {
            planHero
        } else if let today = Mock.program.first(where: { $0.state == .today }) {
            hero {
                HStack {
                    Caps(text: "Today · \(today.day)", color: Sprint.coral)
                    Spacer(minLength: Space.g2)
                    planLink(Route.workout, id: "trainPlan")
                }
                Text("\(today.name) day").font(.display(60, .black)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, Space.g2)
                Text("Chest, shoulders and triceps").tSub()
                HeroStatTray(stats: [("6", "Lifts"), ("58", "Min"), ("230", "Top set, lb")])
                    .padding(.top, Space.g4)
                Button(session.isActive ? "Back to workout" : "Start \(today.name.lowercased()) day") { session.start() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("trainStart")
                    .padding(.top, Space.g4)
            }
        }
    }

    /// Any other program: today's plan, the lifts you last trained (or the
    /// first workout onboarding built), with their sets. Start opens them
    /// with last time's weights. UI tests keep the demo's Push day.
    private var planHero: some View {
        let lifts = session.lifts
        let sets = lifts.reduce(0) { $0 + $1.sets }
        let names = lifts.map(\.name)
        let line = names.prefix(3).joined(separator: " · ") + (names.count > 3 ? "  +\(names.count - 3)" : "")
        return hero {
            HStack {
                Caps(text: session.isActive ? "Under way" : "Today", color: Sprint.coral)
                Spacer(minLength: Space.g2)
                planLink(Route.workout, id: "trainPlan")
            }
            Text(session.title).font(.display(60, .black)).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, Space.g2)
            Text(line).tSub()
                .lineLimit(1).minimumScaleFactor(0.85)
            HeroStatTray(stats: [("\(lifts.count)", "Lifts"), ("\(sets)", "Sets"),
                                 ("\(Int((Double(sets) * 2.5).rounded()))", "Min, about")])
                .padding(.top, Space.g4)
            Button(session.isActive ? "Back to workout" : "Start workout") { session.start() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("trainStart")
                .padding(.top, Space.g4)
        }
    }

    /// "Top set 235 × 1+", plus what readiness or a comeback changed, since
    /// Start applies them without showing the plan.
    private func topLine(_ top: ProgramMath.DaySet, readiness: ProgramMath.Readiness, comeback: Int) -> String {
        var line = "Top set \(top.weight) \(top.repsText)"
        if (1...99).contains(comeback) {
            line += " · back at \(comeback)%"
        } else if readiness != .green {
            line += " · readiness \(readiness.tag.lowercased())"
        }
        return line
    }

    /// The day's whole plan, top right of the hero: drawn as small caps,
    /// with a 44 pt tap area that doesn't push the title down.
    private func planLink(_ route: Route, id: String) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 4) {
                Caps(text: "Plan")
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .padding(.leading, Space.g4)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(.rect)
            .padding(.vertical, -Space.g3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Today's plan")
        .accessibilityIdentifier(id)
    }

    private func hero<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) { content() }
            .padding(Space.g4)
            .background { HeroBackground(glow: Sprint.coral, ghost: .barbell) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// Where you are in the program, and the way to change it. Only the
    /// waves track a week; other programs show how often they train.
    private var programTile: some View {
        let weeks = 4
        let current = ProgramState.week
        let days = TrainingProgram.named(program).map { "\($0.daysText) a week" } ?? ""
        return NavigationLink(value: Route.programs) {
            HalfTile(ghost: .symbol("calendar")) {
                Caps(text: "Program")
                Text(program).font(.display(19, .heavy)).textCase(.uppercase)
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.g2)
                if onWaves {
                    HStack(spacing: 3) {
                        ForEach(0..<weeks, id: \.self) { i in
                            Capsule().fill(i < current ? Sprint.coral : i == current ? Sprint.coral.opacity(0.5) : Sprint.s3)
                                .frame(maxWidth: 18).frame(height: 4)
                        }
                    }
                    .accessibilityHidden(true)
                }
                Text(onWaves ? "Wave \(ProgramState.wave), week \(current + 1)" : days)
                    .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                Text("Change").font(.footnote.weight(.bold)).foregroundStyle(Sprint.coral)
            }
            .contentShape(.rect)
            .zoomSource(ZoomID.programs, in: stackZoom, cornerRadius: 18)
        }
        .pressFeel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(onWaves ? "Program \(program), wave \(ProgramState.wave), week \(current + 1) of \(weeks). Change program"
                                    : "Program \(program), \(days). Change program")
        .accessibilityIdentifier("changeProgram")
    }

    /// Every lift with its how-to, by kit.
    private var libraryTile: some View {
        Button { browsing = true } label: {
            HalfTile(ghost: .symbol("dumbbell")) {
                Caps(text: "Exercise library")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(ExerciseLibrary.all.count)").font(.numeral(40, .black))
                    Text("lifts").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
                Spacer(minLength: Space.g2)
                Text("Every kit, each lift with a how-to.")
                    .font(.caption).foregroundStyle(Sprint.muted)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Text("Browse").font(.footnote.weight(.bold)).foregroundStyle(Sprint.coral)
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .matchedTransitionSource(id: "library", in: zoom)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Exercise library, \(ExerciseLibrary.all.count) lifts")
        .accessibilityIdentifier("exerciseLibrary")
    }

    /// The week as one strip: done days dim with a check, today in coral,
    /// what's next with its top set. Program progress and the switch sit
    /// under it, so the whole plan reads in one glance.
    private var weekStrip: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: 6) {
                if onWaves {
                    ForEach(Array(MainLift.allCases.enumerated()), id: \.element.id) { i, lift in
                        let top = ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: lift.trainingMax, readiness: .green).last
                        weekCell(label: "Day \(i + 1)", name: lift.rawValue,
                                 state: i < ProgramState.day ? .past : i == ProgramState.day ? .today : .upcoming,
                                 note: top.map { "\($0.weight)" } ?? "")
                    }
                } else if Motion.uiTesting {
                    ForEach(Mock.program) { day in
                        weekCell(label: day.day, name: day.name, state: day.state,
                                 note: day.state == .upcoming && day.name != "Rest" ? "Next" : "")
                    }
                } else {
                    // The program's week, Monday first. A check only on days
                    // a workout was logged.
                    let plan = Array(TrainingProgram.named(program)?.week ?? "-------")
                    let cal = TrainingLog.calendar
                    let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
                    let todayIndex = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: .now)).day ?? 0
                    let trained = Set(TrainingLog.logs.filter { $0.date >= start }
                        .map { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0.date)).day ?? -1 })
                    ForEach(0..<7, id: \.self) { i in
                        let letter = i < plan.count ? String(plan[i]) : "-"
                        weekCell(label: Self.weekdays[i], name: letter == "-" ? "Rest" : letter,
                                 state: i == todayIndex ? .today : (i < todayIndex && trained.contains(i)) ? .past : .upcoming,
                                 note: "")
                    }
                }
            }
        }
    }

    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private func weekCell(label: String, name: String, state: Mock.ProgramDay.State, note: String) -> some View {
        let today = state == .today
        return VStack(spacing: 6) {
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(today ? Sprint.coral : Sprint.faint)
            Text(name).font(.display(15, .heavy)).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(state == .past ? Sprint.muted : .white)
            Group {
                switch state {
                case .past: Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Sprint.muted)
                case .today: Circle().fill(Sprint.coral).frame(width: 7, height: 7)
                case .upcoming: Text(note).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint).monospacedDigit()
                }
            }
            .frame(height: 12)
        }
        .padding(.vertical, Space.g3)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
        .background(today ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay {
            if today { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Sprint.coral.opacity(0.7), lineWidth: 1.5) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(name), \(state == .past ? "done" : state == .today ? "today" : note)")
    }

    /// Weight moved each week for the last 8 weeks. This week's bar is pale
    /// and marked "so far" until Sunday.
    private var volumeChart: some View {
        let cal = TrainingLog.calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let starts = (0..<8).reversed().map { cal.date(byAdding: .weekOfYear, value: -$0, to: thisWeek) ?? thisWeek }
        let logs = TrainingLog.logs
        let totals = starts.map { start -> Double in
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            return Double(logs.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.volume })
        }
        let last = starts.count >= 2 ? starts[starts.count - 2] : thisWeek
        return TrendChart(kind: .volume, points: TrendPoint.series(totals, dates: starts, partialLast: true),
                          caption: "Weekly volume",
                          context: "Last full week · \(last.formatted(.dateTime.month(.abbreviated).day()))",
                          contextTint: Sprint.muted, height: 140, identifier: "volumeChart")
            .panel()
            .scrollTilt()
    }

    private var muscleSets: some View {
        let scale = 20.0
        return VStack(alignment: .leading, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: Space.g1) {
                SectionHead(title: "Sets per muscle", link: "Map") { path.append(Route.muscles) }
                Text("Last 7 days. The outline is your target.").tSub()
            }
            HStack(spacing: Space.g3) {
                Text(fixAdded ? "Added two sets of RDLs to Tuesday." : "Hamstrings are short this week. Two sets of RDLs on Tuesday closes it.")
                    .tSub()
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !fixAdded {
                    Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { fixAdded = true } } label: { Label("Add", systemImage: "plus") }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("addFix")
                }
            }
            .panel()
            VStack(spacing: 0) {
                ForEach(Array(MuscleVolume.week.enumerated()), id: \.element.id) { i, m in
                    let sets = m.name == "Hamstrings" && fixAdded ? m.sets + 2 : m.sets
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.name).tTitle()
                            Spacer()
                            if m.target.contains(sets) {
                                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Sprint.coral)
                            }
                            Text("\(sets)").nM()
                            Text("/ \(m.target.lowerBound)–\(m.target.upperBound)").font(.caption.weight(.semibold)).foregroundStyle(Sprint.faint)
                        }
                        GeometryReader { geo in
                            let w = geo.size.width
                            ZStack(alignment: .leading) {
                                Capsule().fill(Sprint.s2)
                                Capsule().fill(sets < m.target.lowerBound ? Sprint.faint : Sprint.coral)
                                    .frame(width: w * min(1, Double(sets) / scale))
                                RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5)
                                    .frame(width: w * Double(m.target.upperBound - m.target.lowerBound) / scale, height: 14)
                                    .offset(x: w * Double(m.target.lowerBound) / scale)
                            }
                        }
                        .frame(height: 8)
                        if !m.note.isEmpty { Text(m.note).tCap() }
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { if i < MuscleVolume.week.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(m.name): \(sets) sets, target \(m.target.lowerBound) to \(m.target.upperBound)")
                    .scrollTilt()
                }
            }
        }
    }
}

/// Today's lifts before you start. Tap a lift for its history and how to.
struct WorkoutPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var swapping: Stall?
    @State private var sharing = false
    @State private var kept: Set<String> = []
    @State private var swapped: [String: String] = [:]
    @State private var adding = false
    /// A lift's sheet zooms out of the row that opened it.
    @Namespace private var zoom

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(session.title).tXL()
                    Text(Motion.uiTesting ? "Week 4 · 6 lifts · about 58 min · chest, shoulders, triceps" : planLine).tSub()
                }
                VStack(spacing: Space.g2) {
                    ForEach(groups, id: \.first.id) { group in
                        if let second = group.second {
                            supersetBlock(group.first, second)
                        } else {
                            liftRow(group.first, tag: nil, divider: true)
                            if let stall = Stall.all[group.first.id], !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                                stallCard(stall, name: group.first.name)
                            }
                        }
                    }
                    Button { adding = true } label: {
                        Label("Add a lift", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Sprint.coral)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("previewAddLift")
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        // Start sits in the bottom safe area, so the list scrolls clear of
        // it: the last row (Add a lift) ends above the button, not under it.
        // The strip behind it is the screen's black, so nothing shows
        // through around the button while the list scrolls.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(session.isActive ? "Back to workout" : (Motion.uiTesting ? "Start push day" : "Start workout")) { session.start() }
                .buttonStyle(.sprint())
                .padding(.horizontal, Space.g3)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g2)
                .background(Sprint.bg)
                .accessibilityIdentifier("previewStart")
        }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
                .navigationTransition(.zoom(sourceID: lift.id, in: zoom))
        }
        .sheet(isPresented: $adding) {
            ExerciseLibraryView { e in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    session.addLift(e)
                    session.select(0)
                }
            }
        }
        .sheet(item: $swapping) { stall in
            SwapSheet(stall: stall, name: session.lifts.first { $0.id == stall.liftID }?.name ?? "") { pick in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { swapped[stall.liftID] = pick }
            }
        }
        .sheet(item: $pairing) { lift in
            PairSheet(lift: lift)
                .presentationDetents([.height(340)])
        }
        .sheet(isPresented: $sharing) {
            ShareRoutineSheet().presentationDetents([.large])
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.together) {
                    Label("Train together", systemImage: "person.2.fill")
                }
                .accessibilityIdentifier("trainTogether")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Share routine", systemImage: "square.and.arrow.up") { sharing = true }
                    .accessibilityIdentifier("shareRoutineButton")
            }
        }
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "4 lifts · 15 sets · about 38 min", from the lifts themselves.
    private var planLine: String {
        let lifts = session.lifts
        let sets = lifts.reduce(0) { $0 + $1.sets }
        let minutes = Int((Double(sets) * 2.5).rounded())
        return "\(lifts.count) \(lifts.count == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets") · about \(minutes) min"
    }

    private struct LiftGroup { let first: Lift; let second: Lift? }

    /// Lifts in order, with each superset folded into one group.
    private var groups: [LiftGroup] {
        var out: [LiftGroup] = []
        var used: Set<String> = []
        for lift in session.lifts where !used.contains(lift.id) {
            used.insert(lift.id)
            if let id = session.pairs[lift.id], let b = session.lifts.first(where: { $0.id == id }) {
                used.insert(b.id)
                out.append(LiftGroup(first: lift, second: b))
            } else {
                out.append(LiftGroup(first: lift, second: nil))
            }
        }
        return out
    }

    private func liftRow(_ lift: Lift, tag: String?, divider: Bool) -> some View {
        HStack(spacing: Space.g2) {
            if let tag {
                Text(tag).font(.caption.weight(.heavy)).foregroundStyle(Sprint.coral).frame(width: 24, alignment: .leading)
            }
            Button { detail = lift } label: {
                Row(divider: divider) {
                    HStack(spacing: Space.g3) {
                    LiftThumb(name: swapped[lift.id] ?? lift.name, glyph: lift.glyph, size: 44)
                    VStack(alignment: .leading, spacing: Space.g1) {
                        HStack(spacing: Space.g1) {
                            Text(swapped[lift.id] ?? lift.name).tTitle()
                            if Stall.all[lift.id] != nil && swapped[lift.id] == nil {
                                Label("Stuck", systemImage: "arrow.right")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6).frame(height: 20)
                                    .background(Sprint.s2, in: .rect(cornerRadius: 6))
                            }
                        }
                        Text(swapped[lift.id].map { _ in "Swapped for 4 weeks. \(lift.name) comes back \(Stall.all[lift.id]?.retest ?? "")" } ?? lift.lastLine).tSub()
                    }
                    }
                } trailing: {
                    HStack(spacing: Space.g2) {
                        Text(lift.target).font(.numeral(20))
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                    }
                }
            }
            .pressFeel()
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityIdentifier("lift-\(lift.id)")
            if tag == nil {
                Button { pairing = lift } label: {
                    Image(systemName: "link").font(.system(size: 13, weight: .bold)).foregroundStyle(Sprint.muted)
                        .frame(width: 32, height: 32)
                        .background(Sprint.s2, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Superset \(lift.name) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
    }

    private func stallCard(_ stall: Stall, name: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(CoachVoice.current.stalled(name, weeks: stall.weeks)).tTitle()
            Text(stall.detail).tSub()
            HStack(spacing: Space.g2) {
                Button { swapping = stall } label: { Label("See swaps", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("seeSwaps")
                Button("Keep it") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = kept.insert(stall.liftID) } }
                    .buttonStyle(.sprint(.secondary, .small))
            }
            .padding(.top, Space.g1)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .padding(.vertical, Space.g2)
    }

    private func supersetBlock(_ a: Lift, _ b: Lift) -> some View {
        let rest = session.pairRest[a.id] ?? 90
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Superset · rest \(TimeInterval(rest).clock) after both").tCap()
                Spacer()
                Button("Break") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) } }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
                    .accessibilityIdentifier("break-\(a.id)")
            }
            .padding(.top, Space.g2)
            liftRow(a, tag: "A1", divider: true)
            liftRow(b, tag: "A2", divider: false)
        }
        .padding(.horizontal, Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Pick a neighbour to superset with and the rest after both.
private struct PairSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let lift: Lift
    @State private var partnerID: String?
    @State private var rest = 90

    private var neighbours: [Lift] {
        guard let i = session.lifts.firstIndex(where: { $0.id == lift.id }) else { return [] }
        return [i + 1, i - 1]
            .filter { session.lifts.indices.contains($0) }
            .map { session.lifts[$0] }
            .filter { session.partner(of: $0.id) == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Text("Superset \(lift.name)").tM()
            Text("One set of each back to back, then rest once.").tSub()
            if neighbours.isEmpty {
                Text("The lifts next to this one are already paired.").tSub()
            } else {
                HStack(spacing: Space.g2) {
                    ForEach(neighbours) { other in
                        let on = (partnerID ?? neighbours.first?.id) == other.id
                        Button(other.name) { partnerID = other.id }
                            .buttonStyle(.sprint(on ? .tint : .secondary, .medium))
                    }
                }
            }
            HStack(spacing: Space.g3) {
                Text("Rest after both").tTitle()
                Spacer()
                Button("−15") { rest = max(15, rest - 15) }.buttonStyle(.sprint(.secondary, .small))
                Text(TimeInterval(rest).clock).nM().frame(width: 64)
                Button("+15") { rest = min(600, rest + 15) }.buttonStyle(.sprint(.secondary, .small))
            }
            Button("Make superset") {
                if let other = partnerID ?? neighbours.first?.id {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.makeSuperset(lift.id, with: other, rest: rest) }
                }
                dismiss()
            }
            .buttonStyle(.sprint())
            .disabled(neighbours.isEmpty)
            .accessibilityIdentifier("makeSuperset")
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Sprint.bg)
    }
}

extension Stall: Identifiable { var id: String { liftID } }

/// Three swaps that train the same thing, best fit first.
private struct SwapSheet: View {
    @Environment(\.dismiss) private var dismiss
    let stall: Stall
    let name: String
    var onSwap: (String) -> Void
    @State private var choice = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Swap \(name)").tL()
                    Text("For 4 weeks, then you test it again").tSub()
                }
                Spacer()
                IconButton(systemName: "xmark", label: "Close") { dismiss() }
            }
            VStack(spacing: 0) {
                ForEach(Array(stall.swaps.enumerated()), id: \.offset) { i, s in
                    Button { choice = i } label: {
                        HStack(alignment: .top, spacing: Space.g3) {
                            Circle()
                                .strokeBorder(choice == i ? Sprint.coral : Sprint.s3, lineWidth: choice == i ? 7 : 2)
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: Space.g1) {
                                HStack(spacing: Space.g1) {
                                    Text(s.name).tTitle()
                                    if i == 0 { Tag(text: "Best fit", tint: Sprint.coral) }
                                    if let lift = ExerciseLibrary.named(s.name) {
                                        HStack(spacing: 4) {
                                            EquipmentIcon(kind: lift.glyph, filled: choice == i, size: 13)
                                            Text(lift.stations.first(where: \.ownsIcon)?.title ?? lift.equipment.rawValue)
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(choice == i ? Sprint.coral : Sprint.muted)
                                        .padding(.horizontal, Space.g2).padding(.vertical, 3)
                                        .background((choice == i ? Sprint.coral : Sprint.muted).opacity(0.16) as Color, in: .capsule)
                                    }
                                }
                                Text(s.why).tSub()
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Space.g3)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityAddTraits(choice == i ? .isSelected : [])
                }
            }
            Text("\(name) comes back on \(stall.retest). If you beat 135 × 8, it stays.").tSub()
            Spacer()
            Button("Swap for 4 weeks") { onSwap(stall.swaps[choice].name); dismiss() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("confirmSwap")
        }
        .padding(Space.g4)
        .background(Sprint.bg)
    }
}

/// Off-center rows and cards lean back a little as they scroll in and out:
/// up to 8 degrees of tilt and down to 0.96 scale at the edges, flat in the
/// middle. Reduce Motion and UI tests keep them flat.
private struct ScrollTilt: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 0 keeps everything flat.
    private var amount: Double { reduceMotion || Motion.uiTesting ? 0 : 1 }

    func body(content: Content) -> some View {
        content.scrollTransition(.interactive, axis: .vertical) { [k = self.amount] effect, phase in
            effect
                .scaleEffect(CGFloat(1 - 0.04 * abs(phase.value) * k))
                .rotation3DEffect(.degrees(phase.value * 8 * k), axis: (x: 1, y: 0, z: 0))
        }
    }
}

private extension View {
    func scrollTilt() -> some View { modifier(ScrollTilt()) }
}

/// Your heaviest set of a lift, for Train's Records list.
struct LiftRecord: Identifiable {
    let lift: String
    let weight: Int
    /// "Heaviest set · 5 reps · Nov 18".
    let detail: String
    /// Pounds over the heaviest set before it, when there was one.
    let gain: Int?
    var id: String { lift }

    /// The five most recent bests from the logged sets, newest first. The
    /// screenshot walk shows the demo records.
    static var current: [LiftRecord] {
        if Motion.uiTesting {
            return Mock.records.map { LiftRecord(lift: $0.lift, weight: $0.weight, detail: "Heaviest single · \($0.when)", gain: $0.gain) }
        }
        let loaded = LiftHistory.all.filter { $0.weight > 0 && $0.reps > 0 && !$0.lift.hasSuffix(", volume") }
        var out: [(record: LiftRecord, date: Date)] = []
        for sets in Dictionary(grouping: loaded, by: { $0.lift.lowercased() }).values {
            guard let best = sets.max(by: { a, b in a.weight == b.weight ? a.date > b.date : a.weight < b.weight }) else { continue }
            let before = sets.filter { $0.date < best.date }.map(\.weight).max()
            let day = best.date.formatted(.dateTime.month(.abbreviated).day())
            let reps = best.reps == 1 ? "1 rep" : "\(best.reps) reps"
            out.append((LiftRecord(lift: best.lift, weight: best.weight, detail: "Heaviest set · \(reps) · \(day)",
                                   gain: before.map { best.weight - $0 }), best.date))
        }
        return out.sorted { $0.date > $1.date }.prefix(5).map { $0.record }
    }
}
