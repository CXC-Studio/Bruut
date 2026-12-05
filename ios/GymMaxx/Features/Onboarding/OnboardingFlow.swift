import SwiftUI

/// First open to first Home in seven screens (design/bruut-ahead/DESIGN.md,
/// "Onboarding"; onboarding.html): name, goal, experience, days, kit,
/// Apple Health, then the payoff, your first week. One decision a screen
/// on plain black; each step's colour is in its icons, the bar, the last
/// words of the question, the dot picture and the picked answer (a ring
/// and a glow). Bruut Pro is not a step: it rises once as a sheet over
/// the first Home (ProOffer). Answers stay on the phone.
///
/// Not asked, and where it comes from instead: bar and plates (Loading's
/// defaults, Profile > Equipment), session length (each program knows its
/// minutes), the five-rep weights (the waves' estimates, then your logged
/// sets), units (lb, in, oz; Profile), the steps and water goals (10,000
/// and 100 oz; Profile), notifications (asked when a workout starts, by
/// RestAlerts). The program is picked from the answers (ProgramChoice)
/// and saved when the payoff's either button is tapped.
struct OnboardingFlow: View {
    /// true when they tapped Start on the payoff.
    let done: (_ startNow: Bool) -> Void

    enum Step: Int, CaseIterable {
        case name = 1, goal, experience, days, kit, health, payoff

        var tone: ObTone {
            switch self {
            case .name, .kit: .red
            case .goal: .gold
            case .experience, .health: .emerald
            case .days: .blue
            case .payoff: .red
            }
        }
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

    @State private var step: Step = OnboardingFlow.stagedStep ?? .name
    @State private var forward = true
    @State private var answered: Set<Step> = OnboardingFlow.stagedStep == nil ? [] : Set(Step.allCases)
    @State private var connecting = false
    @AppStorage("userName") private var name = ""
    @AppStorage("goal") private var goal = 0
    @AppStorage("experience") private var experience = 1
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage(HomeKit.gymKey) private var gym = 0
    @AppStorage(HomeKit.key) private var homeKit = ""
    @AppStorage(OnboardingFlow.placeKey) private var place = 0
    @AppStorage(Loading.dumbbellRackKey) private var rackText = ""
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @State private var recovery = Recovery.shared
    @FocusState private var nameFocused: Bool

    var body: some View {
        ZStack {
            Sprint.bg.ignoresSafeArea()
            screen
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
        }
        .sprintAnimation(Motion.glide, value: step)
        .task { stageRack() }
    }

    /// Screenshots (-uiTesting): `-obRack dial-52` saves that rack first.
    private func stageRack() {
        guard Motion.uiTesting, let id = UserDefaults.standard.string(forKey: "obRack"),
              let preset = DumbbellRack.presets.first(where: { $0.id == id }) else { return }
        Loading.storeDumbbellRack(DumbbellRack(preset: preset))
        rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
    }

    @ViewBuilder private var screen: some View {
        switch step {
        case .name: nameStep
        case .goal: goalStep
        case .experience: experienceStep
        case .days: daysStep
        case .kit: kitStep
        case .health: healthStep
        case .payoff:
            OnboardingPayoff(onStart: { finish(start: true) }, onHome: { finish(start: false) })
        }
    }

    // MARK: Moving

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        nameFocused = false
        if next != step { Feel.selection() }
        // The payoff shows the program the answers pick; Change on it
        // picks another.
        if next == .payoff { program = ProgramChoice.forYou.name }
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

    /// The step's Continue, on from the first pick.
    private func continueButton(_ s: Step) -> some View {
        ObPrimary("Continue", enabled: answered.contains(s), action: advance)
            .accessibilityIdentifier("obContinue")
    }

    /// A step's frame: its content from the top, the button at the foot.
    private func page<Content: View, Foot: View>(scrolls: Bool = false, @ViewBuilder _ content: () -> Content,
                                                 @ViewBuilder foot: () -> Foot) -> some View {
        VStack(spacing: 0) {
            if scrolls {
                ScrollView {
                    VStack(spacing: 0) { content() }.padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                VStack(spacing: 0) { content() }
                Spacer(minLength: 8)
            }
            foot().padding(.horizontal, 16)
        }
        .padding(.bottom, 8)
    }

    // MARK: 1. Name

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private var nameStep: some View {
        let tone = Step.name.tone
        return VStack(alignment: .leading, spacing: 0) {
            ObHeader(step: 1, tone: tone, mark: true, skip: "Skip", onSkip: {
                name = ""
                go(.goal)
            })
            ObQuestion(lines: [("What should", ""), ("we call ", "you?")], tone: tone)
                .padding(.top, 22)
                .padding(.horizontal, 20)
            HStack(alignment: .top, spacing: 10) {
                ObIconView(icon: .lock, size: 26, tone: tone)
                    .frame(width: 28, height: 28)
                Text("\(Text("No account. No server.").font(ObType.subBold).foregroundStyle(Color.white)) What you tell Bruut stays on this phone.")
                    .font(ObType.sub)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 13)
            .padding(.leading, 22)
            .padding(.trailing, 24)
            nameField(tone)
                .padding(.top, 19)
                .padding(.horizontal, 16)
            ObPrimary("Continue", enabled: !trimmedName.isEmpty, action: advance)
                .accessibilityIdentifier("obContinue")
                .padding(.top, 26)
                .padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .background(alignment: .top) { NameField() }
    }

    private func nameField(_ tone: ObTone) -> some View {
        HStack(spacing: 8) {
            TextField("", text: $name)
                .font(ObType.wide(26))
                .tracking(-0.04 * 26)
                .foregroundStyle(Color.white)
                .tint(tone.ink)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($nameFocused)
                .onSubmit { if !trimmedName.isEmpty { advance() } }
                .accessibilityLabel("First name")
                .accessibilityIdentifier("obName")
            Text("First name")
                .font(ObType.answerLine)
                .foregroundStyle(ObInk.quiet)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .frame(height: 64)
        .background(Sprint.s1, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tone.ink, lineWidth: 2) }
        .onAppear { if !Motion.uiTesting { nameFocused = true } }
    }

    // MARK: 2. Goal

    /// The four goals, for the step and for Programs' "Picked for you".
    static let goals: [(String, String)] = [("Get stronger", "Heavier lifts on the big ones"), ("Build muscle", "More sets where you need them"),
                                            ("Lose fat, keep muscle", "Train hard while you lean out"), ("Just show up", "A plan that fits a busy week")]
    private static let goalIcons: [ObIcon] = [.stronger, .muscle, .leaner, .showup]

    /// Where each goal works, lit on the dot body.
    private var goalMuscles: Set<Muscle> {
        switch goal {
        case 1: [.chest, .frontdelts, .sidedelts, .biceps, .triceps, .lats, .upperback]
        case 2: [.abs, .obliques, .chest, .lats, .lowerback]
        case 3: [.chest, .frontdelts, .sidedelts, .reardelts, .traps, .lats, .upperback, .biceps, .triceps, .abs]
        default: [.chest, .frontdelts, .sidedelts, .reardelts, .traps, .upperback, .lats, .triceps]
        }
    }

    private var goalStep: some View {
        let tone = Step.goal.tone
        return page {
            ObHeader(step: 2, tone: tone, back: back)
            HStack(spacing: 20) {
                HalftoneBody(side: .front, lit: goalMuscles, region: .upper, spacing: 3.6, tint: tone.dot)
                HalftoneBody(side: .back, lit: goalMuscles, region: .upper, spacing: 3.6, tint: tone.dot)
            }
            .frame(width: 300, height: 160)
            ObQuestion(lines: [("What are you", ""), ("", "training for?")], tone: tone)
                .padding(.top, 6)
                .padding(.horizontal, 20)
            ObSub(text: "It picks your program. Change it any time.")
                .padding(.top, 5)
                .padding(.horizontal, 22)
            VStack(spacing: 6) {
                ForEach(Array(Self.goals.enumerated()), id: \.offset) { i, g in
                    ObAnswer(icon: Self.goalIcons[i], title: g.0, detail: g.1, on: isOn(.goal, goal == i), tone: tone) {
                        pick(.goal) { goal = i }
                    }
                    .accessibilityIdentifier("goal-\(i)")
                }
            }
            .padding(.top, 12)
            .padding(.horizontal, 16)
        } foot: {
            continueButton(.goal)
        }
    }

    // MARK: 3. Experience

    private static let levels: [(ObIcon, String, String)] = [(.exp0, "Under a year", "Form cues on every lift"),
                                                            (.exp1, "1 to 3 years", "Steady weekly jumps"),
                                                            (.exp2, "3 years or more", "Waves and lighter weeks")]

    private var experienceStep: some View {
        let tone = Step.experience.tone
        let lit = answered.contains(.experience) ? min(2, max(0, experience)) + 1 : 1
        return page {
            ObHeader(step: 3, tone: tone, back: back)
            DotPicture(key: "plates-\(lit)", size: CGSize(width: 340, height: 132), colour: tone.dot) { DotArt.plates(lit: lit) }
                .padding(.top, 16)
            ObQuestion(lines: [("How long have", ""), ("you been ", "lifting?")], tone: tone)
                .padding(.top, 22)
                .padding(.horizontal, 20)
            ObSub(text: "Beginners get weight added every session.")
                .padding(.top, 5)
                .padding(.horizontal, 22)
            VStack(spacing: 8) {
                ForEach(Array(Self.levels.enumerated()), id: \.offset) { i, l in
                    ObAnswer(icon: l.0, title: l.1, detail: l.2, on: isOn(.experience, experience == i), tone: tone, height: 64) {
                        pick(.experience) { experience = i }
                    }
                    .accessibilityIdentifier("exp-\(i)")
                }
            }
            .padding(.top, 20)
            .padding(.horizontal, 16)
        } foot: {
            continueButton(.experience)
        }
    }

    // MARK: 4. Days

    static let splits: [Int: (String, String)] = [
        2: ("Full body, twice", "Every lift twice a week in two longer sessions."),
        3: ("Full body, three times", "Short sessions, each lift three times a week."),
        4: ("Upper, Lower, Upper, Lower", "Every lift twice a week, which is where strength moves fastest."),
        5: ("Upper, Lower, Push, Pull, Legs", "Strength early in the week, size work after."),
        6: ("Push, Pull, Legs, twice", "High volume. Readiness will tell you when to back off."),
    ]
    /// The split as a week, Monday first: a letter a training day.
    static let splitWeeks: [Int: String] = [2: "F--F---", 3: "F-F-F--", 4: "UL-UL--", 5: "UL-PPL-", 6: "PPLPPL-"]

    private var daysStep: some View {
        let tone = Step.days.tone
        let shown = answered.contains(.days) ? min(6, max(2, days)) : 0
        let week = Self.splitWeeks[shown] ?? "-------"
        return page {
            ObHeader(step: 4, tone: tone, back: back)
            weekPicture(week, tone: tone)
                .padding(.top, 12)
            ObQuestion(lines: [("How many", ""), ("", "days a week?")], tone: tone)
                .padding(.top, 12)
                .padding(.horizontal, 20)
            ObSub(text: "The days you can really make.")
                .padding(.top, 5)
                .padding(.horizontal, 22)
            HStack(spacing: 8) {
                ForEach(2...6, id: \.self) { d in dayKey(d, on: shown == d, tone: tone) }
            }
            .padding(.top, 14)
            .padding(.horizontal, 16)
            if let split = Self.splits[shown] {
                HStack(spacing: 12) {
                    ObIconView(icon: .showup, size: 41, tone: tone)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(split.0).font(ObType.answer).foregroundStyle(Color.white).lineLimit(1)
                        Text(split.1).font(ObType.answerLine).foregroundStyle(ObInk.grey)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 84)
                .aheadTile()
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .accessibilityElement(children: .combine)
            }
        } foot: {
            continueButton(.days)
        }
    }

    /// The week in dots: training days tall with their letter, rest days low.
    private func weekPicture(_ week: String, tone: ObTone) -> some View {
        let letters = Array(week)
        let names = ["M", "T", "W", "T", "F", "S", "S"]
        let gap: CGFloat = (340 - 40 - 7 * 34) / 6
        return DotPicture(key: "week-\(week)", size: CGSize(width: 340, height: 164), colour: tone.dot) { DotArt.week(week) }
            .overlay(alignment: .topLeading) {
                HStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(letters[i] == "-" ? "" : String(letters[i]))
                            .font(ObType.wide(15))
                            .foregroundStyle(ObInk.black)
                            .frame(width: 34)
                    }
                }
                .padding(.leading, 20)
                .offset(y: 104)
            }
            .overlay(alignment: .topLeading) {
                HStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(names[i])
                            .font(ObType.weekLetter)
                            .tracking(0.84)
                            .foregroundStyle(letters[i] == "-" ? Color.white.opacity(0.4) : Color.white)
                            .frame(width: 34)
                    }
                }
                .padding(.leading, 20)
                .offset(y: 144)
            }
            .accessibilityHidden(true)
    }

    private func dayKey(_ d: Int, on: Bool, tone: ObTone) -> some View {
        Button {
            pick(.days) { days = d }
        } label: {
            Text("\(d)")
                .font(ObType.wide(28))
                .tracking(-0.035 * 28)
                .foregroundStyle(on ? tone.ink : ObInk.grey)
                .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70)
                .obPicked(on, tone: tone, radius: 20)
                .contentShape(.rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(d) days")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("days-\(d)")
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

    private var kitStep: some View {
        let tone = Step.kit.tone
        return page(scrolls: expanded) {
            ObHeader(step: 5, tone: tone, back: back)
            if expanded {
                let icon: ObIcon = place == 2 ? .dumbbells : .home
                DotPicture(key: "glyph-\(icon.rawValue)", size: CGSize(width: 260, height: 108), step: 4, colour: tone.dot) {
                    DotArt.glyph(icon)
                }
                .padding(.top, -2)
                ObQuestion(lines: [("Where do", ""), ("", "you lift?")], tone: tone)
                    .padding(.top, 6)
                    .padding(.horizontal, 20)
                VStack(spacing: 6) {
                    ForEach(Array(Self.places.enumerated()), id: \.offset) { i, p in
                        let on = place == i
                        ObAnswer(icon: p.0, title: p.1, detail: on ? p.2 : nil, on: on, tone: tone,
                                 height: on ? 58 : 44, slot: on ? 44 : 30) {
                            pick(.kit) { choosePlace(i) }
                        }
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                .padding(.top, 10)
                .padding(.horizontal, 16)
                if place == 2 { dumbbellsAndBench(tone) } else { homeStations(tone) }
            } else {
                Group {
                    if answered.contains(.kit), place == 3 {
                        DotPicture(key: "glyph-bands", size: CGSize(width: 300, height: 150), step: 4.2, colour: tone.dot) {
                            DotArt.glyph(.bands, size: CGSize(width: 300, height: 150))
                        }
                    } else {
                        DotPicture(key: "rack", size: CGSize(width: 300, height: 150), colour: tone.dot) { DotArt.rack() }
                    }
                }
                .padding(.top, 2)
                ObQuestion(lines: [("Where do", ""), ("", "you lift?")], tone: tone)
                    .padding(.top, 14)
                    .padding(.horizontal, 20)
                ObSub(text: "Bruut only plans weights you can load.")
                    .padding(.top, 5)
                    .padding(.horizontal, 22)
                VStack(spacing: 6) {
                    ForEach(Array(Self.places.enumerated()), id: \.offset) { i, p in
                        ObAnswer(icon: p.0, title: p.1, detail: p.2, on: isOn(.kit, place == i), tone: tone) {
                            pick(.kit) { choosePlace(i) }
                        }
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                .padding(.top, 12)
                .padding(.horizontal, 16)
            }
        } foot: {
            continueButton(.kit)
        }
    }

    /// A caps line over a row of pills, with a note on the right.
    private func pillsHead(_ title: String, _ note: String) -> some View {
        HStack {
            ObCaps(text: title, colour: ObInk.label)
            Spacer(minLength: 8)
            Text(note).font(ObType.small).foregroundStyle(ObInk.quiet).lineLimit(1)
        }
        .padding(.horizontal, 22)
    }

    /// The racks, in the mockup's order, then Other (set in Profile).
    private static let racks: [(String, ObIcon)] = [("dial-52", .adjustable), ("selector-90", .adjustable), ("fixed-50", .fixed),
                                                     ("fixed-100", .fixed), ("gym-120", .dbrack), ("fixed-100-by-10", .fixed)]

    /// Dumbbell lifts that need no bench, of all of them.
    private static let benchFree: (none: Int, all: Int) = {
        let lifts = ExerciseLibrary.all.filter { $0.equipment == .dumbbell }
        let free = lifts.filter { e in !e.stations.contains { $0 == .bench || $0 == .incline } }
        return (free.count, lifts.count)
    }()

    private func dumbbellsAndBench(_ tone: ObTone) -> some View {
        let _ = rackText
        let rack = Loading.dumbbellRack
        let have = HomeKit.have(homeKit)
        let bench = have.contains(.incline) ? 1 : (have.contains(.bench) ? 0 : 2)
        return VStack(alignment: .leading, spacing: 0) {
            pillsHead("Your dumbbells", "Pounds per hand")
                .padding(.top, 14)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Self.racks, id: \.0) { id, icon in
                        if let preset = DumbbellRack.presets.first(where: { $0.id == id }) {
                            ObChip(title: preset.name, on: rack.presetID == id, tone: tone, action: {
                                Feel.selection()
                                Loading.storeDumbbellRack(DumbbellRack(preset: preset))
                                rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
                            }) {
                                ObIconView(icon: icon, size: 21, tone: tone)
                            }
                            .accessibilityIdentifier("rack-\(id)")
                        }
                    }
                    ObChip(title: "Other", on: rack.presetID == nil, tone: tone, action: {
                        Feel.selection()
                        var mine = Loading.dumbbellRack
                        mine.makeCustom()
                        Loading.storeDumbbellRack(mine)
                        rackText = UserDefaults.standard.string(forKey: Loading.dumbbellRackKey) ?? ""
                    }) {
                        ObIconView(icon: .other, size: 21, tone: tone)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.8),
                                         .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .padding(.top, 6)
            pillsHead("A bench?", "\(Self.benchFree.none) of \(Self.benchFree.all) lifts need none")
                .padding(.top, 12)
            HStack(spacing: 6) {
                benchChip("Flat", .flat, on: bench == 0, tone: tone) { [.bench] }
                benchChip("Adjustable", .incline, on: bench == 1, tone: tone) { [.bench, .incline] }
                benchChip("None", .nobench, on: bench == 2, tone: tone) { [] }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    private func benchChip(_ title: String, _ icon: ObIcon, on: Bool, tone: ObTone,
                           kit: @escaping () -> Set<EquipmentGlyph.Kind>) -> some View {
        ObChip(title: title, on: on, tone: tone, action: {
            Feel.selection()
            let set = kit()
            homeKit = set.isEmpty ? "none" : HomeKit.text(set)
        }) {
            ObIconView(icon: icon, size: 21, tone: tone)
        }
        .accessibilityIdentifier("bench-\(title.lowercased())")
    }

    /// Home gym: the stations, so lifts that need a missing rack or bench
    /// are planned around (KitFit) and marked in the library.
    private func homeStations(_ tone: ObTone) -> some View {
        let have = HomeKit.have(homeKit)
        return VStack(alignment: .leading, spacing: 0) {
            pillsHead("In your gym", "\(have.count) of \(HomeKit.choices.count)")
                .padding(.top, 14)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(HomeKit.choices, id: \.self) { k in
                    ObChip(title: k.title, on: have.contains(k), tone: tone, action: {
                        Feel.selection()
                        var next = have
                        if next.contains(k) { next.remove(k) } else { next.insert(k) }
                        homeKit = next.isEmpty ? "none" : HomeKit.text(next)
                    }) {
                        stationIcon(k, tone: tone)
                    }
                    .accessibilityIdentifier("home-\(k.rawValue)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    @ViewBuilder private func stationIcon(_ k: EquipmentGlyph.Kind, tone: ObTone) -> some View {
        switch k {
        case .rack: ObIconView(icon: .gym, size: 21, tone: tone)
        case .bench: ObIconView(icon: .flat, size: 21, tone: tone)
        case .incline: ObIconView(icon: .incline, size: 21, tone: tone)
        default: EquipmentIcon(kind: k, filled: false, size: 18).foregroundStyle(tone.hi)
        }
    }

    // MARK: 6. Apple Health

    private static let healthRows: [(ObIcon, String, String, Bool)] = [
        (.sleep, "Sleep", "Short night, lighter day", false),
        (.heart, "HRV and resting heart rate", "Your readiness score", false),
        (.steps, "Steps", "The tile on Home", false),
        (.weight, "Weight", "Your trend on Body", false),
        (.workouts, "Workouts", "Count in Fitness and your rings", true),
    ]

    private var healthStep: some View {
        let tone = Step.health.tone
        return page {
            ObHeader(step: 6, tone: tone, skip: "Not now", back: back, onSkip: { go(.payoff) })
            DotPicture(key: "heartbeat", size: CGSize(width: 340, height: 118), colour: tone.dot) { DotArt.heartbeat() }
                .padding(.top, 2)
            ObQuestion(lines: [("Readiness", ""), ("", "from day one")], tone: tone)
                .padding(.top, 12)
                .padding(.horizontal, 20)
            ObSub(text: "Your iPhone and Watch already keep your sleep and heart rate. Bruut turns them into a score that sets today's weights.")
                .padding(.top, 5)
                .padding(.leading, 22)
                .padding(.trailing, 24)
            VStack(alignment: .leading, spacing: 0) {
                ObCaps(text: "From Apple Health")
                    .padding(.leading, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 6)
                ForEach(Array(Self.healthRows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 12) {
                        ObIconView(icon: row.0, size: 32, tone: tone).frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.1).font(ObType.rowName).foregroundStyle(Color.white).lineLimit(1)
                            Text(row.2).font(ObType.rowLine).foregroundStyle(ObInk.grey).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if row.3 {
                            Text("SAVE").font(ObType.tag).tracking(0.8).foregroundStyle(ObInk.black)
                                .padding(.horizontal, 7)
                                .frame(height: 20)
                                .background(tone.ink, in: .capsule)
                        } else {
                            Text("READ").font(ObType.tag).tracking(0.8).foregroundStyle(ObInk.grey)
                        }
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 16)
                    .frame(height: 44)
                    .overlay(alignment: .bottom) { if i < Self.healthRows.count - 1 { TileRule() } }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.bottom, 8)
            .aheadTile()
            .padding(.top, 9)
            .padding(.horizontal, 16)
        } foot: {
            VStack(spacing: 6) {
                ObPrimary("Connect Apple Health", enabled: !connecting, action: connect) {
                    ObIconView(icon: .heart, size: 20, tone: .plain(ObTone.red.ink))
                }
                .accessibilityIdentifier("obConnectHealth")
                Text("Apple asks next. It's read here and kept here.")
                    .font(ObType.small)
                    .foregroundStyle(ObInk.quiet)
            }
        }
    }

    /// One Apple Health request for everything on the list, steps
    /// included, so Home's Steps tile works on day one.
    private func connect() {
        guard !connecting else { return }
        connecting = true
        Task {
            await recovery.connect()
            await StepsStore.shared.refresh()
            connecting = false
            go(.payoff)
        }
    }

    // MARK: Done

    /// Either payoff button: the program is saved from day 1, then the
    /// splash's zoom into the first Home, and Bruut Pro once over it.
    private func finish(start: Bool) {
        let p = TrainingProgram.named(program) ?? ProgramChoice.forYou
        if p.kind == .waves {
            ProgramState.restart()
        } else {
            ProgramRun.start(p, perWeek: days)
        }
        program = p.name
        ProOffer.arm(startAfter: start)
        done(start)
    }
}

/// The name step's faint field of equipment icons, the splash's, behind
/// the mark and the question: white 11%, clear round the mark, gone by
/// the name field.
private struct NameField: View {
    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let size = CGSize(width: geo.size.width, height: 440 + top)
            let mark = CGPoint(x: 57, y: top + 22)
            let icons = IconField.layout(size: size, mark: mark, clear: CGSize(width: 66, height: 38), top: -100)
            Canvas { ctx, _ in
                for it in icons {
                    let fade = min(1, max(0, (380 + top - it.y) / 200)) * min(1, max(0, (it.y - top + 4) / 26))
                    let near = min(1, max(0, (hypot((it.x - mark.x) / 66, (it.y - mark.y) / 38) - 1) / 0.5))
                    IconField.draw(&ctx, kind: it.kind, at: CGPoint(x: it.x, y: it.y), size: 30, alpha: 0.11 * fade * near)
                }
            }
            .frame(width: size.width, height: size.height)
            .offset(y: -top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The first workout the onboarding built, handed to the logger once.
/// Now empty: the program's day 1 is the first workout.
enum FirstPlan {
    static var lifts: [Lift] = []
}

extension Lift {
    /// A lift with sets, reps and a weight already chosen, like "5 × 5" at 175.
    static func planned(_ e: Exercise, scheme: String, weight: Int?) -> Lift {
        let parts = scheme.components(separatedBy: " × ")
        let sets = Int(parts.first ?? "") ?? e.defaultSets
        let reps = Int(parts.last ?? "") ?? 8
        return Lift(id: "\(e.id)-first", name: e.name, kit: e.equipment.rawValue,
                    sets: sets, reps: reps, today: weight ?? 0, best: 0, bestReps: 0, bestWhen: "", e1rm: 0, gain: 0,
                    trend: [], history: [], repBests: [], volume: "0", primary: e.muscle, secondary: e.pattern.rawValue.lowercased(),
                    steps: [], cue: "", mistake: "", restSeconds: reps <= 5 ? 180 : 120,
                    hands: e.hands, unilateral: e.unilateral)
    }
}

/// First run: the seven onboarding screens. Either payoff button lands on
/// the first Home (GymMaxxApp plays the zoom), where Bruut Pro rises once;
/// Start goes on to the logger after it.
struct FirstRunView: View {
    let done: (_ startNow: Bool) -> Void

    var body: some View {
        OnboardingFlow { startNow in
            UserDefaults.standard.set(false, forKey: "firstWorkoutDone")
            TrainingLog.startFresh()
            LiftHistory.erase()
            SavedWorkout.delete()
            done(startNow)
        }
    }
}
