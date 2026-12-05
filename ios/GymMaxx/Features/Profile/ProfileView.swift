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
    @State private var store = Store.shared
    @State private var icons = AppIconStore.shared
    @State private var paywall = false
    @State private var editing = false
    @Environment(\.openURL) private var openURL
    let close: () -> Void

    var body: some View {
        let logs = TrainingLog.logs
        let summary = TrainingLog.summary()
        let plates = PlateWall.current()
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header

                ProfileHeader(name: name, since: since(logs),
                              stats: headerStats(logs: logs, plates: plates, summary: summary)) {
                    editing = true
                }

                training
                app
                account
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

    /// "Fri, Dec 4 · Profile", and the × exactly where the avatar was.
    private var header: some View {
        HStack(spacing: Space.g3) {
            Text("\(Day.today) · Profile")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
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
        }
        .frame(minHeight: 44)
    }

    // MARK: Groups

    /// How you train: your kit, units and the logger's settings.
    private var training: some View {
        BoardGroup {
            link("Equipment", icon: "dumbbell.fill", value: "\(Plates.text(bar)) lb bar", id: "equipmentSettings") {
                EquipmentSettingsView()
            }
            BoardRow(icon: "ruler", title: "Units", value: "lb · in · oz")
                .accessibilityIdentifier("profileUnits")
            link("Workout", icon: "timer", value: "Rest, warm-ups, water", id: "openSettings", divider: false) {
                SettingsView()
            }
        }
    }

    /// How Bruut talks to you and looks on your Home Screen.
    private var app: some View {
        BoardGroup {
            link("Coach voice", icon: "waveform", value: voice, id: "coachVoice") { CoachVoiceView() }
            link("App icon", icon: "app.fill", value: icons.current.title, id: "profileAppIcon") { AppIconPicker() }
            link("Notifications", icon: "bell.fill", value: "\(NotificationKind.allCases.filter(\.isOn).count) on",
                 id: "profileNotifications", divider: false) { NotificationSettingsView() }
        }
    }

    /// Apple Health, your data, Pro and the small print.
    private var account: some View {
        BoardGroup {
            Button { if let url = URL(string: "x-apple-health://") { openURL(url) } } label: {
                BoardRow(icon: "heart.fill", title: "Apple Health", value: healthOff ? "Off" : "On", chevron: true)
            }
            .pressFeel()
            .accessibilityIdentifier("profileAppleHealth")
            link("Your data", icon: "square.and.arrow.up", value: "Export, erase", id: "profileYourData") { SettingsView() }
            if !store.isPro {
                Button { paywall = true } label: {
                    BoardRow(icon: "bolt.fill", title: "Bruut Pro", value: "\(Store.trialDays) days free", chevron: true)
                }
                .pressFeel()
                .accessibilityLabel("Try Bruut Pro free for \(Store.trialDays) days. Adapt picks today's weight from your recovery.")
                .accessibilityIdentifier("profileTryPro")
            }
            link("About", icon: "info.circle.fill", value: Self.version, id: "profileAbout", divider: false) {
                PrivacyPolicyView()
            }
        }
    }

    private static var version: String {
        "Bruut " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    }

    private func link<D: View>(_ title: String, icon: String, value: String, id: String, divider: Bool = true,
                               @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: {
            BoardRow(icon: icon, title: title, value: value, chevron: true, divider: divider)
        }
        .pressFeel()
        .accessibilityIdentifier(id)
    }

    // MARK: Header numbers

    /// "Lifting with Bruut since Oct 2026", from the first workout logged;
    /// nil before it.
    private func since(_ logs: [WorkoutLog]) -> String? {
        logs.map(\.date).min().map { "Lifting with Bruut since \($0.formatted(.dateTime.month(.abbreviated).year()))" }
    }

    /// Workouts, records (gold) and the weekly streak. Records are the
    /// Plate Wall's plates, so Profile and Progress always agree. Empty
    /// before the first workout, so the header says what will fill it.
    private func headerStats(logs: [WorkoutLog], plates: [RecordPlate], summary: TrainingLog.Summary) -> [ProfileStat] {
        guard !logs.isEmpty else { return [] }
        let week = summary.current
        let met = week.map { ($0.sessions >= $0.target) } ?? false
        return [
            ProfileStat(id: "workouts", value: "\(logs.count)", label: logs.count == 1 ? "Workout" : "Workouts"),
            ProfileStat(id: "records", value: "\(plates.count)", label: plates.count == 1 ? "Record" : "Records",
                        tone: plates.isEmpty ? .plain : .gold, plate: true),
            ProfileStat(id: "streak", value: "\(summary.streak)", label: "Week streak", tone: met ? .green : .plain,
                        spoken: "\(summary.streak) week streak."),
        ]
    }
}

/// Zoom ids for the screens Progress opens from its own cards.
enum ProfileZoom {
    static let plateWall = "zoom.plateWall"
    static let yearInIron = "zoom.yearInIron"
}
