import SwiftUI

/// Step 7, the payoff (R1; DESIGN.md "Onboarding", 7): the strip has grown
/// into Home's real day-one card, in Home's exact frame. Home's first
/// screen is laid out here as Home lays it out (`HomeTopRow`,
/// `HomeFirstScreen`, the card's range, the tiles' and the button's room),
/// so the card is the same view (`HomeWorkoutCard`) with the same model
/// (`HomeCardContent.dayOne`) at the same place and size as on the first
/// Home. Where Home's top row has the wordmark and the avatar, the
/// payoff has Back, with the six bars under it, all done, where every
/// step has them (`ObTop`); the greeting's line is Home's (L4), the
/// greeting at the left and the date at the right. Under the card, where
/// Home's tiles and button will be: PICKED FOR YOU with Change (opens
/// Programs), the program and its line with
/// the answers in it, day one's first lifts, then grey Home and white
/// "▶ Start Squat". After 8 PM the first workout is tomorrow: grey Train
/// now and white Go to Home. Home and Start both end onboarding.
struct OnboardingPayoff: View {
    var compact = false
    /// The strip's namespace: the card grows out of it. Nil (Reduce
    /// Motion) cross-fades.
    var grow: Namespace.ID? = nil
    let back: () -> Void
    let onStart: () -> Void
    let onHome: () -> Void

    @Environment(WorkoutSession.self) private var session
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("goal") private var goal = 0
    @AppStorage("experience") private var experience = 0
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage("userName") private var name = ""
    @State private var showsPrograms = false

    /// After 8 PM the first workout is tomorrow. Screenshots pick with
    /// -obTomorrow.
    static var tomorrow: Bool {
        if Motion.uiTesting { return UserDefaults.standard.bool(forKey: "obTomorrow") }
        return Calendar.current.component(.hour, from: .now) >= 20
    }

    private var picked: TrainingProgram? {
        guard let p = TrainingProgram.named(program), KitFit.fits(p) else { return nil }
        return p
    }

    var body: some View {
        let p = picked
        let now = HomeDemo.now
        let later = Self.tomorrow
        let day: TodayWorkout? = p == nil ? session.today : p.flatMap(Self.firstDay)
        let card = p.flatMap { selected in day.map { Self.dayOneCard(selected, day: $0, now: now) } }
            ?? Self.starterCard(p, day: day, now: now)
        let fold = HomeFold.window(floating: BottomNav.floating(workout: false), lead: Space.g1, more: false)
        let room = fold?.fit
        // What lies under the slot on Home: the nav's gap and the nav.
        let below = HomeLook.slotGap(room: room) + HomeLook.navGap + BottomNav.floating(workout: false)
        VStack(spacing: 0) {
            HomeFirstScreen(fold: fold, flexible: 1, bodyRange: HomeView.cardRange(card)) {
                HomeTopRow(greeting: HomeView.greeting(now, name: name), date: now) {
                    ObTop(step: ObBars.steps + 1, compact: compact) {
                        HStack(spacing: 0) {
                            ObBack(action: back)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.bottom, Space.g3)

                HomeWorkoutCard(content: card, live: false)
                    .modifier(ObCardGrow(space: grow))

                HomeTilePairSpace()
                    .padding(.top, HomeLook.cardGap(room: room))
                    .overlay(alignment: .top) {
                        GeometryReader { geo in
                            // From the card's foot to the screen's, less a
                            // little: Home's tiles, button and nav room.
                            dock(p, day: day, later: later, height: geo.size.height + 56 + below - 8)
                        }
                    }

                HomeSlotSpace()
                    .padding(.top, HomeLook.slotGap(room: room))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.g1)
        .sheet(isPresented: $showsPrograms) {
            NavigationStack {
                ProgramsView { showsPrograms = false }
            }
        }
    }

    // MARK: The dock

    /// Under the card, as much as fits: the program, its line, day one's
    /// first lifts and the footnote, then the buttons. On a short phone the
    /// footnote goes first, then lifts one at a time.
    private func dock(_ p: TrainingProgram?, day: TodayWorkout?, later: Bool, height: CGFloat) -> some View {
        ViewThatFits(in: .vertical) {
            dockBody(p, day: day, later: later, lifts: 3, footer: true)
            dockBody(p, day: day, later: later, lifts: 2, footer: true)
            dockBody(p, day: day, later: later, lifts: 2, footer: false)
            dockBody(p, day: day, later: later, lifts: 1, footer: false)
            dockBody(p, day: day, later: later, lifts: 0, footer: false)
        }
        .frame(height: max(0, height), alignment: .top)
    }

    private func dockBody(_ p: TrainingProgram?, day: TodayWorkout?, later: Bool, lifts: Int, footer: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text(later ? "YOUR PLAN · FIRST WORKOUT TOMORROW" : "YOUR PLAN")
                    .font(ObType.groupCaps)
                    .tracking(0.945)
                    .foregroundStyle(Color.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Button { showsPrograms = true } label: {
                    HStack(spacing: 5) {
                        Text("Change").font(ObType.change).foregroundStyle(Color.white)
                        ObIconView(icon: .chev, size: 12, tone: .plain(ObInk.grey))
                    }
                    .frame(minHeight: 28)
                    .contentShape(MinHitShape())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change program")
                .accessibilityIdentifier("obChangeProgram")
            }
            Text(p?.name ?? "My own plan")
                .font(ObType.wide(24))
                .tracking(-0.04 * 24)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text(p.map { Self.line($0, goal: goal, days: days, sets: day?.setCount) }
                 ?? "Choose exercises for your \(days) days. Edit the starter workout or browse other schedules.")
                .font(ObType.note(13.5))
                .foregroundStyle(Color.white.opacity(0.7))
                .lineSpacing(2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if let choice = ProgramChoice.forYou, ProgramChoice.needsReview(choice, experience: experience),
               let template = ProgramCatalog.plan(choice.id) {
                let count = template.days.flatMap(\.slots).reduce(0) { $0 + $1.sets }
                Button {
                    program = p == nil ? choice.name : ""
                    Feel.selection()
                } label: {
                    Text(p == nil ? "Choose 4-day upper/lower · \(count) sets a week" : "Use the shorter starter workout")
                        .font(ObType.change).foregroundStyle(Color.white)
                        .lineLimit(1).minimumScaleFactor(0.8).frame(minHeight: 40)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("obReviewVolume")
            }
            if let day, lifts > 0 {
                liftsTile(day, count: lifts)
                    .padding(.top, 12)
            }
            if let day, footer {
                Text(Self.footer(day, dumbbells: p?.needs == .dumbbells))
                    .font(ObType.listLine)
                    .foregroundStyle(ObInk.quiet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
            Spacer(minLength: 12)
            buttons(day, later: later)
        }
        .padding(.top, compact ? 14 : 20)
    }

    /// Day one's first lifts on a tile, each with its kind, its sets.
    private func liftsTile(_ day: TodayWorkout, count: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let items = Array(day.items.prefix(count))
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                liftRow(item)
                    .overlay(alignment: .top) {
                        if i > 0 { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
                    }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .padding(.vertical, 4)
        .background(Sprint.s1, in: shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    private func liftRow(_ item: TodayWorkout.Item) -> some View {
        let dumbbell = item.lift.kit.lowercased().contains("dumbbell")
        let sub = dumbbell ? (item.lift.hands == 1 ? "Dumbbell · one" : "Dumbbells · a pair") : item.lift.kit
        return HStack(spacing: 11) {
            ObIconView(icon: dumbbell ? .dumbbell : (item.lift.kit == Equipment.bodyweight.rawValue ? .workouts : .barbell), size: 20, tone: .mono)
                .frame(width: 28, height: 28)
                .background(Sprint.s2, in: .rect(cornerRadius: 8.4, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(HomeLiftName.shown(item.lift.name)).font(ObType.listName).foregroundStyle(Color.white)
                Text(sub).font(ObType.listLine).foregroundStyle(ObInk.grey)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            Text(item.scheme)
                .font(ObType.wide(14.5))
                .tracking(-0.03 * 14.5)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: 42)
        .accessibilityElement(children: .combine)
    }

    /// Today: grey Home and white "▶ Start Squat". Tomorrow: grey Train now
    /// and white Go to Home.
    private func buttons(_ day: TodayWorkout?, later: Bool) -> some View {
        HStack(spacing: 10) {
            if later {
                ObGoGrey(title: "Train now", action: onStart)
                    .frame(width: 120)
                    .accessibilityIdentifier("obTrainNow")
                ObGo("Go to Home", action: onHome)
                    .accessibilityIdentifier("obGoHome")
            } else {
                ObGoGrey(title: "Home", action: onHome)
                    .frame(width: 104)
                    .accessibilityIdentifier("obHome")
                ObGo(Self.startTitle(day), action: onStart) {
                    ObIconView(icon: .play, size: 14, tone: .plain(Sprint.onPrimary))
                }
                .accessibilityIdentifier("obStart")
            }
        }
    }

    // MARK: The card

    /// Day one's card for this program, as the first Home will show it:
    /// Home's own constructor, this week from the program's days with
    /// nothing trained yet (onboarding starts the log afresh), Home's
    /// target, and the workout's length with no measured pace yet.
    static func dayOneCard(_ p: TrainingProgram, day: TodayWorkout, now: Date) -> HomeCardContent {
        HomeCardContent.dayOne(day, minutes: TrainPace.freshEstimate(day), week: firstWeek(p, now: now))
    }

    /// This week as the first Home draws it: the program's planned days,
    /// none trained, today ringed, Home's target.
    static func firstWeek(_ p: TrainingProgram, now: Date) -> HomeWeek {
        HomeWeek.make(trained: [], plan: p.calendar(perWeek: ProgramRun.perWeek(p)), today: HomeWeek.dayIndex(now, calendar: TrainingLog.calendar),
                      target: HomeView.weekTarget(now: now))
    }

    /// The editable starter when no matching program is available.
    private static func starterCard(_ p: TrainingProgram?, day: TodayWorkout?, now: Date) -> HomeCardContent {
        let week = p.map { firstWeek($0, now: now) } ?? HomeWeek.make(
            trained: [], plan: nil, today: HomeWeek.dayIndex(now, calendar: TrainingLog.calendar),
            target: HomeView.weekTarget(now: now))
        if let day { return HomeCardContent.dayOne(day, minutes: TrainPace.freshEstimate(day), week: week) }
        return HomeCardContent(eyebrow: HomeCardWords.eyebrow(.dayOne, week: week, trainedToday: false, doneAt: nil, daysOff: nil),
                               title: "First workout", rows: [], lit: [], week: week, heroID: "todayHero")
    }

    // MARK: Words

    /// "Start Squat", as Home's button names a program day ("Pull ·
    /// deadlift" is "Start Pull"); "Start workout" for a long name.
    static func startTitle(_ day: TodayWorkout?) -> String {
        guard let name = day?.name else { return "Start workout" }
        let short = HomeName.short(name)
        guard !short.isEmpty, short.count <= 14 else { return "Start workout" }
        return "Start \(short)"
    }

    /// The program's one line with the answers in it: its first clause,
    /// what you train for, and the days it runs for the days you said.
    static func line(_ p: TrainingProgram, goal: Int, days: Int, sets: Int? = nil) -> String {
        let blurb = p.blurb
        let cut = blurb.firstIndex { $0 == "," || $0 == "." } ?? blurb.endIndex
        let first = String(blurb[..<cut])
        let why = ["getting stronger", "building muscle", "losing fat and keeping muscle", "showing up"][min(3, max(0, goal))]
        let n = OnboardingWords.runs(p, days: days)
        if let sets {
            return "First workout · \(sets) sets for \(why). \(n) days a week."
        }
        return "\(first), for \(why), \(n) days a week."
    }

    /// "Choose a manageable starting weight for each lift." when the day has none
    /// planned; otherwise where the weights come from: with nothing logged,
    /// the lightest the kit makes (the empty bar, the lightest pair).
    static func footer(_ day: TodayWorkout, dumbbells: Bool) -> String {
        let weighed = day.items.contains { $0.top > 0 }
        if dumbbells { return "Try an easy pair first. Go lighter or skip if needed." }
        return weighed ? "Try an easy set first. Go lighter or skip if needed." : "Stop early or skip any set as needed."
    }

    /// Day 1 of the program as the logger will open it.
    static func firstDay(_ p: TrainingProgram) -> TodayWorkout? {
        let readiness = ProgramToday.readiness
        let wave = TodayWorkout.Wave(week: 0, day: 0, trainingMax: MainLift.squat.trainingMax, readiness: readiness, comeback: 0,
                                     bar: Loading.barPounds)
        let inputs = ProgramEngine.Inputs.live(readiness: readiness, comeback: 0)
        let run = ProgramProgress(program: p.id, perWeek: ProgramRun.perWeek(p), started: .now)
        let day = TodayWorkout.resolve(program: p, kitFits: KitFit.fits(p), wave: wave, base: { TodayWorkout.baseLift($0) },
                                       planName: "", plan: [],
                                       days: { prog in ProgramCatalog.plan(prog.id).flatMap { ProgramEngine.day($0, run: run, inputs: inputs) } })
        return day.isProgramDay ? day : nil
    }
}
