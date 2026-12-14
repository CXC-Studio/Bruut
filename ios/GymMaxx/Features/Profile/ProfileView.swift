import SwiftUI

/// The profile is presented over the tabs and owns its close button.
struct ProfileView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage("goal") private var focus = 0
    @AppStorage("experience") private var experience = 0
    @AppStorage("hideStrengthLevels") private var hideLevels = false
    @AppStorage("userName") private var name = ""
    @AppStorage("restMain") private var rest = 150
    @AppStorage(LiftGoal.key) private var savedLift = Data()
    @AppStorage(BodyKeys.maxGoal) private var goal = 0
    @AppStorage(BodyKeys.scoreGoal) private var score = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var accessChoice = ""
    @AppStorage(Units.key) private var units = WeightUnit.lb.rawValue
    @State private var icons = AppIconStore.shared
    @State private var steps = StepsStore.shared
    @State private var editing = false
    @State private var pinned = false
    @State private var scrolled = false
    @State private var openingAdjustment: CGFloat?
    private var halfAdjustment: CGFloat { (openingAdjustment ?? 0) / 2 }
    let close: () -> Void

    var body: some View {
        let now = HomeDemo.now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let history = TrainingCalendar(visits: logs.map(\.date), now: now, calendar: TrainingLog.calendar)
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ProfileHeader(name: name, since: logs.map(\.date).min(), workouts: logs.count,
                                  records: PlateWall.current(now: now).filter { $0.date <= now }.count) {
                        editing = true
                    }
                    .padding(.bottom, halfAdjustment)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY <= 0 } action: { pinned = $0 }
                    goals
                    training(history)
                    ProfileLessonTiles(streak: history.streak).padding(.top, 8)
                    ProfilePanel(title: "Your plan") {
                        Text(Store.shared.isPro ? "Plus" : "Free").font(ProfileStyle.heading)
                        Text("Your workouts and routines stay on this phone.").font(.caption).foregroundStyle(Sprint.muted)
                            .padding(.vertical, 8)
                        QuickLogLink()
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .background(Sprint.s2, in: .rect(cornerRadius: 14))
                        if connected {
                            NavigationLink { SettingsView(section: .subscriptions) } label: {
                                Text("Manage subscriptions").font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Sprint.s2, in: .rect(cornerRadius: 14))
                            }.buttonStyle(.plain).padding(.top, 8)
                        }
                    }
                    app
                    account
                    EraseProfileData().padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16 + halfAdjustment)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            // The list runs on under the home indicator (build 17 clipped it at
            // the safe area, a hard black band that cut the last row's letters).
            .overlayPreferenceValue(HomeLineBounds.self) { anchors in
                GeometryReader { proxy in
                    let origin = proxy.frame(in: .global).origin
                    let lines = openingAdjustment == nil
                        ? anchors.map { proxy[$0].offsetBy(dx: origin.x, dy: origin.y) } : []
                    Color.clear.task(id: lines) {
                        guard !lines.isEmpty, !scrolled, openingAdjustment == nil else { return }
                        try? await Task.sleep(for: .milliseconds(450))
                        // The home indicator's top, or the screen's bottom without one.
                        guard !Task.isCancelled, !scrolled, openingAdjustment == nil,
                              let edge = NavEdge.current(nav: false) else { return }
                        // Split the adjustment across both identity gaps and keep each ≥12.
                        openingAdjustment = HomeGlance.adjustment(lines: lines, top: edge.top,
                            indicator: nil, bottom: edge.bottom, gap: 16)
                    }
                }.allowsHitTesting(false)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 0 } action: { _, value in scrolled = value }
        }
        .foregroundStyle(.white)
        .background(ProfileStyle.page.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $editing) { EditProfileSheet() }
    }

    private var header: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "xmark").font(.subheadline.bold())
                    .frame(width: 44, height: 44).background(Sprint.s2, in: .circle)
                    .overlay { Circle().strokeBorder(ProfileStyle.edge) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Profile")
            .accessibilityIdentifier("profileClose")
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 60)
        .overlay { if pinned { Text("Profile").font(.headline).accessibilityAddTraits(.isHeader) } }
        .overlay(alignment: .bottom) { if scrolled { Divider() } }
    }

    private var connected: Bool {
        _ = accessChoice
        return ExternalAccess.featuresOn
    }

    private var goals: some View {
        let lift = connected ? LiftGoal.read(savedLift) : nil
        return ProfilePanel(title: lift.map { "Your goal · set " + Day.header($0.date) } ?? "Your goal", raised: true) {
            if let lift {
                ProfileLiftGoal(goal: lift)
            } else if goal > 0 {
                let estimate = MaxTileModel.current(now: HomeDemo.now).first { $0.lift == .bench }
                Text("Bench \(Units.text(goal))").font(ProfileStyle.identity)
                if let estimate, let value = estimate.value {
                    Text("\(Units.text(value)) estimated max · \(estimate.line)")
                        .font(.subheadline).foregroundStyle(Sprint.muted)
                    ProgressView(value: min(1, max(0, Double(value) / Double(goal))))
                        .tint(value >= goal ? ProfileStyle.gold : Sprint.currentPosition)
                        .padding(.vertical, 16)
                        .accessibilityLabel("Bench goal")
                }
            } else {
                Text("What are you after?").font(ProfileStyle.heading)
                Text("Set an optional strength goal or change your weekly targets.")
                    .font(.subheadline).foregroundStyle(Sprint.muted)
                    .padding(.vertical, 4)
            }
            if lift == nil {
                link(goal > 0 ? "Change goal" : "Lift a weight", "dumbbell", "Bench press · estimated max", "profileMax") { MaxCalc(lift: "Bench") }
            }
            if connected {
                link("Stronger all round", "chart.line.uptrend.xyaxis", score.isEmpty ? "Your three main lifts together" : score, "profileScore") {
                    ScoreCalc().task { await BodyNumbers.shared.refresh() }
                }
            }
            link("Weekly goals", "flag", "\(min(6, max(2, days))) workouts · Steps \(ProfileGoalsPage.stepsText(steps.goal.goal))", "profileGoals", false) {
                ProfileGoalsPage()
            }
        }
    }

    private func training(_ history: TrainingCalendar) -> some View {
        ProfilePanel(title: "What Bruut knows") {
            ProfileWeeks(snapshot: history)
            if let selected = TrainingProgram.named(program), KitFit.fits(selected) {
                Divider().padding(.vertical, 16)
                ProfileProgram(program: selected)
            }
            Divider().padding(.vertical, 12)
            let focuses = OnboardingFlow.goals.map { $0.0 }
            let experienceBands = ["Under a year", "1 to 3 years", "3 years or more"]
            link("Focus", "scope", focuses.indices.contains(focus) ? focuses[focus] : "Choose a focus", "profileFocus") {
                ProfilePreference(title: "Focus", options: focuses, choice: $focus)
            }
            link("Experience", "clock", experienceBands.indices.contains(experience) ? experienceBands[experience] : "Choose experience", "profileExperience") {
                ProfilePreference(title: "Experience", options: experienceBands, choice: $experience)
            }
            link("Equipment", "circle.circle", "\(Plates.text(Loading.bar)) \(Units.current.symbol) bar · \(Loading.plates.count) plate sizes", "equipmentSettings") {
                EquipmentSettingsView()
            }
            if connected {
                link("Body weight", "scalemass", "Weigh-ins and measurements", "profileBody") { BodyPage() }
            }
            link("Your numbers", "function", "Energy, protein and strength calculators", "yourNumbers", false) { YourNumbersView() }
        }
    }

    private var app: some View {
        ProfilePanel(title: "Settings") {
            link("Workout", "timer", "Rest \(Duration.seconds(rest).formatted(.time(pattern: .minuteSecond))) · sounds and haptics", "openSettings") { SettingsView() }
            if connected {
                link("Notifications", "bell", "\(NotificationKind.allCases.filter(\.isOn).count) on", "profileNotifications") { NotificationSettingsView() }
            }
            link("Units", "ruler", WeightUnit(rawValue: units)?.symbol ?? Units.current.symbol, "profileUnits") { SettingsView(section: .units) }
            link("Coach voice", "waveform", voice, "coachVoice") { CoachVoiceView() }
            link("Badges", "medal", "Training and steps", "profileBadges") { BadgesView() }
            Toggle("Strength levels", isOn: Binding(get: { !hideLevels }, set: { hideLevels = !$0 }))
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 62)
                .tint(Sprint.green)
                .accessibilityIdentifier("profileStrengthLevels")
            Divider()
            link("App icon", "square.grid.2x2", icons.current.title, "profileAppIcon", false) { AppIconPicker() }
        }
    }

    private var account: some View {
        ProfilePanel(title: "Your data and help") {
            link("Apple Health", "heart", "Health and water connections", "profileAppleHealth") { SettingsView(section: .access) }
            link("Your data", "square.and.arrow.up", "Export and manage records", "profileYourData") { SettingsView(section: .data) }
            link("Privacy policy", "info.circle", "How Bruut uses your data", "profileAbout", false) { PrivacyPolicyView() }
        }
    }

    private func link<D: View>(_ title: String, _ icon: String, _ detail: String, _ id: String, _ divider: Bool = true,
                               @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            ProfileRow(icon: icon, title: title, detail: detail, divider: divider)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

private struct ProfileLiftGoal: View {
    let goal: LiftGoal
    var body: some View {
        let now = HomeDemo.now
        let sets = PlateWall.currentSets(now: now).filter { $0.lift.lowercased() == goal.name.lowercased() && $0.dropOf == nil }
        let current = StrengthTrend.best(sets, through: now)?.e1rm
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(ProgressInk.name(goal.name)) \(Units.text(goal.target))").font(ProfileStyle.title)
                Spacer()
                ProgressFigure(lift: goal.name)
            }
            if let current {
                let reached = current >= goal.target
                let detail = reached ? "Goal reached" : "\(Units.gap(goal.target, current)) \(Units.current.symbol) to go"
                Text("\(Units.text(current)) estimated max · \(detail)").font(.subheadline)
                ProgressView(value: goal.fraction(current))
                    .tint(reached ? ProfileStyle.gold : Sprint.currentPosition)
                    .accessibilityLabel("Estimated max progress")
                HStack(alignment: .top) {
                    stop("Start", goal.start)
                    Spacer()
                    stop("Now", current)
                    if !reached, goal.next(current) < goal.target {
                        Spacer()
                        stop("Next", goal.next(current))
                    }
                    Spacer()
                    stop("Goal", goal.target)
                }
            } else {
                Text("Log a qualifying set to see your progress.").font(.subheadline)
            }
            NavigationLink(value: Route.lift(goal.name)) {
                Text("View lift and goal")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Sprint.s2, in: .rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profileLiftGoal")
        }.padding(.bottom, 8)
    }

    private func stop(_ label: String, _ pounds: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Units.number(pounds)).font(ProfileStyle.metric)
            Text(label).font(.caption).foregroundStyle(Sprint.muted)
        }.accessibilityElement(children: .combine)
    }
}

private struct ProfilePreference: View {
    let title: String
    let options: [String]
    @Binding var choice: Int
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        ScrollView {
            ProfilePanel(title: title) {
                ForEach(options.indices, id: \.self) { index in
                    Button {
                        guard !session.isActive else { return }
                        choice = index
                    } label: {
                        HStack {
                            Text(options[index]).font(.subheadline.weight(.semibold))
                            Spacer()
                            if choice == index { Image(systemName: "checkmark") }
                        }.frame(minHeight: 56).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(choice == index ? .isSelected : [])
                    .disabled(session.isActive)
                    Divider()
                }
                Text(session.isActive ? "Finish your workout before changing this." : "Used for program suggestions. Your current program and saved workouts stay in place.")
                    .font(.footnote).foregroundStyle(Sprint.muted).padding(.top, 12)
            }.padding(16)
        }
        .background(ProfileStyle.page.ignoresSafeArea())
        .navigationTitle(title)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ProfileProgram: View {
    let program: TrainingProgram
    var body: some View {
        let run = ProgramRun.run(for: program)
        let cursor = ProgramCatalog.plan(program.id).flatMap { ProgramEngine.slots($0, run: run)?.cursor }
        NavigationLink { ProgramDetailView(program: program) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(program.name).font(ProfileStyle.heading).profileLine()
                    Spacer()
                    if let cursor { Text(cursor.weekText).font(.subheadline.bold()) }
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Sprint.faint)
                }
                Text("About \(program.minutes) min · change it on Train").font(.caption).foregroundStyle(Sprint.muted).profileLine()
                if let cursor {
                    let start = max(0, cursor.week - 19)
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(0..<min(20, cursor.weeks ?? 20), id: \.self) { n in
                            let week = start + n
                            RoundedRectangle(cornerRadius: 4)
                                .fill(week < cursor.week ? Sprint.green : week == cursor.week ? Color.white : Color.clear)
                                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(ProfileStyle.edge) }
                                .frame(height: week == cursor.week ? 46 : 24)
                        }
                    }.accessibilityHidden(true)
                    HStack {
                        Text("WEEK \(start + 1)")
                        Spacer()
                        Text(program.cycle.uppercased())
                    }.font(.caption2.bold()).foregroundStyle(Sprint.muted).profileLine()
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct ProfileWeeks: View {
    let snapshot: TrainingCalendar
    var body: some View {
        let weeks = snapshot.profileWeeks
        let past = weeks.dropLast()
        let average = Int((Double(past.reduce(0) { $0 + $1.sessions }) / Double(max(1, past.count))).rounded())
        HStack {
            Text(past.isEmpty ? "\(TrainingLog.target) a week" : "About \(average) a week").font(ProfileStyle.heading)
            Spacer()
            Text(past.isEmpty ? "Your target" : "Completed weeks shown").font(.caption).foregroundStyle(Sprint.muted)
        }.profileLine().padding(.bottom, 12)
        Grid(horizontalSpacing: 5, verticalSpacing: 6) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(0..<7, id: \.self) { day in
                    Text(["M","T","W","T","F","S","S"][day]).font(.caption2.bold()).foregroundStyle(Sprint.muted).profileLine()
                }
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
            }.accessibilityHidden(true)
            ForEach(weeks) { week in
                GridRow {
                    Text(week.start == snapshot.week ? "THIS WEEK" : week.start.formatted(.dateTime.month(.abbreviated).day()).uppercased())
                        .font(.caption2.bold()).profileLine().gridColumnAlignment(.leading)
                    ForEach(week.dates, id: \.self) { day in
                        let trained = snapshot.days.contains(day)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(trained ? Sprint.green : Sprint.s3.opacity(day > snapshot.today ? 0.45 : 0.85))
                            .frame(maxWidth: 26, minHeight: 23, maxHeight: 23)
                            .overlay {
                                if day == snapshot.today { RoundedRectangle(cornerRadius: 6).strokeBorder(.white, lineWidth: 2) }
                            }
                            .accessibilityLabel("\(Day.header(day)), \(trained ? "trained" : day > snapshot.today ? "upcoming" : "no workout")")
                    }
                    Text("\(week.sessions)").font(ProfileStyle.metric).profileLine().frame(minWidth: 28)
                        .accessibilityLabel("\(week.sessions) training days")
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

struct ProfileGoalsPage: View {
    @AppStorage("daysPerWeek") private var days = 4
    @State private var steps = StepsStore.shared
    @State private var water = WaterStore.shared
    @State private var sheet: Sheet?

    private enum Sheet: String, Identifiable {
        case steps, water
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Goals")
                    .padding(.bottom, Space.g4)
                VStack(spacing: 0) {
                    HStack(spacing: Space.g3) {
                        GlyphTile(systemName: "dumbbell.fill", size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Workouts a week")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                            Text("Your target for a typical week.")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Sprint.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: Space.g2)
                        Stepper(value: Binding(get: { min(6, max(2, days)) }, set: { days = $0; Feel.selection() }), in: 2...6) {
                            Text("\(min(6, max(2, days)))").wide(.row).foregroundStyle(Color.white)
                        }
                        .fixedSize()
                        .accessibilityLabel("Workouts a week")
                        .accessibilityValue("\(min(6, max(2, days)))")
                        .accessibilityIdentifier("goalDays")
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 58)
                    .overlay(alignment: .bottom) { TileRule().padding(.leading, 54) }
                    Button { sheet = .steps } label: {
                        AheadSettingsRow(icon: "figure.walk", title: "Steps a day", value: Self.stepsText(steps.goal.goal))
                    }
                    .pressFeel()
                    .accessibilityIdentifier("goalSteps")
                    if ExternalAccess.featuresOn {
                        Button { sheet = .water } label: {
                            AheadSettingsRow(icon: "drop.fill", title: "Water a day", value: water.goalText, divider: false)
                        }
                        .pressFeel()
                        .accessibilityIdentifier("goalWater")
                    }
                }
                .aheadTile(radius: 22)
                Text("One training day keeps your weekly streak. Changing the target leaves your current program in place.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.g3)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .sheet(item: $sheet) { s in
            switch s {
            case .steps: StepGoalSheet()
            case .water: WaterSettingsSheet()
            }
        }
        .accessibilityIdentifier("goalsPage")
    }

    /// "10K", "7.5K", "Paused".
    static func stepsText(_ goal: Int) -> String {
        guard goal > 0 else { return "Paused" }
        guard goal >= 1_000, goal % 100 == 0 else { return goal.formatted() }
        let k = Double(goal) / 1_000
        return k == k.rounded() ? "\(Int(k))K" : "\(k.formatted(.number.precision(.fractionLength(1))))K"
    }
}

/// Zoom ids for the screens Progress opens from its own cards.
enum ProfileZoom {
    static let plateWall = "zoom.plateWall"
    static let yearInIron = "zoom.yearInIron"
}
