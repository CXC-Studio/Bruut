import SwiftUI

/// You, and how Bruut is set up for you. Opens from the avatar on any tab
/// as one full screen over the tabs (design/bruut-ahead/DESIGN.md,
/// "Profile"): flat black, no nav, the × where the avatar was. Your photo,
/// name and three numbers, then three short groups of settings. Records,
/// badges, the heatmap, maxes and recaps live on Progress, not here, and
/// there's no white button.
struct ProfileView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("userName") private var name = ""
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Recovery.offKey) private var healthOff = false
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage("restMain") private var rest = 150
    @AppStorage(Feel.hapticsKey) private var haptics = true
    @State private var store = Store.shared
    @State private var icons = AppIconStore.shared
    @State private var water = WaterStore.shared
    @State private var steps = StepsStore.shared
    @State private var paywall = false
    @State private var editing = false
    @Environment(\.openURL) private var openURL
    let close: () -> Void

    var body: some View {
        // The same numbers as Progress, read at the same moment.
        let now = HomeDemo.now
        let logs = TrainingLog.logs.filter { $0.date <= now }
        let summary = TrainingLog.summary(now: now)
        let plates = PlateWall.current(now: now).filter { $0.date <= now }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 8)
                ProfileHeader(name: name, since: since(logs),
                              stats: headerStats(logs: logs, plates: plates, summary: summary)) {
                    editing = true
                }
                .padding(.bottom, 22)
                VStack(spacing: 10) {
                    training
                    app
                    account
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .statusFade()
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $editing) { EditProfileSheet() }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
    }

    /// The × top LEFT, the standard place (DESIGN.md, "Back, close and
    /// minimise"), then "Sun, Dec 6 · Profile".
    private var header: some View {
        HStack(spacing: Space.g3) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(Sprint.s2, in: .circle)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Profile")
            .accessibilityIdentifier("profileClose")
            Text("\(Day.header(HomeDemo.now)) · Profile")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
        }
        .frame(minHeight: 44)
    }

    // MARK: Groups

    /// How you train: your kit, units, goals and the logger's settings.
    private var training: some View {
        VStack(spacing: 0) {
            link("Equipment", icon: "circle.circle.fill", value: equipmentText, id: "equipmentSettings") {
                EquipmentSettingsView()
            }
            AheadSettingsRow(icon: "ruler", title: "Units",
                             value: "\(BodyUnits.app.massSymbol) · \(BodyUnits.app.lengthSymbol) · \(water.unit == .milliliters ? "ml" : "oz")")
                .accessibilityIdentifier("profileUnits")
            link("Goals", icon: "flag.fill", value: goalsText, id: "profileGoals") { ProfileGoalsPage() }
            link("Workout", icon: "timer", value: workoutText, id: "openSettings", divider: false) {
                SettingsView()
            }
        }
        .padding(.vertical, 6)
        .aheadTile(radius: 22)
    }

    /// How Bruut talks to you and looks on your Home Screen.
    private var app: some View {
        VStack(spacing: 0) {
            link("Coach voice", icon: "waveform", value: voice, id: "coachVoice") { CoachVoiceView() }
            NavigationLink(value: Route.appIcon) {
                AheadSettingsRow(icon: "square.grid.2x2.fill", title: "App icon", value: icons.current.title) {
                    Image(icons.current.preview)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 22, height: 22)
                        .clipShape(.rect(cornerRadius: 6, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
            .pressFeel()
            .accessibilityIdentifier("profileAppIcon")
            link("Notifications", icon: "bell.fill", value: "\(NotificationKind.allCases.filter(\.isOn).count) on",
                 id: "profileNotifications", divider: false) { NotificationSettingsView() }
        }
        .padding(.vertical, 6)
        .aheadTile(radius: 22)
    }

    /// Apple Health, your data, Pro and the small print.
    private var account: some View {
        VStack(spacing: 0) {
            Button { if let url = URL(string: "x-apple-health://") { openURL(url) } } label: {
                AheadSettingsRow(icon: "heart.fill", title: "Apple Health", value: healthOff ? "Off" : "On",
                                 iconColor: HealthLook.healthPink)
            }
            .pressFeel()
            .accessibilityIdentifier("profileAppleHealth")
            link("Your data", icon: "square.and.arrow.up", value: "Export · erase", id: "profileYourData") { SettingsView() }
            if !store.isPro {
                Button { paywall = true } label: {
                    AheadSettingsRow(icon: "bolt.fill", title: "Bruut Pro", value: "\(Store.trialDays) days free")
                }
                .pressFeel()
                .accessibilityLabel("Try Bruut Pro free for \(Store.trialDays) days. Adapt picks today's weight from your recovery.")
                .accessibilityIdentifier("profileTryPro")
            }
            link("About", icon: "info.circle.fill", value: Self.version, id: "profileAbout", divider: false) {
                PrivacyPolicyView()
            }
        }
        .padding(.vertical, 6)
        .aheadTile(radius: 22)
    }

    // MARK: Values

    /// "45 lb bar · 7 plates".
    private var equipmentText: String {
        let n = Loading.plates.count
        return "\(Plates.text(Loading.bar)) \(Units.current.symbol) bar · \(n) plate\(n == 1 ? "" : "s")"
    }

    /// "4 a week · 10K · 100 oz".
    private var goalsText: String {
        "\(TrainingLog.target) a week · \(ProfileGoalsPage.stepsText(steps.goal.goal)) · \(water.goalText)"
    }

    /// "Rest 2:30 · haptics".
    private var workoutText: String {
        let r = "Rest \(Duration.seconds(rest).formatted(.time(pattern: .minuteSecond)))"
        return haptics ? "\(r) · haptics" : r
    }

    /// "v1.0 · Privacy".
    private static var version: String {
        "v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") + " · Privacy"
    }

    private func link<D: View>(_ title: String, icon: String, value: String, id: String, divider: Bool = true,
                               @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            AheadSettingsRow(icon: icon, title: title, value: value, divider: divider)
        }
        .pressFeel()
        .accessibilityIdentifier(id)
    }

    // MARK: Header numbers

    /// "Oct 2026", from the first workout logged; nil before it.
    private func since(_ logs: [WorkoutLog]) -> String? {
        logs.map(\.date).min().map { $0.formatted(.dateTime.month(.abbreviated).year()) }
    }

    /// Workouts, records (gold) and the weekly streak. Records are the
    /// Plate Wall's plates, so Profile and Progress always agree. Empty
    /// before the first workout, so the header says what will fill it.
    private func headerStats(logs: [WorkoutLog], plates: [RecordPlate], summary: TrainingLog.Summary) -> [AheadStat] {
        guard !logs.isEmpty else { return [] }
        return [
            AheadStat(value: "\(logs.count)", word: logs.count == 1 ? "workout" : "workouts"),
            AheadStat(value: "\(plates.count)", word: plates.count == 1 ? "record" : "records", gold: !plates.isEmpty),
            AheadStat(value: "\(summary.streak)", word: "week streak"),
        ]
    }
}

/// Profile › Goals: the three numbers Bruut aims you at, each where it's
/// set. Workouts a week steps here; the step goal and the water goal open
/// their own sheets, the same ones Steps and Water use.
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
                            Text("Your weekly target and streak count these.")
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
                    Button { sheet = .water } label: {
                        AheadSettingsRow(icon: "drop.fill", title: "Water a day", value: water.goalText, divider: false)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("goalWater")
                }
                .aheadTile(radius: 22)
                Text("Goals change your plan from the next workout. Days you've had keep the goal they had.")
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
        guard goal >= 1_000 else { return "\(goal)" }
        let k = Double(goal) / 1_000
        return k == k.rounded() ? "\(Int(k))K" : "\(k.formatted(.number.precision(.fractionLength(1))))K"
    }
}

/// Zoom ids for the screens Progress opens from its own cards.
enum ProfileZoom {
    static let plateWall = "zoom.plateWall"
    static let yearInIron = "zoom.yearInIron"
}
