import StoreKit
import SwiftUI
import UserNotifications

/// One level under Profile, in plain grouped lists.
struct SettingsView: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage("restMain") private var restMain = 150
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(Recovery.offKey) private var healthOff = false
    @AppStorage("onboarded") private var onboarded = true
    @AppStorage(WorkoutSession.warmupsKey) private var warmupsOn = false
    @AppStorage(WorkoutSession.effortKey) private var rpeOn = false
    @AppStorage("autoRest") private var autoRest = true
    @AppStorage("levelsOn") private var levelsOn = true
    @State private var store = Store.shared
    @State private var paywall = false
    @State private var confirmDelete = false
    @State private var manage = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                Text("Settings").tXL()

                group("Training") {
                    // Kilograms aren't built yet, so there's nothing to pick.
                    Row {
                        TitleSub(title: "Units", sub: "Pounds everywhere for now")
                    } trailing: {
                        Text("lb").tSub()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settingsUnits")
                    link("Bar and plates", value: "\(Plates.text(bar)) lb bar", id: "settingsEquipment") { EquipmentSettingsView() }
                    Row {
                        TitleSub(title: "Rest timer", sub: "Big lifts. Accessories keep their own.")
                    } trailing: {
                        Stepper(Duration.seconds(restMain).formatted(.time(pattern: .minuteSecond)), value: $restMain, in: 60...300, step: 15)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .fixedSize()
                            .accessibilityIdentifier("restStepper")
                    }
                    smartToggle("Auto-start rest", autoRest ? "Starts the timer when you tick a set" : "Tap Start rest when you're ready", $autoRest, id: "settingsAutoRest")
                    smartToggle("Suggest warm-up sets", "Off by default. When on, every lift offers warm-ups worked out from your working weight and the plates you own. You can always add them to one lift from its ••• menu.", $warmupsOn, id: "settingsWarmups")
                    smartToggle("Log effort (RPE)", "Off by default. When on, an optional row after a set to note how hard it was. It's saved with the set and never changes your weights.", $rpeOn, id: "settingsRPE")
                    smartToggle("Strength levels", "Against competitive raw lifters at your body weight", $levelsOn, id: "settingsLevels")
                    Row(divider: false) {
                        Text("Coach voice").tTitle()
                    } trailing: {
                        Picker("Coach voice", selection: $voice) {
                            ForEach(CoachVoice.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 124)
                    }
                    NavigationLink { CoachVoiceView() } label: {
                        Text("Hear both voices").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.coral)
                    }
                    .padding(.bottom, Space.g2)
                }

                // The same rows as the water tracker's settings sheet.
                group("Water") {
                    WaterSettingsRows()
                }

                group("Notifications and sound") {
                    link("Notifications", value: "\(NotificationKind.allCases.filter(\.isOn).count) on", id: "settingsNotifications") { NotificationSettingsView() }
                    link("Sounds and haptics", value: Feel.restSound.title, id: "settingsFeel", divider: false) { FeelSettingsView() }
                }

                group("Home Screen") {
                    link("App icon", value: AppIconStore.shared.current.title, id: "settingsAppIcon", divider: false) { AppIconPicker() }
                }

                group("Connected apps") {
                    Button { if let url = URL(string: "x-apple-health://") { openURL(url) } } label: {
                        Row {
                            icon("heart.fill", Color(red: 1, green: 0.22, blue: 0.37), "Apple Health")
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text(healthOff ? "Off" : "On").tSub().foregroundStyle(healthOff ? Sprint.muted : Sprint.green)
                                chevron
                            }
                        }
                    }
                    .pressFeel()
                    Row(divider: false) {
                        icon("figure.run", Color(red: 0.99, green: 0.30, blue: 0.01), "Strava")
                    } trailing: {
                        Tag(text: "Soon", tint: Sprint.muted)
                    }
                }

                group("Bruut Pro") {
                    Row {
                        TitleSub(title: store.isPro ? "Pro is on" : "Free", sub: store.isPro ? "Adapt, every program, full history" : "Logging stays free. Pro adds Adapt and every program.")
                    } trailing: {
                        if store.isPro {
                            Button("Manage") { manage = true }.buttonStyle(.sprint(.secondary, .small))
                        } else {
                            Button("Try Pro") { paywall = true }.buttonStyle(.sprint(.tint, .small))
                                .accessibilityIdentifier("settingsTryPro")
                        }
                    }
                    Button("Restore purchases") { Task { await store.restore() } }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.coral)
                        .frame(minHeight: 44)
                }

                group("Your data") {
                    if let file = WorkoutExport.file() {
                        ShareLink(item: file, preview: SharePreview("Bruut workouts.csv")) {
                            Row {
                                icon("square.and.arrow.up", Sprint.s3, "Export workouts")
                            } trailing: {
                                HStack(spacing: Space.g2) { Text("CSV").tSub(); chevron }
                            }
                        }
                        .pressFeel()
                        .accessibilityIdentifier("exportCSV")
                    } else {
                        // Nothing logged yet: say so instead of exporting an empty file.
                        Row {
                            VStack(alignment: .leading, spacing: 2) {
                                icon("square.and.arrow.up", Sprint.s3, "Export workouts")
                                Text("Finish a workout first. The CSV holds every set you've logged.").tSub()
                            }
                        } trailing: {
                            Text("CSV").tSub()
                        }
                        .opacity(0.6)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("exportCSV")
                    }
                    privacyPolicyRow
                }

                // On its own, in red, so it can't be mistaken for the rows above.
                group(nil) {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Row(divider: false) {
                            icon("trash.fill", .red, "Erase all data")
                                .foregroundStyle(.red)
                        } trailing: { EmptyView() }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("deleteAccount")
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("About").tCap()
                    Text("Bruut \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").tSub()
                    // The how-to drawings' license asks for this credit and a
                    // link to the license.
                    Text(ExerciseArt.credit).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                    Link("CC BY-SA 4.0 license", destination: ExerciseArt.licenseURL)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Sprint.coral)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("aboutCredits")
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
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

    private func smartToggle(_ title: String, _ sub: String, _ value: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: value) { TitleSub(title: title, sub: sub) }
            .tint(Sprint.coral)
            .padding(.vertical, Space.g3)
            .overlay(alignment: .bottom) { Rectangle().fill(Sprint.line).frame(height: 1) }
            .accessibilityIdentifier(id)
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
        Row(divider: false) {
            icon("hand.raised.fill", Sprint.s3, "Privacy Policy")
        } trailing: {
            chevron
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
    }

    private func icon(_ name: String, _ tint: Color, _ title: String) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: name)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: .rect(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title).tTitle()
        }
    }

    private func link<D: View>(_ title: String, value: String, id: String, divider: Bool = true, @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            Row(divider: divider) {
                Text(title).tTitle()
            } trailing: {
                HStack(spacing: Space.g2) { Text(value).tSub(); chevron }
            }
        }
        .pressFeel()
        .accessibilityIdentifier(id)
    }

    /// Each group is its own card, like iOS Settings: the caps label above,
    /// the rows inside on the raised surface.
    private func group<Content: View>(_ title: String?, @ViewBuilder _ content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        return VStack(alignment: .leading, spacing: Space.g2) {
            if let title { Caps(text: title).padding(.leading, Space.g1) }
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, Space.g4)
                .background(Sprint.s1, in: shape)
                .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
        }
    }
}

/// Six switches, the cap and quiet hours in one line, and a Lock Screen
/// preview in whichever voice will actually show.
struct NotificationSettingsView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(NotificationPlanner.rawKey) private var rawNotifications = false
    @State private var toggles: [NotificationKind: Bool] = Dictionary(uniqueKeysWithValues: NotificationKind.allCases.map { ($0, $0.isOn) })
    @State private var denied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Notifications").tXL().lineLimit(1).minimumScaleFactor(0.7)
                    Text("Never more than 2 a day outside a workout. Nothing before 7 AM or after 9 PM.").tSub()
                }

                if denied {
                    HStack(spacing: Space.g3) {
                        Image(systemName: "bell.slash.fill").foregroundStyle(Sprint.amber)
                        Text("Notifications are off for Bruut in iOS Settings, so none of these will show.").tSub()
                        Spacer(minLength: 0)
                        Button("Open") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(.sprint(.tint, .small))
                    }
                    .panel()
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "Send me").padding(.leading, Space.g1)
                    ListCard {
                        ForEach(NotificationKind.allCases) { kind in
                            Toggle(isOn: binding(kind)) {
                                TitleSub(title: kind.title, sub: kind.when)
                            }
                            .tint(Sprint.coral)
                            .padding(.vertical, Space.g3)
                            .overlay(alignment: .bottom) { Rectangle().fill(Sprint.line).frame(height: 1) }
                            .accessibilityIdentifier("notify-\(kind.rawValue)")
                        }
                        Toggle(isOn: $rawNotifications) {
                            TitleSub(title: "Raw in notifications", sub: voice == CoachVoice.raw.rawValue ? "Off keeps your lock screen plain" : "Turn on Raw in Coach voice first")
                        }
                        .tint(Sprint.coral)
                        .disabled(voice != CoachVoice.raw.rawValue)
                        .padding(.vertical, Space.g3)
                        .accessibilityIdentifier("rawNotifications")
                    }
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    HStack {
                        Caps(text: "On your Lock Screen", color: .white)
                        Spacer()
                        Caps(text: NotificationPlanner.usesRaw ? "Raw" : "Plain")
                    }
                    ForEach(NotificationPlanner.samples, id: \.self) { n in
                        HStack(alignment: .top, spacing: Space.g3) {
                            Text("B")
                                .font(.display(16, .heavy))
                                .foregroundStyle(Sprint.coralInk)
                                .frame(width: 30, height: 30)
                                .background(Sprint.coral, in: .rect(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(n.title).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(n.time).font(.caption2).foregroundStyle(Sprint.muted)
                                }
                                Text(n.body(raw: NotificationPlanner.usesRaw)).font(.subheadline)
                                    .contentTransition(.opacity)
                            }
                        }
                        .padding(Space.g3)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(Space.g4)
                .background(
                    LinearGradient(colors: [Color(red: 0.25, green: 0.12, blue: 0.10), Color(red: 0.07, green: 0.07, blue: 0.12)], startPoint: .top, endPoint: .bottom),
                    in: .rect(cornerRadius: Radius.panel, style: .continuous)
                )
                .animation(Motion.glide, value: rawNotifications)
                .animation(Motion.glide, value: voice)
                .accessibilityIdentifier("notificationPreview")
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Sounds and haptics").tXL().lineLimit(1).minimumScaleFactor(0.7)
                    Text("Sounds mix with your music and follow the Silent switch.").tSub()
                }

                section(nil) {
                    toggle("Sounds", "speaker.wave.2.fill", Sprint.s3, $sounds, id: "feelSounds")
                    toggle("Haptics", "waveform", Sprint.s3, $haptics, id: "feelHaptics", divider: false)
                }

                section("Rest timer sound") {
                    ForEach(Feel.RestSound.allCases) { sound in
                        Button {
                            restSound = sound.rawValue
                            Feel.preview(sound)
                        } label: {
                            Row {
                                Text(sound.title).tTitle()
                            } trailing: {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(Sprint.coral)
                                    .opacity(restSound == sound.rawValue ? 1 : 0)
                            }
                            .contentShape(.rect)
                        }
                        .pressFeel()
                        .accessibilityAddTraits(restSound == sound.rawValue ? .isSelected : [])
                        .accessibilityIdentifier("restSound-\(sound.rawValue)")
                    }
                    Row(divider: false) {
                        Text("Volume").tTitle()
                    } trailing: {
                        Picker("Volume", selection: $volume) {
                            Text("Low").tag(0)
                            Text("Normal").tag(1)
                            Text("High").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)
                        .accessibilityIdentifier("restVolume")
                    }
                }
                .onChange(of: volume) { Feel.preview(Feel.restSound) }

                section("When your phone is on Silent", foot: "Rings through Silent and Focus, and on your Watch. Apple shows it like an alarm, with a Stop button.") {
                    toggle("Alarm-style rest timer", "alarm.fill", Sprint.coral, $alarm, id: "alarmRest", divider: false)
                }
                .onChange(of: alarm) { _, on in if on { RestAlarm.shared.prepare() } }

                section(nil, foot: "A Fitness Focus can mute rest alerts. Allow Bruut there so the timer always reaches you.") {
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        Row(divider: false) {
                            icon("moon.fill", Color(red: 0.37, green: 0.36, blue: 0.9), "Let Bruut through Focus")
                        } trailing: {
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("focusSettings")
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("feelSettings")
    }

    private func section<Content: View>(_ title: String?, foot: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            if let title { Text(title).tCap() }
            VStack(spacing: 0) { content() }
                .padding(.horizontal, Space.g4)
                .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            if let foot { Text(foot).tSub().padding(.horizontal, Space.g1) }
        }
    }

    private func toggle(_ title: String, _ symbol: String, _ tint: Color, _ value: Binding<Bool>, id: String, divider: Bool = true) -> some View {
        Toggle(isOn: value) { icon(symbol, tint, title) }
            .tint(Sprint.coral)
            .padding(.vertical, Space.g3)
            .overlay(alignment: .bottom) { if divider { Rectangle().fill(Sprint.line).frame(height: 1) } }
            .accessibilityIdentifier(id)
    }

    private func icon(_ name: String, _ tint: Color, _ title: String) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: name)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: .rect(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title).tTitle()
        }
    }
}

/// Every set you've logged, oldest first, as CSV. One workout's sets share
/// its date and time, which is how rows group into workouts.
enum WorkoutExport {
    static let header = "workout_date,lift,set,weight_lb,reps,reps_right,rpe"

    /// The file, or nil when nothing has been logged yet.
    static func file() -> URL? {
        // By workout time; within a workout, in the order the sets were saved.
        let sets = LiftHistory.all.enumerated()
            .sorted { a, b in a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset }
            .map { $0.element }
        guard !sets.isEmpty else { return nil }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH:mm"
        var rows = [header]
        for s in sets {
            let lift = "\"" + s.lift.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            let right = s.repsRight.map(String.init) ?? ""
            let rpe = s.rpe.map { String(format: "%g", $0) } ?? ""
            rows.append("\(stamp.string(from: s.date)),\(lift),\(s.position + 1),\(s.weight),\(s.reps),\(right),\(rpe)")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Bruut workouts.csv")
        do {
            try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return nil
        }
        return url
    }
}
