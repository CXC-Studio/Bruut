import SwiftUI

/// Confirm the plan and units before showing the exact opening set.
/// After 8 PM the first workout is tomorrow. Start still trains now.
struct OnboardingPayoff: View {
    var compact = false
    /// The strip's namespace: the card grows out of it. Nil (Reduce
    /// Motion) cross-fades.
    var grow: Namespace.ID? = nil
    let back: () -> Void
    let onStart: () -> Void
    let onHome: () -> Void

    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("goal") private var goal = 0
    @AppStorage("experience") private var experience = 0
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @State private var showsPrograms = false
    @State private var showsUnits = false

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
        let later = Self.tomorrow
        let day: TodayWorkout? = p == nil ? session.today : p.flatMap(Self.firstDay)
        let m = compact ? BruutMetrics.compact : BruutMetrics.phone
        VStack(alignment: .leading, spacing: 0) {
            ObTop(step: ObBars.steps + 1, compact: compact, bars: false) {
                HStack(spacing: 0) {
                    ObBack(action: back)
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, Space.g1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Workout setup")
                        .font(BruutFont.wide(compact ? 25 : 30, type))
                        .foregroundStyle(BruutColor.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, compact ? 12 : 16)
                    programRow(p, later: later)
                        .padding(.top, compact ? 8 : 14)
                    unitsRow
                    if let day {
                        openingWorkout(day)
                            .modifier(ObCardGrow(space: grow))
                            .padding(.top, compact ? 12 : 16)
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    // Clear before its foot, so the tops of a line that starts
                    // there don't show as marks over START.
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0), location: 0.6)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                }
            }
            VStack(spacing: 8) {
                Button(action: onStart) {
                    BruutPlayLabel("Start workout")
                }
                .buttonStyle(BruutPrimaryStyle())
                .accessibilityLabel("Start workout")
                .accessibilityValue(day?.name ?? "")
                .accessibilityIdentifier("obStart")
                Button("Go to Home", action: onHome)
                    .buttonStyle(BruutTertiaryStyle(chevron: false))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obHome")
            }
            .padding(.top, 6)
            // Where Continue stood over its own quiet line.
            .padding(.bottom, compact ? 14 : 8)
        }
        .padding(.horizontal, m.gutter)
        .navigationDestination(isPresented: $showsPrograms) {
            ProgramsView { showsPrograms = false }
        }
        .navigationDestination(isPresented: $showsUnits) { PrfUnitsPage() }
    }

    private func openingWorkout(_ day: TodayWorkout) -> some View {
        let name = HomeName.short(day.name)
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            layout {
                Text(name.isEmpty ? day.name : name)
                    .font(BruutFont.wide(compact ? 21 : 25, type))
                    .foregroundStyle(BruutColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("obCard")
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                Text(HomeLineupWords.planMeta(lifts: day.items.count, minutes: TrainPace.freshEstimate(day)))
                    .font(BruutFont.text(14, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let item = day.items.first, let first = item.sets.first {
                let uniform = !first.allOut && item.sets.allSatisfy { $0 == first }
                HomeWorkingSetRow(set: HomeWorkingSet(lift: item.lift, weight: first.weight,
                                                       reps: first.reps, ordinal: 1, count: item.sets.count,
                                                       uniformPlan: uniform, allOut: first.allOut))
            }
        }
        .padding(compact ? 16 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutHero()
    }

    /// "You're set, Sam."
    static func title(name: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "You\u{2019}re set." : "You\u{2019}re set, \(n)."
    }

    /// The title on one line, or a name of more than eight letters on its
    /// own second line, so it stays the question's size.
    static func titleLines(name: String) -> [String] {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.count > 8 ? ["You\u{2019}re set,", "\(n)."] : [title(name: name)]
    }

    /// Day one as Home's card F: its lineup with the weights, the first
    /// lift ringed, and no button of its own (START is under it).
    static func cardF(_ day: TodayWorkout) -> HomeCardModel {
        var m = HomeCardModel(eyebrow: "Today · Workout 1", title: HomeName.short(day.name).isEmpty ? day.name : HomeName.short(day.name),
                              titleID: "obCard")
        m.lineup = HomeLineupBuild.plan(day, ringFirst: true)
        m.focus = m.lineup.isEmpty ? nil : 0
        m.homeMeta = HomeLineupWords.planMeta(lifts: day.items.count, minutes: TrainPace.freshEstimate(day))
        return m
    }

    /// "6-Day Push Pull Legs" / "Build muscle · 6 days a week · Change".
    private func programRow(_ p: TrainingProgram?, later: Bool) -> some View {
        let why = ["Get stronger", "Build muscle", "Lose fat, keep muscle", "Just show up"][min(3, max(0, goal))]
        let n = p.map { OnboardingWords.runs($0, days: days) } ?? days
        let sub = later ? "First workout tomorrow · \(n) days a week" : "\(why) · \(n) days a week"
        return row(title: p?.name ?? "My own plan", sub: sub, value: "Change", id: "obChangeProgram") {
            showsPrograms = true
        }
    }

    private var unitsRow: some View {
        let kg = unitRaw == WeightUnit.kg.rawValue
        return row(title: "Units", sub: kg ? "Kilograms and centimeters" : "Pounds and inches",
                   value: kg ? "kg, cm" : "lb, in", id: "obUnits") {
            showsUnits = true
        }
    }

    /// A 52 pt row on the page with a hairline under it.
    private func row(title: String, sub: String, value: String, id: String, action: @escaping () -> Void) -> some View {
        let large = type.isAccessibilitySize
        return Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(BruutFont.text(16, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                    // At the accessibility sizes the value goes under the
                    // words: beside them it left no room for either.
                    if large { words(value) }
                }
                .lineLimit(large ? nil : 2)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                if !large { words(value).lineLimit(1).fixedSize() }
                BruutEndChevron()
            }
            .frame(minHeight: 52)
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier(id)
    }

    /// A row's value on the right ("Change", "lb, in").
    private func words(_ value: String) -> some View {
        Text(value)
            .font(BruutFont.text(15, .medium, type))
            .foregroundStyle(BruutColor.grey1)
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
        return weighed ? "Try an easy set first. Go lighter or skip if needed." : "Skip any set you like."
    }

    /// Day 1 of the program as the logger will open it.
    static func firstDay(_ p: TrainingProgram) -> TodayWorkout? {
        let readiness = ProgramToday.readiness
        let wave = TodayWorkout.Wave(week: 0, day: 0, trainingMax: MainLift.squat.trainingMax, readiness: readiness, comeback: 0,
                                     bar: Loading.barPounds)
        let inputs = ProgramEngine.Inputs.live(readiness: readiness, comeback: 0)
        let run = ProgramRun.run(for: p)
        let day = TodayWorkout.resolve(program: p, kitFits: KitFit.fits(p), wave: wave, base: { TodayWorkout.baseLift($0) },
                                       planName: "", plan: [],
                                       days: { prog in ProgramCatalog.plan(prog.id).flatMap { ProgramEngine.day($0, run: run, inputs: inputs) } })
        return day.isProgramDay ? day : nil
    }
}
