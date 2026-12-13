import StoreKit
import UniformTypeIdentifiers
import SwiftUI
import UserNotifications

/// One level under Profile: boards of rows under the inline title, no
/// second title in the content. Switches are green, links white with a
/// chevron. Erasing always requires a separate confirmation.
struct SettingsView: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.barKgKey) private var barKg = KiloKit.bar
    /// Pounds or kilograms (`Units`). A new install starts on the region's.
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @AppStorage("coachHintsV1") private var coachHints = true
    @AppStorage("restMain") private var restMain = 150
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(WorkoutSession.warmupsKey) private var warmupsOn = false
    @AppStorage(WorkoutSession.effortKey) private var rpeOn = false
    @AppStorage("autoRest") private var autoRest = true
    @AppStorage(NotificationKind.rest.key) private var restNotifications = NotificationKind.rest.onByDefault
    /// Read by the logger: a short count before a workout opens. Off by default.
    @AppStorage("startCountdown") private var startCountdown = false
    @State private var store = Store.shared
    @State private var access = HealthAccess.shared
    @State private var requestingWorkouts = false
    @State private var confirmLocal = false
    @State private var localFailed = false
    @State private var restoreResult: Store.RestoreResult?
    @State private var manage = false
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var accessChoice = ""
    @AppStorage("hideStrengthLevels") private var hideLevels = false
    enum Section: String {
        case all = "Settings"
        case access = "Optional access"
        case data = "Your data"
        case units = "Units"
        case subscriptions = "Your plan"
    }
    var section = Section.all

    private var connected: Bool {
        _ = accessChoice
        return ExternalAccess.adultConfirmed
    }
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if section == .units { BoardGroup(title: "Weight") { unitPicker } }
                if section == .all {
                    training
                    BoardGroup(title: "Notifications and sound") {
                        if connected {
                            link("Notifications", value: "\(NotificationKind.allCases.filter(\.isOn).count) on", id: "settingsNotifications") { NotificationSettingsView() }
                        } else {
                            BoardToggleRow(title: "Rest timer alerts", sub: "Alert me when a rest ends while Bruut is in the background.", isOn: $restNotifications)
                                .accessibilityIdentifier("localRestAlerts")
                                .onChange(of: restNotifications) { _, enabled in
                                    if !enabled { RestAlerts.shared.disableBackgroundAlerts() }
                                }
                        }
                        link("Sounds and haptics", value: Feel.restSound.title, id: "settingsFeel", divider: false) { FeelSettingsView() }
                    }
                    BoardGroup(title: "Appearance") {
                        BoardToggleRow(title: "Strength levels", sub: "Show on the lift page.", isOn: Binding(get: { !hideLevels }, set: { hideLevels = !$0 }))
                            .accessibilityIdentifier("settingsStrengthLevels")
                        link("App icon", value: AppIconStore.shared.current.title, id: "settingsAppIcon", divider: false) { AppIconPicker() }
                    }
                }
                if section == .subscriptions {
                    ProfilePanel(title: "Your plan") {
                        Text(store.isPro ? "Pro" : "Free").font(ProfileStyle.title)
                        Text("Workout logging and calculators are free. This version offers no new subscriptions.")
                            .font(.subheadline).foregroundStyle(Sprint.muted)
                            .padding(.top, 8)
                    }
                }
                if section != .units { OptionalTrainingAccess() }
                if connected {
                    if section == .all || section == .access {
                        BoardGroup(title: "Water") {
                            WaterSettingsRows().padding(.horizontal, 16)
                        }
                        connectedApps
                        Button("Use local training only") { confirmLocal = true }
                            .frame(minHeight: 44)
                            .disabled(session.isActive || requestingWorkouts)
                            .accessibilityIdentifier("localTrainingOnly")
                            .confirmationDialog("Turn off connected features?", isPresented: $confirmLocal,
                                                titleVisibility: .visible) {
                                Button("Use local training only") {
                                    guard !session.isActive, !requestingWorkouts else { return }
                                    localFailed = !ExternalAccess.useLocalOnly()
                                }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("Workouts and Quick log stay on this iPhone. This turns off connected coaching, Health sync, widget updates and reminders. Manage Apple Health permissions and subscriptions separately.")
                            }
                        if session.isActive { Text("Finish or close your workout before switching access.") }
                        if localFailed { Text("Unable to change access. Unlock this iPhone and try again.") }
                    }
                    if section == .all || section == .subscriptions { subscriptions }
                } else if section == .access {
                    Text("You can log workouts without connecting Apple Health. Enabling optional features does not grant access to any Health data.")
                        .font(.subheadline).foregroundStyle(Sprint.muted)
                }
                if section == .all || section == .data {
                    yourData
                    if TrainingMode.canTrain, !Motion.uiTesting { WorkoutRecoveryRows() }
                    about
                    EraseProfileData()
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(ProfileStyle.page.ignoresSafeArea())
        .navigationTitle(section.rawValue)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .manageSubscriptionsSheet(isPresented: $manage)
        .onChange(of: voice) { Task { await NotificationPlanner.refreshRecurring() } }
    }

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lb }

    // MARK: Boards

    private var unitPicker: some View {
        BoardControlRow(title: "Units", sub: session.isActive ? "Finish or discard this workout to change units." : unit == .kg ? "Kilograms for every weight, plate and program" : "Pounds for every weight, plate and program") {
            SegmentedTrack(options: WeightUnit.allCases, selected: unit, title: { $0.symbol },
                           identifier: { "unit-\($0.rawValue)" }, label: "Units") { picked in
                guard !session.isActive, picked != unit else { return }
                withAnimation(Motion.snap) { unitRaw = picked.rawValue }
                Units.set(picked)
                // The widgets and the Live Activity follow.
                HomeWidgets.refresh(session: session)
            }
            .disabled(session.isActive)
            .frame(width: 120)
        }
        .accessibilityIdentifier("settingsUnits")
    }

    private var training: some View {
        BoardGroup(title: "Training") {
            unitPicker
            link("Equipment", value: "\(Plates.text(unit == .kg ? barKg : bar)) \(unit.symbol) bar", id: "settingsEquipment") { EquipmentSettingsView() }
            if connected {
                BoardToggleRow(title: "Coach hints", sub: "Includes optional rest trials and live hints. Timers still work when off.", isOn: $coachHints)
            }
            BoardControlRow(title: "Rest timer", sub: "Default for big lifts. A specific plan or a choice today takes priority.") {
                Stepper(Duration.seconds(restMain).formatted(.time(pattern: .minuteSecond)), value: $restMain, in: 60...300, step: 15)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityIdentifier("restStepper")
            }
            BoardToggleRow(title: "Auto-start rest",
                           sub: autoRest ? "Starts the timer when you tick a set" : "Tap Start rest when you're ready",
                           isOn: $autoRest)
                .accessibilityIdentifier("settingsAutoRest")
            BoardToggleRow(title: "Countdown before a workout",
                           sub: startCountdown ? "A short count, then the first set" : "The logger opens straight on the first set",
                           isOn: $startCountdown)
                .accessibilityIdentifier("settingsStartCountdown")
            BoardToggleRow(title: "Suggest warm-up sets",
                           sub: "Off by default. When on, supported lifts can offer warm-ups based on your working weight and equipment.",
                           isOn: $warmupsOn)
                .accessibilityIdentifier("settingsWarmups")
            BoardToggleRow(title: "Log effort (RPE)",
                           sub: "Off by default. When on, you can record how hard a set felt. This rating is optional and is saved with the set.",
                           isOn: $rpeOn)
                .accessibilityIdentifier("settingsRPE")
            BoardControlRow(title: "Coach voice") {
                SegmentedTrack(options: CoachVoice.allCases,
                               selected: CoachVoice(rawValue: voice) ?? .plain,
                               title: { $0.rawValue },
                               label: "Coach voice") { picked in
                    withAnimation(Motion.snap) { voice = picked.rawValue }
                }
                .frame(width: 150)
            }
            NavigationLink { CoachVoiceView() } label: {
                BoardRow(title: "Hear both voices", chevron: true, divider: false)
            }
            .pressFeel()
        }
    }

    private var connectedApps: some View {
        BoardGroup(title: "Health permissions") {
            if access.healthAvailable {
                BoardToggleRow(title: "Save workouts to Apple Health", sub: workoutExplanation,
                               isOn: Binding(get: { requestingWorkouts || access.workoutsAsked }, set: { enabled in
                    if enabled {
                        requestingWorkouts = true
                        Task {
                            await access.connectWorkouts()
                            requestingWorkouts = false
                        }
                    } else {
                        access.disconnectWorkouts()
                    }
                }))
                .disabled(requestingWorkouts)
                .accessibilityIdentifier("workoutHealthSync")
                Button { if let url = URL(string: "x-apple-health://") { openURL(url) } } label: {
                    BoardRow(icon: "heart.fill", title: "Apple Health", detail: "Review access in the Health app on your iPhone.", value: "Open", chevron: true, divider: false)
                }
                .pressFeel()
            } else {
                BoardRow(title: "Apple Health", detail: "Unavailable on this device.", divider: false)
            }
        }
    }

    private var workoutExplanation: String {
        if requestingWorkouts { return "Waiting for Apple Health." }
        if access.workoutsAsked && !access.workoutsAllowed {
            return "Sync requested. Apple Health isn’t accepting workouts. Review workout access in Apple Health or turn off this request."
        }
        return "Save new completed workouts. Turning this off leaves previous records in Apple Health."
    }

    private var subscriptions: some View {
        BoardGroup(title: "Subscriptions") {
            Button { manage = true } label: {
                BoardRow(title: "Manage subscriptions", chevron: true)
            }
            .pressFeel()
            Button {
                restoreResult = nil
                Task { restoreResult = await store.restore() }
            } label: {
                BoardRow(title: store.busy ? "Checking purchases…" : "Restore purchases",
                         detail: restoreResult?.message, divider: false)
            }
            .pressFeel()
            .disabled(store.busy)
            .accessibilityIdentifier("restorePurchases")
        }
    }

    private var yourData: some View {
        BoardGroup(title: "Your data") {
            if !LiftHistory.all.isEmpty || !LiftHistory.allDrops.isEmpty {
                ShareLink(item: WorkoutCSV(), preview: SharePreview("Bruut workouts.csv")) {
                    BoardRow(icon: "square.and.arrow.up", title: "Export workouts", detail: "Includes notes and effort ratings. Excludes Quick log and health records.", value: "CSV", chevron: true)
                }
                .pressFeel()
                .accessibilityIdentifier("exportCSV")
            } else {
                // Nothing logged yet: say so instead of exporting an empty file.
                BoardRow(icon: "square.and.arrow.up", title: "Export workouts",
                         detail: "Finish a workout first. The CSV holds saved working and drop sets from training plans.", value: "CSV")
                    .opacity(0.6)
                    .accessibilityIdentifier("exportCSV")
            }
            if connected {
                LegacyHealthControls()
            } else {
                BoardRow(title: "Earlier health records", detail: "Optional access is required for private archive export and earlier lab file removal.")
            }
            privacyPolicyRow
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("About").tCap()
            Text("BRUUT provides fitness tracking, training guidance and informational estimates. It does not provide medical advice, diagnosis or treatment. Exercise within your abilities and consult a qualified professional if you have health concerns.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Space.g1)
                .accessibilityIdentifier("fitnessNotice")
            Text("Bruut \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").tSub()
        }
        .padding(.horizontal, Space.g1)
        .padding(.top, Space.g2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("about")
    }

    /// Opens the hosted policy once there is one; until then, the copy in the app.
    @ViewBuilder private var privacyPolicyRow: some View {
        if let url = Legal.privacyURL {
            Button { openURL(url) } label: { privacyPolicyLabel }
                .pressFeel()
                .accessibilityIdentifier("privacyPolicy")
        } else {
            NavigationLink { PrivacyPolicyView() } label: { privacyPolicyLabel }
                .pressFeel()
                .accessibilityIdentifier("privacyPolicy")
        }
    }

    private var privacyPolicyLabel: some View {
        BoardRow(icon: "hand.raised.fill", title: "Privacy Policy", chevron: true)
    }

    private func link<D: View>(_ title: String, value: String, id: String, divider: Bool = true, @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            BoardRow(title: title, value: value, chevron: true, divider: divider)
        }
        .pressFeel()
        .accessibilityIdentifier(id)
    }
}

/// A switch for each notification Bruut sends, quiet hours in one line, and
/// a Lock Screen preview in whichever voice will actually show.
struct NotificationSettingsView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(NotificationPlanner.rawKey) private var rawNotifications = false
    @State private var toggles: [NotificationKind: Bool] = Dictionary(uniqueKeysWithValues: NotificationKind.allCases.map { ($0, $0.isOn) })
    @State private var denied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Workout reminders and recaps run between 7 AM and 9 PM. Rest timers, alarms and any existing subscription reminders are separate.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)

                if denied { deniedBoard }

                BoardGroup(title: "Send me") {
                    ForEach(NotificationKind.allCases) { kind in
                        BoardToggleRow(title: kind.title, sub: kind.when, isOn: binding(kind))
                            .accessibilityIdentifier("notify-\(kind.rawValue)")
                    }
                    BoardToggleRow(title: "Raw in notifications",
                                   sub: voice == CoachVoice.raw.rawValue ? "Off keeps your lock screen plain" : "Turn on Raw in Coach voice first",
                                   isOn: $rawNotifications,
                                   divider: false)
                        .disabled(voice != CoachVoice.raw.rawValue)
                        .accessibilityIdentifier("rawNotifications")
                }

                preview
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Notifications")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !Motion.uiTesting else { return }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            denied = settings.authorizationStatus == .denied
        }
        .onChange(of: toggles) { Task { await NotificationPlanner.refreshRecurring() } }
        .onChange(of: rawNotifications) { Task { await NotificationPlanner.refreshRecurring() } }
    }

    /// Notifications are off in iOS: amber icon and words, and a way there.
    private var deniedBoard: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "bell.slash.fill")
                .foregroundStyle(Sprint.amber)
                .accessibilityHidden(true)
            Text("Notifications are off for Bruut in iOS Settings, so none of these will show.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Open") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(.sprint(.quiet, .small))
        }
        .padding(14)
        .boardCard()
    }

    /// The samples as they'd land: the app's own icon over a dark lock
    /// screen, in the voice that would actually show.
    private var preview: some View {
        let icon = AppIconStore.shared.current.preview
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("On your Lock Screen").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text(NotificationPlanner.usesRaw ? "Raw" : "Plain").boardTag(14).foregroundStyle(Sprint.muted)
            }
            VStack(spacing: Space.g2) {
                ForEach(NotificationPlanner.samples, id: \.self) { n in
                    HStack(alignment: .top, spacing: Space.g3) {
                        Image(icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 30, height: 30)
                            .clipShape(.rect(cornerRadius: 7, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(n.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(n.time).font(.caption2).foregroundStyle(Sprint.muted)
                            }
                            Text(n.body(raw: NotificationPlanner.usesRaw)).font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                                .contentTransition(.opacity)
                        }
                    }
                    .padding(Space.g3)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Space.g3)
            .background(
                LinearGradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.13), Color(red: 0.06, green: 0.06, blue: 0.09)], startPoint: .top, endPoint: .bottom),
                in: .rect(cornerRadius: Radius.control, style: .continuous)
            )
            .padding(14)
        }
        .boardCard()
        .animation(Motion.glide, value: rawNotifications)
        .animation(Motion.glide, value: voice)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notificationPreview")
    }

    private func binding(_ kind: NotificationKind) -> Binding<Bool> {
        Binding {
            toggles[kind] ?? kind.onByDefault
        } set: { on in
            toggles[kind] = on
            UserDefaults.standard.set(on, forKey: kind.key)
        }
    }
}

/// Sounds and Haptics switches, the rest sound with volume, and the honest
/// opt-in for ringing through Silent. Picking a sound plays it.
struct FeelSettingsView: View {
    @AppStorage(Feel.soundsKey) private var sounds = true
    @AppStorage(Feel.hapticsKey) private var haptics = true
    @AppStorage(Feel.restSoundKey) private var restSound = Feel.RestSound.bell.rawValue
    @AppStorage(Feel.restVolumeKey) private var volume = 1
    @AppStorage(Feel.alarmKey) private var alarm = false

    private static let volumes = ["Low", "Normal", "High"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Sounds mix with your music and follow the Silent switch.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)

                BoardGroup {
                    BoardToggleRow(title: "Sounds", icon: "speaker.wave.2.fill", isOn: $sounds)
                        .accessibilityIdentifier("feelSounds")
                    BoardToggleRow(title: "Haptics", icon: "waveform", isOn: $haptics, divider: false)
                        .accessibilityIdentifier("feelHaptics")
                }

                BoardGroup(title: "Rest timer sound") {
                    ForEach(Feel.RestSound.allCases) { sound in soundRow(sound) }
                    BoardControlRow(title: "Volume", divider: false) {
                        SegmentedTrack(options: [0, 1, 2],
                                       selected: volume,
                                       title: { Self.volumes[$0] },
                                       label: "Volume") { volume = $0 }
                            .frame(width: 210)
                            .accessibilityIdentifier("restVolume")
                    }
                }
                .onChange(of: volume) { Feel.preview(Feel.restSound) }

                BoardGroup(title: "When your phone is on Silent",
                           foot: "Rings through Silent and Focus, and on your Watch. Apple shows it like an alarm, with a Stop button.") {
                    BoardToggleRow(title: "Alarm-style rest timer", icon: "alarm.fill", isOn: $alarm, divider: false)
                        .accessibilityIdentifier("alarmRest")
                }
                .onChange(of: alarm) { _, on in if on { RestAlarm.shared.prepare() } }

                BoardGroup(foot: "A Fitness Focus can mute rest alerts. Allow Bruut there so the timer always reaches you.") {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        BoardRow(icon: "moon.fill", title: "Let Bruut through Focus", chevron: true, divider: false)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("focusSettings")
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Sounds and haptics")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("feelSettings")
    }

    /// One sound: its name, and a white check on the picked one.
    private func soundRow(_ sound: Feel.RestSound) -> some View {
        let on = restSound == sound.rawValue
        return Button {
            restSound = sound.rawValue
            Feel.preview(sound)
        } label: {
            HStack(spacing: Space.g3) {
                Text(sound.title).tTitle().foregroundStyle(Color.white)
                Spacer(minLength: Space.g2)
                Image(systemName: "checkmark")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Color.white)
                    .opacity(on ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { BoardRule().padding(.leading, 14) }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("restSound-\(sound.rawValue)")
    }
}

/// Every saved working and drop set, oldest first. One workout's sets share
/// its date and time, which is how rows group into workouts. Weights are in
/// both units, named in the header: `weight_lb` as stored (whole pounds),
/// `weight_kg` as the app shows kilograms (to the half). Then the set's note
/// and the workout's note. Lifts you made yourself are there by name like
/// any other, deleted ones included.
enum WorkoutExport {
    static let header = "workout_date,workout_id,start_reference_seconds,exercise_id,occurrence,parent_row_id,entered_load,entered_unit,load_meaning,implements,unilateral,row_id,drop_after_set,lift,set,weight_lb,reps,reps_right,rpe,weight_kg,set_note,workout_note"

    /// The CSV text for these sets, with each workout's note from the log;
    /// nil when there are no sets.
    static func csv(sets all: [LoggedSet], logs: [WorkoutLog]) -> String? {
        // By workout time; within a workout, in the order the sets were saved.
        let sets = all.enumerated()
            .sorted { a, b in a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset }
            .map { $0.element }
        guard !sets.isEmpty else { return nil }
        let notes = Dictionary(logs.compactMap { log in log.note.map { (log.date, $0) } }, uniquingKeysWith: { a, _ in a })
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = TimeZone(secondsFromGMT: 0)
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSXXXXX"
        let sessions = Dictionary(logs.compactMap { log in log.sessionID.map { (log.date, $0) } },
                                  uniquingKeysWith: { first, _ in first })
        var rows = [header]
        for s in sets {
            let lift = quoted(s.lift)
            let right = s.repsRight.map(String.init) ?? ""
            let rpe = s.rpe.map { String(format: "%g", $0) } ?? ""
            let kg = Units.number(s.weight, .kg)
            let setNote = s.note.map(quoted) ?? ""
            let workoutNote = notes[s.date].map(quoted) ?? ""
            let token = s.enteredLoad.map { quoted($0.token) } ?? ""
            let unit = s.enteredLoad?.unit.rawValue ?? ""
            let meaning = s.loadMeaning ?? ""
            let implements = meaning == "per implement" ? s.hands.map(String.init) ?? "" : ""
            let side = s.unilateral.map { $0 ? "true" : "false" } ?? ""
            let identity = s.rowID?.uuidString ?? ""
            let parent = s.dropOf.map { String($0 + 1) } ?? ""
            let prefix = [stamp.string(from: s.date), sessions[s.date]?.uuidString ?? "",
                          String(s.date.timeIntervalSinceReferenceDate), s.exerciseID.map(quoted) ?? "",
                          s.occurrence.map(quoted) ?? "", s.parentRowID?.uuidString ?? ""].joined(separator: ",")
            rows.append("\(prefix),\(token),\(unit),\(meaning),\(implements),\(side),\(identity),\(parent),\(lift),\(s.position + 1),\(s.weight),\(s.reps),\(right),\(rpe),\(kg),\(setNote),\(workoutNote)")
        }
        return rows.joined(separator: "\n")
    }

    /// A field in quotes, its own quotes doubled.
    static func quoted(_ text: String) -> String {
        let first = text.trimmingCharacters(in: .whitespacesAndNewlines).first
        let safeText = first.map { "=+-@".contains($0) } == true ? "'" + text : text
        return "\"" + safeText.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

// Generate the CSV only when a destination requests it. No app-owned temporary copy.
nonisolated private struct WorkoutCSV: Transferable, Sendable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { (_: WorkoutCSV) in
            try await MainActor.run {
                guard TrainingMode.canTrain, HistoryCommit.readable(LiftHistory.store),
                      HistoryCommit.readable(LiftHistory.dropStore), HistoryCommit.readable(TrainingLog.store),
                      let csv = WorkoutExport.csv(sets: LiftHistory.all + LiftHistory.allDrops, logs: TrainingLog.logs)
                else { throw CocoaError(.fileReadNoSuchFile) }
                return Data(csv.utf8)
            }
        }
        .suggestedFileName("Bruut workouts.csv")
    }
}

/// Private inspection only. No merge, resume, export or program transition.
private struct WorkoutRecoveryRows: View {
    @State private var copies: [SavedWorkout.RecoveryCopy] = []
    @State private var unavailable = false

    var body: some View {
        VStack(alignment: .leading) {
            if unavailable {
                Button("Couldn’t check workout recovery. Retry", action: reload)
            } else if !copies.isEmpty {
                DisclosureGroup("Workout recovery") {
                    Text("Read-only drafts. These workouts are excluded from coaching and records. You can’t resume or count them here.")
                        .font(.footnote)
                    ForEach(copies) { copy in
                        Text(verbatim: copy.detail)
                            .fixedSize(horizontal: false, vertical: true)
                            .privacySensitive()
                            .padding(.vertical, 8)
                    }
                }
                .accessibilityIdentifier("workoutRecovery")
            }
        }
        .onAppear(perform: reload)
    }

    private func reload() {
        guard TrainingMode.canTrain, !Motion.uiTesting else {
            copies = []
            unavailable = false
            return
        }
        let result = SavedWorkout.recoveryCopies()
        unavailable = result == nil
        copies = result ?? []
    }
}


struct EraseProfileData: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage("onboarded") private var onboarded = true
    @State private var deletionBlocked = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { confirmDelete = true } label: {
                Text("Erase all data")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Sprint.s2, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("deleteAccount")
            Text("Removes local records, including Quick log. Apple Health, backups and subscriptions are separate.")
                .font(.caption).foregroundStyle(Sprint.muted)
        }
        .alert("Local erase incomplete", isPresented: $deletionBlocked) {
            Button("Close", role: .cancel) {}
        } message: { Text("Some files may already be gone. Unlock your device and try again.") }
        .confirmationDialog("Erase all data?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { deleteEverything() }
        } message: {
            Text("This permanently deletes your Bruut data on this phone, including your separate manual log and any workout in progress.\n\nWorkouts, water, weight, body fat and waist measurements saved to Apple Health stay there. To delete them, open Health, choose the data type, tap Show All Data, then Edit.\n\nA Pro subscription keeps billing until you cancel it in Settings. A scheduled trial reminder may still appear.")
        }
    }

    private func deleteEverything() {
        guard DataEraser.eraseAll(session: session) else { deletionBlocked = true; return }
        session.close()
        onboarded = false
    }

}
