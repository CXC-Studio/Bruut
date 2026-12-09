import StoreKit
import SwiftUI
import UserNotifications

/// One level under Profile: boards of rows under the inline title, no
/// second title in the content. Switches are green, links white with a
/// chevron, and Erase all data is red text behind a confirmation.
struct SettingsView: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.barKgKey) private var barKg = KiloKit.bar
    /// Pounds or kilograms (`Units`). A new install starts on the region's.
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @AppStorage("restMain") private var restMain = 150
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(Recovery.offKey) private var healthOff = false
    @AppStorage("onboarded") private var onboarded = true
    @AppStorage(WorkoutSession.warmupsKey) private var warmupsOn = false
    @AppStorage(WorkoutSession.effortKey) private var rpeOn = false
    @AppStorage("autoRest") private var autoRest = true
    @AppStorage("levelsOn") private var levelsOn = true
    /// Read by the logger: a short count before a workout opens. Off by default.
    @AppStorage("startCountdown") private var startCountdown = false
    @State private var store = Store.shared
    @State private var paywall = false
    @State private var confirmDelete = false
    @State private var manage = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                training

                // The same rows as the water tracker's settings sheet. They
                // draw their own hairlines; the board gives them the inset.
                BoardGroup(title: "Water") {
                    WaterSettingsRows()
                        .padding(.horizontal, 14)
                }

                BoardGroup(title: "Notifications and sound") {
                    link("Notifications", value: "\(NotificationKind.allCases.filter(\.isOn).count) on", id: "settingsNotifications") { NotificationSettingsView() }
                    link("Sounds and haptics", value: Feel.restSound.title, id: "settingsFeel", divider: false) { FeelSettingsView() }
                }

                BoardGroup(title: "Home Screen") {
                    link("App icon", value: AppIconStore.shared.current.title, id: "settingsAppIcon", divider: false) { AppIconPicker() }
                }

                connectedApps

                // Only once Pro is offered again, or for someone who has it.
                if Store.offersPro || store.isPro { pro }

                yourData

                about
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Settings")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
        .manageSubscriptionsSheet(isPresented: $manage)
        .confirmationDialog("Erase all data?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { deleteEverything() }
        } message: {
            Text("This erases your workouts, program, lab results and settings from this phone. It can't be undone. Workouts Bruut saved to Apple Health stay there. A Pro subscription keeps billing until you cancel it in Settings.")
        }
    }

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lb }

    // MARK: Boards

    private var training: some View {
        BoardGroup(title: "Training") {
            BoardControlRow(title: "Units", sub: unit == .kg ? "Kilograms for every weight, plate and program" : "Pounds for every weight, plate and program") {
                SegmentedTrack(options: WeightUnit.allCases, selected: unit, title: { $0.symbol },
                               identifier: { "unit-\($0.rawValue)" }, label: "Units") { picked in
                    guard picked != unit else { return }
                    withAnimation(Motion.snap) { unitRaw = picked.rawValue }
                    Units.set(picked)
                    // The widgets and the Live Activity follow.
                    WidgetSync.publish(session)
                    HomeWidgets.refresh()
                }
                .frame(width: 120)
            }
            .accessibilityIdentifier("settingsUnits")
            link("Bar and plates", value: "\(Plates.text(unit == .kg ? barKg : bar)) \(unit.symbol) bar", id: "settingsEquipment") { EquipmentSettingsView() }
            BoardControlRow(title: "Rest timer", sub: "Big lifts. Accessories keep their own.") {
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
                           sub: "Off by default. When on, every lift offers warm-ups worked out from your working weight and the plates you own. You can always add them to one lift from its ••• menu.",
                           isOn: $warmupsOn)
                .accessibilityIdentifier("settingsWarmups")
            BoardToggleRow(title: "Log effort (RPE)",
                           sub: "Off by default. When on, an optional row after a set to note how hard it was. It's saved with the set and never changes your weights.",
                           isOn: $rpeOn)
                .accessibilityIdentifier("settingsRPE")
            BoardToggleRow(title: "Strength levels", sub: "Against competitive raw lifters at your body weight", isOn: $levelsOn)
                .accessibilityIdentifier("settingsLevels")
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
        BoardGroup(title: "Connected apps") {
            Button { if let url = URL(string: "x-apple-health://") { openURL(url) } } label: {
                BoardRow(icon: "heart.fill", title: "Apple Health", value: healthOff ? "Off" : "On", chevron: true)
            }
            .pressFeel()
            BoardRow(icon: "figure.run", title: "Strava", value: "Soon", divider: false)
        }
    }

    private var pro: some View {
        BoardGroup(title: "Bruut Pro", tag: store.isPro ? nil : "\(Store.trialDays) days free") {
            if store.isPro {
                Button { manage = true } label: {
                    BoardRow(title: "Manage subscription", detail: "Pro is on", chevron: true)
                }
                .pressFeel()
            } else {
                Button { paywall = true } label: {
                    BoardRow(title: "Try Bruut Pro", detail: "Logging stays free.", chevron: true)
                }
                .pressFeel()
                .accessibilityIdentifier("settingsTryPro")
            }
            Button { Task { await store.restore() } } label: {
                BoardRow(title: "Restore purchases", divider: false)
            }
            .pressFeel()
        }
    }

    private var yourData: some View {
        BoardGroup(title: "Your data") {
            if let file = WorkoutExport.file() {
                ShareLink(item: file, preview: SharePreview("Bruut workouts.csv")) {
                    BoardRow(icon: "square.and.arrow.up", title: "Export workouts", value: "CSV", chevron: true)
                }
                .pressFeel()
                .accessibilityIdentifier("exportCSV")
            } else {
                // Nothing logged yet: say so instead of exporting an empty file.
                BoardRow(icon: "square.and.arrow.up", title: "Export workouts",
                         detail: "Finish a workout first. The CSV holds every set you've logged.", value: "CSV")
                    .opacity(0.6)
                    .accessibilityIdentifier("exportCSV")
            }
            privacyPolicyRow
            // Red text only, last, and behind a confirmation.
            Button(role: .destructive) { confirmDelete = true } label: {
                HStack(spacing: Space.g3) {
                    Text("Erase all data").tTitle()
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Sprint.destructive)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityIdentifier("deleteAccount")
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("About").tCap()
            Text("Bruut \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").tSub()
        }
        .padding(.horizontal, Space.g1)
        .padding(.top, Space.g2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("about")
    }

    private func deleteEverything() {
        DataEraser.eraseAll()
        session.close()
        onboarded = false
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
                Text("Nothing before 7 AM or after 9 PM, outside a workout.")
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

/// Every set you've logged, oldest first, as CSV. One workout's sets share
/// its date and time, which is how rows group into workouts. Weights are in
/// both units, named in the header: `weight_lb` as stored (whole pounds),
/// `weight_kg` as the app shows kilograms (to the half). Then the set's note
/// and the workout's note. Lifts you made yourself are there by name like
/// any other, deleted ones included.
enum WorkoutExport {
    static let header = "workout_date,lift,set,weight_lb,reps,reps_right,rpe,weight_kg,set_note,workout_note"

    /// The file, or nil when nothing has been logged yet.
    static func file() -> URL? {
        guard let text = csv(sets: LiftHistory.all, logs: TrainingLog.logs) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Bruut workouts.csv")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return nil
        }
        return url
    }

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
        stamp.dateFormat = "yyyy-MM-dd HH:mm"
        var rows = [header]
        for s in sets {
            let lift = quoted(s.lift)
            let right = s.repsRight.map(String.init) ?? ""
            let rpe = s.rpe.map { String(format: "%g", $0) } ?? ""
            let kg = Units.number(s.weight, .kg)
            let setNote = s.note.map(quoted) ?? ""
            let workoutNote = notes[s.date].map(quoted) ?? ""
            rows.append("\(stamp.string(from: s.date)),\(lift),\(s.position + 1),\(s.weight),\(s.reps),\(right),\(rpe),\(kg),\(setNote),\(workoutNote)")
        }
        return rows.joined(separator: "\n")
    }

    /// A field in quotes, its own quotes doubled.
    static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
