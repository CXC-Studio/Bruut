import SwiftUI

/// First open to first Home in seven screens, R1 · "The question leads"
/// (design/bruut-ahead/DESIGN.md, "Onboarding"; onboarding.html): name,
/// goal, experience, days, kit, Apple Health, then the payoff. Home's red
/// wash bleeds down from the top of every step. Under the controls sits a
/// slim strip of Home's own card (`HomeCardStrip`, fed by
/// `OnboardingStrip`) that fills in with each answer; the full question and
/// roomy answer tiles own the rest of the screen, and the one button sits
/// at the foot. At the payoff the strip grows into the real day-one card in
/// Home's exact frame. The legacy Pro sheet is disabled outside the
/// staged Debug walk. Answers remain on the phone.
///
/// Equipment details, weight units and step and water goals are separate
/// settings. The payoff offers a compatible program or editable workout.
struct OnboardingFlow: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(KitFit.pullUpKey) private var pullUpBar = false
    /// true when they tapped Start on the payoff.
    let done: (_ startNow: Bool) -> Void

    enum Step: Int, CaseIterable {
        case name = 1, goal, experience, days, kit, health, payoff
    }

    /// Onboarding's own answer to "Where do you lift?" (0 gym, 1 home gym,
    /// 2 dumbbells only, 3 bands and bodyweight), so the step shows it
    /// again. What the app reads is `gymKind` and `homeKit`.
    static let placeKey = "kitPlace"

    /// Screenshots (-uiTesting): `-obStep 4` opens on that step with its
    /// answer picked.
    private static var stagedStep: Step? {
        guard Motion.uiTesting else { return nil }
        return Step(rawValue: UserDefaults.standard.integer(forKey: "obStep"))
    }

    /// Screenshots: a staged step has every answer picked, or none with
    /// `-obUnanswered YES` (Continue grey and inert).
    private static var stagedAnswered: Set<Step> {
        guard stagedStep != nil else { return [] }
        return UserDefaults.standard.bool(forKey: "obUnanswered") ? [] : Set(Step.allCases)
    }

    @State private var step: Step = OnboardingFlow.stagedStep ?? .name
    @State private var forward = true
    @State private var answered: Set<Step> = OnboardingFlow.stagedAnswered
    @State private var connecting = false
    @AppStorage("userName") private var name = ""
    @AppStorage("goal") private var goal = 0
    /// Unanswered reads as a beginner (`ProgramChoice`).
    @AppStorage("experience") private var experience = 0
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage(HomeKit.gymKey) private var gym = 0
    @AppStorage(HomeKit.key) private var homeKit = ""
    @AppStorage(OnboardingFlow.placeKey) private var place = 0
    @AppStorage(Loading.dumbbellRackKey) private var rackText = ""
    /// The kilogram rack, for a phone on kilograms (the region's unit).
    @AppStorage(Loading.dumbbellRackKgKey) private var rackKgText = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var access = HealthAccess.shared
    @FocusState private var nameFocused: Bool
    /// The strip and the payoff's card share it: the strip grows into the card.
    @Namespace private var cardSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let compact = ObLayout.compact
        ZStack(alignment: .top) {
            if step == .payoff {
                OnboardingPayoff(compact: compact, grow: reduceMotion ? nil : cardSpace,
                                 back: { go(.health) },
                                 onStart: { finish(start: true) }, onHome: { finish(start: false) })
                    .transition(.opacity)
            } else {
                questionPage(compact)
                    .transition(.opacity)
            }
        }
        .sprintAnimation(Motion.glide, value: step)
        .dayWash(rest: false)
        .bruutBackground()
        .task {
            stageRack()
            await stageKeyboard()
        }
    }

    /// Screenshots (-uiTesting): `-obRack dial-52` saves that rack first.
    private func stageRack() {
        guard Motion.uiTesting, let id = UserDefaults.standard.string(forKey: "obRack"),
              let preset = DumbbellRack.presets.first(where: { $0.id == id }) else { return }
        Loading.storeDumbbellRack(DumbbellRack(preset: preset))
        rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
    }

    /// Screenshots (-uiTesting): `-obKeyboard YES` puts the name field's
    /// keyboard up, as a real first open does.
    private func stageKeyboard() async {
        guard Motion.uiTesting, UserDefaults.standard.bool(forKey: "obKeyboard"), step == .name else { return }
        try? await Task.sleep(for: .milliseconds(600))
        nameFocused = true
    }

    // MARK: Moving

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        nameFocused = false
        if next != step { Feel.selection() }
        // The payoff shows the program the answers pick; Change on it
        // picks another.
        if next == .payoff {
            program = ProgramChoice.onboardingDefault?.name ?? ""
            session.refreshStarter()
        }
        step = next
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) { go(next) }
    }

    private func back() {
        if let previous = Step(rawValue: step.rawValue - 1) { go(previous) }
    }

    /// An answer: one tick, the value, and the step counts as answered
    /// (its Continue comes on).
    private func pick(_ s: Step, _ set: () -> Void) {
        Feel.selection()
        set()
        answered.insert(s)
    }

    private func isOn(_ s: Step, _ match: Bool) -> Bool { answered.contains(s) && match }

    /// An answer the strip shows: given, and on a step up to this one.
    private func seen(_ s: Step) -> Bool { answered.contains(s) && s.rawValue <= step.rawValue }

    // MARK: The strip

    /// The strip from the answers so far (`OnboardingStrip`). From Days on
    /// it lights the week the program those answers pick would train; from
    /// Kit on it is the real day-one card, from the same constructor as the
    /// payoff's and the first Home's.
    private var strip: OnboardingStrip {
        let now = HomeDemo.now
        var a = OnboardingStrip.Answers(name: name)
        if seen(.goal) { a.goal = goal }
        if seen(.experience) { a.experience = experience }
        if seen(.days) {
            a.days = days
            a.plan = ProgramChoice.onboardingDefault?.calendar(perWeek: days)
        }
        if seen(.kit), let p = ProgramChoice.onboardingDefault {
            if let day = OnboardingPayoff.firstDay(p) { a.dayOne = OnboardingPayoff.dayOneCard(p, day: day, now: now) }
        }
        a.onHealth = step == .health
        return OnboardingStrip.make(a, now: now, today: HomeWeek.dayIndex(now, calendar: TrainingLog.calendar))
    }

    // MARK: The page

    /// Steps 1 to 6: the top row with the controls and the bars under it,
    /// the strip, the step's question and answers, the button at the foot.
    /// The header and the strip stay put between steps; the question and
    /// answers slide (cross-fade under Reduce Motion).
    private func questionPage(_ compact: Bool) -> some View {
        let s = strip
        return VStack(spacing: 0) {
            header(compact)
                .padding(.top, Space.g1)
            HomeCardStrip(content: s.card, greeting: s.greeting, compact: compact)
                .modifier(ObCardGrow(space: reduceMotion ? nil : cardSpace))
                .sprintAnimation(Motion.settle, value: s)
                .padding(.top, ObTopLayout.stripGap(compact: compact))
            ZStack(alignment: .top) {
                ScrollView {
                    stepBody(compact)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Scrolled to the end, the last row clears the fade.
                        .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // What runs on under Continue (the Kit step's stations on
                // an iPhone SE) fades out at the foot instead of being cut
                // mid-pill, so it reads as more to scroll to.
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 28)
                    }
                }
                .id(step)
                .transition(bodyTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            foot
                .padding(.top, 6)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, compact ? 14 : 8)
    }

    private var bodyTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    /// The top (O3, `ObTop`): on Name, BRUUT where Back will be and Skip;
    /// after it Back, and Not now on Apple Health. The six bars run full
    /// width under the row and never move.
    private func header(_ compact: Bool) -> some View {
        ObTop(step: step.rawValue, compact: compact) {
            HStack(spacing: 0) {
                if step == .name {
                    HomeWordmark()
                    Spacer(minLength: Space.g3)
                    ObWashPill(title: "Skip") {
                        name = ""
                        go(.goal)
                    }
                } else {
                    ObBack(action: back)
                    Spacer(minLength: Space.g3)
                    if step == .health {
                        ObWashPill(title: "Not now") { go(.payoff) }
                    }
                }
            }
        }
    }

    /// The question: Unbounded 30 in two lines, white (24 on an iPhone SE).
    private func ask(_ lines: [String], compact: Bool) -> some View {
        ObQuestion(lines: lines.map { ($0, "") }, tone: .plain(.white), size: compact ? 24 : ObType.question)
            .padding(.top, compact ? 16 : 22)
    }

    /// The line under the question: Inter 15, white 66%.
    private func lead(_ text: String, compact: Bool) -> some View {
        Text(text)
            .font(ObType.lead(compact ? 13.5 : 15))
            .foregroundStyle(Color.white.opacity(0.66))
            .lineSpacing(compact ? 2.5 : 2.8)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
    }

    private func tileHeight(_ compact: Bool) -> CGFloat { compact ? 54 : 66 }
    private func tileGap(_ compact: Bool) -> CGFloat { compact ? 6 : 8 }
    private func answersTop(_ compact: Bool) -> CGFloat { compact ? 12 : 20 }

    @ViewBuilder private func stepBody(_ compact: Bool) -> some View {
        switch step {
        case .name: nameStep(compact)
        case .goal: goalStep(compact)
        case .experience: experienceStep(compact)
        case .days: daysStep(compact)
        case .kit: kitStep(compact)
        case .health: healthStep(compact)
        case .payoff: EmptyView()
        }
    }

    /// The step's one button: Continue, grey and inert until there's an
    /// answer (a name on step 1); Connect Apple Health on step 6.
    @ViewBuilder private var foot: some View {
        switch step {
        case .name:
            ObGo("Continue", enabled: !trimmedName.isEmpty, action: advance)
                .accessibilityIdentifier("obContinue")
        case .health:
            VStack(spacing: 10) {
                Text(access.healthAvailable
                     ? "Choose what to allow in Apple Health. Existing permissions may apply."
                     : "Apple Health is unavailable. Choose Not now to continue.")
                    .font(ObType.listLine)
                    .foregroundStyle(Color.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                ObGo("Connect steps", enabled: access.healthAvailable && !connecting, action: connect) {
                    ObIconView(icon: .heart, size: 20, tone: .heart)
                }
                .accessibilityIdentifier("obConnectHealth")
            }
        default:
            ObGo("Continue", enabled: answered.contains(step), action: advance)
                .accessibilityIdentifier("obContinue")
        }
    }

    // MARK: 1. Name

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private func nameStep(_ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ask(["What should we", "call you?"], compact: compact)
            nameField
                .padding(.top, 14)
            HStack(alignment: .top, spacing: 9) {
                ObIconView(icon: .lock, size: 16, tone: .plain(.white))
                    .frame(width: 16, height: 16)
                Text("Optional. Your name can appear on cards and routine links you share.")
                    .font(ObType.note(13))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 12)
            .padding(.leading, 2)
        }
    }

    private var nameField: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 8) {
            TextField("", text: $name)
                .font(ObType.wide(28))
                .tracking(-0.04 * 28)
                .foregroundStyle(Color.white)
                .tint(Color.white)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($nameFocused)
                .onSubmit { if !trimmedName.isEmpty { advance() } }
                .accessibilityLabel("First name")
                .accessibilityIdentifier("obName")
            Text("First name")
                .font(ObType.hint)
                .foregroundStyle(Color.white.opacity(0.55))
                .accessibilityHidden(true)
        }
        .padding(.leading, 20)
        .padding(.trailing, 18)
        .frame(height: 64)
        .background(Color.black.opacity(0.3), in: shape)
        .overlay { shape.strokeBorder(Color.white, lineWidth: 2) }
        .onAppear { if !Motion.uiTesting { nameFocused = true } }
    }

    // MARK: 2. Goal

    /// The four goals, for the step and for Programs' "Picked for you".
    static let goals: [(String, String)] = [("Get stronger", "Heavier lifts on the big ones"), ("Build muscle", "Train for muscle growth"),
                                            ("Lose fat, keep muscle", "Keep strength training in your week"), ("Just show up", "A plan that fits a busy week")]

    private func goalStep(_ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ask(["What are you", "training for?"], compact: compact)
            lead("This helps suggest a program. You can change it.", compact: compact)
            VStack(spacing: tileGap(compact)) {
                ForEach(Array(Self.goals.enumerated()), id: \.offset) { i, g in
                    ObTile(title: g.0, detail: g.1, on: isOn(.goal, goal == i), height: tileHeight(compact)) {
                        pick(.goal) { goal = i }
                    }
                    .accessibilityIdentifier("goal-\(i)")
                }
            }
            .padding(.top, answersTop(compact))
        }
    }

    // MARK: 3. Experience

    private static let levels: [(String, String)] = [("Under a year", "Start light, build up"),
                                                     ("1 to 3 years", "Progress at your pace"),
                                                     ("3 years or more", "Review your training plan")]

    private func experienceStep(_ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ask(["How long have you", "been lifting?"], compact: compact)
            lead("Start with a manageable weight. You can repeat it or go lighter.", compact: compact)
            VStack(spacing: tileGap(compact)) {
                ForEach(Array(Self.levels.enumerated()), id: \.offset) { i, l in
                    ObTile(title: l.0, detail: l.1, on: isOn(.experience, experience == i), height: tileHeight(compact)) {
                        pick(.experience) { experience = i }
                    }
                    .accessibilityIdentifier("exp-\(i)")
                }
            }
            .padding(.top, answersTop(compact))
        }
    }

    // MARK: 4. Days

    private func daysStep(_ compact: Bool) -> some View {
        let shown = answered.contains(.days) ? min(6, max(2, days)) : 0
        return VStack(alignment: .leading, spacing: 0) {
            ask(["How many days", "a week?"], compact: compact)
            lead("The days you can really make.", compact: compact)
            HStack(spacing: 8) {
                ForEach(2...6, id: \.self) { d in
                    ObDayKey(day: d, on: shown == d, height: compact ? 64 : 72) {
                        pick(.days) { days = d }
                    }
                    .accessibilityIdentifier("days-\(d)")
                }
            }
            .padding(.top, answersTop(compact))
            if shown > 0 {
                daysLine(shown)
                    .padding(.top, compact ? 14 : 20)
            }
        }
    }

    /// Only what is true before Kit is answered: the days the picked
    /// program will run and how long its days are, never a split
    /// (`OnboardingWords.daysLine`).
    private func daysLine(_ d: Int) -> some View {
        let line = OnboardingWords.daysLine(goal: goal, experience: experience, days: d)
        return Text("\(Text(line.lead).font(ObType.say15Bold).foregroundStyle(Color.white))\(line.rest)")
            .font(ObType.say15)
            .foregroundStyle(Color.white.opacity(0.72))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("obDaysLine")
    }

    // MARK: 5. Kit

    private static let places: [(ObIcon, String, String)] = [(.gym, "Gym", "Bars, racks, cables, machines"),
                                                            (.home, "Home gym", "A rack, a bench, your garage"),
                                                            (.dumbbells, "Dumbbells only", "An adjustable pair or a rack"),
                                                            (.bands, "Bands and bodyweight", "No weights, or nearly none")]

    /// Stores the place in what the app already reads: `gymKind` (0 gym,
    /// 1 home, 2 bands) and the home gym's kit. Dumbbells only is a home
    /// gym with no rack, its bench as picked ("none" for no bench).
    private func choosePlace(_ i: Int) {
        let was = place
        place = i
        switch i {
        case 0:
            gym = 0
        case 1:
            gym = 1
            if was == 2 || homeKit == "none" { homeKit = "" }
        case 2:
            gym = 1
            if was != 2 || answered.contains(.kit) == false { homeKit = HomeKit.text([.bench]) }
        default:
            gym = 2
        }
    }

    private var expanded: Bool { answered.contains(.kit) && (place == 1 || place == 2) }

    /// Home gym and Dumbbells only open their kit under the answers, which
    /// fold to one line each (the picked one keeps its detail).
    private func kitStep(_ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if expanded {
                ask(compact ? ["Where do you lift?"] : ["Where do", "you lift?"], compact: compact)
                VStack(spacing: 6) {
                    ForEach(Array(Self.places.enumerated()), id: \.offset) { i, p in
                        let on = place == i
                        ObTile(icon: p.0, title: p.1, detail: on ? p.2 : nil, on: on,
                               height: on ? (compact ? 50 : 62) : (compact ? 40 : 46), folded: !on) {
                            pick(.kit) { choosePlace(i) }
                        }
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                .padding(.top, compact ? 10 : 12)
                if place == 2 { dumbbellsAndBench(compact) } else { homeStations(compact) }
            } else {
                ask(["Where do", "you lift?"], compact: compact)
                lead("Check your equipment and try a manageable weight.", compact: compact)
                VStack(spacing: tileGap(compact)) {
                    ForEach(Array(Self.places.enumerated()), id: \.offset) { i, p in
                        ObTile(icon: p.0, title: p.1, detail: p.2, on: isOn(.kit, place == i), height: tileHeight(compact)) {
                            pick(.kit) { choosePlace(i) }
                        }
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                .padding(.top, answersTop(compact))
            }
        }
    }

    /// The racks, in the mockup's order, then Other (set in Profile).
    private static let racks: [String] = ["dial-52", "selector-90", "fixed-50", "fixed-100", "gym-120", "fixed-100-by-10"]

    /// Dumbbell lifts that need no bench, of all of them.
    private static let benchFree: (none: Int, all: Int) = {
        let lifts = ExerciseLibrary.all.filter { $0.equipment == .dumbbell }
        let free = lifts.filter { e in !e.stations.contains { $0 == .bench || $0 == .incline } }
        return (free.count, lifts.count)
    }()

    private func dumbbellsAndBench(_ compact: Bool) -> some View {
        let _ = rackText
        let _ = rackKgText
        let rack = Loading.dumbbellRack
        let kilos = Units.current == .kg
        let have = HomeKit.have(homeKit)
        let bench = have.contains(.incline) ? 1 : (have.contains(.bench) ? 0 : 2)
        let chip: CGFloat = compact ? 30 : 32
        let size: CGFloat = compact ? 12.5 : 13
        return VStack(alignment: .leading, spacing: 0) {
            ObGroupHead(title: "Your dumbbells", note: kilos ? "Kilograms per hand" : "Pounds per hand")
                .padding(.top, compact ? 10 : 14)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(kilos ? DumbbellRack.kgPresets.map(\.id) : Self.racks, id: \.self) { id in
                        if let preset = DumbbellRack.presets(for: kilos ? .kg : .lb).first(where: { $0.id == id }) {
                            ObWashChip(title: preset.name, on: rack.presetID == id, height: chip, size: size) {
                                Feel.selection()
                                Loading.storeDumbbellRack(DumbbellRack(preset: preset))
                                rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
                                rackKgText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKgKey) ?? ""
                            }
                            .accessibilityIdentifier("rack-\(id)")
                        }
                    }
                    ObWashChip(title: "Other", on: rack.presetID == nil, height: chip, size: size) {
                        Feel.selection()
                        var mine = Loading.dumbbellRack
                        mine.makeCustom()
                        Loading.storeDumbbellRack(mine)
                        rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
                        rackKgText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKgKey) ?? ""
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.85),
                                         .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .padding(.top, 8)
            ObGroupHead(title: "A bench?", note: "\(Self.benchFree.none) of \(Self.benchFree.all) lifts need none")
                .padding(.top, compact ? 10 : 14)
            HStack(spacing: 6) {
                benchChip("Flat", on: bench == 0, height: chip, size: size) { [.bench] }
                benchChip("Adjustable", on: bench == 1, height: chip, size: size) { [.bench, .incline] }
                benchChip("None", on: bench == 2, height: chip, size: size) { [] }
            }
            .padding(.top, 8)
        }
    }

    private func benchChip(_ title: String, on: Bool, height: CGFloat, size: CGFloat,
                           kit: @escaping () -> Set<EquipmentGlyph.Kind>) -> some View {
        ObWashChip(title: title, on: on, height: height, size: size) {
            Feel.selection()
            let set = kit()
            homeKit = set.isEmpty ? "none" : HomeKit.text(set)
        }
        .accessibilityIdentifier("bench-\(title.lowercased())")
    }

    /// Home gym: the stations, so lifts that need a missing rack or bench
    /// are planned around (KitFit) and marked in the library.
    private func homeStations(_ compact: Bool) -> some View {
        let have = HomeKit.have(homeKit)
        return VStack(alignment: .leading, spacing: 0) {
            ObGroupHead(title: "In your gym", note: "\(have.count) of \(HomeKit.choices.count)")
                .padding(.top, compact ? 10 : 14)
            ObFlow(spacing: 6) {
                ForEach(HomeKit.choices, id: \.self) { k in
                    ObWashChip(title: k.title, on: have.contains(k), height: compact ? 30 : 32, size: compact ? 12.5 : 13) {
                        Feel.selection()
                        var next = have
                        if next.contains(k) { next.remove(k) } else { next.insert(k) }
                        homeKit = next.isEmpty ? "none" : HomeKit.text(next)
                    }
                    .accessibilityIdentifier("home-\(k.rawValue)")
                }
            }
            .padding(.top, 8)
            if have.contains(.rack) && have.contains(.bench) {
                Toggle("Pull-up bar available", isOn: $pullUpBar)
                    .font(.subheadline)
                    .accessibilityHint("Allows plans with pull-ups, chin-ups and hanging leg raises.")
                    .accessibilityIdentifier("homePullUpBar")
            }
        }
    }

    // MARK: 6. Apple Health

    /// Everything the one request covers, row by row
    /// (`OnboardingWords.healthRows`, held to `HealthAsk` by a test), and
    /// what Not now means.
    private func healthStep(_ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ask(["Connect", "your steps"], compact: compact)
            if !compact {
                lead("Follow your daily steps on Home. Body measurements and workout sync have separate controls.",
                     compact: compact)
            }
            healthList(compact)
                .padding(.top, compact ? 12 : 20)
            Text("\(Text("Not now?").font(ObType.noteBold(13.5)).foregroundStyle(Color.white)) Training works without Apple Health.")
                .font(ObType.note(13.5))
                .foregroundStyle(Color.white.opacity(0.62))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .accessibilityIdentifier("obNotNowLine")
        }
    }

    private func healthList(_ compact: Bool) -> some View {
        let rows = OnboardingWords.healthRows
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(spacing: 12) {
                    ObIconView(icon: row.icon, size: 20, tone: .mono)
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.title)
                            .font(ObType.listName)
                            .foregroundStyle(Color.white)
                        Text(row.detail)
                            .font(ObType.listLine)
                            .foregroundStyle(ObInk.grey)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    ObReadTag(saves: row.saves)
                }
                .frame(minHeight: compact ? 44 : 48)
                .overlay(alignment: .top) {
                    if i > 0 { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.title). \(row.detail). \(row.saves ? "Saved only" : "Read only")")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
        .background(Sprint.s1, in: shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// One Apple Health request for everything on the list, steps
    /// included, so Home's Steps tile works on day one.
    private func connect() {
        guard !connecting else { return }
        connecting = true
        Task {
            await StepsStore.shared.connect()
            connecting = false
            guard step == .health, ExternalAccess.adultConfirmed, !Task.isCancelled else { return }
            go(.payoff)
        }
    }

    // MARK: Done

    /// Either payoff button saves the plan before opening Home.
    private func finish(start: Bool) {
        guard ExternalAccess.adultConfirmed else { return }
        session.refreshStarter()
        if let p = TrainingProgram.named(program), KitFit.fits(p) {
            if p.kind == .waves {
                ProgramState.restart()
            } else {
                ProgramRun.start(p, perWeek: days)
            }
            program = p.name
        } else {
            program = ""
        }
        ProOffer.arm(startAfter: start)
        // The adult root schedules reminders after setup completes.
        done(start)
    }
}

/// The strip grows into the payoff's card (matched geometry); with no
/// space (Reduce Motion) the two simply cross-fade.
struct ObCardGrow: ViewModifier {
    let space: Namespace.ID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let space {
            content.matchedGeometryEffect(id: "homeCard", in: space)
        } else {
            content
        }
    }
}

/// The first workout the onboarding built, handed to the logger once.
/// Now empty: the program's day 1 is the first workout.
enum FirstPlan {
    static var lifts: [Lift] = []
}

extension Lift {
    /// A lift with sets, reps and a weight already chosen, like "5 × 5" at 175.
    static func planned(_ e: Exercise, scheme: String, weight: Int?, occurrenceID: String? = nil) -> Lift {
        let parts = scheme.components(separatedBy: " × ")
        let sets = Int(parts.first ?? "") ?? e.defaultSets
        let reps = Int(parts.last ?? "") ?? 8
        return Lift(id: occurrenceID ?? UUID().uuidString, name: e.name, kit: e.equipment.rawValue,
                    sets: sets, reps: reps, today: weight ?? 0, best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0,
                    trend: [], history: [], repBests: [], volume: "0", primary: e.muscle, secondary: e.pattern.rawValue.lowercased(),
                    steps: [], cue: "", mistake: "", restSeconds: reps <= 5 ? 180 : 120,
                    hands: e.hands, unilateral: e.unilateral, exerciseID: e.id)
    }
}

/// Either payoff button opens Home. Start continues to the logger.
struct FirstRunView: View {
    let done: (_ startNow: Bool) -> Void

    var body: some View {
        OnboardingFlow { startNow in
            // Missing histories already read as empty. Setup never owns a
            // restored log, personal records or a workout in progress.
            if UserDefaults.standard.object(forKey: "firstWorkoutDone") == nil {
                UserDefaults.standard.set(false, forKey: "firstWorkoutDone")
            }
            done(startNow)
        }
        .safeAreaInset(edge: .top) {
            if !Motion.uiTesting {
                Button("Change training mode") { ExternalAccess.reset() }
                    .font(.footnote).frame(minHeight: 44)
            }
        }
    }
}
