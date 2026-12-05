import Charts
import SwiftUI
import UserNotifications

/// The thirteen first-run screens after the glow story: seven quick
/// questions, Apple Health, your real nights, the build, the plan, the soft
/// paywall and the first workout. Answers stay on the phone.
struct OnboardingFlow: View {
    /// true when they tapped Start workout on the last screen.
    let done: (_ startNow: Bool) -> Void

    enum Step: Int, CaseIterable {
        case welcome, name, goal, experience, days, equipment, lifts, health, recovery, building, reveal, paywall, first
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
    @State private var recovery = Recovery.shared
    @State private var built = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var askedNotifications = false
    @State private var notificationsOn = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        ZStack {
            Color.clear.bruutBackground().ignoresSafeArea()
            screen
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
        }
        .sprintAnimation(Motion.glide, value: step)
    }

    @ViewBuilder private var screen: some View {
        switch step {
        case .welcome: welcome
        case .name: question("What should we call you?", sub: "Your plan uses it.") { nameField }
        case .goal: question("What are you training for?") {
            cards(Self.goals, glyphs: Self.goalGlyphs, selection: $goal, id: "goal")
        }
        case .experience: question("How long have you been lifting?") {
            cards(Self.experienceLevels, glyphs: Self.experienceGlyphs, selection: $experience, id: "exp")
        }
        case .days: question("How many days a week?") { daysPicker }
        case .equipment: question("Where do you lift?") { equipmentPicker }
        case .lifts: question("What can you lift for 5?", sub: "Five clean reps, in pounds. A guess is fine.") { liftsPicker }
        case .health: healthPrimer
        case .recovery: recoveryScreen
        case .building: buildingScreen
        case .reveal: revealScreen
        case .paywall:
            PaywallView(lead: name.isEmpty ? "Your bench plan is ready" : "\(name), your bench plan is ready",
                        onClose: { go(.first) }, onBought: { go(.first) })
        case .first: firstWorkout
        }
    }

    private func go(_ next: Step) {
        forward = next.rawValue > step.rawValue
        nameFocused = false
        if next != step { Feel.selection() }
        step = next
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) { go(next) }
    }

    // MARK: Frame

    /// The seven questions, for the progress segments and the step tag.
    private static let questionCount = 7

    /// One question: the top row, one display title with a muted line
    /// under it, the step's content, and CONTINUE, the step's one primary.
    private func question<Content: View>(_ title: String, sub: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            heading(title, sub: sub)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g5)
            content()
            Spacer(minLength: Space.g4)
            continueButton()
        }
        .padding(.horizontal, Space.g4)
    }

    /// A step's title: 44 for a question, 34 where the screen is busy.
    private func heading(_ title: String, sub: String? = nil, hero: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(title)
                .font(hero ? Font.displayHero : Font.displayTitle)
                .textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let sub {
                Text(sub)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Progress segments in white (done) and white 16% (to come), then the
    /// back button and the muted step tag.
    private var topBar: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let n = step.question {
                HStack(spacing: Space.g1) {
                    ForEach(1...Self.questionCount, id: \.self) { i in
                        Capsule()
                            .fill(i <= n ? Color.white : Color.white.opacity(0.16))
                            .frame(height: 4)
                    }
                }
                .padding(.top, 6)
                .accessibilityHidden(true)
            }
            HStack(spacing: Space.g3) {
                Button { if let back = Step(rawValue: step.rawValue - 1) { go(back) } } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 40, height: 40)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: Space.minHit, height: Space.minHit)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("obBack")
                Spacer(minLength: Space.g2)
                if let n = step.question {
                    Text("Step \(n) of \(Self.questionCount)")
                        .boardTag(14)
                        .foregroundStyle(Sprint.muted)
                        .monospacedDigit()
                        .accessibilityLabel("Question \(n) of \(Self.questionCount)")
                }
            }
            .frame(height: Space.minHit)
            .padding(.top, Space.g1)
        }
    }

    /// The step's one primary action, in the kit's inset style (56 tall,
    /// r14). The kit insets it 12; pulled out 12 here, it sits 16 from the
    /// screen's edges like the content above it.
    private func continueButton(_ title: String = "Continue", id: String = "obContinue", action: (() -> Void)? = nil) -> some View {
        ActionButton(title: title) { if let action { action() } else { advance() } }
            .accessibilityIdentifier(id)
            .padding(.horizontal, -Space.g3)
    }

    // MARK: 1. Welcome

    private var welcome: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            Spacer()
            VStack(alignment: .leading, spacing: Space.g3) {
                BrandWordmark(height: 60)
                Text("Lift heavy. Log fast.\nIt reads your recovery.")
                    .font(.headline)
                    .foregroundStyle(Color.white.opacity(0.75))
            }
            VStack(spacing: 0) {
                BoardRow(icon: "heart.fill", title: "Readiness on day one", detail: "From the sleep and HRV your iPhone already has.")
                BoardRow(icon: "dumbbell.fill", title: "The weight, picked for you", detail: "Every set starts at a number. Tap to log it.")
                BoardRow(icon: "circle.grid.2x2.fill", title: "Plates per side, done", detail: "For your bar and the plates your gym has.", divider: false)
            }
            .padding(.vertical, Space.g1)
            .boardCard()
            Spacer()
            ActionButton(title: "Get started") { advance() }
                .accessibilityIdentifier("obGetStarted")
                .padding(.horizontal, -Space.g3)
        }
        .padding(.horizontal, Space.g4)
    }

    // MARK: 2. Name

    private var nameField: some View {
        TextField("Your first name", text: $name)
            .font(.displayScreen)
            .tint(Color.white)
            .textContentType(.givenName)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.continue)
            .focused($nameFocused)
            .onSubmit { advance() }
            .padding(.horizontal, Space.g4)
            .frame(height: 64)
            .boardCard(radius: Radius.control)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 2)
                    .opacity(nameFocused ? 1 : 0)
            }
            .accessibilityIdentifier("obName")
            .onAppear { if !Motion.uiTesting { nameFocused = true } }
    }

    // MARK: 3, 4. Cards

    static let goals: [(String, String)] = [("Get stronger", "Heavier lifts on the big three"), ("Build muscle", "More sets where you need them"),
                                            ("Lose fat, keep muscle", "Train hard, eat a little less"), ("Show up", "A plan that fits a busy week")]
    static let experienceLevels: [(String, String)] = [("Under a year", "Form cues on every lift"), ("1 to 3 years", "Steady weekly jumps"), ("3 years or more", "Waves, heavy days and deloads")]

    private static let goalGlyphs: [OptionGlyph] = [.equipment(.barbell), .symbol("figure.strengthtraining.traditional"),
                                                    .symbol("flame.fill"), .symbol("calendar")]
    private static let experienceGlyphs: [OptionGlyph] = [.symbol("gauge.with.dots.needle.0percent"),
                                                          .symbol("gauge.with.dots.needle.50percent"),
                                                          .symbol("gauge.with.dots.needle.100percent")]

    /// Pick one: the options as rows on one board.
    private func cards(_ list: [(String, String)], glyphs: [OptionGlyph], selection: Binding<Int>, id: String) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, item in
                OptionRow(title: item.0, detail: item.1,
                          glyph: glyphs.indices.contains(i) ? glyphs[i] : .symbol("circle"),
                          on: selection.wrappedValue == i, divider: i < list.count - 1) {
                    guard selection.wrappedValue != i else { return }
                    Feel.selection()
                    selection.wrappedValue = i
                }
                .accessibilityIdentifier("\(id)-\(i)")
            }
        }
        .boardCard()
        .sprintAnimation(Motion.snap, value: selection.wrappedValue)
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
            HStack(spacing: Space.tile) {
                ForEach(2...6, id: \.self) { d in dayKey(d) }
            }
            VStack(alignment: .leading, spacing: Space.g2) {
                Text("About how long?").tCap()
                SegmentedTrack(options: [45, 60, 75], selected: minutes, title: { "\($0) min" },
                               identifier: { "minutes-\($0)" }, label: "Session length") { minutes = $0 }
            }
            if let split = Self.splits[days] {
                splitBoard(split)
            }
        }
        .sprintAnimation(Motion.glide, value: days)
    }

    /// One day count. Picked is white with a black numeral; never the primary.
    private func dayKey(_ d: Int) -> some View {
        let on = days == d
        return Button {
            guard days != d else { return }
            Feel.selection()
            days = d
        } label: {
            Text("\(d)")
                .font(.numeralTile)
                .foregroundStyle(on ? Color.black : Color.white)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(on ? Color.white : Color.white.opacity(0.08), in: .rect(cornerRadius: Radius.control, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(d) days")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("days-\(d)")
    }

    private func splitBoard(_ split: (String, String)) -> some View {
        Board("Your split") {
            Text("\(days) days").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            HStack(alignment: .top, spacing: Space.g3) {
                OptionGlyph.symbol("calendar").tile
                VStack(alignment: .leading, spacing: 2) {
                    Text(split.0).tTitle().contentTransition(.opacity)
                    Text(split.1).tSub().contentTransition(.opacity)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: 6. Equipment

    private static let gymKinds: [(String, String, EquipmentGlyph.Kind)] = [
        ("Gym", "Barbells, racks, cables and machines", .barbell),
        ("Home gym", "A rack and what's in your garage", .rack),
        ("Bands only", "Bands and bodyweight", .bands),
    ]

    private var equipmentPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(spacing: 0) {
                    ForEach(Array(Self.gymKinds.enumerated()), id: \.offset) { i, g in
                        OptionRow(title: g.0, detail: g.1, glyph: .equipment(g.2), on: gym == i,
                                  divider: i < Self.gymKinds.count - 1) {
                            guard gym != i else { return }
                            Feel.selection()
                            gym = i
                        }
                        .accessibilityIdentifier("gym-\(i)")
                    }
                }
                .boardCard()
                if gym < 2 {
                    barAndPlates
                        .transition(.opacity)
                    if gym == 1 { homeGymGrid.transition(.opacity) }
                } else {
                    Text("Bruut will build around bands and bodyweight, with dumbbell and kettlebell swaps when you have them.").tSub()
                }
            }
            .sprintAnimation(Motion.glide, value: gym)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    private var barAndPlates: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Your bar").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Picker("Bar", selection: $bar) {
                    ForEach([45.0, 35.0, 33.0, 25.0, 15.0], id: \.self) { Text("\(Plates.text($0)) lb").tag($0) }
                }
                .tint(Sprint.muted)
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Plates you can use").tTitle()
                HStack(spacing: Space.tile) {
                    ForEach(Loading.allPlates, id: \.self) { p in plateKey(p) }
                }
                Text("The plate loader only uses what you tap. Dumbbells and stacks are in Settings.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .boardCard()
    }

    /// One plate size. Owned is a white key with a black number.
    private func plateKey(_ p: Double) -> some View {
        let on = Loading.plates.contains(p)
        return Button {
            var list = Loading.plates
            if let i = list.firstIndex(of: p) { if list.count > 1 { list.remove(at: i) } } else { list.append(p) }
            let before = platesText
            Loading.storePlates(list)
            platesText = UserDefaults.standard.string(forKey: Loading.platesKey) ?? ""
            if platesText != before { Feel.selection() }
        } label: {
            Text(Plates.text(p))
                .font(.numeralMicro)
                .foregroundStyle(on ? Color.black : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Color.white : Color.white.opacity(0.08), in: .rect(cornerRadius: Radius.key, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.key, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Plates.text(p)) lb plates")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Home gym: what's in the garage, so lifts that need a missing rack or
    /// bench are marked in the library. Owned is a white tile.
    private var homeGymGrid: some View {
        let have = HomeKit.have(homeKit)
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("What's in your gym?").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("\(have.count) of \(HomeKit.choices.count)").boardTag(14).foregroundStyle(Sprint.muted)
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.tile), count: 3), spacing: Space.tile) {
                    ForEach(HomeKit.choices, id: \.self) { k in homeKey(k, have: have) }
                }
                Text("Lifts that need something you don't have are marked in the library, so you know before you pick them.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .boardCard()
    }

    private func homeKey(_ k: EquipmentGlyph.Kind, have: Set<EquipmentGlyph.Kind>) -> some View {
        let on = have.contains(k)
        return Button {
            var next = have
            if on { next.remove(k) } else { next.insert(k) }
            Feel.selection()
            homeKit = HomeKit.text(next)
        } label: {
            VStack(spacing: 6) {
                EquipmentIcon(kind: k, filled: on, size: 22)
                Text(k.title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Color.black : Sprint.muted)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(on ? Color.white : Color.white.opacity(0.06), in: .rect(cornerRadius: Radius.key, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.key, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(k.title)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("home-\(k.rawValue)")
    }

    // MARK: 7. Lifts

    private var liftsPicker: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            VStack(spacing: 0) {
                liftRow("Bench", value: $bench, divider: true)
                liftRow("Squat", value: $squat, divider: true)
                liftRow("Deadlift", value: $deadlift, divider: false)
            }
            .boardCard()
            Text("Not sure? Week one finds them for you.").tCap()
        }
    }

    private func liftRow(_ title: String, value: Binding<Int>, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            Text(title).tTitle()
            Spacer(minLength: Space.g2)
            stepper("minus", "Less \(title.lowercased())") { nudge(value, by: -5) }
            Text("\(value.wrappedValue)")
                .font(.numeralTile)
                .foregroundStyle(Color.white)
                .frame(minWidth: 64)
                .contentTransition(.numericText(value: Double(value.wrappedValue)))
            stepper("plus", "More \(title.lowercased())") { nudge(value, by: 5) }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 64)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
    }

    /// Five pounds up or down, kept between 45 and 900, with one tick.
    private func nudge(_ value: Binding<Int>, by step: Int) {
        let next = min(900, max(45, value.wrappedValue + step))
        guard next != value.wrappedValue else { return }
        Feel.selection()
        value.wrappedValue = next
    }

    private func stepper(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 36, height: 36)
                .background(Sprint.s2, in: .circle)
                .frame(width: Space.minHit, height: Space.minHit)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    // MARK: 8. Health primer

    private var healthPrimer: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            VStack(alignment: .leading, spacing: Space.g4) {
                Image(systemName: "heart.fill")
                    .font(.title.weight(.bold))
                    .foregroundStyle(Color(red: 1, green: 0.22, blue: 0.4))
                    .frame(width: 64, height: 64)
                    .background(Color.white, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .accessibilityHidden(true)
                heading("Readiness from day one",
                        sub: "Bruut reads the sleep, HRV and resting heart rate your iPhone and Watch already saved. With a few nights there, you get a score today.",
                        hero: false)
                Board("Apple Health") {
                    Text("On this iPhone").boardTag(14).foregroundStyle(Sprint.muted)
                } content: {
                    BoardRow(icon: "moon.fill", title: "Sleep", detail: "Short night, lighter target", value: "Read")
                    BoardRow(icon: "waveform.path.ecg", title: "HRV and resting HR", detail: "Sets your readiness", value: "Read")
                    BoardRow(icon: "dumbbell.fill", title: "Workouts", detail: "Lifts count in Fitness", value: "Write", divider: false)
                }
            }
            .padding(.top, Space.g2)
            Spacer(minLength: Space.g4)
            continueButton { Task { await recovery.connect(); go(.recovery) } }
            Text("Apple asks next. Change it any time in Settings.")
                .tCap()
                .frame(maxWidth: .infinity)
                .padding(.bottom, Space.g2)
        }
        .padding(.horizontal, Space.g4)
    }

    // MARK: 9. Recovery

    private var recoveryScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            recoveryBody
                .padding(.top, Space.g2)
            Spacer(minLength: Space.g4)
            continueButton()
        }
        .padding(.horizontal, Space.g4)
    }

    @ViewBuilder private var recoveryBody: some View {
        if let today = recovery.today {
            VStack(alignment: .leading, spacing: Space.g4) {
                heading("Your last \(recovery.recentNights.count) nights", sub: "Bars are sleep. The line is HRV.", hero: false)
                VStack(alignment: .leading, spacing: Space.g3) {
                    NightsChart(nights: recovery.recentNights)
                        .frame(height: 150)
                    nightsLegend
                }
                .padding(14)
                .boardCard()
                readinessBoard(today)
            }
        } else {
            // No readiness yet: say why and what happens meanwhile.
            // Never a number made up from an answer.
            VStack(alignment: .leading, spacing: Space.g4) {
                heading("Readiness comes later", sub: recovery.emptyState.detail, hero: false)
                Text("Until then, your plan runs as written and weights come from your logs.").tCap()
            }
        }
    }

    private var nightsLegend: some View {
        HStack(spacing: Space.g4) {
            legendItem("square.fill", String(format: "Sleep %.1f h avg", recovery.sleepAverage), tint: Color.white)
            if recovery.hrvAverage > 0 {
                legendItem("circle.fill", "HRV \(Int(recovery.hrvAverage.rounded())) ms avg", tint: Sprint.steelInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legendItem(_ icon: String, _ text: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 8)).foregroundStyle(tint).accessibilityHidden(true)
            Text(text).tCap()
        }
    }

    /// Readiness as a state: the call in its colour (green Ready, amber
    /// Hold or Back off), the reason under it, and the score as a white
    /// number beside its gauge disc. A score is not progress: no ring.
    private func readinessBoard(_ today: TodayReadiness) -> some View {
        let gauge = ReadinessMark.gauge(today.score)
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Readiness today").boardTag()
            } trailing: {
                EmptyView()
            }
            StateHeadline(kind: gauge.kind, title: today.band.word, line: today.why, size: .foot) {
                ReadinessMark(score: today.score)
            }
        }
        .boardCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("obReadiness")
    }

    // MARK: 10. Building

    private var buildItems: [String] {
        let split = Self.splits[days]?.0 ?? "Your split"
        return [recovery.hasData ? "Readiness baseline from \(recovery.nights.count) nights" : "Readiness after a few nights of Apple Health sleep",
                "Starting weights from your lifts",
                "\(split), \(days) days",
                gym < 2 ? "Plate math for your \(Plates.text(bar)) lb bar" : "Swaps for bands and bodyweight"]
    }

    /// The plan builds in front of you: the week lays itself out day by
    /// day, each training day stamping in with its split and a light tap,
    /// while the steps behind it tick off in green. Continue arrives with
    /// the last day. Reduce Motion shows the finished week.
    private var buildingScreen: some View {
        let week = weekDays
        let landed = Int((built * Double(week.count)).rounded(.down))
        let finished = built >= 1
        return VStack(alignment: .leading, spacing: Space.g6) {
            Spacer()
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name.isEmpty ? "Building your program" : "Building your program, \(name)").tCap()
                    Spacer()
                    Text("\(Int(built * 100))%").tCap().monospacedDigit()
                        .contentTransition(.numericText(value: built))
                }
                Text(finished ? "Your week is set" : "\(days) days a week")
                    .font(.displayHero).textCase(.uppercase)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)

            weekGrid(week, landed: landed)

            buildChecklist

            Spacer()
            continueButton()
                .opacity(finished ? 1 : 0)
                .offset(y: finished ? 0 : 12)
                .disabled(!finished)
        }
        .padding(.horizontal, Space.g4)
        .task { await build() }
        .onChange(of: landed) { old, new in
            if new > old { Feel.rollTick() }
        }
        .onChange(of: finished) { _, done in
            if done { Feel.success() }
        }
    }

    private var buildChecklist: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            ForEach(Array(buildItems.enumerated()), id: \.offset) { i, item in
                let on = built >= Double(i + 1) / Double(buildItems.count)
                HStack(spacing: Space.g3) {
                    ZStack {
                        Circle()
                            .strokeBorder(Sprint.s3, lineWidth: 2)
                            .opacity(on ? 0 : 1)
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(Sprint.done)
                            .opacity(on ? 1 : 0)
                    }
                    .frame(width: 22, height: 22)
                    .scaleEffect(on ? 1 : 0.8)
                    .accessibilityHidden(true)
                    Text(item)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(on ? Color.white : Sprint.faint)
                }
                .sprintAnimation(Motion.snap, value: on)
            }
        }
    }

    /// Seven columns, Monday first. Training days stamp in with a white
    /// outline and their split; rest days stay quiet.
    private func weekGrid(_ week: [(String, String)], landed: Int) -> some View {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return HStack(spacing: Space.tile) {
            ForEach(names, id: \.self) { d in
                let index = week.firstIndex { $0.0 == d }
                let on = index.map { $0 < landed } ?? false
                VStack(spacing: Space.g2) {
                    Text(String(d.prefix(1))).tCap()
                    weekTile(index.map { week[$0].1 }, on: on)
                        .frame(height: 112)
                        .sprintAnimation(Motion.snap, value: on)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(index.map { "\(d), \(week[$0].1)" } ?? "\(d), rest")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("obWeekGrid")
    }

    /// One day of the building week: a quiet cell, and for a training day
    /// a white outline and its split stamping in over it.
    private func weekTile(_ split: String?, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        return ZStack {
            shape.fill(split == nil ? BoardPalette.restCell : Sprint.s2)
            shape
                .fill(Color.white.opacity(0.08))
                .overlay { shape.strokeBorder(Color.white, lineWidth: 1.5) }
                .scaleEffect(on ? 1 : 0.4)
                .opacity(on ? 1 : 0)
            if let split {
                Text(split)
                    .font(.display(13, .black)).textCase(.uppercase)
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .padding(.horizontal, 3)
                    .opacity(on ? 1 : 0)
            }
        }
    }

    private func build() async {
        if Motion.uiTesting || reduceMotion { built = 1; return }
        built = 0
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(55))
            if Task.isCancelled { return }
            // A steady progress tick, linear on purpose: kept off the springs.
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
        VStack(alignment: .leading, spacing: 0) {
            topBar
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(name.isEmpty ? "Your 12 weeks" : "\(name), your 12 weeks").tCap()
                    // The one stamped headline in onboarding: it lands once the
                    // screen has slid in.
                    Text("Bench \(benchGoal) by \(goalMonth)")
                        .font(.displayTitle).textCase(.uppercase)
                        .fixedSize(horizontal: false, vertical: true)
                        .stampIn(delay: .milliseconds(320))
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: Space.g2) {
                    ProjectionChart(now: benchNow, goal: benchGoal, month: goalMonth)
                        .frame(height: 140)
                    Text("An estimate from your answers, not a promise. Adapt adjusts it as you train.").tCap()
                }
                .padding(14)
                .boardCard()
                revealWeek
                firstSetBoard
            }
            .padding(.top, Space.g2)
            Spacer(minLength: Space.g4)
            continueButton("Start my program", id: "obStartProgram")
        }
        .padding(.horizontal, Space.g4)
    }

    /// The training days, day one outlined in white.
    private var revealWeek: some View {
        HStack(spacing: Space.tile) {
            ForEach(Array(weekDays.enumerated()), id: \.offset) { i, d in
                let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                VStack(spacing: 2) {
                    Text(d.0).font(.caption2.weight(.semibold)).foregroundStyle(i == 0 ? Color.white : Sprint.muted)
                    Text(d.1).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Color.white)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color.white.opacity(0.06), in: shape)
                .overlay { shape.strokeBorder(Color.white, lineWidth: 1.5).opacity(i == 0 ? 1 : 0) }
            }
        }
    }

    private var firstSetBoard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(weekDays.first?.0 ?? "Day 1"), first set").tCap()
                Text("Bench 5 × 5").tTitle()
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(firstSet(bench))").font(.numeralBig).foregroundStyle(Color.white)
                Text("lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
        }
        .padding(14)
        .boardCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: 13. First workout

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
        VStack(alignment: .leading, spacing: Space.g4) {
            firstHeader
                .padding(.top, Space.g6)
            firstPlanBoard
            alertsBoard
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                continueButton("Start workout", id: "obStart") { finish(start: true) }
                Button("I'll start later") { finish(start: false) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: Space.minHit)
                    .accessibilityIdentifier("obLater")
                Text("Saved on this iPhone. Nothing is uploaded.").tCap()
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.bottom, Space.g2)
    }

    /// Day one's name, with readiness on the right as a white number and
    /// its gauge disc, or the steel "nothing yet" disc when there is none
    /// (the day runs as written).
    private var firstHeader: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Day 1 · \(recovery.today?.band.word ?? "As written")").tCap()
                Text(weekDays.first?.1 ?? "Upper")
                    .font(.displayHero)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: Space.g2)
            if let today = recovery.today {
                ReadinessMark(score: today.score, size: .hero)
            } else {
                DiscGlyph(kind: .neutral, size: .hero)
            }
        }
    }

    private var firstPlanBoard: some View {
        let plan = firstPlan
        return Board("First workout") {
            Text("\(plan.count) lifts").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            ForEach(Array(plan.enumerated()), id: \.offset) { i, item in
                HStack(spacing: Space.g3) {
                    TitleSub(title: item.0.name, sub: item.1)
                    Spacer(minLength: Space.g2)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(item.2.map(String.init) ?? "BW").font(.numeralRow).foregroundStyle(Color.white)
                        if item.2 != nil { Text("lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 56)
                .overlay(alignment: .bottom) {
                    if i < plan.count - 1 { BoardRule().padding(.leading, 14) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var alertsBoard: some View {
        HStack(spacing: Space.g3) {
            if notificationsOn {
                DiscGlyph(kind: .trained, size: .row)
            } else {
                Image(systemName: "bell.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(Sprint.s2, in: .circle)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(notificationsOn ? "Rest timer is on" : "Rest timer alerts?").tTitle()
                Text(notificationsOn ? "It shows on your Lock Screen between sets." : "A buzz when your next set is up.").tSub()
            }
            .contentTransition(.opacity)
            Spacer(minLength: 0)
            if !notificationsOn {
                Button("Allow") { Task { await allowNotifications() } }
                    .buttonStyle(.sprint(.quiet, .small))
                    .accessibilityIdentifier("obAllowAlerts")
            }
        }
        .padding(14)
        .boardCard()
        .sprintAnimation(Motion.glide, value: notificationsOn)
    }

    private func allowNotifications() async {
        if Motion.uiTesting { notificationsOn = true; return }
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { Feel.success() }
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

/// The 40 pt glyph tile on an onboarding option: an SF Symbol or one of
/// Bruut's equipment glyphs, white on the control grey.
private enum OptionGlyph {
    case symbol(String)
    case equipment(EquipmentGlyph.Kind)

    var tile: some View {
        glyph
            .foregroundStyle(Color.white)
            .frame(width: 40, height: 40)
            .background(Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        switch self {
        case .symbol(let name):
            Image(systemName: name).font(.body.weight(.bold))
        case .equipment(let kind):
            EquipmentIcon(kind: kind, size: 22)
        }
    }
}

/// One option on an onboarding board: the glyph tile, a title and a
/// detail, and a check tile on the right. Picked: the check tile turns
/// white with a black check, and the row gets a white-6% fill with a white
/// outline (every option board is pick-one). Never the primary.
private struct OptionRow: View {
    let title: String
    let detail: String
    let glyph: OptionGlyph
    let on: Bool
    var divider = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.g3) {
                glyph.tile
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tTitle().foregroundStyle(Color.white)
                    Text(detail).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Space.g2)
                CheckTile(on: on)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g2)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background { picked }
            .overlay(alignment: .bottom) {
                if divider { BoardRule().padding(.leading, 14) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The picked row: white 6% and a white outline, 4 in from the row.
    private var picked: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        return shape
            .fill(Color.white.opacity(0.06))
            .overlay { shape.strokeBorder(Color.white, lineWidth: 1.5) }
            .padding(Space.g1)
            .opacity(on ? 1 : 0)
    }
}

/// The 30 pt check tile: white with a black check when picked, white 8%
/// and empty when not.
private struct CheckTile: View {
    let on: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                .fill(on ? Color.white : Color.white.opacity(0.08))
            Image(systemName: "checkmark")
                .font(.footnote.weight(.heavy))
                .foregroundStyle(Color.black)
                .opacity(on ? 1 : 0)
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}

/// Readiness as the board language draws it: the score as a white number
/// beside its gauge disc (green up for Ready, amber pause for Hold, amber
/// down on a hatched disc for Back off). A score is not progress, so it is
/// never a ring.
struct ReadinessMark: View {
    let score: Int
    var size: MarkSize = .row

    static func gauge(_ score: Int) -> ReadinessGauge {
        switch ReadinessBand(score: score) {
        case .ready: .ready
        case .hold: .hold
        case .backOff: .backOff
        }
    }

    var body: some View {
        HStack(spacing: Space.g2) {
            Text("\(score)")
                .font(size == .hero ? Font.numeralBig : Font.numeralTile)
                .foregroundStyle(Color.white)
            GaugeDisc(gauge: Self.gauge(score), size: size)
        }
        .accessibilityElement()
        .accessibilityLabel("Readiness \(score)")
    }
}

/// Sleep as bars, HRV as a steel line over them, last night in white.
struct NightsChart: View {
    let nights: [Night]

    var body: some View {
        let maxH = max(1, nights.compactMap(\.hrv).max() ?? 1)
        let lastID = nights.last?.id
        let lastBar = Color.white
        let bar = Color.white.opacity(0.22)
        let hrv = Sprint.steelInk
        let corner = Radius.micro
        Chart {
            ForEach(nights) { n in
                BarMark(x: .value("Night", n.date, unit: .day), y: .value("Sleep", n.sleep), width: .ratio(0.55))
                    .foregroundStyle(n.id == lastID ? lastBar : bar)
                    .cornerRadius(corner)
            }
            ForEach(nights.filter { $0.hrv != nil }) { n in
                // HRV drawn on the sleep scale so both fit one chart.
                LineMark(x: .value("Night", n.date, unit: .day), y: .value("HRV", (n.hrv ?? 0) / maxH * 9.5))
                    .foregroundStyle(hrv)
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

/// Bench now, the goal, and an easing curve between them over 12 weeks,
/// drawn in white.
struct ProjectionChart: View {
    let now: Int
    let goal: Int
    let month: String

    private var points: [(Int, Double)] {
        (0...12).map { w in (w, Double(now) + Double(goal - now) * (1 - pow(1 - Double(w) / 12, 1.6))) }
    }

    var body: some View {
        let ink = Color.white
        let area = LinearGradient(colors: [Color.white.opacity(0.16), .clear], startPoint: .top, endPoint: .bottom)
        let rule = Sprint.faint
        Chart {
            RuleMark(y: .value("Goal", goal))
                .foregroundStyle(rule)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: .top, alignment: .leading) { Text("\(goal) goal").tCap() }
            ForEach(points, id: \.0) { p in
                AreaMark(x: .value("Week", p.0), yStart: .value("Base", Double(now) - 6), yEnd: .value("Bench", p.1))
                    .foregroundStyle(area)
                LineMark(x: .value("Week", p.0), y: .value("Bench", p.1))
                    .foregroundStyle(ink)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            PointMark(x: .value("Week", 0), y: .value("Bench", now))
                .foregroundStyle(ink)
                .annotation(position: .bottom, alignment: .leading) { Text("Now \(now)").tCap() }
            PointMark(x: .value("Week", 12), y: .value("Bench", goal))
                .foregroundStyle(ink)
                .symbolSize(90)
                .annotation(position: .bottom, alignment: .trailing) { Text(month).tCap() }
        }
        .chartYScale(domain: Double(now - 6)...Double(goal + 6))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Bench from \(now) now to \(goal) by \(month)")
    }
}

/// First run: the glow story, then the thirteen screens. Tapping Start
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
                    // The first workout becomes today's plan, saved, so Start
                    // opens it after a relaunch and again after it's done.
                    if !FirstPlan.lifts.isEmpty, startNow || !Motion.uiTesting {
                        session.adoptPlan(FirstPlan.lifts)
                    }
                    if startNow, !FirstPlan.lifts.isEmpty {
                        session.start()
                    }
                    done()
                }
                .transition(.opacity)
            } else {
                OnboardingView { withAnimation(Motion.glide) { storyDone = true } }
                    .transition(.opacity)
            }
        }
    }
}
