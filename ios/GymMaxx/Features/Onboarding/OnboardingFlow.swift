import Charts
import SwiftUI
import UserNotifications

/// The fourteen first-run screens after the glow story: seven quick
/// questions, Apple Health, your real nights, the build, the plan, the soft
/// paywall, saving the program and the first workout. Answers stay on the phone.
struct OnboardingFlow: View {
    /// true when they tapped Start workout on the last screen.
    let done: (_ startNow: Bool) -> Void

    enum Step: Int, CaseIterable {
        case welcome, name, goal, experience, days, equipment, lifts, health, recovery, building, reveal, paywall, save, first
        /// The seven numbered questions show a progress bar.
        var question: Int? { (1...7).contains(rawValue) ? rawValue : nil }
    }

    @State private var step: Step = .welcome
    @State private var forward = true
    @AppStorage("userName") private var name = ""
    @AppStorage("goal") private var goal = 0
    @AppStorage("experience") private var experience = 1
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage("sessionMinutes") private var minutes = 60
    @AppStorage("gymKind") private var gym = 0
    @AppStorage(HomeKit.key) private var homeKit = ""
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.platesKey) private var platesText = ""
    @AppStorage("start-bench") private var bench = 205
    @AppStorage("start-squat") private var squat = 265
    @AppStorage("start-deadlift") private var deadlift = 315
    @AppStorage("manualSleep") private var manualSleep = 1
    @AppStorage("accountEmail") private var email = ""
    @State private var recovery = Recovery.shared
    @State private var built = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var askedNotifications = false
    @State private var notificationsOn = false
    @State private var emailOpen = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        ZStack {
            Sprint.bg.ignoresSafeArea()
            if step == .welcome { glow }
            screen
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
        }
        .animation(Motion.calm, value: step)
        .sensoryFeedback(.selection, trigger: step)
    }

    @ViewBuilder private var screen: some View {
        switch step {
        case .welcome: welcome
        case .name: question("What should we call you?", sub: "Your plan uses it.") { nameField }
        case .goal: question("What are you training for?") { cards(Self.goals, selection: $goal, id: "goal") }
        case .experience: question("How long have you been lifting?") { cards(Self.experienceLevels, selection: $experience, id: "exp") }
        case .days: question("How many days a week?") { daysPicker }
        case .equipment: question("Where do you lift?") { equipmentPicker }
        case .lifts: question("What can you lift for 5?", sub: "Five clean reps, in pounds. A guess is fine.") { liftsPicker }
        case .health: healthPrimer
        case .recovery: recoveryScreen
        case .building: buildingScreen
        case .reveal: revealScreen
        case .paywall:
            PaywallView(lead: name.isEmpty ? "Your bench plan is ready" : "\(name), your bench plan is ready",
                        onClose: { go(.save) }, onBought: { go(.save) })
        case .save: saveScreen
        case .first: firstWorkout
        }
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        nameFocused = false
        step = next
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) { go(next) }
    }

    // MARK: Frame

    private func question<Content: View>(_ title: String, sub: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            topBar
            VStack(alignment: .leading, spacing: Space.g2) {
                Text(title).font(.display(36)).textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
                if let sub { Text(sub).tSub() }
            }
            content()
            Spacer(minLength: 0)
            continueButton()
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    private var topBar: some View {
        HStack(spacing: Space.g3) {
            Button { if let back = Step(rawValue: step.rawValue - 1) { go(back) } } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(Sprint.s2, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            .accessibilityIdentifier("obBack")
            if let n = step.question {
                Bar(value: Double(n) / 7, height: 4)
                    .accessibilityHidden(true)
                Text("\(n) of 7").tCap().monospacedDigit()
                    .accessibilityLabel("Question \(n) of 7")
            } else {
                Spacer()
            }
        }
        .padding(.top, Space.g2)
    }

    private func continueButton(_ title: String = "Continue", id: String = "obContinue", action: (() -> Void)? = nil) -> some View {
        Button(title) { if let action { action() } else { advance() } }
            .buttonStyle(.sprint())
            .accessibilityIdentifier(id)
    }

    // MARK: 1. Welcome

    private func welcomeRow(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: Space.g3) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Sprint.coral)
                .frame(width: 30, height: 30)
                .background(Sprint.coralSoft, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(sub).tSub()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Spacer()
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("BR\(Text("UU").foregroundStyle(Sprint.coral))T")
                    .font(.display(84))
                    .accessibilityLabel("Bruut")
                Text("Lift heavy. Log fast.\nIt reads your recovery.")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            VStack(alignment: .leading, spacing: Space.g4) {
                welcomeRow("heart.fill", "Readiness on day one", "From the sleep and HRV your iPhone already has.")
                welcomeRow("dumbbell.fill", "The weight, picked for you", "Every set starts at a number. Tap to log it.")
                welcomeRow("circle.grid.2x2.fill", "Plates per side, done", "For your bar and the plates your gym has.")
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.35), in: .rect(cornerRadius: Radius.panel, style: .continuous))
            Spacer()
            VStack(spacing: Space.g2) {
                Button("Get started") { advance() }
                    .buttonStyle(.sprint())
                    .accessibilityIdentifier("obGetStarted")
                Button("I already have an account") { go(.save) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obHaveAccount")
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    private var glow: some View {
        GeometryReader { geo in
            Ellipse()
                .fill(RadialGradient(colors: [Sprint.coral.opacity(0.7), Sprint.coral.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: geo.size.width * 0.9))
                .frame(width: geo.size.width * 1.8, height: geo.size.height * 0.7)
                .blur(radius: 10)
                .position(x: geo.size.width / 2, y: geo.size.height * 1.02)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 2. Name

    private var nameField: some View {
        TextField("Your first name", text: $name)
            .font(.display(30, .heavy))
            .textContentType(.givenName)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.continue)
            .focused($nameFocused)
            .onSubmit { advance() }
            .padding(.horizontal, Space.g4)
            .frame(height: 64)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).stroke(nameFocused ? Sprint.coral : Sprint.line, lineWidth: nameFocused ? 2 : 1))
            .accessibilityIdentifier("obName")
            .onAppear { if !Motion.uiTesting { nameFocused = true } }
    }

    // MARK: 3, 4. Cards

    static let goals: [(String, String)] = [("Get stronger", "Heavier lifts on the big three"), ("Build muscle", "More sets where you need them"),
                                            ("Lose fat, keep muscle", "Train hard, eat a little less"), ("Show up", "A plan that fits a busy week")]
    static let experienceLevels: [(String, String)] = [("Under a year", "Form cues on every lift"), ("1 to 3 years", "Steady weekly jumps"), ("3 years or more", "Waves, heavy days and deloads")]

    private func cards(_ list: [(String, String)], selection: Binding<Int>, id: String) -> some View {
        VStack(spacing: Space.g2) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, item in
                choice(item.0, sub: item.1, on: selection.wrappedValue == i) { selection.wrappedValue = i }
                    .accessibilityIdentifier("\(id)-\(i)")
            }
        }
        .sensoryFeedback(.selection, trigger: selection.wrappedValue)
    }

    private func choice(_ title: String, sub: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tTitle()
                    Text(sub).tSub()
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Sprint.coralInk)
                    .frame(width: 24, height: 24)
                    .background(on ? Sprint.coral : .clear, in: .circle)
                    .overlay(Circle().stroke(on ? .clear : Sprint.s3, lineWidth: 2))
                    .opacity(on ? 1 : 0.9)
            }
            .padding(Space.g4)
            .background(on ? Sprint.coralSoft : Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Sprint.coral : Sprint.line, lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: 5. Days

    static let splits: [Int: (String, String)] = [
        2: ("Full body, twice", "Every lift twice a week in two longer sessions."),
        3: ("Full body, three times", "Short sessions, each lift three times a week."),
        4: ("Upper, Lower, Upper, Lower", "Every lift twice a week, which is where strength moves fastest."),
        5: ("Upper, Lower, Push, Pull, Legs", "Strength early in the week, size work after."),
        6: ("Push, Pull, Legs, twice", "High volume. Readiness will tell you when to back off."),
    ]

    private var daysPicker: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack(spacing: Space.g2) {
                ForEach(2...6, id: \.self) { d in
                    Button { days = d } label: {
                        Text("\(d)")
                            .font(.display(30, .heavy)).monospacedDigit()
                            .foregroundStyle(days == d ? Sprint.coralInk : .white)
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(days == d ? Sprint.coral : Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(d) days")
                    .accessibilityAddTraits(days == d ? .isSelected : [])
                    .accessibilityIdentifier("days-\(d)")
                }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("About how long?").tCap()
                Picker("Session length", selection: $minutes) {
                    Text("45 min").tag(45); Text("60 min").tag(60); Text("75 min").tag(75)
                }
                .pickerStyle(.segmented)
            }
            if let split = Self.splits[days] {
                HStack(alignment: .top, spacing: Space.g3) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Sprint.coralInk)
                        .frame(width: 24, height: 24)
                        .background(Sprint.coral, in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(split.0).tTitle().contentTransition(.opacity)
                        Text(split.1).tSub().contentTransition(.opacity)
                    }
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .sensoryFeedback(.selection, trigger: days)
        .animation(Motion.calm, value: days)
    }

    // MARK: 6. Equipment

    private var equipmentPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(spacing: Space.g2) {
                    ForEach(Array(["Gym", "Home gym", "Bands only"].enumerated()), id: \.offset) { i, e in
                        Button { gym = i } label: {
                            Text(e)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(gym == i ? Sprint.coralInk : .white)
                                .padding(.horizontal, Space.g4)
                                .frame(height: 40)
                                .background(gym == i ? Sprint.coral : Sprint.s2, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(gym == i ? .isSelected : [])
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                if gym < 2 {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        HStack {
                            Text("Bar").tTitle()
                            Spacer()
                            Picker("Bar", selection: $bar) {
                                ForEach([45.0, 35.0, 33.0, 25.0, 15.0], id: \.self) { Text("\(Plates.text($0)) lb").tag($0) }
                            }
                            .tint(Sprint.muted)
                        }
                        Divider().overlay(Sprint.line)
                        Label {
                            Text("Plates you can use").tTitle()
                        } icon: {
                            EquipmentIcon(kind: .plate, size: 17).foregroundStyle(Sprint.coral)
                        }
                        HStack(spacing: 6) {
                            ForEach(Loading.allPlates, id: \.self) { p in
                                let on = Loading.plates.contains(p)
                                Button {
                                    var list = Loading.plates
                                    if let i = list.firstIndex(of: p) { if list.count > 1 { list.remove(at: i) } } else { list.append(p) }
                                    Loading.storePlates(list)
                                    platesText = UserDefaults.standard.string(forKey: Loading.platesKey) ?? ""
                                } label: {
                                    Text(Plates.text(p))
                                        .font(.display(17, .heavy)).monospacedDigit()
                                        .foregroundStyle(on ? Sprint.coralInk : Sprint.muted)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(on ? Sprint.coral : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(Plates.text(p)) lb plates")
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        Text("The plate loader only uses what you tap. Dumbbells and stacks are in Settings.").tSub()
                    }
                    .padding(Space.g4)
                    .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
                    .transition(.opacity)
                    if gym == 1 { homeGymGrid.transition(.opacity) }
                } else {
                    Text("Bruut will build around bands and bodyweight, with dumbbell and kettlebell swaps when you have them.").tSub()
                }
            }
            .animation(Motion.calm, value: gym)
            .sensoryFeedback(.selection, trigger: platesText)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    /// Home gym: what's in the garage, so lifts that need a missing rack or
    /// bench are marked in the library.
    private var homeGymGrid: some View {
        let have = HomeKit.have(homeKit)
        return VStack(alignment: .leading, spacing: Space.g3) {
            Text("What's in your gym?").tTitle()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(HomeKit.choices, id: \.self) { k in
                    let on = have.contains(k)
                    Button {
                        var next = have
                        if on { next.remove(k) } else { next.insert(k) }
                        homeKit = HomeKit.text(next)
                    } label: {
                        VStack(spacing: 6) {
                            EquipmentIcon(kind: k, filled: on, size: 22)
                            Text(k.title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(on ? Sprint.coral : Sprint.muted)
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .background(on ? Sprint.coral.opacity(0.14) : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                                .strokeBorder(on ? Sprint.coral.opacity(0.6) : .clear, lineWidth: 1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(k.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("home-\(k.rawValue)")
                }
            }
            Text("Lifts that need something you don't have are marked in the library, so you know before you pick them.").tSub()
        }
        .padding(Space.g4)
        .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
        .sensoryFeedback(.selection, trigger: homeKit)
    }

    // MARK: 7. Lifts

    private var liftsPicker: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            VStack(spacing: 0) {
                liftRow("Bench", value: $bench, divider: true)
                liftRow("Squat", value: $squat, divider: true)
                liftRow("Deadlift", value: $deadlift, divider: false)
            }
            .padding(.horizontal, Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            Text("Not sure? Week one finds them for you.").tCap()
        }
    }

    private func liftRow(_ title: String, value: Binding<Int>, divider: Bool) -> some View {
        Row(divider: divider) {
            Text(title).tTitle()
        } trailing: {
            HStack(spacing: Space.g3) {
                stepper("minus", "Less \(title.lowercased())") { value.wrappedValue = max(45, value.wrappedValue - 5) }
                Text("\(value.wrappedValue)")
                    .font(.display(28, .heavy)).monospacedDigit()
                    .frame(minWidth: 64)
                    .contentTransition(.numericText(value: Double(value.wrappedValue)))
                stepper("plus", "More \(title.lowercased())") { value.wrappedValue = min(900, value.wrappedValue + 5) }
            }
            .sensoryFeedback(.selection, trigger: value.wrappedValue)
        }
    }

    private func stepper(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 36, height: 36)
                .background(Sprint.s2, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    // MARK: 8. Health primer

    private var healthPrimer: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            topBar
            Image(systemName: "heart.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Color(red: 1, green: 0.22, blue: 0.4))
                .frame(width: 64, height: 64)
                .background(.white, in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("Readiness from day one").font(.display(36)).textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
                Text("Bruut reads what your iPhone and Watch already saved, so you get a score today.").tSub()
            }
            VStack(spacing: 0) {
                healthRow("moon.fill", "Sleep", "Short night, lighter target", "Read", divider: true)
                healthRow("waveform.path.ecg", "HRV and resting HR", "Sets your readiness", "Read", divider: true)
                healthRow("dumbbell.fill", "Workouts", "Lifts count in Fitness", "Write", divider: false)
            }
            .padding(.horizontal, Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            Spacer(minLength: 0)
            VStack(spacing: Space.g2) {
                continueButton { Task { await recovery.connect(); go(.recovery) } }
                Text("Apple asks next. Change it any time in Settings.").tCap()
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    private func healthRow(_ icon: String, _ title: String, _ sub: String, _ access: String, divider: Bool) -> some View {
        Row(divider: divider) {
            HStack(spacing: Space.g3) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Sprint.coral)
                    .frame(width: 32, height: 32)
                    .background(Sprint.coralSoft, in: .circle)
                TitleSub(title: title, sub: sub)
            }
        } trailing: {
            Text(access).tCap()
        }
    }

    // MARK: 9. Recovery

    private var recoveryScreen: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            topBar
            if recovery.hasData {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Your last \(recovery.nights.count) nights").font(.display(36)).textCase(.uppercase)
                        .accessibilityAddTraits(.isHeader)
                    Text("Bars are sleep. The line is HRV.").tSub()
                }
                NightsChart(nights: recovery.nights)
                    .frame(height: 150)
                HStack(spacing: Space.g4) {
                    Label(String(format: "Sleep %.1f h avg", recovery.sleepAverage), systemImage: "square.fill")
                    if recovery.hrvAverage > 0 {
                        Label("HRV \(Int(recovery.hrvAverage.rounded())) ms avg", systemImage: "circle.fill")
                    }
                }
                .labelStyle(LegendLabel())
                .accessibilityElement(children: .combine)
                HStack(spacing: Space.g4) {
                    ReadinessRing(value: recovery.readiness, size: 76)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Readiness today").tCap()
                        Text(recovery.verdict).tTitle()
                        Text(recovery.why).tSub()
                    }
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("obReadiness")
            } else {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("How did you sleep?").font(.display(36)).textCase(.uppercase)
                        .accessibilityAddTraits(.isHeader)
                    Text("No Health data reached us. Tap one each morning and readiness still works.").tSub()
                }
                cards([("Rough", "Lighter targets today"), ("OK", "Normal plan"), ("Great", "Room to push")], selection: $manualSleep, id: "sleep")
                Text("Turn Health on later in Settings for the automatic score.").tCap()
            }
            Spacer(minLength: 0)
            continueButton()
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    // MARK: 10. Building

    private var buildItems: [String] {
        let split = Self.splits[days]?.0 ?? "Your split"
        return [recovery.hasData ? "Readiness baseline from \(recovery.nights.count) nights" : "Readiness from your morning check-in",
                "Starting weights from your lifts",
                "\(split), \(days) days",
                gym < 2 ? "Plate math for your \(Plates.text(bar)) lb bar" : "Swaps for bands and bodyweight"]
    }

    /// The plan builds in front of you: the week lays itself out day by
    /// day, each training day stamping in with its split and a light tap,
    /// while the steps behind it tick off. Continue arrives with the last
    /// day. Reduce Motion shows the finished week.
    private var buildingScreen: some View {
        let week = weekDays
        let landed = Int((built * Double(week.count)).rounded(.down))
        return VStack(alignment: .leading, spacing: Space.g6) {
            Spacer()
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name.isEmpty ? "Building your program" : "Building your program, \(name)").tCap()
                        .foregroundStyle(Sprint.coral)
                    Spacer()
                    Text("\(Int(built * 100))%").tCap().monospacedDigit()
                        .contentTransition(.numericText(value: built))
                }
                Text(built >= 1 ? "Your week is set" : "\(days) days a week")
                    .font(.display(48, .black)).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)

            weekGrid(week, landed: landed)

            VStack(alignment: .leading, spacing: Space.g3) {
                ForEach(Array(buildItems.enumerated()), id: \.offset) { i, item in
                    let on = built >= Double(i + 1) / Double(buildItems.count)
                    HStack(spacing: Space.g3) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(on ? Sprint.coralInk : Sprint.faint)
                            .frame(width: 22, height: 22)
                            .background(on ? Sprint.coral : Sprint.s2, in: .circle)
                            .scaleEffect(on ? 1 : 0.8)
                        Text(item).tSub().foregroundStyle(on ? .white : Sprint.faint)
                    }
                    .animation(Motion.uiTesting ? nil : .spring(duration: 0.3, bounce: 0.35), value: on)
                }
            }
            Spacer()
            continueButton()
                .opacity(built >= 1 ? 1 : 0)
                .offset(y: built >= 1 ? 0 : 12)
                .disabled(built < 1)
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
        .task { await build() }
        .sensoryFeedback(.success, trigger: built >= 1)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: landed)
    }

    /// Seven columns, Monday first. Training days drop in as coral tiles
    /// with their split; rest days stay quiet.
    private func weekGrid(_ week: [(String, String)], landed: Int) -> some View {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return HStack(spacing: 6) {
            ForEach(names, id: \.self) { d in
                let index = week.firstIndex { $0.0 == d }
                let on = index.map { $0 < landed } ?? false
                VStack(spacing: Space.g2) {
                    Text(String(d.prefix(1))).tCap().foregroundStyle(index == nil ? Sprint.faint : Sprint.muted)
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(index == nil ? Sprint.s1 : Sprint.s2)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Sprint.coral)
                            .scaleEffect(on ? 1 : 0.4)
                            .opacity(on ? 1 : 0)
                        if let index {
                            Text(week[index].1)
                                .font(.display(13, .black)).textCase(.uppercase)
                                .foregroundStyle(Sprint.coralInk)
                                .multilineTextAlignment(.center)
                                .lineLimit(2).minimumScaleFactor(0.7)
                                .padding(.horizontal, 3)
                                .opacity(on ? 1 : 0)
                        }
                    }
                    .frame(height: 112)
                    .animation(Motion.uiTesting ? nil : .spring(duration: 0.35, bounce: 0.4), value: on)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(index.map { "\(d), \(week[$0].1)" } ?? "\(d), rest")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("obWeekGrid")
    }

    private func build() async {
        if Motion.uiTesting || reduceMotion { built = 1; return }
        built = 0
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(55))
            if Task.isCancelled { return }
            withAnimation(.linear(duration: 0.05)) { built = min(1, built + 0.025) }
        }
    }

    // MARK: 11. Reveal

    /// Five-rep max to a one-rep estimate, then a goal 12 weeks out that
    /// grows less for people who have lifted longer.
    private var benchNow: Int { Int((Double(bench) * 1.13).rounded()) }
    private var benchGoal: Int {
        let growth = [1.12, 1.08, 1.05][min(experience, 2)]
        return Int((Double(benchNow) * growth / 5).rounded(.up)) * 5
    }
    private var goalMonth: String {
        (Calendar.current.date(byAdding: .weekOfYear, value: 12, to: .now) ?? .now).formatted(.dateTime.month(.wide))
    }
    private func firstSet(_ fiveRM: Int) -> Int { Int((Double(fiveRM) * 0.85 / 5).rounded()) * 5 }

    private var weekDays: [(String, String)] {
        switch days {
        case 2: [("Mon", "Full body"), ("Thu", "Full body")]
        case 3: [("Mon", "Full A"), ("Wed", "Full B"), ("Fri", "Full A")]
        case 5: [("Mon", "Upper"), ("Tue", "Lower"), ("Thu", "Push"), ("Fri", "Pull"), ("Sat", "Legs")]
        case 6: [("Mon", "Push"), ("Tue", "Pull"), ("Wed", "Legs"), ("Thu", "Push"), ("Fri", "Pull"), ("Sat", "Legs")]
        default: [("Mon", "Upper"), ("Tue", "Lower"), ("Thu", "Upper"), ("Fri", "Lower")]
        }
    }

    private var revealScreen: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            topBar
            VStack(alignment: .leading, spacing: Space.g1) {
                Text(name.isEmpty ? "Your 12 weeks" : "\(name), your 12 weeks").tCap().foregroundStyle(Sprint.coral)
                Text("Bench \(benchGoal) by \(goalMonth)").font(.display(36)).textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                ProjectionChart(now: benchNow, goal: benchGoal, month: goalMonth)
                    .frame(height: 140)
                Text("An estimate from your answers, not a promise. Adapt adjusts it as you train.").tCap()
            }
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            HStack(spacing: 6) {
                ForEach(Array(weekDays.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 2) {
                        Text(d.0).font(.caption2.weight(.semibold)).foregroundStyle(i == 0 ? Sprint.coralInk : Sprint.muted)
                        Text(d.1).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(i == 0 ? Sprint.coralInk : .white)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(i == 0 ? Sprint.coral : Sprint.s1, in: .rect(cornerRadius: Radius.small, style: .continuous))
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(weekDays.first?.0 ?? "Day 1"), first set").tCap()
                    Text("Bench 5 × 5").tTitle()
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(firstSet(bench))").font(.display(40, .heavy)).monospacedDigit().foregroundStyle(Sprint.coral)
                    Text("lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            continueButton("Start my program", id: "obStartProgram")
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    // MARK: 13. Save

    private var saveScreen: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            Spacer()
            VStack(alignment: .leading, spacing: Space.g3) {
                Image(systemName: "checkmark")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(Sprint.coralInk)
                    .frame(width: 56, height: 56)
                    .background(Sprint.coral, in: .circle)
                    .accessibilityHidden(true)
                Text("Saved on this iPhone").font(.display(36)).textCase(.uppercase)
                    .accessibilityAddTraits(.isHeader)
                Text("Nothing is uploaded, so it doesn't move to a new phone yet.").tSub()
            }
            // What was just saved, so the screen shows the program it's
            // protecting instead of a tick over empty space.
            VStack(spacing: 0) {
                savedRow("calendar", "Your program", "\(days) days a week, \(minutes) min sessions")
                savedRow("scalemass", "Starting weights", "Bench \(firstSet(bench)) lb to start")
                savedRow("list.bullet.rectangle", "Every set you log", "History, records and streaks", last: true)
            }
            .padding(.horizontal, Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .padding(.top, Space.g2)
            Spacer()
            if emailOpen {
                HStack(spacing: Space.g2) {
                    TextField("you@example.com", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, Space.g4)
                        .frame(height: 52)
                        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .accessibilityIdentifier("obEmail")
                    Button("Save") { advance() }
                        .buttonStyle(.sprint(.primary, .medium))
                        .disabled(!email.contains("@"))
                }
                .transition(.opacity)
            }
            VStack(spacing: Space.g2) {
                Button {
                    // Needs the Sign in with Apple capability on a paid
                    // developer account. Until then this keeps the program on the phone.
                    UserDefaults.standard.set(true, forKey: "wantsAppleAccount")
                    advance()
                } label: {
                    Label("Sign in with Apple", systemImage: "apple.logo")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(.white, in: .rect(cornerRadius: Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("obApple")
                if !emailOpen {
                    Button { emailOpen = true } label: {
                        Label("Continue with email", systemImage: "envelope")
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("obEmailOpen")
                }
                Button("Not now") { advance() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obNotNow")
                Text("Accounts are coming. An email you add stays on this iPhone only.").tCap()
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
        .animation(Motion.calm, value: emailOpen)
    }

    private func savedRow(_ icon: String, _ title: String, _ sub: String, last: Bool = false) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Sprint.coral)
                .frame(width: 34, height: 34)
                .background(Sprint.coralSoft, in: .rect(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).tTitle()
                Text(sub).tSub()
            }
            Spacer(minLength: 0)
            Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Sprint.faint)
        }
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Sprint.line).frame(height: 1).padding(.leading, 46) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: 14. First workout

    private var firstPlan: [(Exercise, String, Int?)] {
        let lib = ExerciseLibrary.named
        var out: [(Exercise, String, Int?)] = []
        if let e = lib("Bench Press") { out.append((e, "5 × 5", firstSet(bench))) }
        if let e = lib("Barbell Row") { out.append((e, "4 × 8", max(65, firstSet(bench) - 40))) }
        if let e = lib("Standing OHP") { out.append((e, "3 × 8", max(45, firstSet(bench) * 55 / 100 / 5 * 5))) }
        if let e = lib("Pull-Up") { out.append((e, "3 × max", nil)) }
        return out
    }

    private var firstWorkout: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            HStack(spacing: Space.g4) {
                ReadinessRing(value: recovery.hasData ? recovery.readiness : [55, 70, 85][min(manualSleep, 2)], size: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Day 1 · \(recovery.hasData ? recovery.verdict : "Train as planned")").tCap()
                    Text(weekDays.first?.1 ?? "Upper").font(.display(34)).textCase(.uppercase)
                }
            }
            .padding(.top, Space.g6)
            VStack(spacing: 0) {
                ForEach(Array(firstPlan.enumerated()), id: \.offset) { i, item in
                    Row(divider: i < firstPlan.count - 1) {
                        TitleSub(title: item.0.name, sub: item.1)
                    } trailing: {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(item.2.map(String.init) ?? "BW").font(.display(24, .heavy)).monospacedDigit()
                            if item.2 != nil { Text("lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
                        }
                    }
                }
            }
            .padding(.horizontal, Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))

            HStack(spacing: Space.g3) {
                Image(systemName: notificationsOn ? "checkmark" : "bell.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(notificationsOn ? Sprint.coralInk : Sprint.coral)
                    .frame(width: 36, height: 36)
                    .background(notificationsOn ? Sprint.coral : Sprint.coralSoft, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notificationsOn ? "Rest timer is on" : "Rest timer alerts?").tTitle()
                    Text(notificationsOn ? "It shows on your Lock Screen between sets." : "A buzz when your next set is up.").tSub()
                }
                .contentTransition(.opacity)
                Spacer(minLength: 0)
                if !notificationsOn {
                    Button("Allow") { Task { await allowNotifications() } }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("obAllowAlerts")
                }
            }
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: 16, style: .continuous))
            .animation(Motion.calm, value: notificationsOn)

            Spacer(minLength: 0)
            VStack(spacing: Space.g2) {
                continueButton("Start workout", id: "obStart") { finish(start: true) }
                Button("I'll start later") { finish(start: false) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("obLater")
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
        .sensoryFeedback(.success, trigger: notificationsOn)
    }

    private func allowNotifications() async {
        if Motion.uiTesting { notificationsOn = true; return }
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        notificationsOn = granted
        askedNotifications = true
    }

    private func finish(start: Bool) {
        FirstPlan.lifts = firstPlan.map { Lift.planned($0.0, scheme: $0.1, weight: $0.2) }
        done(start)
    }
}

/// The first workout the onboarding builds, handed to the logger once.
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

// MARK: - Pieces

/// Sleep as bars, HRV as a line over them, last night in coral.
struct NightsChart: View {
    let nights: [Night]

    var body: some View {
        let maxH = max(1, nights.compactMap(\.hrv).max() ?? 1)
        Chart {
            ForEach(nights) { n in
                BarMark(x: .value("Night", n.date, unit: .day), y: .value("Sleep", n.sleep), width: .ratio(0.55))
                    .foregroundStyle(n.id == nights.last?.id ? Sprint.coral : Sprint.s3)
                    .cornerRadius(5)
            }
            ForEach(nights.filter { $0.hrv != nil }) { n in
                // HRV drawn on the sleep scale so both fit one chart.
                LineMark(x: .value("Night", n.date, unit: .day), y: .value("HRV", (n.hrv ?? 0) / maxH * 9.5))
                    .foregroundStyle(.white)
                    .interpolationMethod(.catmullRom)
                    .symbol(.circle)
                    .symbolSize(24)
            }
        }
        .chartYScale(domain: 0...10)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow))
            }
        }
        .accessibilityLabel("Sleep and HRV, last \(nights.count) nights")
    }
}

/// Bench now, the goal, and an easing curve between them over 12 weeks.
struct ProjectionChart: View {
    let now: Int
    let goal: Int
    let month: String

    private var points: [(Int, Double)] {
        (0...12).map { w in (w, Double(now) + Double(goal - now) * (1 - pow(1 - Double(w) / 12, 1.6))) }
    }

    var body: some View {
        Chart {
            RuleMark(y: .value("Goal", goal))
                .foregroundStyle(Sprint.faint)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: .top, alignment: .leading) { Text("\(goal) goal").tCap() }
            ForEach(points, id: \.0) { p in
                AreaMark(x: .value("Week", p.0), yStart: .value("Base", Double(now) - 6), yEnd: .value("Bench", p.1))
                    .foregroundStyle(LinearGradient(colors: [Sprint.coral.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Week", p.0), y: .value("Bench", p.1))
                    .foregroundStyle(Sprint.coral)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            PointMark(x: .value("Week", 0), y: .value("Bench", now))
                .foregroundStyle(.white)
                .annotation(position: .bottom, alignment: .leading) { Text("Now \(now)").tCap() }
            PointMark(x: .value("Week", 12), y: .value("Bench", goal))
                .foregroundStyle(Sprint.coral)
                .symbolSize(90)
                .annotation(position: .bottom, alignment: .trailing) { Text(month).tCap() }
        }
        .chartYScale(domain: Double(now - 6)...Double(goal + 6))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Bench from \(now) now to \(goal) by \(month)")
    }
}

/// Readiness ring, green when ready to push, amber when it eases off.
struct ReadinessRing: View {
    let value: Int
    var size: CGFloat = 76

    private var tint: Color { value >= 75 ? Sprint.green : value >= 60 ? .white : Sprint.amber }

    var body: some View {
        ZStack {
            Circle().stroke(Sprint.s3, lineWidth: size * 0.1)
            Circle()
                .trim(from: 0, to: Double(value) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(value)").font(.display(size * 0.36, .heavy)).monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Readiness \(value)")
    }
}

private struct LegendLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8)).foregroundStyle(Sprint.coral)
            configuration.title.tCap()
        }
    }
}

/// First run: the glow story, then the fourteen screens. Tapping Start
/// workout at the end opens the logger on the plan they just built.
struct FirstRunView: View {
    let done: () -> Void
    @Environment(WorkoutSession.self) private var session
    @State private var storyDone = false

    var body: some View {
        Group {
            if storyDone {
                OnboardingFlow { startNow in
                    UserDefaults.standard.set(false, forKey: "firstWorkoutDone")
                    TrainingLog.startFresh()
                    LiftHistory.erase()
                    SavedWorkout.delete()
                    if startNow, !FirstPlan.lifts.isEmpty {
                        session.lifts = FirstPlan.lifts
                        session.start()
                    }
                    done()
                }
                .transition(.opacity)
            } else {
                OnboardingView { withAnimation(Motion.calm) { storyDone = true } }
                    .transition(.opacity)
            }
        }
    }
}
