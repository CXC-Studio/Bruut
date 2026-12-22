import StoreKit
import SwiftUI

/// The profile (mockups/app-v1 p-profile.js): what the avatar on every tab
/// opens. One page of compact rows (a glyph, a short label, the current
/// value) under section heads; each group opens its own full page with
/// back. Who you are and three numbers from your log at the top; the
/// destructive rows last, each behind a confirmation. Nothing here needs an
/// account: everything stays on the phone.
///
/// Plans and prices stay hidden while `Store.offersPro` is off.
struct ProfileView: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage("userName") private var name = ""
    @AppStorage("daysPerWeek") private var days = 4
    @AppStorage("restMain") private var rest = 150
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.barKgKey) private var barKg = KiloKit.bar
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var accessChoice = ""
    @AppStorage(Feel.soundsKey) private var sounds = true
    @AppStorage(Feel.restSoundKey) private var restSound = Feel.RestSound.bell.rawValue
    // Read here so the Notifications row's count follows its page.
    @AppStorage(NotificationKind.rest.key) private var notifyRest = true
    @AppStorage(NotificationKind.reminder.key) private var notifyReminder = true
    @AppStorage(NotificationKind.recap.key) private var notifyRecap = true
    @AppStorage(NotificationKind.comeback.key) private var notifyComeback = true
    @State private var icons = AppIconStore.shared
    @State private var store = Store.shared
    @State private var access = HealthAccess.shared
    @State private var numbers = BodyNumbers.shared
    @State private var water = WaterStore.shared
    @State private var editing = false
    @State private var manage = false
    @State private var restoreResult: Store.RestoreResult?
    let close: () -> Void

    var body: some View {
        let facts = PrfFacts.current()
        PrfPage(title: "Profile", id: "profilePage", backID: "profileClose", backLabel: "Close profile", onBack: close) {
            PrfTextAction(title: "Edit") { editing = true }
                .accessibilityIdentifier("editProfile")
        } content: {
            PrfWho(name: name, since: facts.since) { editing = true }
            PrfStats(facts: facts)
            if Store.offersPro { PrfPlanCard(isPro: store.isPro) }
            training
            bodyGroup
            appGroup
            dataGroup
            aboutGroup
            EraseProfileData()
                .padding(.top, 24)
            version
        }
        .navigationDestination(isPresented: $editing) { PrfEditProfilePage() }
        .navigationDestination(for: PrfRoute.self) { $0.page }
        .manageSubscriptionsSheet(isPresented: $manage)
        .task {
            guard connected else { return }
            await numbers.refresh()
        }
    }

    // MARK: Values

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lb }

    /// The features behind the access choice (Notifications, body weight).
    private var connected: Bool {
        _ = accessChoice
        return ExternalAccess.featuresOn
    }

    private var target: Int { min(6, max(2, days)) }

    private var notificationsOn: Int {
        [notifyRest, notifyReminder, notifyRecap, notifyComeback].filter { $0 }.count
    }

    private var feelValue: String {
        sounds ? (Feel.RestSound(rawValue: restSound) ?? .bell).title : "Off"
    }

    private var healthOn: Bool { access.asked || access.workoutsAsked || access.bodyAsked }

    /// "5′11″ · 181 lb", from Apple Health and your weigh-ins; nil when
    /// neither is known.
    private var bodyValue: String? {
        PrfBodyText.summary(heightCm: PrfBodyText.heightCm(numbers), weightLb: PrfBodyText.weightLb(numbers), unit: unit)
    }

    /// "Waist 33.5 in", the newest of your tape measurements.
    private var measured: String? {
        MsrFacts.newest(BodyStore.shared).map { "\($0.title) \($0.text)" }
    }

    // MARK: Groups

    private var training: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Training")
            // Build 29: Units is a full page with back (lb and in, or kg and
            // cm, together).
            PrfLinkRow(glyph: .weight, title: "Units", value: unit == .kg ? "kg, cm" : "lb, in", id: "settingsUnits") {
                PrfUnitsPage()
            }
            PrfControlRow(glyph: .target, title: "Weekly target", tall: false) {
                PrfStepper(value: "\(target)", label: "Weekly target, workouts", canDown: target > 2, canUp: target < 6,
                           width: 44, id: "weeklyTarget", down: { days = target - 1 }, up: { days = target + 1 })
            }
            PrfLinkRow(glyph: .timer, title: "Workout", value: "Rest \(PrfTime.minSec(rest))", id: "openSettings") {
                PrfWorkoutPage()
            }
            PrfLinkRow(glyph: .barbell, title: "Equipment",
                       value: "\(Plates.text(unit == .kg ? barKg : bar)) \(unit.symbol) bar", last: true, id: "equipmentSettings") {
                EquipmentSettingsView()
            }
            if session.isActive {
                PrfNote(text: "Units change after this workout")
            }
        }
    }

    private var bodyGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Body")
            PrfLinkRow(glyph: .person, title: "Height and weight", value: bodyValue, id: "profileBody") {
                PrfBodyPage()
            }
            PrfLinkRow(glyph: .tape, title: "Measurements", value: measured, id: "profileMeasurements") {
                MsrPage()
            }
            PrfLinkRow(glyph: .drop, title: "Water", value: water.goalText, id: "profileWater") {
                PrfWaterPage()
            }
            PrfLinkRow(glyph: .calculator, title: "Calculators", last: true, id: "profileCalculators") {
                YourNumbersView()
            }
        }
    }

    private var appGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "App")
            PrfLinkRow(glyph: .heart, glyphColor: healthOn ? BruutColor.red : BruutColor.grey1, title: "Apple Health",
                       value: healthOn ? "On" : "Off", id: "profileAppleHealth") {
                PrfHealthPage()
            }
            if connected {
                PrfLinkRow(glyph: .bell, title: "Notifications", value: "\(notificationsOn) on", id: "settingsNotifications") {
                    NotificationSettingsView()
                }
            }
            PrfLinkRow(glyph: .speaker, title: "Sounds and haptics", value: feelValue, id: "settingsFeel") {
                FeelSettingsView()
            }
            // Build 29: Edit Home went with the Home tiles it arranged.
            PrfLinkRow(glyph: .appIcon, title: "Appearance", value: icons.current.title, last: true, id: "profileAppIcon") {
                AppIconPicker()
            }
        }
    }

    private var dataGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Your data")
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("profileYourData")
            // Build 29: Export opens Your data as a full page with Back
            // (owner rule: pages, not sheets).
            PrfLinkRow(glyph: .export, title: "Export workouts", value: "CSV", last: true, id: "exportCSV") {
                PrfDataPage()
            }
        }
    }

    private var aboutGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "About")
            PrfLinkRow(glyph: .shield, title: "Privacy", value: "On this phone", id: "privacyPolicy") {
                PrfLegalPage(kind: .privacy)
            }
            if Legal.termsURL != nil {
                PrfLinkRow(glyph: .doc, title: "Terms of use", id: "termsOfUse") {
                    PrfLegalPage(kind: .terms)
                }
            }
            if store.isPro {
                PrfActionRow(glyph: .star, title: "Manage subscription", id: "manageSubscriptions") { manage = true }
            }
            PrfActionRow(glyph: .restore, title: store.busy ? "Checking purchases…" : "Restore purchases",
                         sub: restoreResult.map(PrfRestoreText.short), chevron: false, last: true, id: "restorePurchases") {
                guard !store.busy else { return }
                restoreResult = nil
                Task { restoreResult = await store.restore() }
            }
            .disabled(store.busy)
        }
    }

    private var version: some View {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return PrfVersionLine(text: build.isEmpty ? "BRUUT \(short)" : "BRUUT \(short) (\(build))")
    }
}

// MARK: - Routes

/// The profile's pages as navigation values, so a launch can open one
/// (`-screen prfBody` and so on; see `init(screen:)`). The profile's own
/// rows push their pages directly; only the screenshot walk uses these.
enum PrfRoute: String, Hashable, CaseIterable {
    case workout, body, health, notifications, feel, appearance, privacy, terms, edit, lessons, voice, data, units, water

    /// "prfBody" → `.body`; nil for any other screen name.
    init?(screen: String) {
        guard screen.hasPrefix("prf"), screen.count > 3 else { return nil }
        let rest = screen.dropFirst(3)
        self.init(rawValue: rest.prefix(1).lowercased() + rest.dropFirst())
    }

    /// The `-screen` launch value while UI testing; nil otherwise.
    static var stagedScreen: String? {
        Motion.uiTesting ? UserDefaults.standard.string(forKey: "screen") : nil
    }

    @ViewBuilder var page: some View {
        switch self {
        case .workout: PrfWorkoutPage()
        case .body: PrfBodyPage()
        case .health: PrfHealthPage()
        case .notifications: NotificationSettingsView()
        case .feel: FeelSettingsView()
        case .appearance: AppIconPicker()
        case .privacy: PrfLegalPage(kind: .privacy)
        case .terms: PrfLegalPage(kind: .terms)
        case .edit: PrfEditProfilePage()
        case .lessons: ProfileLessonLibrary()
        case .voice: CoachVoiceView()
        case .data: PrfDataPage()
        case .units: PrfUnitsPage()
        case .water: PrfWaterPage()
        }
    }
}

// MARK: - Facts

/// The numbers at the top of the profile, from this phone's log.
struct PrfFacts {
    let workouts: Int
    /// Weeks in a row on the weekly target (`TrainingLog.summary`), the same
    /// streak as Progress, History and the widgets.
    let streak: Int
    let records: Int
    /// The first workout's day.
    let since: Date?

    static func current() -> PrfFacts {
        let now = HomeDemo.now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let streak = TrainingLog.summary(now: now).streak
        let records = PlateWall.current(now: now).filter { $0.date <= now }.count
        return PrfFacts(workouts: logs.count, streak: streak, records: records, since: logs.map(\.date).min())
    }

    /// "Since Sep 1"; "Since Sep 2025" before this year; "No workouts yet".
    static func sinceText(_ since: Date?, now: Date = HomeDemo.now, calendar: Calendar = .current) -> String {
        guard let since else { return "No workouts yet" }
        let sameYear = calendar.component(.year, from: since) == calendar.component(.year, from: now)
        let style = sameYear ? Date.FormatStyle.dateTime.month(.abbreviated).day() : Date.FormatStyle.dateTime.month(.abbreviated).year()
        return "Since " + since.formatted(style)
    }
}

/// Words for times and body numbers on the profile's rows.
enum PrfTime {
    /// 150 → "2:30".
    static func minSec(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

enum PrfBodyText {
    /// 180.3 cm → "5′11″" in pounds, "180 cm" in kilograms.
    static func height(_ cm: Double, unit: WeightUnit) -> String {
        if unit == .kg { return "\(Int(cm.rounded())) cm" }
        let inches = Int((cm / 2.54).rounded())
        return "\(inches / 12)′\(inches % 12)″"
    }

    /// 181.4 lb → "181.4 lb" or "82.3 kg": as you entered it.
    static func weight(_ lb: Double, unit: WeightUnit) -> String {
        "\(BodyFormat.trimmed(unit == .kg ? lb * Units.kgPerLb : lb)) \(unit.symbol)"
    }

    /// Your latest weigh-in, else Apple Health's weight (never the demo's).
    static func weightLb(_ numbers: BodyNumbers) -> Double? {
        if let kg = BodyStore.shared.latest?.value { return kg / BodyUnits.kgPerLb }
        return numbers.isSample ? nil : numbers.stats.weightLb
    }

    /// The height you asked the calculators to remember, else Apple Health's.
    static func heightCm(_ numbers: BodyNumbers) -> Double? {
        CalcDetails.shared.saved?.heightCm ?? numbers.stats.heightCm
    }

    static func summary(heightCm: Double?, weightLb: Double?, unit: WeightUnit) -> String? {
        let parts = [heightCm.map { height($0, unit: unit) }, weightLb.map { weight($0, unit: unit) }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

enum PrfRestoreText {
    static func short(_ r: Store.RestoreResult) -> String {
        switch r {
        case .verified: "Plus is active"
        case .noVerifiedPurchase: "No purchases to restore"
        case .unavailable: "Couldn’t check. Try again."
        }
    }
}

// MARK: - Who you are

/// The avatar (tap: Edit profile), your name in Unbounded, and since when.
struct PrfWho: View {
    let name: String
    let since: Date?
    let edit: () -> Void
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                           : AnyLayout(HStackLayout(alignment: .center, spacing: m.small ? 14 : 16))
        let size: CGFloat = m.small ? 26 : 30
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        layout {
            Button(action: edit) {
                ProfileAvatar(size: m.avatar)
                    .contentShape(.circle)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel("Edit photo and name")
            .accessibilityIdentifier("profilePhoto")
            VStack(alignment: .leading, spacing: 6) {
                Text(trimmed.isEmpty ? "You" : trimmed)
                    .font(BruutFont.wide(size, type))
                    .tracking(-0.04 * size)
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("profileName")
                Text(PrfFacts.sinceText(since))
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 0 : 6)
    }
}

/// Workouts › the calendar, the week streak, records › the records, in
/// one card. On first use the zeros are grey and nothing opens.
struct PrfStats: View {
    let facts: PrfFacts
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    private enum Link { case calendar, records }

    var body: some View {
        let first = facts.workouts == 0
        let large = type.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            cell(facts.workouts, facts.workouts == 1 ? "workout" : "workouts", link: first ? nil : .calendar,
                 id: "statWorkouts", grey: first)
            separator(across: large)
            cell(facts.streak, "week streak", link: nil, id: "statStreak", grey: first)
            separator(across: large)
            cell(facts.records, facts.records == 1 ? "record" : "records", medal: facts.records > 0,
                 link: first || facts.records == 0 ? nil : .records, id: "statRecords", grey: first)
        }
        .padding(.vertical, m.small ? 8 : 10)
        .frame(maxWidth: .infinity)
        .bruutSurface()
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 10 : 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profileStats")
    }

    /// A hairline between the thirds, or between the rows at the
    /// accessibility sizes.
    private func separator(across: Bool) -> some View {
        Rectangle().fill(BruutColor.hair)
            .frame(width: across ? nil : 1, height: across ? 1 : nil)
            .padding(across ? .horizontal : .vertical, across ? m.pad : 6)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ value: Int, _ label: String, medal: Bool = false, link: Link?, id: String, grey: Bool) -> some View {
        let face = PrfStatFace(value: value, label: label, medal: medal, grey: grey)
        switch link {
        case .calendar?:
            NavigationLink(value: CalendarLink()) { face }
                .buttonStyle(PrfPress())
                .accessibilityIdentifier(id)
        case .records?:
            NavigationLink(value: Route.records) { face }
                .buttonStyle(PrfPress())
                .accessibilityIdentifier(id)
        case nil:
            face.accessibilityIdentifier(id)
        }
    }
}

private struct PrfStatFace: View {
    let value: Int
    let label: String
    let medal: Bool
    let grey: Bool
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                // A row each: the word on the left, the number on the right.
                HStack(spacing: 12) {
                    Text(rowLabel)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    number
                }
                .padding(.horizontal, m.pad)
            } else {
                // Centred in its third, the medal and its number as one group.
                VStack(spacing: 0) {
                    number
                        .frame(minHeight: 28)
                    Text(label)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }

    /// "Workouts", as a row's label.
    private var rowLabel: String { label.prefix(1).uppercased() + label.dropFirst() }

    private var number: some View {
        let size: CGFloat = m.small ? 20 : 22
        return HStack(spacing: 6) {
            if medal { BruutMedal(size: m.small ? 15 : 16) }
            Text(value.formatted())
                .font(BruutFont.wide(size, type))
                .tracking(-0.03 * size)
                .foregroundStyle(grey ? BruutColor.grey2 : BruutColor.text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

/// Your plan: shown only once plans are on sale (`Store.offersPro`).
private struct PrfPlanCard: View {
    let isPro: Bool
    @State private var paywall = false
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            BruutEyebrow(text: "Your plan")
            Text(isPro ? "Plus" : "Free")
                .font(BruutFont.wide(m.small ? 24 : 26, type))
                .foregroundStyle(BruutColor.text)
            if !isPro {
                Button("See Plus") { paywall = true }
                    .buttonStyle(BruutKeyStyle(height: m.small ? 44 : 48))
                    .padding(.top, 8)
                    .accessibilityIdentifier("profileUpgrade")
            }
        }
        .padding(m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 8 : 12)
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
    }
}

/// The mark and the version, last on the profile.
private struct PrfVersionLine: View {
    let text: String
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            BruutLogoMark(width: 22, color: BruutColor.grey3)
            Text(text)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .monospacedDigit()
        }
        .padding(.horizontal, m.gutter)
        .padding(.top, m.small ? 14 : 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("about")
    }
}

// MARK: - A choice of a few (focus, experience)

/// Pick one of a few, a check on the picked one. Locked while a workout
/// runs. Used for program suggestions only.
struct PrfChoicePage: View {
    let title: String
    let options: [String]
    @Binding var choice: Int
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        PrfPage(title: title) {
            PrfTitle(title: title)
            VStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { index in
                    Button {
                        guard !session.isActive, choice != index else { return }
                        Feel.selection()
                        choice = index
                    } label: {
                        PrfChoiceRow(title: options[index], on: choice == index, last: index == options.count - 1)
                    }
                    .buttonStyle(PrfPress())
                    .disabled(session.isActive)
                    .accessibilityAddTraits(choice == index ? .isSelected : [])
                }
            }
            .padding(.top, 12)
            PrfNote(text: session.isActive ? "Finish your workout to change this" : "For program suggestions only", top: 12)
        }
    }
}

/// A row with a check on the right when it's the pick.
struct PrfChoiceRow: View {
    let title: String
    let on: Bool
    var last = false
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            BruutGlyphView(glyph: .check, size: 18, color: BruutColor.text)
                .opacity(on ? 1 : 0)
        }
        .padding(.vertical, 4)
        .frame(minHeight: m.row1)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { if !last { PrfHair() } }
        .padding(.horizontal, m.gutter)
    }
}

// MARK: - Goals (Steps opens it)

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
                Text("Hitting your target each week keeps your streak going. Changing the target leaves your current program in place.")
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
