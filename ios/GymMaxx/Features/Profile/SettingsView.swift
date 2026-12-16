import StoreKit
import UniformTypeIdentifiers
import SwiftUI
import UserNotifications

/// The pages under the profile that used to be one Settings screen. The
/// profile holds every setting as a row now (mockups/app-v1 p-profile.js);
/// `SettingsView` stays as the way the app's routes open them: Workout by
/// default (`Route.settings`), Apple Health, and Your data.
struct SettingsView: View {
    enum Section: String {
        case all = "Workout"
        case access = "Apple Health"
        case data = "Your data"
        case units = "Units"
        case subscriptions = "Your plan"
    }
    var section = Section.all

    var body: some View {
        switch section {
        case .all, .units: PrfWorkoutPage()
        case .access: PrfHealthPage()
        case .data, .subscriptions: PrfDataPage()
        }
    }
}

// MARK: - Workout

/// Rest, logging and the coach (p-workout): the rest timer, start rest on
/// a tick, the countdown, warm-ups, effort, coach hints and the voice. Then
/// the coach's lessons and the two answers program suggestions use.
struct PrfWorkoutPage: View {
    @AppStorage("restMain") private var restMain = 150
    @AppStorage("autoRest") private var autoRest = true
    /// Read by the logger: a short count before a workout opens. Off by default.
    @AppStorage("startCountdown") private var startCountdown = false
    @AppStorage(WorkoutSession.warmupsKey) private var warmupsOn = false
    @AppStorage(WorkoutSession.effortKey) private var rpeOn = false
    @AppStorage("coachHintsV1") private var coachHints = true
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(ProfileLessons.key) private var lessonsRead = 0
    @AppStorage("goal") private var focus = 0
    @AppStorage("experience") private var experience = 0

    private static let experienceBands = ["Under a year", "1 to 3 years", "3 years or more"]

    var body: some View {
        PrfPage(title: "Workout", id: "workoutSettings") {
            PrfTitle(label: "Settings", title: "Workout")
            rest
            logging
            coach
            about
        }
        .onChange(of: voice) { Task { await NotificationPlanner.refreshRecurring() } }
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Rest", top: 18)
            PrfControlRow(title: "Rest timer") {
                PrfStepper(value: PrfTime.minSec(restMain), label: "Rest timer", canDown: restMain > 60, canUp: restMain < 300,
                           width: 56, id: "restStepper",
                           down: { restMain = max(60, restMain - 15) }, up: { restMain = min(300, restMain + 15) })
            }
            PrfSwitchRow(title: "Start rest on tick", isOn: $autoRest, last: true, id: "settingsAutoRest")
            PrfNote(text: "A routine’s own rest comes first")
        }
    }

    private var logging: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Logging")
            PrfSwitchRow(title: "Countdown at Start", isOn: $startCountdown, id: "settingsStartCountdown")
            PrfSwitchRow(title: "Offer warm-up sets", isOn: $warmupsOn, id: "settingsWarmups")
            PrfSwitchRow(title: "Log effort (RPE)", isOn: $rpeOn, last: true, id: "settingsRPE")
        }
    }

    private var coach: some View {
        let read = ProfileLessons.all.filter { $0.read(in: lessonsRead) }.count
        return VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Coach")
            PrfSwitchRow(title: "Coach hints", isOn: $coachHints, id: "coachHints")
            PrfControlRow(title: "Voice") {
                PrfSegmented(options: CoachVoice.allCases, selected: CoachVoice(rawValue: voice) ?? .plain,
                             title: { $0.rawValue }, label: "Coach voice", width: 120,
                             ident: { "voiceSeg-\($0.rawValue)" }) { picked in
                    voice = picked.rawValue
                }
            }
            PrfLinkRow(title: "Hear both voices", id: "coachVoice") { CoachVoiceView() }
            PrfLinkRow(title: "Lessons", value: "\(read) of \(ProfileLessons.all.count)", last: true, id: "profileLessons") {
                ProfileLessonLibrary()
            }
        }
    }

    /// Used for program suggestions only (programs are on hold).
    private var about: some View {
        let focuses = OnboardingFlow.goals.map { $0.0 }
        let bands = Self.experienceBands
        return VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "You")
            PrfLinkRow(title: "Focus", value: focuses.indices.contains(focus) ? focuses[focus] : "Choose", id: "profileFocus") {
                PrfChoicePage(title: "Focus", options: focuses, choice: $focus)
            }
            PrfLinkRow(title: "Experience", value: bands.indices.contains(experience) ? bands[experience] : "Choose",
                       last: true, id: "profileExperience") {
                PrfChoicePage(title: "Experience", options: bands, choice: $experience)
            }
        }
    }
}

// MARK: - Notifications

/// A switch for each notification Bruut sends (p-notify), Raw on the Lock
/// Screen when the voice is Raw, and the quiet hours in one line. When iOS
/// has notifications off, one row says so and opens Settings.
struct NotificationSettingsView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(NotificationPlanner.rawKey) private var rawNotifications = false
    @AppStorage(NotificationKind.rest.key) private var rest = true
    @AppStorage(NotificationKind.reminder.key) private var reminder = true
    @AppStorage(NotificationKind.recap.key) private var recap = true
    @AppStorage(NotificationKind.comeback.key) private var comeback = true
    @State private var denied = false

    var body: some View {
        let on = [reminder, rest, recap, comeback].filter { $0 }.count
        PrfPage(title: "Notifications", id: "notificationSettings") {
            PrfTitle(label: "\(on) of 4 on", title: "Notifications")
            if denied {
                PrfActionRow(glyph: .bell, title: "Off in iOS Settings", value: "Open", id: "notificationsDenied") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                }
                .padding(.top, 10)
            }
            VStack(spacing: 0) {
                PrfSwitchRow(title: "Workout reminder", isOn: $reminder, id: "notify-\(NotificationKind.reminder.rawValue)")
                PrfSwitchRow(title: "Rest timer ends", isOn: $rest, id: "notify-\(NotificationKind.rest.rawValue)")
                PrfSwitchRow(title: "Monday recap", isOn: $recap, id: "notify-\(NotificationKind.recap.rawValue)")
                PrfSwitchRow(title: "Comeback nudge", isOn: $comeback, last: true, id: "notify-\(NotificationKind.comeback.rawValue)")
            }
            .padding(.top, 12)
            if voice == CoachVoice.raw.rawValue {
                PrfSection(title: "Voice")
                PrfSwitchRow(title: "Raw on the Lock Screen", isOn: $rawNotifications, last: true, id: "rawNotifications")
            }
            PrfNote(text: "Only between 7 AM and 9 PM", top: 12)
        }
        .task {
            guard !Motion.uiTesting else { return }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            denied = settings.authorizationStatus == .denied
        }
        .onChange(of: [reminder, rest, recap, comeback, rawNotifications]) {
            Task { await NotificationPlanner.refreshRecurring() }
        }
    }
}

// MARK: - Sounds and haptics

/// Sounds, haptics and gym mode; the moments that can make a sound; the
/// rest timer's sound and volume; and ringing on Silent (p-feel, motion
/// spec section 4). Each switch takes effect at once: the keys are Feel's.
/// Picking a sound plays it.
struct FeelSettingsView: View {
    @AppStorage(Feel.soundsKey) private var sounds = true
    @AppStorage(Feel.hapticsKey) private var haptics = true
    @AppStorage(Feel.gymModeKey) private var gymMode = true
    @AppStorage(Feel.restKnocksKey) private var knocks = true
    @AppStorage(Feel.recordClinkKey) private var clink = false
    @AppStorage(Feel.finishSoundKey) private var finishSound = false
    @AppStorage(Feel.restSoundKey) private var restSound = Feel.RestSound.bell.rawValue
    @AppStorage(Feel.restVolumeKey) private var volume = 1
    @AppStorage(Feel.alarmKey) private var alarm = false

    private static let volumes = ["Low", "Normal", "High"]

    var body: some View {
        PrfPage(title: "Sounds and haptics", id: "feelSettings") {
            PrfTitle(label: "Follows the Silent switch", title: "Sounds and haptics")
            VStack(spacing: 0) {
                PrfSwitchRow(title: "Sounds", isOn: $sounds, id: "feelSounds")
                PrfSwitchRow(title: "Haptics", isOn: $haptics, id: "feelHaptics")
                PrfSwitchRow(title: "Gym mode", isOn: $gymMode, last: true, id: "feelGymMode")
            }
            .padding(.top, 12)
            PrfNote(text: "Gym mode taps harder while you train")
            moments
            restSounds
            silent
        }
    }

    private var moments: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Moments")
            PrfSwitchRow(title: "Rest-over knocks", isOn: $knocks, id: "feelKnocks")
            PrfSwitchRow(title: "Record clink", isOn: $clink, id: "feelClink")
            PrfSwitchRow(title: "Finish sound", isOn: $finishSound, last: true, id: "feelFinishSound")
        }
    }

    private var restSounds: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Rest timer sound")
            ForEach(Feel.RestSound.allCases) { sound in
                let on = restSound == sound.rawValue
                Button {
                    restSound = sound.rawValue
                    Feel.selection()
                    Feel.preview(sound)
                } label: {
                    PrfChoiceRow(title: sound.title, on: on)
                }
                .buttonStyle(PrfPress())
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("restSound-\(sound.rawValue)")
            }
            PrfControlRow(title: "Volume", last: true) {
                PrfSegmented(options: [0, 1, 2], selected: min(2, max(0, volume)), title: { Self.volumes[$0] },
                             label: "Volume", width: 204, ident: { "restVolume-\($0)" }) { picked in
                    volume = picked
                }
                .accessibilityIdentifier("restVolume")
            }
        }
        .onChange(of: volume) { Feel.preview(Feel.restSound) }
    }

    private var silent: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "On Silent")
            PrfSwitchRow(title: "Ring like an alarm", isOn: $alarm, id: "alarmRest")
            PrfActionRow(title: "Let Bruut through Focus", last: true, id: "focusSettings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
            PrfNote(text: "Rings through Silent and Focus, with a Stop button")
        }
        .onChange(of: alarm) { _, on in if on { RestAlarm.shared.prepare() } }
    }
}

// MARK: - Your data

/// Export workouts as a short confirmation (p-export): what the file holds,
/// then the share sheet. Older private data and read-only workout drafts,
/// when there are any, come under it.
struct PrfExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text("Export workouts")
                        .font(BruutFont.text(17, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    PrfTextAction(title: "Cancel") { dismiss() }
                        .accessibilityIdentifier("exportCancel")
                }
                .padding(.top, 18)
                .padding(.horizontal, 20)
                PrfExportContent()
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .environment(\.prfMetrics, PrfMetrics(small: false))
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(BruutColor.surface)
    }
}

/// The same as a page, where a route asks for Your data.
struct PrfDataPage: View {
    var body: some View {
        PrfPage(title: "Your data", id: "dataPage") {
            PrfTitle(label: "On this phone", title: "Your data")
            PrfExportContent()
        }
    }
}

/// The counts in the file, the export key, then the older data and the
/// workout drafts when there are any.
private struct PrfExportContent: View {
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let sets = LiftHistory.all + LiftHistory.allDrops
        let workouts = Set(sets.map(\.date)).count
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                figure(workouts.formatted(), workouts == 1 ? "workout" : "workouts")
                figure(sets.count.formatted(), sets.count == 1 ? "set" : "sets")
                figure("CSV", "file")
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 12)
            PrfNote(text: "With notes, in lb and kg", top: 12)
            Group {
                if sets.isEmpty {
                    Text("Nothing to export yet")
                        .frame(maxWidth: .infinity)
                        .modifier(PrfGreyKeyFace(height: m.key))
                        .accessibilityIdentifier("exportShare")
                } else {
                    ShareLink(item: WorkoutCSV(), preview: SharePreview("Bruut workouts.csv")) {
                        Text("EXPORT").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BruutRedKeyStyle(height: m.key))
                    .accessibilityIdentifier("exportShare")
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, 16)
            LegacyHealthControls()
                .padding(.top, 20)
            WorkoutRecoveryRows()
                .padding(.horizontal, m.gutter)
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        let size: CGFloat = m.small ? 20 : 22
        return VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(BruutFont.wide(size, type))
                .tracking(-0.03 * size)
                .foregroundStyle(BruutColor.text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A neutral key's face for a label that isn't a button (nothing to do).
struct PrfGreyKeyFace: ViewModifier {
    var height: CGFloat = 54
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.grey2)
            .lineLimit(1)
            .frame(minHeight: height)
            .background(Capsule().fill(BruutColor.raised))
            .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) }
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
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if unavailable {
                Button(action: reload) {
                    Text("Couldn’t check workout drafts. Retry")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(PrfPress())
                .padding(.top, 20)
            } else if !copies.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Read-only drafts. Not in coaching or records.")
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(copies) { copy in
                            Text(verbatim: copy.detail)
                                .font(BruutFont.text(15, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                                .fixedSize(horizontal: false, vertical: true)
                                .privacySensitive()
                                .padding(.vertical, 8)
                        }
                    }
                } label: {
                    Text("Workout drafts")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .frame(minHeight: 44)
                }
                .tint(BruutColor.grey1)
                .padding(.top, 20)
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

/// Erase all data: the red row last on the profile, behind a short sheet
/// whose key has to be tapped twice (p-erase).
struct EraseProfileData: View {
    @Environment(WorkoutSession.self) private var session
    @AppStorage("onboarded") private var onboarded = true
    @State private var store = Store.shared
    @State private var deletionBlocked = false
    /// The screenshot walk opens the confirmation (`-screen prfErase`).
    @State private var confirmDelete = PrfRoute.stagedScreen == "prfErase"

    var body: some View {
        PrfRedRow(glyph: .trash, title: "Erase all data", last: true, id: "deleteAccount") {
            confirmDelete = true
        }
        .sheet(isPresented: $confirmDelete) {
            PrfConfirmSheet(title: "Erase all data?",
                            line: "Everything on this phone",
                            sub: store.isPro
                                ? "A workout in progress too · Apple Health keeps its copy · Your subscription bills until you cancel it in Settings"
                                : "A workout in progress too · Apple Health keeps its copy",
                            key: "Erase", armedKey: "Tap again to erase", id: "eraseConfirm") {
                confirmDelete = false
                deleteEverything()
            }
        }
        .alert("Erase didn’t finish", isPresented: $deletionBlocked) {
            Button("Close", role: .cancel) {}
        } message: { Text("Some data may be gone already. Unlock your iPhone and try again.") }
    }

    private func deleteEverything() {
        guard DataEraser.eraseAll(session: session) else { deletionBlocked = true; return }
        session.close()
        onboarded = false
    }
}
