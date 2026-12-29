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

    /// Your estimated max from recent qualifying sessions of this lift
    /// logged on this phone, else a five-rep weight you typed at setup (an
    /// older onboarding asked). Nil with neither: Bruut never makes one up.
    var known: (value: Int, fromLog: Bool)? {
        let logged = ProgramEngine.recentEstimate(exercise)
        if let logged, logged > 0 { return (logged, true) }
        return setupEstimate.map { ($0, false) }
    }

    var setupEstimate: Int? {
        guard let five = setupFiveRep else { return nil }
        return SmartSets.estimatedMax(weight: five, reps: 5)
    }

    /// The five-rep weight you typed at setup, where an older onboarding
    /// asked. Nil when you never gave one, and always for press.
    private var setupFiveRep: Int? {
        guard let key = setupKey, let v = UserDefaults.standard.object(forKey: key) as? Int, (1...100_000).contains(v) else { return nil }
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
    /// one. With no same-lift evidence, start on the empty bar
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
        // Setup values from older onboarding have no date or equipment
        // evidence. Keep them visible in the profile, never auto-load them.
        return ProgramEngine.recentEstimate(exercise)
    }

    private var key: String { "tm.\(rawValue.lowercased())" }

    /// The training max the program works from: the one set (Training
    /// maxes, or a wave's end), else 85 or 90% of your estimate, else the
    /// empty bar, so with nothing of yours every set starts on the bar.
    var savedTrainingMax: Int? {
        let v = UserDefaults.standard.integer(forKey: key)
        return v > 0 ? v : nil
    }

    /// Opening a saved program is a review. Only a deliberate edit can
    /// replace a saved training max, even after a different recent estimate.
    func proposedTrainingMax(percent: Int, adjusted: Int? = nil) -> Int {
        if let adjusted { return max(Loading.barPounds, adjusted) }
        if let savedTrainingMax { return savedTrainingMax }
        guard let est = estimated else { return Loading.barPounds }
        return max(Loading.barPounds, ProgramMath.trainingMax(estimated: est, percent: percent))
    }

    var trainingMax: Int { proposedTrainingMax(percent: ProgramState.tmPercent) }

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

    private static var uiTesting: Bool { Motion.uiTesting }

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
        defaults.removeObject(forKey: startMaxKey)
        defaults.removeObject(forKey: easedKey)
    }

    // MARK: The heavy week's tests

    /// An undated record cannot establish a recent test. Preserve the saved
    /// max and require another matched test before allowing an increase.
    private static let testVersion = 4
    private static var barContext: [Int] {
        [Loading.unit == .kg ? 1 : 0, Loading.barPounds] + Loading.plates.map { Int(($0 * 100).rounded()) }
    }
    static let testsKey = "waveTests"
    /// Set when a waves day starts: a welcome-back percent
    /// lightened it, so its top set can't count.
    static let easedKey = "waveDayEased"
    private static let startMaxKey = "waveStartMax"

    static func beginDay(now: Date = .now) {
        // A later log must not recalculate an implicit max mid-wave.
        let baseline = lift.trainingMax
        if !Motion.uiTesting { lift.setTrainingMax(baseline) }
        defaults.set([baseline, wave, week, day, Int(now.timeIntervalSince1970)] + barContext, forKey: startMaxKey)
    }

    /// Keeps a lift's heavy-week test for the wave it was in.
    static func recordTest(_ lift: MainLift, reps: Int, wave: Int, testedMax: Int, now: Date = .now) {
        var all = defaults.dictionary(forKey: testsKey) as? [String: [Int]] ?? [:]
        all[lift.rawValue] = [testVersion, wave, testedMax, reps, Int(now.timeIntervalSince1970)] + barContext
        defaults.set(all, forKey: testsKey)
    }

    /// A lift's counted 3+ set's reps in that wave, or nil: none counted.
    static func test(_ lift: MainLift, wave: Int, now: Date = .now) -> Int? {
        guard let kept = (defaults.dictionary(forKey: testsKey) as? [String: [Int]])?[lift.rawValue],
              kept.count >= 5, Array(kept.dropFirst(5)) == barContext, kept[0] == testVersion, kept[1] == wave,
              kept[2] > 0, kept[2] == lift.trainingMax, kept[3] > 0,
              Double(kept[4]) <= now.timeIntervalSince1970,
              !ProgramEngine.needsRecheck(since: Date(timeIntervalSince1970: Double(kept[4])), now: now) else { return nil }
        return kept[3]
    }

    /// Finish and the logger use the same frozen bar, max and start.
    private static func matchingStart(now: Date) -> (max: Int, date: Date)? {
        guard KitFit.kit.barbell, let frozen = defaults.array(forKey: startMaxKey) as? [Int],
              frozen.count >= 5, Array(frozen.prefix(4)) == [lift.trainingMax, wave, week, day],
              Array(frozen.dropFirst(5)) == barContext else { return nil }
        let started = Date(timeIntervalSince1970: Double(frozen[4]))
        guard started <= now, !ProgramEngine.needsRecheck(since: started, now: now) else { return nil }
        return (frozen[0], started)
    }

    static var startMatchesCurrentSetup: Bool { matchingStart(now: .now) != nil }

    /// Finishing a waves day, before it moves on: on the heavy week, the
    /// main lift's top set is kept as its test when it counts
    /// (`ProgramMath.waveTest`). `sets` are the main lift's ticked sets.
    static func finishDay(sets: [(weight: Int, reps: Int)], logged: [(weight: Int, reps: Int)] = [], now: Date = .now) {
        let eased = defaults.bool(forKey: easedKey)
        let frozen = matchingStart(now: now)
        defaults.removeObject(forKey: easedKey)
        defaults.removeObject(forKey: startMaxKey)
        if !eased, let frozen { adoptStart(tm: frozen.max, logged: logged) }
        guard week == 2, let frozen,
              let reps = ProgramMath.waveTest(sets: sets, tm: frozen.max, eased: eased, bar: Loading.barPounds,
                                                plates: Loading.plates) else { return }
        recordTest(lift, reps: reps, wave: wave, testedMax: frozen.max, now: frozen.date)
    }

    // MARK: Starting from your own weights (build 21)

    static let startKey = "waveStartFrom"

    /// While today's lift is still on the empty bar, a main set logged
    /// heavier than asked and fully completed sets its training max
    /// (`ProgramMath.startingMax`), so a new install leaves the bar.
    private static func adoptStart(tm: Int, logged: [(weight: Int, reps: Int)]) {
        let bar = Loading.barPounds
        let asked = ProgramMath.day(ProgramMath.waveWeek(week), tm: tm, readiness: .green, bar: bar, plates: Loading.plates)
            .map { (weight: $0.weight, reps: $0.reps) }
        guard asked.count == logged.count,
              let start = ProgramMath.startingMax(tm: tm, bar: bar, asked: asked, logged: logged,
                                                  percent: tmPercent, unit: Units.current) else { return }
        let main = lift
        main.setTrainingMax(start.max)
        var all = defaults.dictionary(forKey: startKey) as? [String: [Int]] ?? [:]
        all[main.rawValue] = [start.from, start.max]
        defaults.set(all, forKey: startKey)
    }

    /// The day's reason line after a start from your own weight.
    static func startNote(_ lift: MainLift) -> String? {
        guard let kept = (defaults.dictionary(forKey: startKey) as? [String: [Int]])?[lift.rawValue],
              kept.count == 2, kept[1] == lift.trainingMax else { return nil }
        return "Starting from the \(Units.text(kept[0])) you lifted last time: training max \(Units.text(kept[1]))."
    }
}

// MARK: - Picker

/// Programs: one pick from your onboarding answers on top, then the rest,
/// filtered by days a week. Each says what kit it needs, and the ones your
/// kit fits come first.
struct ProgramsView: View {
    @State private var scrolled = false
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

    @AppStorage(KitFit.pullUpKey) private var pullUpBar = false
    static let dayFilters = ["Any days", "2 days", "3 days", "4 days", "5+ days"]

    @AppStorage("goal") private var goal = 0
    /// Unanswered reads as a beginner (`ProgramChoice`).
    @AppStorage("experience") private var experience = 0

    /// New lifters get one of the three beginner plans; muscle goals look at
    /// the hypertrophy plans first, everything else at the strength ones,
    /// then the first that fits your kit and your days (ProgramChoice, as
    /// onboarding picks).
    private var picked: TrainingProgram? {
        ProgramChoice.pick(goal: goal, experience: experience, days: daysPerWeek) { p in
            KitFit.fits(p) && (ProgramRun.progress(for: p)?.perWeek ?? daysPerWeek) == daysPerWeek
        }
    }

    private var goalText: String {
        let goals = OnboardingFlow.goals
        return goals.indices.contains(goal) ? goals[goal].0.lowercased() : "get stronger"
    }

    /// The program on top: the one you're on, else the one picked for you.
    private var hero: TrainingProgram? { TrainingProgram.named(current) ?? picked }
    private var onHero: Bool { TrainingProgram.named(current) != nil }

    private var rest: [TrainingProgram] {
        KitFit.ordered(TrainingProgram.all.filter { $0 != hero }.filter { p in
            switch filter {
            case 1...3: p.days.contains(filter + 1)
            case 4: p.days.upperBound >= 5
            default: true
            }
        })
    }

    /// The kit filter (t-programs): every program, or the ones a gym, a
    /// pair of dumbbells or your body weight can run.
    @State private var kitFilter = 0
    private static let kits = ["All", "Gym", "Dumbbells", "Body weight"]

    static func fitsKit(_ p: TrainingProgram, _ i: Int) -> Bool {
        switch i {
        case 1: p.needs == .barbell || p.needs == .anyKit
        case 2: p.needs == .dumbbells || p.needs == .anyKit
        case 3: p.needs == .anyKit
        default: true
        }
    }

    /// The days filter, kept from before: 2, 3, 4, 5 or more a week.
    private func fitsDays(_ p: TrainingProgram) -> Bool {
        switch filter {
        case 1...3: p.days.contains(filter + 1)
        case 4: p.days.upperBound >= 5
        default: true
        }
    }

    /// A row's figure (t-programs PICON).
    static func icon(_ p: TrainingProgram) -> String {
        switch p.id {
        case "fullBody": "goblet"
        case "ppl": "bench"
        case "novice": "squat_back"
        case "powerUL": "deadlift"
        case "waves": "ohp"
        case "meso": "db_incline"
        case "dbFull": "db_bench"
        case "dbUL": "lunge"
        case "dbPPL": "db_press_seated"
        default: "generic"
        }
    }

    var body: some View {
        let shown = rest.filter { Self.fitsKit($0, kitFilter) }
        let top = hero.flatMap { Self.fitsKit($0, kitFilter) && fitsDays($0) ? $0 : nil }
        TrnPage(title: "Programs") {
            TrnTitle(label: "\(TrainingProgram.all.count) programs", title: "Programs")
            TrnSegmented(options: Self.kits.enumerated().map { (value: $0.offset, title: $0.element) }, selected: kitFilter,
                         id: "programKit") { kitFilter = $0 }
                .trnGutter()
                .padding(.top, 14)
            // The same control for both, every choice inside the page.
            TrnSegmented(options: Self.dayFilters.enumerated().map { (value: $0.offset, title: $0.element) }, selected: filter,
                         id: "programFilter") { filter = $0 }
                .trnGutter()
                .padding(.top, 10)
            VStack(spacing: 0) {
                if let top {
                    NavigationLink {
                        ProgramDetailView(program: top, onFinish: onFinish)
                    } label: {
                        programRow(top, tag: onHero ? "Yours" : "For you", last: shown.isEmpty)
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("program-0")
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, p in
                    NavigationLink {
                        ProgramDetailView(program: p, onFinish: onFinish)
                    } label: {
                        programRow(p, tag: nil, last: i == shown.count - 1)
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier(p.id == "ppl" ? "program-ppl" : "program-\(i + 1)")
                }
                if top == nil && shown.isEmpty {
                    TrnNote(text: "No program for that equipment and those days.")
                        .padding(.vertical, 12)
                }
            }
            .padding(.top, 2)
            .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: kitFilter)
            .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: filter)
            yours
        }
    }

    /// Your program's own actions (the maxes, back to your own plan), or
    /// what to do when nothing fits; then the pull-up bar.
    @ViewBuilder
    private var yours: some View {
        if let hero, onHero {
            TrnSection(title: "Your program", note: ProgramRun.status(hero) ?? "")
            if !KitFit.fits(hero) {
                TrnNote(text: "Paused: it needs \(KitFit.needs(hero).lowercased()). Your place is saved.", color: BruutColor.redText)
                    .padding(.top, 6)
            }
            VStack(spacing: 0) {
                if hero.kind == .waves, KitFit.fits(hero) {
                    NavigationLink { TrainingMaxView(program: hero, onFinish: onFinish) } label: {
                        TrnRow(title: "Check your maxes") { TrnGlyph(kind: .ramp) }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("programsCheckMaxes")
                }
                Button {
                    current = ""
                    Feel.selection()
                    onFinish()
                } label: {
                    TrnRow(title: "Use my own plan", sub: "Start opens your own workout", chevron: false, last: true) {
                        TrnGlyph(kind: .minus)
                    }
                }
                .buttonStyle(BruutPressStyle(dimsDisabled: true))
                .accessibilityHint(Voice.programLeave(current: current))
                .disabled(session.isActive)
                .accessibilityIdentifier("programsLeave")
            }
            .padding(.top, 4)
        } else if hero == nil {
            TrnSection(title: "Your own plan")
            TrnNote(text: "No program fits \(daysPerWeek) days with your equipment and experience. Keep your own plan or pick one above.")
                .padding(.top, 6)
            VStack(spacing: 0) {
                if let shorter = ProgramChoice.alternative(goal: goal, experience: experience, days: daysPerWeek, fits: KitFit.fits) {
                    NavigationLink {
                        ProgramDetailView(program: shorter, onFinish: onFinish)
                    } label: {
                        TrnRow(title: shorter.name, sub: "\(ProgramRun.run(for: shorter).perWeek) days") {
                            BruutLiftIcon(key: Self.icon(shorter), size: 22, color: BruutColor.grey1)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                }
                Button {
                    current = ""
                    onFinish()
                } label: {
                    TrnRow(title: "Use my own plan", chevron: false, last: true) { TrnGlyph(kind: .minus) }
                }
                .buttonStyle(BruutPressStyle(dimsDisabled: true))
                .disabled(session.isActive)
            }
            .padding(.top, 4)
            .accessibilityIdentifier("programOwnPlan")
        }
        if HomeKit.isHome && KitFit.barbellStation {
            TrnToggleRow(title: "Pull-up bar", sub: "Allows plans with pull-ups, chin-ups and hanging leg raises.",
                         isOn: $pullUpBar, id: "programPullUpBar", last: true)
                .disabled(session.isActive)
                .padding(.top, 16)
        }
    }

    /// The program's figure, name (and Yours or For you) over "4 days · 60
    /// min · Intermediate", or what it needs when your kit can't run it.
    private func programRow(_ p: TrainingProgram, tag: String?, last: Bool) -> some View {
        let fits = KitFit.fits(p)
        let sub = fits ? "\(Self.daysNumber(p)) days · \(p.minutes) min · \(p.level)" : "Needs \(KitFit.needs(p).lowercased())"
        return TrnRow(title: p.name, sub: sub, last: last, dim: !fits) {
            BruutLiftIcon(key: Self.icon(p), size: 22, color: fits ? BruutColor.grey1 : BruutColor.grey2)
        } tag: {
            if let tag { TrnTag(text: tag, color: tag == "Yours" ? BruutColor.text : BruutColor.grey1) }
        }
        .accessibilityElement(children: .combine)
    }

    /// "4", "3–4".
    static func daysNumber(_ p: TrainingProgram) -> String {
        p.days.lowerBound == p.days.upperBound ? "\(p.days.lowerBound)" : "\(p.days.lowerBound)–\(p.days.upperBound)"
    }
}

// MARK: - Program page

/// What it is, what it needs, how it moves in three lines, what happens
/// when you miss, and real weights at your max, not percentages to work out.
struct ProgramDetailView: View {
    @State private var scrolled = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let program: TrainingProgram
    var onFinish: () -> Void = {}
    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var current = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true
    @AppStorage("daysPerWeek") private var requestedDays = 4
    @State private var week = 0
    @State private var confirmRestart = false
    private struct WeightChange {
        let choice: ProgramEngine.WeightChoice
        let weight: Int
    }
    @State private var pendingWeight: WeightChange?
    @State private var confirmWeight = false
    @State private var weightMessage: String?
    /// Build 21: the lift whose weight is being typed in Working weights.
    @State private var typing: ProgramEngine.WeightChoice?
    @State private var showTyping = false
    @State private var typedWeight = ""
    private struct SetChange {
        let run: ProgramProgress
        let lift: String
        let adding: Bool
    }
    @State private var pendingSets: SetChange?
    @State private var confirmSets = false
    @State private var setsMessage: String?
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

    private var isCurrent: Bool { program.id == TrainingProgram.named(current)?.id }

    var body: some View {
        let _ = resets
        let fits = KitFit.fits(program)
        let k = TrnMetrics.pick(height: screenHeight)
        ScrollViewReader { proxy in
            TrnPage(title: program.name, content: {
                TrnTitle(label: Self.facts(program, current: isCurrent, wave: ProgramState.wave), title: program.name)
                TrnNote(text: program.blurb, size: 15, color: BruutColor.grey1)
                    .padding(.top, 8)
                if !fits {
                    TrnNote(text: "Needs \(KitFit.needs(program).lowercased()). Check your setup for this program.",
                            color: BruutColor.redText)
                        .padding(.top, 6)
                }
                if isCurrent, program.kind == .waves {
                    TrainBars(bars: TrainTileRules.wavesBars(week: ProgramState.week, weekDone: false).enumerated().map { pair in
                        TrainBar(id: pair.offset, label: pair.element.label,
                                 state: pair.element.state == .done ? .done : pair.element.state == .now ? .now : .toCome)
                    })
                    .padding(.horizontal, k.gutter)
                    .padding(.top, 12)
                }
                if fits {
                    let snapshot = ProgramWeekPlan(program: program, run: ProgramRun.run(for: program), inputs: weightInputs)
                    // The upcoming rotation only matches a full sample week.
                    // The current week can already contain workouts from history.
                    let schedule = ProgramRun.week(for: program)
                    let combine = !isCurrent && !snapshot.days.isEmpty
                        && schedule.prefix(7).filter { $0 != "-" }.count == snapshot.days.count
                    theWeek(snapshot, schedule: schedule, combined: combine)
                    workload(snapshot, combined: combine)
                }
                // On the program you're on: your maxes, how it moves, own plan.
                if isCurrent { pills(proxy) }
                if program.kind == .waves { waveTable }
                if isCurrent, fits, !session.isActive, program.kind != .waves {
                    workingWeights
                }
                howItMoves(k)
                    .id(Self.howItMovesID)
                if let plan = ProgramCatalog.plan(program.id) {
                    TrnSection(title: "Workouts", note: "Starting targets · " + (plan.weeks.map { "\($0)-week blocks" } ?? "no fixed length"), bottom: 10)
                    daysBoard(plan)
                }
                if !isCurrent {
                    // What starting it touches.
                    TrnNote(text: resumable ? Voice.programResume(status: ProgramRun.status(program), current: current)
                                            : Voice.programStart(current: current))
                        .padding(.top, 20)
                        .accessibilityIdentifier("programScope")
                    if resumable, k.m.small {
                        restartButton
                            .padding(.horizontal, k.gutter)
                            .padding(.top, 4)
                    }
                }
            }, foot: {
                if isCurrent {
                    onItStrip
                } else if fits || (resumable && !k.m.small) {
                    VStack(spacing: 4) {
                        if fits { startButton.disabled(session.isActive) }
                        // On the small iPhone it is at the page's end instead:
                        // two keys and the nav left the week too little room.
                        if resumable, !k.m.small { restartButton.frame(maxWidth: .infinity) }
                    }
                }
            })
        }
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screenHeight = $0 }
        }
        .alert("Change this lift’s starting point?", isPresented: $confirmWeight, presenting: pendingWeight) { change in
            Button("Use \(shown(change.weight, change.choice))") { confirm(change) }
            Button("Cancel", role: .cancel) {}
        } message: { change in
            let choice = change.choice
            let from = shown(choice.current, choice)
            let to = shown(change.weight, choice)
            let label = choice.prescription.trainingMax != nil ? "training max" : "working weight"
            if choice.prescription.eased, let previous = choice.preview.memory[choice.prescription.key],
               let unit = previous.loadUnit {
                Text("\(HomeLiftName.shown(choice.lift)) will use \(to) as its new starting weight in place of \(Units.text(previous.weight, unit)). This clears the previous target and miss count. Your log stays unchanged. Confirm only if this weight is familiar.")
            } else {
                Text("\(HomeLiftName.shown(choice.lift)) \(label) will change from \(from) to \(to). This replaces its progression target. Your log stays unchanged. Choose only a weight you already know you can manage.")
            }
        }
        .confirmationDialog("Restart \(program.name) from day 1?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart from day 1", role: .destructive) { restart() }
                .accessibilityIdentifier("confirmRestartProgram")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(program.kind == .novice
                 ? Voice.programRestart + " Your edits will reset. Foundations will start with 12 sets across two or three days."
                 : Voice.programRestart)
        }
    }

    /// The one line of facts under the name: "Intermediate · 4 days a week ·
    /// 65 min", or "Your program · wave 3 · 4 days · 60 min" on it.
    static func facts(_ p: TrainingProgram, current: Bool, wave: Int) -> String {
        let days = "\(ProgramsView.daysNumber(p)) days"
        return current
            ? BruutPageLayout.facts("Your program", p.kind == .waves ? "wave \(wave)" : nil, days, "\(p.minutes) min")
            : BruutPageLayout.facts(p.level, "\(days) a week", "\(p.minutes) min")
    }

    /// "3 days", "2 or 3 days".
    static func daysWords(_ p: TrainingProgram) -> String {
        p.days.lowerBound == p.days.upperBound ? "\(p.days.lowerBound) days"
            : p.days.upperBound - p.days.lowerBound == 1 ? "\(p.days.lowerBound) or \(p.days.upperBound) days"
            : "\(p.days.lowerBound)–\(p.days.upperBound) days"
    }

    /// How it moves (t-program): each rule after a dot, then what happens
    /// when you miss.
    private func howItMoves(_ k: TrnMetrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "How it moves", note: program.who)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(program.rules.map { TrainingProgram.inUnit($0) }.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(BruutColor.grey2).frame(width: 5, height: 5)
                            .frame(width: 22)
                            .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 5 }
                        Text(r)
                            .font(BruutFont.text(15, .medium, dynamicType))
                            .foregroundStyle(BruutColor.grey1)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    BruutGlyphView(glyph: .back, size: 11, color: BruutColor.grey2)
                        .frame(width: 22)
                    Text(program.miss)
                        .font(BruutFont.text(15, .medium, dynamicType))
                        .foregroundStyle(BruutColor.grey2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
            }
            .padding(.horizontal, k.gutter)
            .padding(.top, 6)
        }
    }

    private var weightInputs: ProgramEngine.Inputs {
        .live(readiness: ProgramToday.readiness, comeback: ProgramToday.comeback)
    }

    private func workload(_ snapshot: ProgramWeekPlan, combined: Bool) -> some View {
        let n = snapshot.days.count
        return VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: combined ? "Training volume" : "Next \(n) workouts",
                       note: combined ? "" : "\(snapshot.total) sets", bottom: 10)
            VStack(alignment: .leading, spacing: 8) {
                if n != requestedDays {
                    TrnSub(text: "You chose \(requestedDays) days a week. This program runs \(n).",
                           color: BruutColor.redText, weight: .semibold)
                }
                VStack(spacing: 0) {
                    ForEach(Array(snapshot.days.enumerated().prefix(combined ? 0 : n)), id: \.offset) { i, d in
                        HStack {
                            Text(d.name)
                                .font(BruutFont.text(15, .semibold, dynamicType))
                                .foregroundStyle(BruutColor.text)
                            Spacer(minLength: 8)
                            Text("\(d.sets) sets")
                                .font(BruutFont.text(13, .semibold, dynamicType))
                                .foregroundStyle(BruutColor.grey1)
                                .monospacedDigit()
                        }
                        .frame(minHeight: 36)
                        .overlay(alignment: .top) {
                            if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if let count = snapshot.days.first?.sets, let mins = TrainPace.minutes(forSets: count) {
                    TrnSub(text: "About \(mins) min for the next workout at your recent pace.")
                }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(snapshot.exposures, id: \.muscle) { entry in
                            TrnSub(text: "\(entry.muscle.name) · \(entry.direct) direct · \(entry.secondary) secondary",
                                   color: BruutColor.grey1)
                        }
                        TrnSub(text: "One set can work several muscles. These counts overlap and may change as you train.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                } label: {
                    Text("Sets by muscle")
                        .font(BruutFont.text(15, .semibold, dynamicType))
                        .foregroundStyle(BruutColor.text)
                }
                .tint(BruutColor.grey1)
                .frame(minHeight: 44)
                if program.kind == .novice {
                    foundationOptions(ProgramRun.run(for: program), planned: snapshot.total)
                } else {
                    TrnSub(text: "Try an easy set first. Use a lighter weight or skip if needed. Extra reps marked + are optional.")
                    if program.kind == .fullBody { gentleOption(ProgramRun.run(for: program)) }
                }
            }
            .trnCard()
        }
        .accessibilityIdentifier("programWorkload")
    }

    @ViewBuilder
    private func foundationOptions(_ run: ProgramProgress, planned: Int) -> some View {
        TrnSub(text: "Try an easy set first. Swap a lift, use less weight or stop early. Unfinished lifts don’t count as misses.")
        TrnSub(text: "Finishing a program workout with a completed working set moves to the next day, even if you only did lifts you added. For extra training, use Empty workout in Home’s Library to keep your place.")
        if run.foundationVolume == nil {
            TrnSub(text: "Your saved plan keeps its original sets and A/B rotation.")
        } else if !run.edits.isEmpty {
            TrnSub(text: "You’ve customized this plan. Use Edit on the workout to change sets.")
        } else if run.foundationVolume?.validatedExtras == nil {
            TrnSub(text: "Your extra set count couldn’t be read. The plan uses the starting sets. Your progress is saved.")
        } else if let volume = run.foundationVolume, let extras = volume.validatedExtras,
                  program.id == TrainingProgram.named(current)?.id,
                  !session.isActive, run.open == nil {
            if planned != 12 + extras {
                TrnSub(text: "The full template has \(12 + extras) sets. Your preview reflects available equipment, usable starting weights and adjustments. Check any unavailable lifts before adding work.")
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    TrnSub(text: "Keep this plan as long as you like. You can add one set every 7 days, up to 15 a week.")
                    if let lift = volume.lift(adding: true) {
                        if planned == 12 + extras, ProgramRun.canOfferFoundationSet(run) {
                            setButton(SetChange(run: run, lift: lift, adding: true))
                        } else {
                            TrnSub(text: "Spend at least 7 days at this level. Work through the rotation and log all five lifts’ targets at this level within the last 14 days. We need the saved sets to verify them.")
                        }
                    }
                    if let lift = volume.lift(adding: false) {
                        setButton(SetChange(run: run, lift: lift, adding: false))
                    }
                    if let setsMessage { TrnSub(text: setsMessage) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            } label: {
                Text("Optional sets · \(12 + extras) in full plan")
                    .font(BruutFont.text(15, .semibold, dynamicType))
                    .foregroundStyle(BruutColor.text)
            }
            .tint(BruutColor.grey1)
            .alert("Change your weekly sets?", isPresented: $confirmSets, presenting: pendingSets) { change in
                Button(change.adding ? "Add one set" : "Remove one set") {
                    guard !session.isActive, program.id == TrainingProgram.named(current)?.id, KitFit.fits(program),
                          !change.adding || ProgramWeekPlan(program: program, run: change.run, inputs: weightInputs).total == 12 + extras,
                          !change.adding || ProgramRun.canOfferFoundationSet(change.run),
                          ProgramRun.changeFoundationSets(change.run, adding: change.adding) else {
                        setsMessage = "Your plan or setup changed. Check it again."
                        return
                    }
                    resets += 1
                    setsMessage = "Updated for the next time you train \(HomeLiftName.shown(change.lift))."
                }
                Button("Cancel", role: .cancel) {}
            } message: { change in
                let before = 12 + (change.run.foundationVolume?.validatedExtras ?? 0)
                let after = before + (change.adding ? 1 : -1)
                let target = change.adding ? "2 × 5 to 3 × 5" : "3 × 5 to 2 × 5"
                let tip = change.adding ? "This won’t also increase the weight for that lift. You can remove extra sets between workouts." : "You can add another set after at least 7 days and fresh progress."
                Text("\(HomeLiftName.shown(change.lift)) will go from \(target). The full plan goes from \(before) to \(after) sets per week. \(tip)")
            }
        }
    }

    /// Build 22: Full Body's gentle start, the lifter's choice (not an age gate).
    @ViewBuilder
    private func gentleOption(_ run: ProgramProgress) -> some View {
        if program.id == TrainingProgram.named(current)?.id, !session.isActive, run.open == nil {
            Toggle(isOn: Binding(get: { run.gentle == true }, set: { on in
                if ProgramRun.setGentle(on, for: program) { resets += 1 }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gentle start").font(.subheadline.weight(.semibold))
                    TrnSub(text: "2 sets of 10 to 15 reps on every lift for the first six weeks.")
                }
            }
            .toggleStyle(.bruutSwitch)
            .accessibilityIdentifier("gentleStart")
        }
    }

    /// Build 22: a band's level reads as its level, never as pounds.
    private func shown(_ weight: Int, _ choice: ProgramEngine.WeightChoice) -> String {
        ExerciseLibrary.named(choice.lift)?.equipment == .band ? BandLevel.text(weight) : Units.text(weight, choice.unit)
    }

    private func setButton(_ change: SetChange) -> some View {
        Button {
            pendingSets = change
            confirmSets = true
        } label: {
            Text(change.adding ? "Add one set · \(HomeLiftName.shown(change.lift))" : "Remove one set · \(HomeLiftName.shown(change.lift))")
                .font(BruutFont.text(15, .semibold, dynamicType))
                .foregroundStyle(BruutColor.text)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier(change.adding ? "addFoundationSet" : "removeFoundationSet")
    }

    @ViewBuilder
    private var workingWeights: some View {
        let choices = ProgramEngine.weightChoices(program, run: ProgramRun.run(for: program), inputs: weightInputs)
        if !choices.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                TrnSection(title: "Working weights", note: "Next workout")
                TrnNote(text: "Type the weight you already lift, or pick one step up or down. Automatic increases stop at 10%, after one equipment step. Review a temporary weight after changing units.")
                    .padding(.bottom, 8)
                VStack(spacing: 0) {
                    ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in
                        weightRow(choice, last: i == choices.count - 1)
                    }
                    if let weightMessage {
                        TrnSub(text: weightMessage)
                            .padding(.vertical, 10)
                    }
                }
                .trnCard(top: 2, bottom: 2)
            }
            .alert(typing?.prescription.trainingMax != nil ? "Your training max" : "Your working weight",
                   isPresented: $showTyping, presenting: typing) { choice in
                TextField("Weight in \(choice.unit.spoken)", text: $typedWeight)
                    .keyboardType(choice.unit == .kg ? .decimalPad : .numberPad)
                Button("Use this weight") { useTyped(choice) }
                Button("Cancel", role: .cancel) {}
            } message: { choice in
                Text("Type the weight you use for \(HomeLiftName.shown(choice.lift)) now. It snaps to the nearest weight your equipment loads and replaces this lift’s progression target. Your log stays unchanged.")
            }
        }
    }

    /// A lift's working weight (or training max), and its menu: a step up
    /// or down, or type one.
    private func weightRow(_ choice: ProgramEngine.WeightChoice, last: Bool) -> some View {
        let adopting = choice.prescription.eased
        let band = ExerciseLibrary.named(choice.lift)?.equipment == .band
        let weight = shown(choice.current, choice)
        let current = choice.prescription.trainingMax != nil ? "Training max \(weight)" : weight
        return HStack(spacing: 12) {
            TrnLiftGlyph(name: choice.lift)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(HomeLiftName.shown(choice.lift))
                    .font(BruutFont.text(15, .semibold, dynamicType))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(dynamicType.isAccessibilitySize ? 3 : 1)
                TrnSub(text: adopting ? "Temporary \(weight)" : current)
            }
            Spacer(minLength: 8)
            Menu {
                ForEach(choice.options, id: \.self) { value in
                    let target = shown(value, choice)
                    Button(adopting ? "Use \(target) as starting weight" : "Set \(target)") {
                        pendingWeight = WeightChange(choice: choice, weight: value)
                        confirmWeight = true
                    }
                }
                if !adopting && !band {
                    Button(choice.prescription.trainingMax != nil ? "Type a training max" : "Type a weight") {
                        typing = choice
                        typedWeight = ""
                        showTyping = true
                    }
                    .accessibilityIdentifier("typeWorkingWeight-\(choice.id)")
                }
            } label: {
                Text(adopting ? "Review" : "Change")
                    .font(BruutFont.text(13, .semibold, dynamicType))
                    .foregroundStyle(BruutColor.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(BruutColor.raised))
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(adopting ? "Review temporary weight of \(weight) for \(HomeLiftName.shown(choice.lift))" : "Change working weight for \(HomeLiftName.shown(choice.lift))")
            .accessibilityIdentifier("workingWeight-\(choice.id)")
        }
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 36) }
        }
    }

    /// Build 21: a typed working weight, snapped to the kit, saved at once
    /// (the lifter typed it and pressed Use).
    private func useTyped(_ choice: ProgramEngine.WeightChoice) {
        guard let value = Units.typed(typedWeight.trimmingCharacters(in: .whitespaces), choice.unit),
              let weight = ProgramEngine.typedWeight(Units.pounds(value, choice.unit), for: choice, inputs: weightInputs)
        else {
            weightMessage = "Type a weight your equipment loads, up to \(Units.text(StartingWeights.ceiling, choice.unit))."
            return
        }
        confirm(WeightChange(choice: choice, weight: weight))
    }

    private func confirm(_ change: WeightChange) {
        guard !session.isActive, program.id == TrainingProgram.named(current)?.id,
              ProgramRun.setWorkingWeight(change.weight, for: change.choice, program: program, inputs: weightInputs) else {
            weightMessage = "The workout or equipment changed. Check the current plan before trying again."
            return
        }
        resets += 1
        weightMessage = "\(change.choice.lift) updated for the next workout."
        WidgetSync.publish(session)
    }

    /// On the program you're on (train-pages.html): a dark strip, the green
    /// disc, "On it · week 3 of 4", and Restart from day 1 as a grey pill in
    /// it, which asks first.
    private var onItStrip: some View {
        let weekWords: String = program.kind == .waves ? "week \(ProgramState.week + 1) of 4"
            : (ProgramRun.status(program).map { $0.components(separatedBy: " · ").first ?? $0 } ?? program.cycle).lowercased()
        return HStack(spacing: 10) {
            BruutDoneDisc(size: 22)
            Text("\(Text("On it").foregroundStyle(BruutColor.text)) · \(weekWords)")
                .font(BruutFont.text(15, .semibold, dynamicType))
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            if resumable {
                Button { confirmRestart = true } label: { Text("Restart from day 1") }
                    .buttonStyle(BruutPillStyle())
                    .frame(minHeight: 44)
                    .fixedSize()
                    .accessibilityHint(Voice.programRestart)
                    .disabled(session.isActive)
                    .accessibilityIdentifier("restartProgram")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Capsule().fill(BruutColor.surface))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("programOnIt")
    }

    /// Restart from day 1, quiet under the main button: it asks first.
    private var restartButton: some View {
        Button("Restart from day 1") { confirmRestart = true }
            .font(BruutFont.text(15, .semibold, dynamicType))
            .foregroundStyle(BruutColor.grey1)
            .frame(minHeight: 44)
            .accessibilityHint(Voice.programRestart)
            .disabled(session.isActive)
            .accessibilityIdentifier("restartProgram")
    }

    /// Back to day 1. The log is never touched.
    private func restart() {
        guard !session.isActive else { return }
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
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Your program", bottom: 10)
            VStack(spacing: 0) {
                if program.kind == .waves {
                    NavigationLink { TrainingMaxView(program: program, onFinish: onFinish) } label: {
                        TrnRow(title: "Your maxes", sub: "The training maxes the waves run on", inset: true) {
                            TrnGlyph(kind: .ramp)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("checkMaxes")
                }
                Button {
                    Feel.selection()
                    // A scroll can't fade: under Reduce Motion it jumps.
                    withAnimation(reduceMotion || Motion.uiTesting ? nil : Motion.travel) { proxy.scrollTo(Self.howItMovesID, anchor: .top) }
                } label: {
                    TrnRow(title: "How it moves", chevron: false, inset: true) { TrnGlyph(kind: .program) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("programHowItMovesPill")
                Button {
                    current = ""
                    Feel.selection()
                    onFinish()
                } label: {
                    TrnRow(title: "Own plan", sub: "Leave the program; Start opens your own plan", chevron: false,
                           last: true, dim: session.isActive, inset: true) { TrnGlyph(kind: .log) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityHint(Voice.programLeave(current: current))
                .disabled(session.isActive)
                .accessibilityIdentifier("leaveProgram")
            }
            .trnCard(top: 2, bottom: 2)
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
            .buttonStyle(BruutRedKeyStyle(height: BruutButton.primaryHeight))
            .accessibilityIdentifier("startProgram")
        } else {
            Button(resumable ? "Resume program" : "Start program") {
                // Where you left off, or day 1 from the next workout; the
                // log stays as it is.
                guard !session.isActive, KitFit.fits(program) else { return }
                if program.kind != .waves { ProgramRun.choose(program) }
                current = program.name
                Feel.entered()
                onFinish()
            }
            .buttonStyle(BruutRedKeyStyle(height: BruutButton.primaryHeight))
            .accessibilityIdentifier("startProgram")
        }
    }

    private var waveTable: some View {
        let tm = MainLift.bench.trainingMax
        let bar = Loading.barPounds
        let sets = ProgramMath.day(ProgramMath.waveWeek(week), tm: tm, readiness: .green, bar: bar, plates: Loading.plates)
        let plan = ProgramMath.waveWeek(week)
        let volume = ProgramMath.bigVolume(tm: tm, readiness: .green, bar: bar, plates: Loading.plates)
        return VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Bench at a \(Units.number(tm)) max", note: "Your weights")
            TrnSegmented(options: [0, 1, 2, 3].map { (value: $0, title: $0 == 3 ? "Deload" : "W\($0 + 1)") },
                         selected: week, id: "programWeek") { pick in
                // The switch plays its own tick.
                Motion.run(Motion.change) { week = pick }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("programWeek")
            .trnGutter()
            .padding(.bottom, 8)
            VStack(spacing: 0) {
                ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(plan[i].percent)%")
                            .font(BruutFont.text(13, .semibold, dynamicType))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                        Spacer()
                        BruutNumber(value: Units.number(s.weight), unit: Units.current.symbol, size: 17)
                            .contentTransition(.numericText(value: Double(s.weight)))
                        Text(s.repsText)
                            .font(BruutFont.text(13, s.allOut ? .bold : .semibold, dynamicType))
                            .foregroundStyle(s.allOut ? BruutColor.text : BruutColor.grey1)
                            .frame(minWidth: 36, alignment: .trailing)
                    }
                    .frame(minHeight: 46)
                    .overlay(alignment: .top) {
                        if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .trnCard(top: 2, bottom: 2)
            TrnNote(text: week == 3 ? "Lighter week. The max can rise only after a qualifying test and an available step."
                    : "The last set allows extra reps. Then \(volume.sets) × \(volume.reps) at \(Units.number(volume.weight)) as Big Volume.")
                .padding(.top, 8)
        }
    }

    /// Each day of the program, as it runs on your kit: its name, then a
    /// line per lift with its sets and reps.
    private func daysBoard(_ plan: ProgramPlan) -> some View {
        let days = dayLines(plan)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(i + 1) · \(day.name)")
                        .font(BruutFont.text(15, .semibold, dynamicType))
                        .foregroundStyle(BruutColor.text)
                    TrnSub(text: day.lines)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) {
                    if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .trnCard(top: 2, bottom: 2)
        .accessibilityIdentifier("programDays")
    }

    /// The days as the board shows them, with your kit's stand-ins for
    /// lifts it can't do.
    private func dayLines(_ plan: ProgramPlan) -> [(name: String, lines: String)] {
        let kit = KitFit.kit
        var run = ProgramRun.run(for: program)
        let rotation = plan.rotation(for: run)
        return rotation.indices.compactMap { index in
            run.done = index
            guard let day = ProgramEngine.slots(plan, run: run)?.day else { return nil }
            let lines: [String] = day.slots.map { slot in
                guard let e = ProgramEngine.exercise(for: slot, kit: kit) else { return "\(HomeLiftName.shown(slot.lift)) · unavailable" }
                let change = e.name == slot.lift ? "" : " in place of \(HomeLiftName.shown(slot.lift))"
                return "\(HomeLiftName.shown(e.name))  \(slot.target)\(change)"
            }
            return (day.name, lines.joined(separator: "\n"))
        }
    }

    /// THE WEEK (train-page-program.png): a row a day, Monday first: the
    /// day's caps, its name and its top set, a green disc on a day trained
    /// this week, TODAY on today, rest days grey. On the program you're on
    /// it is your week: the days trained from the log, today's workout and
    /// the program's days to come, as Home's strip counts them. On any
    /// other program, show the sample rotation with its set counts.
    private func theWeek(_ snapshot: ProgramWeekPlan, schedule: [Character], combined: Bool) -> some View {
        let week = isCurrent ? liveWeek() : plannedWeek(snapshot, schedule: schedule, combined: combined)
        let title = isCurrent ? "This week" : "Sample week"
        let note = combined ? "\(snapshot.total) sets" : (week.caps.map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() } ?? "")
        return VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: title, note: note, bottom: 10)
            // Every top set with its lift ("Deadlift · top 385 × 3+") when
            // they all fit, else every one without it: never a mix.
            ViewThatFits(in: .horizontal) {
                weekGrid(week.rows, lifts: true)
                weekGrid(week.rows, lifts: false)
            }
            .trnCard(top: 6, bottom: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, note, week.rows.map(Self.spoken).joined(separator: ". ")].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityIdentifier("programTheWeek")
    }

    private func weekGrid(_ rows: [ProgramWeekRow], lifts: Bool) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
            ForEach(rows) { row in
                GridRow(alignment: .center) {
                    Text(String(HomeWeek.names[row.weekday].prefix(3)))
                        .font(BruutFont.text(13, .semibold, dynamicType))
                        .foregroundStyle(BruutColor.grey1)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: short ? 36 : 44)
                    Text(row.name ?? (row.kind == .rest ? "Rest" : ""))
                        .font(BruutFont.text(15, row.quiet ? .medium : .semibold, dynamicType))
                        .foregroundStyle(row.quiet ? BruutColor.grey1 : BruutColor.text)
                        .lineLimit(lifts ? 1 : nil)
                        .fixedSize(horizontal: lifts, vertical: true)
                        .padding(.vertical, 5)
                    weekTail(row, lifts: lifts)
                }
            }
        }
    }

    /// The top set (with its lift, or without it on a narrow card), then
    /// Today and the green disc at the right.
    private func weekTail(_ row: ProgramWeekRow, lifts: Bool) -> some View {
        let full = row.kind == .notTrained ? "Not trained" : (row.top ?? "")
        let shown = lifts ? full : (full.components(separatedBy: " · ").last ?? full)
        return HStack(spacing: 8) {
            Group {
                if lifts {
                    Text(shown).lineLimit(1).fixedSize()
                } else {
                    Text(shown).fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(BruutFont.text(13, .medium, dynamicType))
            .foregroundStyle(BruutColor.grey2)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
            if row.isToday {
                Text("Today")
                    .font(BruutFont.text(13, .bold, dynamicType))
                    .foregroundStyle(BruutColor.redText)
                    .fixedSize()
            }
            if row.kind == .trained {
                BruutDoneDisc(size: 20)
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
        let restRecommended = DayKind.isRest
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
                ProgramWeekRows.top(lift: item.lift.name, weight: item.top, reps: item.topRow?.reps ?? item.lift.reps,
                                    allOut: item.topRow?.allOut ?? false, pair: item.lift.isPair)
            }
            return ProgramWeekRows.Day(name: TrainBoardState.shortName(w.name), top: top)
        }
        var today = day(board.todayWorkout)
        if session.isActive {
            today = ProgramWeekRows.Day(name: board.todayName(session: session), top: today?.top)
        }
        let rows = ProgramWeekRows.make(plan: board.plan ?? ProgramRun.week(for: program), trained: trained,
                                        today: board.todayIndex, state: board.today, todayWorkout: today,
                                        ahead: { k in day(board.workout(ahead: k, session: session)) })
        return (rows, TrainBoardState.weekCaps(board.todayWorkout)?.uppercased())
    }

    /// Another program's week: the days it trains, named in turn from its
    /// own days (the waves: squat, bench, deadlift, press), rest days grey.
    private func plannedWeek(_ snapshot: ProgramWeekPlan, schedule letters: [Character],
                             combined: Bool) -> (rows: [ProgramWeekRow], caps: String?) {
        var turn = 0
        let rows: [ProgramWeekRow] = (0..<7).map { d in
            guard d < letters.count, letters[d] != "-" else {
                return ProgramWeekRow(weekday: d, kind: .rest, name: nil, top: nil, isToday: false)
            }
            let workout = snapshot.days.indices.contains(turn) ? snapshot.days[turn] : nil
            let name = workout?.name ?? "Training day"
            let count = combined ? workout.map { "\($0.sets) \($0.sets == 1 ? "set" : "sets")" } : nil
            turn += 1
            return ProgramWeekRow(weekday: d, kind: .toCome, name: name, top: count, isToday: false)
        }
        return (rows, nil)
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
            Text.tight(name, -0.045 * TrainLook.titleSize)
                .font(TrainLook.title)
                .lineLimit(2).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String) -> some View {
        Text.tight(text, -0.045 * TrainLook.titleSize)
            .font(TrainLook.title)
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
    @Environment(\.dynamicTypeSize) private var dynamicType
    let program: TrainingProgram
    var onFinish: () -> Void = {}
    @AppStorage(TodayWorkout.programKey) private var current = ""
    @Environment(WorkoutSession.self) private var session
    @State private var percent = ProgramState.tmPercent
    @State private var adjusted: [MainLift: Int] = [:]

    private func proposal(_ lift: MainLift) -> Int {
        lift.proposedTrainingMax(percent: percent, adjusted: adjusted[lift])
    }

    private func source(_ lift: MainLift) -> String {
        if adjusted[lift] != nil { return "Your edit" }
        if lift.savedTrainingMax != nil { return "Saved" }
        if lift.estimated != nil { return "From estimate" }
        return "Empty bar"
    }

    var body: some View {
        let unit = Units.current
        let blocked = session.isActive || !KitFit.fits(program)
        return TrnPage(title: "Training maxes") {
            TrnTitle(label: program.name, title: "Your maxes")
            TrnNote(text: "Check each training max. Working sets start at the empty bar or above. Reduce or skip a lift if needed.")
                .padding(.top, 6)
            TrnSection(title: "Training maxes", note: unit.symbol, bottom: 10)
            VStack(spacing: 0) {
                ForEach(Array(MainLift.allCases.enumerated()), id: \.element.id) { i, lift in
                    maxRow(lift, last: i == MainLift.allCases.count - 1)
                }
            }
            .trnCard(top: 2, bottom: 2)
            TrnSection(title: "New estimates")
            TrnSegmented(options: [85, 90].map { (value: $0, title: "\($0)%") }, selected: percent, id: "tmPercent") { pick in
                Motion.perform(Motion.change, reduceMotion: reduceMotion) { percent = pick }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tmPercent")
            .trnGutter()
            TrnNote(text: "Only applies to estimated starts. Your edits and saved maxes stay the same.")
                .padding(.top, 8)
        } foot: {
            Button {
                guard !session.isActive, KitFit.fits(program) else { return }
                UserDefaults.standard.set(percent, forKey: "tmPercent")
                for lift in MainLift.allCases {
                    lift.setTrainingMax(proposal(lift))
                }
                // The maxes change; the place in the waves doesn't (a run
                // you left resumes; Restart from day 1 is on the page).
                current = program.name
                Feel.entered()
                onFinish()
            } label: { Text("Looks right") }
                .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.text))
                .opacity(blocked ? 0.4 : 1)
                .disabled(blocked)
                .accessibilityIdentifier("maxesLookRight")
        }
    }

    /// One lift: where its max comes from, and − max + (5 lb a tap, or
    /// 2.5 kg on the kilogram grid; held down, it keeps stepping).
    private func maxRow(_ lift: MainLift, last: Bool) -> some View {
        let from = proposal(lift)
        let kg = Units.current == .kg
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(lift.rawValue)
                    .font(BruutFont.text(15, .semibold, dynamicType))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                TrnSub(text: source(lift))
            }
            Spacer(minLength: 6)
            TrnStepper(value: Units.number(from), unit: Units.current.symbol,
                       canDown: from > Loading.barPounds, label: "\(lift.rawValue) training max",
                       id: "tm-\(lift.id)",
                       down: {
                           Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                               adjusted[lift] = kg ? max(Loading.barPounds, Units.adding(-KiloKit.barStep, to: from, .kg))
                                                   : max(Loading.barPounds, from - 5)
                           }
                       },
                       up: {
                           Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                               adjusted[lift] = kg ? Units.adding(KiloKit.barStep, to: from, .kg) : from + 5
                           }
                       })
                .buttonRepeatBehavior(.enabled)
        }
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(BruutColor.hair).frame(height: 1) }
        }
    }
}

// MARK: - The day

/// Today's program day, worked out in one place so the Train hero's Start
/// and the day page's Start begin the same session.
enum ProgramToday {
    /// Legacy API for saved workouts. New days always use the written program.
    static var readiness: ProgramMath.Readiness { .green }
    static var hasReadiness: Bool { false }

    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    static var comeback: Int {
        let selected = UserDefaults.standard.integer(forKey: TodayWorkout.comebackKey)
        guard TrainingLog.isLapsed else { return 0 }
        if [80, 90, 100].contains(selected) { return selected }
        // A gap suspends progression. Only an explicit choice scales the load.
        return 100
    }

    static func trainingMax(comeback: Int) -> Int {
        let lift = ProgramState.lift
        guard (1...100).contains(comeback), let ceiling = ProgramEngine.returnCeiling(lift.exercise)
        else { return lift.trainingMax }
        return min(lift.trainingMax, ceiling)
    }

    static func sets(readiness _: ProgramMath.Readiness, comeback: Int) -> [ProgramMath.DaySet] {
        ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: trainingMax(comeback: comeback),
                        readiness: .green, bar: Loading.barPounds, comeback: comeback, plates: Loading.plates)
    }

    static func volume(readiness _: ProgramMath.Readiness, comeback: Int = 0) -> (sets: Int, reps: Int, weight: Int) {
        ProgramMath.bigVolume(tm: trainingMax(comeback: comeback), readiness: .green,
                              bar: Loading.barPounds, comeback: comeback, plates: Loading.plates)
    }

    /// Starts today's lifts in the logger. A workout already under way just
    /// opens again.
    static func start(_ session: WorkoutSession, readiness _: ProgramMath.Readiness, comeback: Int) {
        guard !session.isActive else { session.showsLogger = true; return }
        session.start(TodayWorkout.current(plan: session.planItems(), planName: session.title,
                                           readiness: .green, comeback: comeback))
    }
}

struct ProgramDayView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    private var lift: MainLift { ProgramState.lift }
    private var effective: ProgramMath.Readiness { .green }
    /// Set by Welcome back: the first day after a break runs at 80 to 100%.
    @State private var comeback = ProgramToday.comeback
    private var sets: [ProgramMath.DaySet] { ProgramToday.sets(readiness: effective, comeback: comeback) }
    private var volume: (sets: Int, reps: Int, weight: Int) { ProgramToday.volume(readiness: effective, comeback: comeback) }

    private var unavailable: Bool {
        comeback > 0 && ProgramToday.trainingMax(comeback: comeback) < Loading.barPounds
    }

    private var line: String {
        if comeback > 0 { return "First day back. Check the weights below. No all-out test today." }
        if let start = ProgramState.startNote(lift) { return start }
        return "Your program sets today’s weights."
    }

    var body: some View {
        TrnPage(title: "Day \(ProgramState.day + 1)") {
            TrnTitle(label: comeback > 0 ? "Return day" : "Week \(ProgramState.week + 1) · Day \(ProgramState.day + 1)",
                     note: ProgramState.week == 3 ? "Lighter week" : "TM \(Units.number(lift.trainingMax)) \(Units.current.symbol)",
                     title: lift.rawValue)
            TrnNote(text: line, size: 15, color: BruutColor.grey1)
                .padding(.top, 6)
            if unavailable {
                TrnNote(text: "The empty bar is heavier than your return target. Check your setup or use your own plan.",
                        color: BruutColor.redText)
                    .padding(.top, 12)
            } else {
                TrnSection(title: "\(sets.count) sets", note: comeback > 0 ? "Return day" : "As written")
                dayBoard
                TrnSection(title: "Then big volume", bottom: 10)
                HStack(spacing: 12) {
                    TrnGlyph(kind: .ramp)
                    Text("\(volume.sets) × \(volume.reps)")
                        .font(BruutFont.text(15, .semibold, dynamicType))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                    Spacer(minLength: 8)
                    BruutNumber(value: Units.number(volume.weight), unit: Units.current.symbol, size: 17)
                        .contentTransition(.numericText(value: Double(volume.weight)))
                }
                .frame(minHeight: 52)
                .trnCard(top: 2, bottom: 2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Then big volume, \(volume.sets) sets of \(volume.reps) at \(Units.spoken(volume.weight))")
                TrnNote(text: "Try a manageable first set. Extra reps are optional. Go lighter or skip if needed.")
                    .padding(.top, 8)
            }
        } foot: {
            Button { start() } label: { BruutPlayLabel(session.isActive ? "Resume" : "Start") }
                .buttonStyle(BruutRedKeyStyle(height: BruutButton.primaryHeight))
                .opacity(unavailable ? 0.4 : 1)
                .disabled(unavailable)
                .accessibilityLabel(session.isActive ? "Resume workout" : "Start day \(ProgramState.day + 1)")
                .accessibilityIdentifier("programStart")
        }
    }

    /// Each set: its number, a bar as long as its share of the top weight
    /// (the all-out set drawn in full ink), the weight and the reps.
    private var dayBoard: some View {
        let top = max(1, sets.map(\.weight).max() ?? 1)
        return VStack(spacing: 0) {
            ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 12) {
                    Text("\(i + 1)")
                        .font(BruutFont.text(13, .bold, dynamicType))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .frame(width: 16)
                    GeometryReader { geo in
                        Capsule()
                            .fill(s.allOut ? BruutColor.text : BruutColor.grey3)
                            .frame(width: max(24, geo.size.width * CGFloat(s.weight) / CGFloat(top)), height: 6)
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                    .frame(height: 30)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        BruutNumber(value: Units.number(s.weight), unit: Units.current.symbol, size: 17)
                            .contentTransition(.numericText(value: Double(s.weight)))
                        Text(s.repsText)
                            .font(BruutFont.text(13, s.allOut ? .bold : .semibold, dynamicType))
                            .foregroundStyle(s.allOut ? BruutColor.text : BruutColor.grey1)
                            .frame(minWidth: 30, alignment: .trailing)
                    }
                    .fixedSize()
                }
                .frame(minHeight: 46)
                .overlay(alignment: .top) {
                    if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Set \(i + 1), \(Units.spoken(s.weight)), \(s.repsText)")
            }
        }
        .trnCard(top: 2, bottom: 2)
    }

    private func start() {
        Feel.play(.start)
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
             restSeconds: rest, hands: hands, unilateral: unilateral, keepsRecords: keepsRecords, exerciseID: exerciseID, repStyle: repStyle)
    }
}

// MARK: - Folded cards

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
            .buttonStyle(BruutPressStyle())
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
        guard KitFit.kit.barbell, !TrainingLog.isLapsed else { return [] }
        return MainLift.allCases.compactMap { lift -> ProgramMath.WaveResult? in
            guard let reps = ProgramState.test(lift, wave: wave) else { return nil }
            return ProgramMath.endWave(lift: lift.rawValue, lower: lift.lower, tm: lift.trainingMax, topReps: reps, bar: Loading.barPounds, plates: Loading.plates)
        }
    }

    /// Saves the new training maxes. Called once, from Start wave.
    static func apply(_ results: [ProgramMath.WaveResult]) {
        guard !Motion.uiTesting else { return }
        for r in results {
            guard let lift = MainLift(rawValue: r.lift), lift.trainingMax == r.old,
                  counted(wave: ProgramState.wave - 1).contains(r) else { continue }
            lift.setTrainingMax(r.new)
        }
    }

    /// The banner's line, like "3 maxes up, press resets".
    static var summary: String {
        let r = results
        guard !r.isEmpty else { return "No 3+ sets counted, maxes stay" }
        let up = r.filter { $0.new > $0.old }.count
        if up == 0 { return "Training maxes stay the same" }
        return up == 1 ? "1 training max up" : "\(up) training maxes up"
    }

    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let results = Self.results
        VStack(alignment: .leading, spacing: 12) {
            if !results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.offset) { i, r in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(HomeLiftName.shown(r.lift))
                                    .font(BruutFont.text(15, .semibold, dynamicType))
                                    .foregroundStyle(BruutColor.text)
                                TrnSub(text: r.topSet)
                            }
                            Spacer(minLength: 6)
                            Text(Units.number(r.old))
                                .font(BruutFont.text(13, .semibold, dynamicType))
                                .foregroundStyle(BruutColor.grey2)
                                .monospacedDigit()
                            BruutGlyphShape(d: "M5 2.5 9.5 7 5 11.5")
                                .stroke(BruutColor.grey3, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                                .frame(width: 10, height: 10)
                                .accessibilityHidden(true)
                            BruutNumber(value: Units.number(r.new), size: 17)
                            Text(r.change)
                                .font(BruutFont.text(12, .bold, dynamicType))
                                .foregroundStyle(r.new > r.old ? BruutColor.green : BruutColor.grey1)
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                        .frame(minHeight: 56)
                        .overlay(alignment: .top) {
                            if i > 0 { Rectangle().fill(BruutColor.hair).frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .bruutSurface()
            }
            if results.count < MainLift.allCases.count {
                TrnSub(text: results.isEmpty ? "No 3+ set counted this wave, so every training max stays where it was."
                       : "Lifts without a counted 3+ set keep their training max. A temporary lighter day doesn’t count.")
            }
            Button {
                Self.apply(results)
                Feel.entered()
                dismiss()
            } label: { Text("Start wave \(ProgramState.wave)") }
                .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.text))
                .accessibilityIdentifier("startWave")
        }
    }
}

/// After a break the program waits on its day and offers temporary options. The content of a
/// TrainBanner.
struct WelcomeBackCard: View {
    let daysOff: Int
    @State private var percent = 100
    var start: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = ProgramToday.sets(readiness: .green, comeback: percent).last?.weight ?? Loading.barPounds
        VStack(alignment: .leading, spacing: 12) {
            TrnSub(text: "Your place is saved. Pick a temporary load for this session.")
            TrnSegmented(options: [100, 90, 80].map { (value: $0, title: "\($0)%") }, selected: percent, id: "welcomePercent") { pick in
                Motion.perform(Motion.change, reduceMotion: reduceMotion) { percent = pick }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("welcomePercent")
            TrnSub(text: "Choose a starting point. Check the weight below before you begin.")
            HStack {
                Text("\(ProgramState.lift.rawValue) · top set")
                    .font(BruutFont.text(15, .semibold, dynamicType))
                    .foregroundStyle(BruutColor.text)
                Spacer()
                BruutNumber(value: Units.number(top), unit: Units.current.symbol, size: 17)
                    .contentTransition(.numericText(value: Double(top)))
            }
            .frame(minHeight: 52)
            .padding(.horizontal, 14)
            .bruutSurface()
            .accessibilityElement(children: .combine)
            Button { start(percent) } label: { Text("Pick up day \(ProgramState.day + 1)") }
                .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.text))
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
