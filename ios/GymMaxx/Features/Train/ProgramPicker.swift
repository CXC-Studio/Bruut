import SwiftUI

/// The four main lifts a training-max program runs on.
enum MainLift: String, CaseIterable, Identifiable {
    case squat = "Squat", bench = "Bench", deadlift = "Deadlift", press = "Press"
    var id: String { rawValue }
    var exercise: String {
        switch self {
        case .squat: "Back Squat"
        case .bench: "Bench Press"
        case .deadlift: "Deadlift"
        case .press: "Standing OHP"
        }
    }
    var lower: Bool { self == .squat || self == .deadlift }

    /// Your estimated max from your own numbers: the best set of this lift
    /// logged on this phone, else a five-rep weight you typed at setup (an
    /// older onboarding asked). Nil with neither: Bruut never makes one up.
    var known: (value: Int, fromLog: Bool)? {
        let logged = LiftHistory.sets(for: exercise)
            .compactMap { SmartSets.estimatedMax(weight: $0.weight, reps: $0.reps) }
            .max()
        if let logged, logged > 0 { return (logged, true) }
        guard let five = setupFiveRep, let e = SmartSets.estimatedMax(weight: five, reps: 5) else { return nil }
        return (e, false)
    }

    /// The five-rep weight you typed at setup, where an older onboarding
    /// asked. Nil when you never gave one, and always for press.
    private var setupFiveRep: Int? {
        guard let key = setupKey, let v = UserDefaults.standard.object(forKey: key) as? Int, v > 0 else { return nil }
        return v
    }

    /// Where setup kept the five-rep weight.
    private var setupKey: String? {
        switch self {
        case .squat: "start-squat"
        case .bench: "start-bench"
        case .deadlift: "start-deadlift"
        case .press: nil
        }
    }

    /// The estimate the program's maths starts from: yours where Bruut has
    /// one. Press with none of its own starts at about two thirds of your
    /// bench. Nil with nothing of yours: the lift starts on the empty bar
    /// (`trainingMax`), and Training maxes lets you set it.
    var estimated: Int? {
        if Motion.uiTesting {
            // The screenshot walk's lifter.
            if let l = Mock.lifts.first(where: { $0.name == exercise }) { return l.e1rm }
            switch self {
            case .squat: return 315
            case .bench: return 255
            case .deadlift: return 375
            case .press: return 155
            }
        }
        if let known { return known.value }
        if self == .press, let bench = MainLift.bench.estimated { return ProgramMath.round(Double(bench) * 0.65) }
        return nil
    }

    private var key: String { "tm.\(rawValue.lowercased())" }

    /// The training max the program works from: the one set (Training
    /// maxes, or a wave's end), else 85 or 90% of your estimate, else the
    /// empty bar, so with nothing of yours every set starts on the bar.
    var trainingMax: Int {
        let v = UserDefaults.standard.integer(forKey: key)
        if v > 0 { return v }
        guard let est = estimated else { return Loading.barPounds }
        return ProgramMath.trainingMax(estimated: est, percent: ProgramState.tmPercent)
    }

    func setTrainingMax(_ v: Int) { UserDefaults.standard.set(v, forKey: key) }

    /// Back to working from your estimate (or the empty bar without one).
    func clearTrainingMax() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Where you are in the waves. Days are numbered, not dated, so a missed
/// week never breaks anything. Leaving the waves keeps the place, so
/// choosing them again resumes it; `restart()` goes back to day 1.
enum ProgramState {
    /// Tests point this at a suite of their own.
    static var defaults: UserDefaults = .standard

    private static var uiTesting: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    /// UI tests: the walk's fixed place (wave 3, week 3, bench day), or the
    /// one a launch passes (`-waveDay 0 -waveWeek 0 -waveNumber 1`: a new
    /// lifter's first day, as onboarding's payoff plans it).
    private static func staged(_ key: String, _ fixed: Int) -> Int {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-" + key), i + 1 < args.count, let n = Int(args[i + 1]) else { return fixed }
        return n
    }

    static var tmPercent: Int {
        let v = UserDefaults.standard.integer(forKey: "tmPercent")
        return v == 85 ? 85 : 90
    }
    /// Week of the wave, 0 to 3 (3 is the lighter week).
    static var week: Int {
        if uiTesting { return staged("waveWeek", 2) }
        return min(3, max(0, defaults.integer(forKey: "waveWeek")))
    }
    /// Day of the week's four, 0 to 3: squat, bench, deadlift, press.
    static var day: Int {
        if uiTesting { return staged("waveDay", 1) }
        return min(3, max(0, defaults.integer(forKey: "waveDay")))
    }
    static var wave: Int {
        if uiTesting { return staged("waveNumber", 3) }
        return max(1, defaults.integer(forKey: "waveNumber"))
    }
    static var lift: MainLift { MainLift.allCases[day] }

    /// True once the waves have moved past wave 1, week 1, day 1.
    static var hasProgress: Bool { day > 0 || week > 0 || wave > 1 }

    static func advance() {
        var d = day + 1, w = week
        if d > 3 { d = 0; w += 1 }
        if w > 3 {
            w = 0
            defaults.set(wave + 1, forKey: "waveNumber")
            defaults.set(true, forKey: "waveDonePending")
        }
        defaults.set(d, forKey: "waveDay")
        defaults.set(w, forKey: "waveWeek")
    }

    /// Restart from day 1: wave 1, week 1, day 1. The training maxes and
    /// the log stay as they are; the heavy-week tests of the old run go.
    static func restart() {
        defaults.set(0, forKey: "waveWeek")
        defaults.set(0, forKey: "waveDay")
        defaults.set(1, forKey: "waveNumber")
        defaults.removeObject(forKey: "waveDonePending")
        defaults.removeObject(forKey: testsKey)
        defaults.removeObject(forKey: easedKey)
    }

    // MARK: The heavy week's tests

    /// Each lift's counted 3+ set: the wave it was in and its reps.
    static let testsKey = "waveTests"
    /// Set when a waves day starts: readiness or a welcome-back percent
    /// lightened it, so its top set can't count.
    static let easedKey = "waveDayEased"

    /// Keeps a lift's heavy-week test for the wave it was in.
    static func recordTest(_ lift: MainLift, reps: Int, wave: Int) {
        var all = defaults.dictionary(forKey: testsKey) as? [String: [Int]] ?? [:]
        all[lift.rawValue] = [wave, reps]
        defaults.set(all, forKey: testsKey)
    }

    /// A lift's counted 3+ set's reps in that wave, or nil: none counted.
    static func test(_ lift: MainLift, wave: Int) -> Int? {
        guard let kept = (defaults.dictionary(forKey: testsKey) as? [String: [Int]])?[lift.rawValue],
              kept.count == 2, kept[0] == wave else { return nil }
        return kept[1]
    }

    /// Finishing a waves day, before it moves on: on the heavy week, the
    /// main lift's top set is kept as its test when it counts
    /// (`ProgramMath.waveTest`). `sets` are the main lift's ticked sets.
    static func finishDay(sets: [(weight: Int, reps: Int)]) {
        let eased = defaults.bool(forKey: easedKey)
        defaults.removeObject(forKey: easedKey)
        guard week == 2, let reps = ProgramMath.waveTest(sets: sets, tm: lift.trainingMax, eased: eased) else { return }
        recordTest(lift, reps: reps, wave: wave)
    }
}

// MARK: - Picker

/// Programs: one pick from your onboarding answers on top, then the rest,
/// filtered by days a week. Each says what kit it needs, and the ones your
/// kit fits come first.
struct ProgramsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @AppStorage("firstWorkoutDone") private var firstDone = true
    var onFinish: () -> Void = {}
    /// The tool pills' switch (TrainTools).
    var switchTo: ((Route) -> Void)? = nil
    @AppStorage(TodayWorkout.programKey) private var current = ""
    @AppStorage("daysPerWeek") private var daysPerWeek = 4
    @State private var filter = 0
    /// The program page zooms out of the card or row that opened it.
    @Namespace private var zoom

    private let filters = ["All", "3 days", "4 days", "5+ days"]

    @AppStorage("goal") private var goal = 0
    /// Unanswered reads as a beginner (`ProgramChoice`).
    @AppStorage("experience") private var experience = 0

    /// New lifters get one of the three beginner plans; muscle goals look at
    /// the hypertrophy plans first, everything else at the strength ones,
    /// then the first that fits your kit and your days (ProgramChoice, as
    /// onboarding picks).
    private var picked: TrainingProgram {
        ProgramChoice.pick(goal: goal, experience: experience, days: daysPerWeek, fits: { KitFit.fits($0) })
    }

    private var goalText: String {
        let goals = OnboardingFlow.goals
        return goals.indices.contains(goal) ? goals[goal].0.lowercased() : "get stronger"
    }

    /// The program on top: the one you're on, else the one picked for you.
    private var hero: TrainingProgram { TrainingProgram.named(current) ?? picked }
    private var onHero: Bool { hero.name == current }

    private var rest: [TrainingProgram] {
        KitFit.ordered(TrainingProgram.all.filter { $0 != hero }.filter { p in
            switch filter {
            case 1: p.days.contains(3)
            case 2: p.days.contains(4)
            case 3: p.days.upperBound >= 5
            default: true
            }
        })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                // train-pages.html, `?shot=programs`: on the wash, back top
                // left, the tool pills with Programs lit.
                VStack(alignment: .leading, spacing: 2) {
                    BackHeader(title: "Programs", onWash: true, date: Day.header(HomeDemo.now))
                    TrainTools(lit: .programs, switchTo: switchTo)
                }

                NavigationLink {
                    ProgramDetailView(program: hero, onFinish: onFinish)
                        .navigationTransition(.zoom(sourceID: hero.id, in: zoom))
                } label: {
                    if onHero { yourTile } else { heroBlock }
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: hero.id, in: zoom)
                .accessibilityIdentifier("program-0")

                if onHero {
                    HStack(spacing: Space.g2) {
                        if hero.kind == .waves {
                            NavigationLink { TrainingMaxView(program: hero, onFinish: onFinish) } label: {
                                TrainToolPill(title: "Check your maxes")
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("programsCheckMaxes")
                        }
                        Button {
                            current = ""
                            Feel.selection()
                            onFinish()
                        } label: {
                            TrainToolPill(title: "Use my own plan")
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Voice.programLeave(current: current))
                        .accessibilityIdentifier("programsLeave")
                    }
                }

                if KitFit.dumbbellFirst {
                    Text("The dumbbell programs fit your kit. The barbell ones need a bar, a rack and a bench.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }

                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(Array(filters.enumerated()), id: \.offset) { i, f in
                            Button {
                                guard filter != i else { return }
                                Feel.selection()
                                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { filter = i }
                            } label: {
                                Text(f).font(TrainLook.pill)
                                    .foregroundStyle(filter == i ? Color.black : Color.white)
                                    .padding(.horizontal, Space.g4).frame(height: 34)
                                    .background(filter == i ? Color.white : TrainLook.onWash, in: .capsule)
                                    .frame(minHeight: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(filter == i ? .isSelected : [])
                            .accessibilityIdentifier("programFilter-\(i)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()

                VStack(spacing: 0) {
                    HStack {
                        TrainCaps(text: "\(onHero ? "More programs" : "Programs") · \(rest.count)")
                        Spacer()
                        TrainCaps(text: filters[filter], color: TrainLook.second)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                    ForEach(Array(rest.enumerated()), id: \.element.id) { i, p in
                        NavigationLink {
                            ProgramDetailView(program: p, onFinish: onFinish)
                                .navigationTransition(.zoom(sourceID: p.id, in: zoom))
                        } label: {
                            programRow(p, divider: i < rest.count - 1)
                        }
                        .pressFeel()
                        .matchedTransitionSource(id: p.id, in: zoom)
                        .accessibilityIdentifier("program-\(i + 1)")
                    }
                }
                .padding(.bottom, 4)
                .background(TrainCardBackground())
                .animation(Motion.glide, value: filter)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .dayWash(rest: false)
        .bruutBackground()
        .statusFade(DayKind.top(rest: false))
        .aheadPage()
    }

    /// Your program as Train's tile (`TrainBoardState.tile`), "Yours ›" in
    /// place of Change: tap for its page.
    private var yourTile: some View {
        let now = HomeDemo.now
        let board = TrainBoardState.make(now: now, session: session, program: current, firstDone: firstDone,
                                         restRecommended: false)
        let tile = board.tile(now: now, session: session)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                TrainCaps(text: tile.caps)
                Spacer(minLength: Space.g2)
                HStack(spacing: 5) {
                    Text("Yours")
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                }
                .font(TrainLook.change)
                .foregroundStyle(TrainLook.second)
            }
            .frame(height: 16)
            TrainBars(bars: tile.bars.enumerated().map { pair in
                TrainBar(id: pair.offset, label: pair.element.label,
                         state: pair.element.state == .done ? .done : pair.element.state == .now ? .now : .toCome)
            })
            .padding(.top, 10)
            TileType.text(tile.line, size: TrainLook.tileLineSize, plain: TrainLook.quietInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, 16)
                .accessibilityIdentifier("programsStatus")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TrainCardBackground())
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func programRow(_ p: TrainingProgram, divider: Bool) -> some View {
        let fits = KitFit.fits(p)
        return HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.name).font(TrainLook.programName).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.85)
                Text(p.name == current ? (ProgramRun.status(p) ?? p.who) : p.who)
                    .font(TrainLook.statWord).foregroundStyle(TrainLook.quietInk).lineLimit(1)
                if !fits {
                    Text("Needs a \(KitFit.needs(p).lowercased())")
                        .font(.caption.weight(.semibold)).foregroundStyle(Sprint.amber)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            Spacer(minLength: Space.g2)
            VStack(alignment: .trailing, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Self.daysNumber(p)).font(TrainLook.programDays).foregroundStyle(Color.white).lineLimit(1)
                    Text("days").font(TrainLook.rowUnit).tracking(0.7).textCase(.uppercase).foregroundStyle(TrainLook.quietInk)
                }
                .fixedSize()
                Text("\(p.minutes) min").font(TrainLook.statWord).foregroundStyle(TrainLook.quietInk)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(TrainLook.chevron)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 58)
        .overlay(alignment: .bottom) { if divider { TrainRule().padding(.horizontal, 18) } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// "4", "3–4".
    static func daysNumber(_ p: TrainingProgram) -> String {
        p.days.lowerBound == p.days.upperBound ? "\(p.days.lowerBound)" : "\(p.days.lowerBound)–\(p.days.upperBound)"
    }

    /// The program on top, as the page's hero: YOUR PROGRAM · WAVE 3 (or
    /// PICKED FOR YOU), the name in the wide face, the wave's weeks, and a
    /// line on where you are or what it is.
    private var heroBlock: some View {
        let p = hero
        let fits = KitFit.fits(p)
        let caps = onHero ? (p.kind == .waves ? "Your program · wave \(ProgramState.wave)" : "Your program")
                          : "Picked for you · \(daysPerWeek) days · \(goalText)"
        return VStack(alignment: .leading, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Caps(text: caps)
                Text(p.name)
                    .wide(.title)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            if onHero, p.kind == .waves {
                WaveBars(week: ProgramState.week)
            }
            if onHero, let status = ProgramRun.status(p) {
                Text(status)
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("programsStatus")
            } else {
                Text(p.blurb).font(.subheadline).foregroundStyle(Color.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                HStack(alignment: .firstTextBaseline, spacing: Space.g4) {
                    StatsRow(stats: [AheadStat(value: Self.daysNumber(p), word: "days a week"),
                                     AheadStat(value: "\(p.minutes)", word: "min")])
                    Label(fits ? "Fits your kit" : "Needs a \(KitFit.needs(p).lowercased())",
                          systemImage: fits ? "checkmark" : "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(fits ? Sprint.green : Sprint.amber)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

// MARK: - Program page

/// What it is, what it needs, how it moves in three lines, what happens
/// when you miss, and real weights at your max, not percentages to work out.
struct ProgramDetailView: View {
    let program: TrainingProgram
    var onFinish: () -> Void = {}
    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var current = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @State private var recovery = Recovery.shared
    @State private var week = 0
    @State private var confirmRestart = false
    /// Bumped by Restart from day 1, so the page reads the run again.
    @State private var resets = 0
    /// The screen's height, for the iPhone SE's first screen (`short`).
    @State private var screenHeight: CGFloat = 900

    /// The smallest iPhones (667 pt): the blurb steps aside and the week's
    /// rows are a little shorter, so the card and THE WEEK, today's row
    /// included, sit above the slot on the first screen.
    private var short: Bool { screenHeight < 700 }

    /// True when you've been on this program and it has moved: choosing it
    /// resumes, and Restart from day 1 shows.
    private var resumable: Bool {
        program.kind == .waves ? ProgramState.hasProgress : ProgramRun.hasProgress(program)
    }

    var body: some View {
        let _ = resets
        let fits = KitFit.fits(program)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                // train-pages.html, `?shot=program`: on the wash, back top left.
                BackHeader(title: "Program", onWash: true, date: Day.header(HomeDemo.now))
                // Set tight enough that the card, THE WEEK and the pills
                // sit above the slot on a 6.3" iPhone, as the mockup has them.
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            TrainCaps(text: "\(program.level) · \(program.cycle)")
                            Spacer(minLength: Space.g2)
                            if program.name == current, program.kind == .waves {
                                TrainCaps(text: "Wave \(ProgramState.wave)", color: TrainLook.second)
                            }
                        }
                        ProgramTitle(name: program.name, words: program.words)
                    }
                    if !short {
                        Text(program.blurb).font(TrainLook.howToLine).foregroundStyle(Color.white.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if program.name == current, program.kind == .waves {
                        TrainBars(bars: TrainTileRules.wavesBars(week: ProgramState.week, weekDone: false).enumerated().map { pair in
                            TrainBar(id: pair.offset, label: pair.element.label,
                                     state: pair.element.state == .done ? .done : pair.element.state == .now ? .now : .toCome)
                        })
                        .padding(.top, 2)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Space.g4) {
                        // "4 days a week · 60 min", one line as the mockup sets it.
                        TileType.text(TileWords([.bold("\(ProgramsView.daysNumber(program)) days"),
                                                 .plain(" a week · \(program.minutes) min")]),
                                      size: TrainLook.programStatSize, plain: TrainLook.quietInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Label(fits ? "Fits your kit" : "Needs a \(KitFit.needs(program).lowercased())",
                              systemImage: fits ? "checkmark" : "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(fits ? Sprint.green : Sprint.amber)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    if !fits {
                        Text("Needs a \(KitFit.needs(program).lowercased()). Your setup has none.")
                            .font(.footnote.weight(.medium)).foregroundStyle(Sprint.amber)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(TrainCardBackground())

                theWeek
                    .padding(.top, -Space.g4 + 10)

                // On the program you're on: Your maxes, How it moves, Own plan.
                if program.name == current {
                    pills(proxy)
                        .padding(.top, -Space.g4 + 10)
                }

                if program.kind == .waves { waveTable }

                VStack(alignment: .leading, spacing: 0) {
                    TileHead(title: "How it moves", trailing: program.who)
                    ForEach(Array(program.rules.map { TrainingProgram.inUnit($0) }.enumerated()), id: \.offset) { i, r in
                        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                            Text("\(i + 1)").font(.subheadline.weight(.bold)).frame(width: 14, alignment: .leading)
                            Text(r).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { TileRule().padding(.leading, 16) }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Image(systemName: "arrow.uturn.backward").font(.caption.weight(.bold)).foregroundStyle(Sprint.muted).frame(width: 14)
                        Text(program.miss).font(.subheadline).foregroundStyle(Sprint.muted).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, Space.g3)
                }
                .aheadTile()
                .id(Self.howItMovesID)

                if let plan = ProgramCatalog.plan(program.id) { daysBoard(plan) }

                if program.name != current {
                    // What starting it touches, said right above the button.
                    Text(resumable ? Voice.programResume(status: ProgramRun.status(program), current: current)
                                   : Voice.programStart(current: current))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("programScope")
                    startButton
                    if resumable {
                        restartButton.frame(maxWidth: .infinity)
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // On the program you're on, the slot says so and holds Restart.
            // The page fades to black behind it and the nav, so nothing
            // scrolled under them shows in between.
            if program.name == current {
                onItStrip
                    .padding(.horizontal, Space.gutter)
                    .padding(.bottom, BottomNav.floating(workout: false) + HomeLook.navGap)
                    .background { SlotBackdrop() }
            }
        }
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = $0 }
        }
        .dayWash(rest: false)
        .bruutBackground()
        .statusFade(DayKind.top(rest: false))
        .aheadPage()
        .confirmationDialog("Restart \(program.name) from day 1?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart from day 1", role: .destructive) { restart() }
                .accessibilityIdentifier("confirmRestartProgram")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(Voice.programRestart)
        }
    }

    /// On the program you're on (train-pages.html): a dark strip, the green
    /// disc, "On it · week 3 of 4", and Restart from day 1 as a grey pill in
    /// it, which asks first.
    private var onItStrip: some View {
        let weekWords: String = program.kind == .waves ? "week \(ProgramState.week + 1) of 4"
            : (ProgramRun.status(program).map { $0.components(separatedBy: " · ").first ?? $0 } ?? program.cycle).lowercased()
        return HStack(spacing: 10) {
            GreenTick(size: 22)
            TileType.text(TileWords([.bold("On it"), .plain(" · \(weekWords)")]), size: 16, plain: TrainLook.quietInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            if resumable {
                Button { confirmRestart = true } label: {
                    Text("Restart from day 1")
                        .font(TrainLook.stripChip)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(Sprint.s2, in: .capsule)
                        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityHint(Voice.programRestart)
                .accessibilityIdentifier("restartProgram")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Sprint.s1, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("programOnIt")
    }

    /// Restart from day 1, quiet under the main button: it asks first.
    private var restartButton: some View {
        Button("Restart from day 1") { confirmRestart = true }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Sprint.muted)
            .hitArea44()
            .accessibilityHint(Voice.programRestart)
            .accessibilityIdentifier("restartProgram")
    }

    /// Back to day 1. The log is never touched.
    private func restart() {
        if program.kind == .waves {
            ProgramState.restart()
        } else {
            ProgramRun.restart(program)
        }
        Feel.selection()
        resets += 1
    }

    private static let howItMovesID = "programHowItMoves"

    /// The grey pills under THE WEEK on the program you're on
    /// (train-page-program.png): Your maxes (the waves' training maxes),
    /// How it moves (down to its tile) and Own plan (off the program:
    /// Start opens your own plan again).
    private func pills(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 8) {
            if program.kind == .waves {
                NavigationLink { TrainingMaxView(program: program, onFinish: onFinish) } label: {
                    TrainToolPill(title: "Your maxes")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkMaxes")
            }
            Button {
                Feel.selection()
                withAnimation(Motion.uiTesting ? nil : Motion.glide) { proxy.scrollTo(Self.howItMovesID, anchor: .top) }
            } label: {
                TrainToolPill(title: "How it moves")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("programHowItMovesPill")
            Button {
                current = ""
                Feel.selection()
                onFinish()
            } label: {
                TrainToolPill(title: "Own plan")
            }
            .buttonStyle(.plain)
            .accessibilityHint(Voice.programLeave(current: current))
            .accessibilityIdentifier("leaveProgram")
            Spacer(minLength: 0)
        }
    }

    /// Start program: the waves ask for your maxes first; the others start
    /// at once. A program you've been on says Resume and picks up where you
    /// left off (the waves keep their maxes, so they skip the check).
    @ViewBuilder private var startButton: some View {
        if program.kind == .waves, !resumable {
            NavigationLink { TrainingMaxView(program: program, onFinish: onFinish) } label: {
                Text("Start program")
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("startProgram")
        } else {
            Button(resumable ? "Resume program" : "Start program") {
                // Where you left off, or day 1 from the next workout; the
                // log stays as it is.
                if program.kind != .waves { ProgramRun.choose(program) }
                current = program.name
                Feel.entered()
                onFinish()
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("startProgram")
        }
    }

    private var waveTable: some View {
        let tm = MainLift.bench.trainingMax
        let bar = Loading.barPounds
        let sets = ProgramMath.day(ProgramMath.waveWeek(week), tm: tm, readiness: .green, bar: bar)
        let plan = ProgramMath.waveWeek(week)
        return VStack(alignment: .leading, spacing: 0) {
            TileHead(title: "Bench at a \(Units.number(tm)) max", trailing: "Your weights")
            SegmentedTrack(options: [0, 1, 2, 3], selected: week,
                           title: { $0 == 3 ? "Deload" : "W\($0 + 1)" }, label: "Week") { pick in
                withAnimation(Motion.glide) { week = pick }
            }
            .padding(14)
            .accessibilityIdentifier("programWeek")
            ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                HStack {
                    Text("\(plan[i].percent)%").font(.subheadline.weight(.semibold)).foregroundStyle(Sprint.muted).monospacedDigit()
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Units.number(s.weight)).wide(.row).contentTransition(.numericText(value: Double(s.weight)))
                        Text(s.repsText).font(.subheadline.weight(s.allOut ? .heavy : .semibold)).foregroundStyle(s.allOut ? Color.white : Sprint.muted)
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .overlay(alignment: .top) { TileRule().padding(.leading, 14) }
                .accessibilityElement(children: .combine)
            }
            Text(week == 3 ? "Lighter week. Then the training max goes up."
                 : "Last set: as many good reps as you can. Then 5 × 10 at \(Units.number(max(bar, ProgramMath.round(Double(tm) * 0.5)))) as Big Volume.")
                .tSub()
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { TileRule() }
        }
        .aheadTile()
    }

    /// Each day of the program, as it runs on your kit: its name, then a
    /// line per lift with its sets and reps.
    private func daysBoard(_ plan: ProgramPlan) -> some View {
        let days = Self.dayLines(plan)
        return VStack(alignment: .leading, spacing: 0) {
            TileHead(title: "The days", trailing: plan.weeks.map { "\($0)-week blocks" } ?? "No fixed length")
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(i + 1) · \(day.name)").font(.subheadline.weight(.semibold))
                    Text(day.lines).tSub().fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { if i > 0 { TileRule().padding(.leading, 14) } }
                .accessibilityElement(children: .combine)
            }
        }
        .aheadTile()
        .accessibilityIdentifier("programDays")
    }

    /// The days as the board shows them, with your kit's stand-ins for
    /// lifts it can't do.
    private static func dayLines(_ plan: ProgramPlan) -> [(name: String, lines: String)] {
        let kit = KitFit.kit
        return plan.days.map { day in
            let lines: [String] = day.slots.compactMap { slot in
                guard let e = ProgramEngine.exercise(for: slot, kit: kit) else { return nil }
                return "\(e.name)  \(slot.target)"
            }
            return (day.name, lines.joined(separator: "\n"))
        }
    }

    /// THE WEEK (train-page-program.png): a row a day, Monday first: the
    /// day's caps, its name and its top set, a green disc on a day trained
    /// this week, TODAY on today, rest days grey. On the program you're on
    /// it is your week: the days trained from the log, today's workout and
    /// the program's days to come, as Train's cards count them. On any
    /// other program, the days it trains, in turn, with no numbers.
    private var theWeek: some View {
        let onIt = program.name == current
        let week = onIt ? liveWeek() : plannedWeek
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: Space.g2) {
                TrainCaps(text: "The week")
                Spacer(minLength: Space.g2)
                if let caps = week.caps { TrainCaps(text: caps, color: TrainLook.second) }
            }
            .frame(height: 16)
            // Every top set with its lift ("Deadlift · top 385 × 3+") when
            // they all fit, else every one without it: never a mix.
            ViewThatFits(in: .horizontal) {
                weekGrid(week.rows, lifts: true)
                weekGrid(week.rows, lifts: false)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TrainCardBackground())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The week. " + week.rows.map(Self.spoken).joined(separator: ". "))
        .accessibilityIdentifier("programTheWeek")
    }

    private func weekGrid(_ rows: [ProgramWeekRow], lifts: Bool) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
            ForEach(rows) { row in
                GridRow(alignment: .center) {
                    Text(row.caps)
                        .font(TrainLook.weekDay)
                        .tracking(1.1)
                        .foregroundStyle(row.quiet ? TrainLook.barInk : Color.white.opacity(0.88))
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: short ? TrainLook.weekRowHeight - 4 : TrainLook.weekRowHeight)
                    Text(row.name ?? (row.kind == .rest ? "Rest" : ""))
                        .font(row.quiet ? TrainLook.weekTop : TrainLook.weekName)
                        .foregroundStyle(row.quiet ? TrainLook.quietInk : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(lifts ? 1 : 0.8)
                        .fixedSize(horizontal: lifts, vertical: false)
                    weekTail(row, lifts: lifts)
                }
            }
        }
    }

    /// The top set (with its lift, or without it on a narrow card), then
    /// TODAY and the green disc at the right.
    private func weekTail(_ row: ProgramWeekRow, lifts: Bool) -> some View {
        let full = row.kind == .notTrained ? "Not trained" : (row.top ?? "")
        let shown = lifts ? full : (full.components(separatedBy: " · ").last ?? full)
        return HStack(spacing: 8) {
            Group {
                if lifts {
                    Text(shown).lineLimit(1).fixedSize()
                } else {
                    Text(shown).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .font(TrainLook.weekTop)
            .foregroundStyle(TrainLook.quietInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            if row.isToday {
                Text("TODAY")
                    .font(TrainLook.weekToday)
                    .tracking(1)
                    .foregroundStyle(Color.white)
                    .fixedSize()
            }
            if row.kind == .trained {
                GreenTick(size: 22)
            }
        }
    }

    private static func spoken(_ row: ProgramWeekRow) -> String {
        let day = HomeWeek.names[row.weekday]
        var words: String
        switch row.kind {
        case .rest: words = "\(day), rest"
        case .notTrained: words = "\(day), not trained"
        default: words = "\(day), \(row.name ?? "workout")"
        }
        if let top = row.top, !row.quiet { words += ", \(top)" }
        if row.kind == .trained { words += ", trained" }
        if row.isToday { words += ", today" }
        return words
    }

    /// The week you're on: trained days from this week's log (each with
    /// its record lift's set, else its first lift's top set), today's
    /// workout and the program's days to come at today's maxes.
    private func liveWeek() -> (rows: [ProgramWeekRow], caps: String?) {
        let now = HomeDemo.now
        let restRecommended = (Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-restDay"))
            || recovery.today?.band == .backOff
        let board = TrainBoardState.make(now: now, session: session, program: current, firstDone: firstDone,
                                         restRecommended: restRecommended)
        let cal = TrainingLog.calendar
        let logs = TrainingLog.logs
        let allSets = PlateWall.currentSets(now: now)
        var trained: [Int: ProgramWeekRows.Day] = [:]
        for i in board.trained {
            let dayStart = board.date(i)
            let dayLogs = logs.filter { cal.isDate($0.date, inSameDayAs: dayStart) && $0.date <= now }
            let starts = Set(dayLogs.map(\.date))
            let lifts = TrainDoneLift.lifts(allSets.filter { starts.contains($0.date) })
            let shown = lifts.first(where: \.record) ?? lifts.first
            let top = shown.map { l in
                ProgramWeekRows.top(lift: l.name, weight: l.weight, reps: l.reps, allOut: false,
                                    pair: SetStyle.of(l.name) == .pair)
            }
            trained[i] = ProgramWeekRows.Day(name: TrainBoardState.shortName(dayLogs.last?.name ?? "Workout"), top: top)
        }
        let day: (TodayWorkout?) -> ProgramWeekRows.Day? = { w in
            guard let w else { return nil }
            let top = w.items.first.map { item in
                ProgramWeekRows.top(lift: item.lift.name, weight: item.top, reps: item.sets.last?.reps ?? item.lift.reps,
                                    allOut: item.sets.last?.allOut ?? false, pair: item.lift.isPair)
            }
            return ProgramWeekRows.Day(name: TrainBoardState.shortName(w.name), top: top)
        }
        var today = day(board.todayWorkout)
        if session.isActive {
            today = ProgramWeekRows.Day(name: board.todayName(session: session), top: today?.top)
        }
        let rows = ProgramWeekRows.make(plan: board.plan ?? Array(program.week), trained: trained,
                                        today: board.todayIndex, state: board.today, todayWorkout: today,
                                        ahead: { k in day(board.workout(ahead: k, session: session)) })
        return (rows, TrainBoardState.weekCaps(board.todayWorkout)?.uppercased())
    }

    /// Another program's week: the days it trains, named in turn from its
    /// own days (the waves: squat, bench, deadlift, press), rest days grey.
    private var plannedWeek: (rows: [ProgramWeekRow], caps: String?) {
        let names: [String] = program.kind == .waves
            ? MainLift.allCases.map { "\($0.rawValue) day" }
            : ProgramCatalog.plan(program.id)?.days.map(\.name) ?? []
        let letters = Array(program.week)
        var turn = 0
        let rows: [ProgramWeekRow] = (0..<7).map { d in
            guard d < letters.count, letters[d] != "-" else {
                return ProgramWeekRow(weekday: d, kind: .rest, name: nil, top: nil, isToday: false)
            }
            let name = names.isEmpty ? "Training day" : TrainBoardState.shortName(names[turn % names.count])
            turn += 1
            return ProgramWeekRow(weekday: d, kind: .toCome, name: name, top: nil, isToday: false)
        }
        return (rows, "Then it repeats")
    }
}

/// The program's name, Unbounded 40, set as the mockup sets it: on one
/// line when it fits, else on two with the most words on the first
/// ("Training Max / Waves"), the lines tight (0.88 of the size); a name
/// too long for that shrinks on two lines as before.
private struct ProgramTitle: View {
    let name: String
    let words: [String]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(words.joined(separator: " "))
            ForEach(Array(stride(from: words.count - 1, through: 1, by: -1)), id: \.self) { k in
                VStack(alignment: .leading, spacing: 0) {
                    line(words[..<k].joined(separator: " "))
                    line(words[k...].joined(separator: " "))
                }
            }
            Text(name)
                .font(TrainLook.title)
                .tracking(-0.045 * TrainLook.titleSize)
                .lineLimit(2).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(TrainLook.title)
            .tracking(-0.045 * TrainLook.titleSize)
            .lineLimit(1)
            .fixedSize()
            .unboundedLine(TrainLook.titleSize, 0.88)
    }
}

// MARK: - Training max

/// No max test on day one: each lift's estimate comes from your logged
/// sets. A lift with none starts on the empty bar until you set it here,
/// so this is a check, not a form.
struct TrainingMaxView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let program: TrainingProgram
    var onFinish: () -> Void = {}
    @AppStorage(TodayWorkout.programKey) private var current = ""
    @AppStorage("tmPercent") private var percent = 90
    /// Each lift's estimate: from your log, or the one you set here. A lift
    /// with neither has none.
    @State private var estimates: [MainLift: Int] = Dictionary(uniqueKeysWithValues: MainLift.allCases.compactMap { lift in
        lift.estimated.map { (lift, $0) }
    })

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Your maxes").tL()
                Text("From your logged sets. A lift with none starts on the empty bar. Set any you know.").tSub()
            }
            VStack(spacing: 0) {
                ForEach(Array(MainLift.allCases.enumerated()), id: \.element.id) { i, lift in
                    let est = estimates[lift]
                    // Plus from no estimate starts at the empty bar.
                    let from = est ?? Loading.barPounds
                    Row(divider: i < MainLift.allCases.count - 1) {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            Text(lift.rawValue).tTitle()
                            Text(est.map { "Est. max \(Units.number($0)) · training max \(Units.number(ProgramMath.trainingMax(estimated: $0, percent: percent)))" }
                                 ?? "None yet: every set starts on the empty bar").tSub()
                                .contentTransition(.numericText())
                        }
                    } trailing: {
                        HStack(spacing: 6) {
                            // 5 lb a tap, or 2.5 kg on the kilogram grid.
                            if Units.current == .kg {
                                stepButton("minus", "2.5 kg less on \(lift.rawValue)") {
                                    estimates[lift] = est.map { max(Units.pounds(KiloKit.bar, .kg), Units.adding(-KiloKit.barStep, to: $0, .kg)) }
                                }
                                stepButton("plus", "2.5 kg more on \(lift.rawValue)") { estimates[lift] = Units.adding(KiloKit.barStep, to: from, .kg) }
                            } else {
                                stepButton("minus", "5 lb less on \(lift.rawValue)") { estimates[lift] = est.map { max(45, $0 - 5) } }
                                stepButton("plus", "5 lb more on \(lift.rawValue)") { estimates[lift] = from + 5 }
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Train from").tTitle()
                SegmentedTrack(options: [85, 90], selected: percent, title: { "\($0)%" },
                               label: "Train from") { pick in
                    withAnimation(Motion.glide) { percent = pick }
                }
                .accessibilityIdentifier("tmPercent")
                Text("90% is the usual start. 85% gives more room to climb.").tSub()
            }
            Spacer(minLength: 0)
            Button("Looks right") {
                for lift in MainLift.allCases {
                    if let est = estimates[lift] {
                        lift.setTrainingMax(ProgramMath.trainingMax(estimated: est, percent: percent))
                    } else {
                        // No max of yours: the empty bar, then your log.
                        lift.clearTrainingMax()
                    }
                }
                // The maxes change; the place in the waves doesn't (a run
                // you left resumes; Restart from day 1 is on the page).
                current = program.name
                Feel.entered()
                onFinish()
            }
            .buttonStyle(.sprint())
            .padding(.bottom, Space.g2)
            .accessibilityIdentifier("maxesLookRight")
        }
        .sprintScreen()
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Feel.selection()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { action() }
        } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Sprint.s2, in: .circle)
        }
        .buttonStyle(.plain)
        // Held down, it keeps stepping: a max set from the empty bar.
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

// MARK: - The day

/// Today's program day, worked out in one place so the Train hero's Start
/// and the day page's Start begin the same session.
enum ProgramToday {
    /// Readiness from `Recovery`, the app's one source, on its one set of
    /// bands. With no readiness today (no Health access, no data, or no
    /// sleep last night) the day runs green: as written, never adjusted.
    /// Under -uiTesting only, the screenshot walk can pass -dayReadiness
    /// Red (or Amber) to show a lighter day.
    static var readiness: ProgramMath.Readiness {
        if let forced = Self.forced { return forced }
        guard let today = Recovery.shared.today else { return .green }
        return ProgramMath.Readiness(today.band)
    }

    /// A readiness (real, or forced under UI tests) is shaping today.
    static var hasReadiness: Bool { forced != nil || Recovery.shared.today != nil }

    /// Why today's readiness is what it is, in plain words. Nil when there's
    /// none, or when UI tests forced the band.
    static var why: String? { forced == nil ? Recovery.shared.today?.why : nil }

    private static var forced: ProgramMath.Readiness? {
        guard Motion.uiTesting, let raw = UserDefaults.standard.string(forKey: "dayReadiness") else { return nil }
        return ProgramMath.Readiness(rawValue: raw)
    }

    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    static var comeback: Int { UserDefaults.standard.integer(forKey: TodayWorkout.comebackKey) }

    /// The main sets, with readiness and any comeback percent applied.
    static func sets(readiness: ProgramMath.Readiness, comeback: Int) -> [ProgramMath.DaySet] {
        let scale = (1...99).contains(comeback) ? Double(comeback) / 100 : 1
        let bar = Loading.barPounds
        return ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: ProgramState.lift.trainingMax, readiness: readiness,
                               bar: bar).map {
            ProgramMath.DaySet(weight: max(bar, ProgramMath.round(Double($0.weight) * scale)), reps: $0.reps, allOut: $0.allOut,
                               capped: $0.capped)
        }
    }

    static func volume(readiness: ProgramMath.Readiness) -> (sets: Int, reps: Int, weight: Int) {
        ProgramMath.bigVolume(tm: ProgramState.lift.trainingMax, readiness: readiness, bar: Loading.barPounds)
    }

    /// Starts today's lifts in the logger. A workout already under way just
    /// opens again.
    /// The same workout Train, Home and Start show (`TodayWorkout`), with
    /// the day page's choice of readiness ("As written" or not).
    static func start(_ session: WorkoutSession, readiness: ProgramMath.Readiness, comeback: Int) {
        guard !session.isActive else { session.showsLogger = true; return }
        session.start(TodayWorkout.current(plan: session.planItems(), planName: session.title,
                                           readiness: readiness, comeback: comeback))
    }
}

/// Readiness protects, never pushes. Green runs the plan, amber keeps the
/// weights and trims volume, red takes 10% off and drops the all-out set.
struct ProgramDayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    private let readiness = ProgramToday.readiness
    private let hasReadiness = ProgramToday.hasReadiness
    private let why = ProgramToday.why
    @State private var asWritten = false

    private var lift: MainLift { ProgramState.lift }
    private var effective: ProgramMath.Readiness { asWritten ? .green : readiness }
    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    @State private var comeback = ProgramToday.comeback
    private var scale: Double { (1...99).contains(comeback) ? Double(comeback) / 100 : 1 }
    private var sets: [ProgramMath.DaySet] { ProgramToday.sets(readiness: effective, comeback: comeback) }
    private var volume: (sets: Int, reps: Int, weight: Int) { ProgramToday.volume(readiness: effective) }

    private var line: String {
        if scale < 1 { return "First day back at \(comeback)%. Full weights again next session." }
        guard hasReadiness else {
            return "No readiness today, so the day runs as written. Readiness appears after a few nights of sleep in Apple Health."
        }
        let reason = why.map { "\($0) " } ?? ""
        return switch effective {
        case .green: asWritten && readiness != .green ? "Running it as written, your call." : "Ready. \(reason)Run it as written."
        case .amber: "Hold. \(reason)Same weights, top set capped, volume trimmed."
        case .red: "Back off. \(reason)10% lighter, no all-out set."
        }
    }

    /// The band's tint: green for Ready, amber for Hold and Back off, grey
    /// with no readiness.
    private var tint: Color { hasReadiness ? readiness.band.tint : Sprint.muted }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            dayBoard
            HStack(spacing: Space.g3) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 34, height: 34)
                    .background(Sprint.s2, in: .rect(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Then big volume").boardTag(14)
                    Text("\(volume.sets) × \(volume.reps) at \(Units.text(volume.weight))").font(.subheadline.weight(.semibold)).monospacedDigit()
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .boardCard()
            .accessibilityElement(children: .combine)
            Text("A light day never counts as a miss, so your max won't reset over one bad night.").tSub()
            Spacer(minLength: 0)
            HStack(spacing: Space.g3) {
                if readiness != .green {
                    Button(asWritten ? "Use readiness" : "As written") {
                        Feel.selection()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { asWritten.toggle() }
                    }
                    .buttonStyle(.sprint(.secondary))
                    .accessibilityIdentifier("asWritten")
                }
                Button("Start") { start() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("programStart")
            }
            .padding(.bottom, Space.g2)
        }
        .padding(.top, Space.g1)
        .sprintScreen()
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationTitle("Today · Day \(ProgramState.day + 1)")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The readiness call as a full-bleed band: green Ready, amber Hold or
    /// Back off, steel with no readiness.
    private var bandFill: Color {
        guard hasReadiness || asWritten else { return BoardPalette.steel }
        switch effective {
        case .green: return Sprint.done
        case .amber, .red: return Sprint.amber
        }
    }

    private var bandInk: Color {
        guard hasReadiness || asWritten else { return .white }
        return effective == .green ? BoardPalette.greenInk : TrainInk.amber
    }

    /// The day as a board: the lift big, the sets as a ladder, each bar as
    /// long as its weight, the all-out set solid, and the readiness band.
    private var dayBoard: some View {
        let top = max(1, sets.map(\.weight).max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Week \(ProgramState.week + 1) · Day \(ProgramState.day + 1)").boardTag()
            } trailing: {
                if ProgramState.week == 3 { StateTag(text: "Lighter week") }
                else { Text("TM \(Units.number(lift.trainingMax))").boardTag(14).foregroundStyle(Sprint.muted) }
            }
            Text(lift.rawValue).font(.display(52, .black)).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: Space.g1) {
                ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                    HStack(spacing: Space.g3) {
                        Text("\(i + 1)").font(.display(15, .heavy)).foregroundStyle(Sprint.muted)
                            .frame(width: 16)
                        GeometryReader { geo in
                            Capsule()
                                .fill(s.allOut ? Color.white : Color.white.opacity(0.18))
                                .frame(width: max(24, geo.size.width * CGFloat(s.weight) / CGFloat(top)), height: 8)
                                .frame(maxHeight: .infinity, alignment: .center)
                        }
                        .frame(height: 30)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(Units.number(s.weight)).font(.numeral(24))
                                .contentTransition(.numericText(value: Double(s.weight)))
                            Text(s.repsText).font(.subheadline.weight(s.allOut ? .heavy : .semibold)).foregroundStyle(s.allOut ? Color.white : Sprint.muted)
                        }
                        .frame(minWidth: 96, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Set \(i + 1), \(Units.spoken(s.weight)), \(s.repsText)")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            HStack(alignment: .top, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(hasReadiness || asWritten ? effective.tag : "As written")
                        .font(.display(26, .black)).textCase(.uppercase)
                    Text(line).font(.footnote.weight(.semibold)).opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(bandInk)
            .padding(.horizontal, Space.g4)
            .padding(.vertical, Space.g3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bandFill)
            .accessibilityElement(children: .combine)
        }
        .boardCard()
    }

    private func start() {
        ProgramToday.start(session, readiness: effective, comeback: comeback)
    }
}

extension Lift {
    /// The same lift with the program's sets, reps and weight.
    func programmed(id: String, name: String, sets: Int, reps: Int, today: Int, rest: Int, keepsRecords: Bool = true) -> Lift {
        Lift(id: id, name: name, kit: kit, sets: sets, reps: reps, today: today,
             best: keepsRecords ? best : 0, bestReps: keepsRecords ? bestReps : 0, bestWhen: bestWhen,
             e1rm: keepsRecords ? e1rm : 0, gain: gain, trend: trend, history: keepsRecords ? history : [], repBests: repBests,
             volume: volume, primary: primary, secondary: secondary, steps: steps, cue: cue, mistake: mistake,
             restSeconds: rest, hands: hands, unilateral: unilateral, keepsRecords: keepsRecords)
    }
}

// MARK: - Cards on Train

/// A Train interstitial folded to one row, about 64 pt: an icon, a title,
/// one line of detail and a chevron. A tap opens the card's content in
/// place under the row. Train shows one of these at a time, above the hero,
/// so the hero and its Start stay on screen.
struct TrainBanner<Content: View>: View {
    /// The card's identifier; the row itself is "banner-" plus it.
    let id: String
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    @Binding var open: Bool
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Feel.selection()
                withAnimation(reduceMotion ? nil : Motion.glide) { open.toggle() }
            } label: {
                HStack(spacing: Space.g3) {
                    Image(systemName: icon).font(.system(size: 14, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 36, height: 36)
                        .background(tint.opacity(0.16), in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).tTitle().lineLimit(1)
                        Text(detail).tSub().lineLimit(1)
                    }
                    Spacer(minLength: Space.g2)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g2)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Open" : "Folded")
            .accessibilityHint(open ? "Folds the card" : "Opens the card")
            .accessibilityIdentifier("banner-\(id)")
            if open {
                content
                    .padding(.horizontal, Space.g4)
                    .padding(.bottom, Space.g4)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}

/// End of a wave: maxes go up on their own and say why. The content of a
/// TrainBanner, whose row carries the title.
struct WaveDoneCard: View {
    var dismiss: () -> Void

    /// Each main lift's result from its 3+ set: the set kept on the heavy
    /// week's day of the wave just done (`ProgramState.finishDay`), only
    /// when that day ran as written at 95% of the max. A lift without one
    /// (not trained that day, lightened, or under 95%) has no result and
    /// keeps its max. The screenshot walk shows the demo wave.
    static var results: [ProgramMath.WaveResult] {
        if Motion.uiTesting {
            return [ProgramMath.endWave(lift: "Squat", lower: true, tm: 285, topReps: 7),
                    ProgramMath.endWave(lift: "Bench", lower: false, tm: 230, topReps: 4),
                    ProgramMath.endWave(lift: "Deadlift", lower: true, tm: 340, topReps: 6),
                    ProgramMath.endWave(lift: "Press", lower: false, tm: 140, topReps: 2)]
        }
        return counted(wave: ProgramState.wave - 1)
    }

    /// The results of one wave's kept tests.
    static func counted(wave: Int) -> [ProgramMath.WaveResult] {
        MainLift.allCases.compactMap { lift -> ProgramMath.WaveResult? in
            guard let reps = ProgramState.test(lift, wave: wave) else { return nil }
            return ProgramMath.endWave(lift: lift.rawValue, lower: lift.lower, tm: lift.trainingMax, topReps: reps)
        }
    }

    /// Saves the new training maxes. Called once, from Start wave.
    static func apply(_ results: [ProgramMath.WaveResult]) {
        guard !Motion.uiTesting else { return }
        for r in results {
            MainLift(rawValue: r.lift)?.setTrainingMax(r.new)
        }
    }

    /// The banner's line, like "3 maxes up, press resets".
    static var summary: String {
        let r = results
        guard !r.isEmpty else { return "No 3+ sets counted, maxes stay" }
        let up = r.filter { !$0.reset }.count
        let resets = r.filter(\.reset).map { $0.lift.lowercased() }
        let ups = up == 1 ? "1 max up" : "\(up) maxes up"
        return resets.isEmpty ? "Maxes up on all \(r.count) lifts" : "\(ups), \(resets.joined(separator: " and ")) resets"
    }

    var body: some View {
        let results = Self.results
        VStack(alignment: .leading, spacing: Space.g3) {
            VStack(spacing: 0) {
                ForEach(Array(results.enumerated()), id: \.offset) { i, r in
                    Row(divider: i < results.count - 1) {
                        TitleSub(title: r.lift, sub: r.topSet)
                    } trailing: {
                        HStack(spacing: Space.g2) {
                            Text(Units.number(r.old)).font(.subheadline.weight(.semibold)).foregroundStyle(Sprint.muted).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Sprint.faint)
                            Text(Units.number(r.new)).nM()
                            Text(r.change).font(.caption.weight(.bold))
                                .foregroundStyle(r.reset ? Sprint.amber : Sprint.green)
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let reset = results.first(where: \.reset) {
                Text("\(reset.lift) resets to \(reset.new). Under 3 reps at 95% means the old max was too high, and starting a little lower is how it keeps climbing.").tSub()
            }
            if results.count < MainLift.allCases.count {
                Text(results.isEmpty ? "No 3+ set counted this wave, so every training max stays where it was."
                     : "Lifts without a counted 3+ set keep their training max. A heavy day lightened for readiness doesn't count.").tSub()
            }
            Button("Start wave \(ProgramState.wave)") {
                Self.apply(results)
                Feel.entered()
                dismiss()
            }
            .buttonStyle(.sprint(.secondary, .medium))
            .accessibilityIdentifier("startWave")
        }
    }
}

/// Whether the "A lighter week?" notice shows. No rule in the app suggests
/// a lighter week yet (nothing detects stalls), so a real account never
/// sees it: only the screenshot walk does (-uiTesting -deloadSuggested YES).
enum DeloadNotice {
    static var suggested: Bool {
        guard Motion.uiTesting else { return false }
        return ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    }
}

/// A lighter week, suggested early when lifts stall and readiness is low.
/// Always asks first. The content of a TrainBanner. Demo only for now
/// (`DeloadNotice`).
struct DeloadCard: View {
    var take: () -> Void
    var notYet: () -> Void
    private let trend = [78, 74, 80, 71, 66, 70, 62, 58, 64, 49, 55, 44, 52, 41]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("Bench and press have stalled for 2 weeks, and readiness was low 3 of the last 7 days.").tSub()
            HStack(spacing: Space.g2) {
                fact("Volume", "40% fewer sets")
                fact("Weight", "10% lighter")
                fact("Length", "One week")
            }
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(trend.enumerated()), id: \.offset) { _, v in
                    Capsule().fill(ReadinessBand(score: v).tint)
                        .frame(maxWidth: .infinity)
                        .frame(height: CGFloat(v) * 0.4)
                }
            }
            .frame(height: 34, alignment: .bottom)
            .accessibilityElement()
            .accessibilityLabel("Readiness over the last 14 days, falling from 78 to 41")
            HStack(spacing: Space.g3) {
                Button("Not yet", action: notYet).buttonStyle(.sprint(.secondary, .medium))
                    .accessibilityIdentifier("deloadNotYet")
                Button("Take it", action: take).buttonStyle(.sprint(.secondary, .medium))
                    .accessibilityIdentifier("takeDeload")
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).tCap()
            Text(value).font(.footnote.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.g2)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
    }
}

/// After a week or more off: the program waits on its day, and offers a
/// lighter restart that climbs back in two sessions. The content of a
/// TrainBanner.
struct WelcomeBackCard: View {
    let daysOff: Int
    @State private var percent = 90
    var start: (Int) -> Void

    var body: some View {
        let bar = Loading.barPounds
        let plan = ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: ProgramState.lift.trainingMax, readiness: .green, bar: bar)
        let top = max(bar, ProgramMath.round(Double(plan.last?.weight ?? 0) * Double(percent) / 100))
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("No problem. Your program waits on day \(ProgramState.day + 1), not on a calendar date.").tSub()
            SegmentedTrack(options: [100, 90, 80], selected: percent, title: { "\($0)%" },
                           label: "Start at") { pick in
                withAnimation(Motion.glide) { percent = pick }
            }
            .accessibilityIdentifier("welcomePercent")
            Text("Bruut suggests 90% after a week or more off. Full weights again the session after.").tSub()
            HStack {
                Text("\(ProgramState.lift.rawValue) · top set").tTitle()
                Spacer()
                Text(Units.number(top)).nM().contentTransition(.numericText(value: Double(top)))
            }
            Button("Pick up day \(ProgramState.day + 1)") { start(percent) }
                .buttonStyle(.sprint(.secondary, .medium))
                .accessibilityIdentifier("pickUpDay")
        }
    }
}

/// A word in the giant condensed face, solid or drawn as an outline.
struct OutlineWord: View {
    let text: String
    let outline: Bool
    let strength: Double
    var size: CGFloat = 64

    var body: some View {
        let word = Text(text.uppercased()).font(.display(size))
        if outline {
            // Outline: the word drawn eight times a hair off centre, then
            // filled with the background colour so only the edge shows.
            ZStack {
                ZStack {
                    ForEach(0..<8, id: \.self) { k in
                        let a = Double(k) * .pi / 4
                        word.foregroundStyle(.white).offset(x: cos(a) * 1.5, y: sin(a) * 1.5)
                    }
                }
                .compositingGroup()
                .opacity(strength)
                word.foregroundStyle(Sprint.bg)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        } else {
            word.foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}
