import SwiftUI
import UserNotifications
import WidgetKit

enum ExternalAccess {
    static var adultConfirmed: Bool { TrainingMode.adultConfirmed }

    static func reset() {
        TrainingMode.store?.removeObject(forKey: TrainingMode.key)
        disconnect()
    }

    static func disconnect(preservingSession: Bool = false) {
        ProOffer.clear()
        StepHistory.shared.clearCachedReadings()
        StepsStore.shared.clearCachedReadings()
        HealthAccess.shared.disconnect()
        if TrainingMode.plansAvailable {
            BodyStore.shared.disconnectHealth()
            WaterStore.shared.disconnectHealth()
        }
        BodyNumbers.shared.clearCachedReadings()
        AppLinks.disconnect()
        HomeWidgets.disconnect()
        NotificationRouter.shared.open = nil
        if !preservingSession { WorkoutControl.handler = nil }
        AppNavigator.shared.request = nil
        ProfilePresenter.shared.close()
        clearTrainingSurfaces()
    }

    /// Leave the workout store, legacy entries, billing and iOS grants intact.
    /// External controls lose their tickets. A new workout can issue fresh ones
    /// only after the user explicitly enables optional features again.
    static func useLocalOnly() -> Bool {
        guard UIApplication.shared.isProtectedDataAvailable,
              let store = TrainingMode.store, adultConfirmed else { return false }
        store.set(TrainingMode.local.rawValue, forKey: TrainingMode.key)
        guard TrainingMode.canTrain, !adultConfirmed else { return false }
        disconnect(preservingSession: true)
        HealthAccess.shared.forgetHealthRequest()
        BodyStore.shared.disableHealthSync()
        WaterStore.shared.disableHealthSync()
        UserDefaults.standard.removeObject(forKey: BodyNumbers.askedKey)
        StepsStore.shared.updateLegGoal(publish: false)
        return true
    }

    static func clearTrainingSurfaces() {
        StepsWake.stop()
        // Remove derived previews, preserving actual histories and unprocessed water entries.
        for key in [TrainingMode.stepsRequestKey, StepAdjustment.key, SessionSnapshot.key, WidgetSnapshot.key, TodaySnapshot.key, ProgressSnapshot.key,
                    StepsSnapshot.key, WaterSnapshot.key, HeatmapSnapshot.key] {
            TrainingMode.store?.removeObject(forKey: key)
        }
        ControlCenter.shared.reloadControls(ofKind: WaterSnapshot.addControlKind)
        ControlCenter.shared.reloadControls(ofKind: WaterSnapshot.removeControlKind)
        NotificationPlanner.disconnect()
        RestAlerts.shared.endAllActivities()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Entry point for individual sets from setup, Train and Settings. Keep the
/// original decimal journal intact. A single set is not a completed visit.
struct QuickLogLink: View {
    @State private var shown = false

    var body: some View {
        Button {
            shown = true
        } label: {
            Label("Quick log", systemImage: "square.and.pencil")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("quickLog")
        .sheet(isPresented: $shown) { ManualTrainingView() }
    }
}

/// Offered only inside Settings / the optional Health destination. This
/// declaration alone never requests sharing or authorizes a purchase.
struct OptionalTrainingAccess: View {
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var mode = TrainingMode.choose.rawValue
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        if mode == TrainingMode.local.rawValue && !ExternalAccess.adultConfirmed {
            Button {
                confirming = true
            } label: {
                Label("Optional Coach and Health features", systemImage: "slider.horizontal.3")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("optionalAccess")
            .confirmationDialog("Adult features", isPresented: $confirming, titleVisibility: .visible) {
                Button("I’m an adult · Enable features") {
                    guard mode == TrainingMode.local.rawValue, TrainingMode.plansAvailable,
                          UIApplication.shared.isProtectedDataAvailable, let db = TrainingMode.store else {
                        failed = true
                        return
                    }
                    // Never reactivate a prior user's connections on a shared device.
                    HealthAccess.shared.forgetHealthRequest()
                    BodyStore.shared.disableHealthSync()
                    WaterStore.shared.disableHealthSync()
                    UserDefaults.standard.removeObject(forKey: BodyNumbers.askedKey)
                    mode = TrainingMode.coached.rawValue
                    failed = db.string(forKey: TrainingMode.key) != TrainingMode.coached.rawValue
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Live coaching suggestions and connected features are for adults. Each Apple Health connection is optional and has its own controls. You can keep training without them.")
            }
            if failed { Text("Could not update access. Unlock your iPhone and retry.") }
        }
    }
}

private struct SessionTimer: View {
    @State private var started: Date?
    @State private var elapsed: TimeInterval = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Text("Stopwatch").font(.headline)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(elapsed + (started.map { max(0, context.date.timeIntervalSince($0)) } ?? 0))
                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60)).font(.largeTitle.monospacedDigit())
            }
            HStack {
                Button(started == nil ? "Start" : "Pause") {
                    if let start = started {
                        elapsed += max(0, Date.now.timeIntervalSince(start))
                        started = nil
                    } else { started = .now }
                }
                Button("Reset") { elapsed = 0; started = nil }
            }
            Button("Close") { dismiss() }
        }
        .buttonStyle(.bordered)
    }
}

struct ManualTrainingView: View {
    var standalone = false
    @Environment(\.dismiss) private var dismiss
    @State private var eraseEverything = false
    @State private var eraseIssue = false
    @State private var opened: ManualJournal.Snapshot?
    private var entries: [ManualEntry] { opened?.entries ?? [] }
    @State private var exercise = ""
    @State private var reps = ""
    @State private var load = ""
    @State private var unit = Locale.current.measurementSystem == .us ? "lb" : "kg"
    @State private var ready = false
    @State private var error: String?
    @State private var timer = false
    @State private var privacy = false
    @State private var confirmErase = false
    private let journal = ManualJournal.local
    @FocusState private var enteringSet: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Rest stopwatch") { timer = true }
                }
                Section("Log a completed set") {
                    TextField("Exercise", text: $exercise).accessibilityIdentifier("manualExercise").focused($enteringSet)
                    TextField("Reps", text: $reps).accessibilityIdentifier("manualReps").keyboardType(.numberPad).focused($enteringSet)
                    TextField("Weight (optional)", text: $load).accessibilityIdentifier("manualLoad").keyboardType(.decimalPad).focused($enteringSet)
                    Picker("Unit", selection: $unit) {
                        Text("Kilograms").tag("kg")
                        Text("Pounds").tag("lb")
                    }
                    Button("Save set") {
                        enteringSet = false
                        guard let entry = ManualEntry(exercise: exercise, reps: reps, load: load, unit: unit) else {
                            error = "Enter an exercise, whole reps and an optional nonnegative weight with up to three decimal places."
                            return
                        }
                        if save([entry] + entries) { reps = ""; load = "" }
                    }
                    .disabled(!ready)
                    .accessibilityIdentifier("saveManualSet")
                    if let error { Text(error) }
                    if !ready { Button("Retry opening log") { read() } }
                }
                Section("History on this phone") {
                    if ready && entries.isEmpty { Text("Your saved sets will appear here.") }
                    ForEach(entries) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.exercise).font(.headline)
                            Text("\(item.reps) reps" + (item.load.map { " · \($0) \(item.unit)" } ?? ""))
                            Text(item.date.formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { indices in
                        guard ready else { return }
                        var next = entries
                        next.remove(atOffsets: indices)
                        _ = save(next)
                    }
                }
                Section {
                    Button("Privacy policy") { privacy = true }
                    if standalone {
                        Button("Erase all local data", role: .destructive) { eraseEverything = true }
                            .accessibilityIdentifier("eraseLegacyData")
                        if eraseIssue { Text("Local erase was incomplete. Unlock the device and retry.") }
                    }
                    Button("Erase manual log", role: .destructive) { confirmErase = true }
                } footer: {
                    Text("Quick sets stay on this phone. They do not change your training plan or records.")
                }
            }
            .navigationTitle("Quick log")
            .toolbar {
                if !standalone {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { enteringSet = false }.accessibilityIdentifier("manualDone")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $privacy) { PrivacyPolicyView { privacy = false } }
            .sheet(isPresented: $timer) { SessionTimer() }
            .confirmationDialog("Permanently delete all manual sets?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase manual log", role: .destructive) {
                    do {
                        opened = try journal.erase()
                        exercise = ""; reps = ""; load = ""; ready = true; error = nil
                    } catch { self.error = "Could not erase this log. Unlock the phone and retry." }
                }
            }
            .confirmationDialog("Erase all local data?", isPresented: $eraseEverything, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) {
                    eraseIssue = !DataEraser.eraseAll()
                    read()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes local workouts, quick sets, photos, settings and saved logs. Apple Health records and backups are managed separately.")
            }
            .onAppear { read() }
        }
    }

    private func read() {
        do { opened = try journal.snapshot(); error = nil; ready = true }
        catch { opened = nil; ready = false; self.error = "Your log could not be opened. Unlock the phone and retry. Your entries have not been replaced." }
    }

    private func save(_ next: [ManualEntry]) -> Bool {
        guard let prior = opened else { return false }
        do { opened = try journal.write(next, replacing: prior); error = nil; return true }
        catch {
            opened = nil
            ready = false
            self.error = "Change not saved. Reopen the log and check it before retrying."
            return false
        }
    }
}
