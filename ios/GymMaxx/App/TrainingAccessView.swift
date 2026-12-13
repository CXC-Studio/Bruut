import SwiftUI
import UserNotifications
import WidgetKit

enum ExternalAccess {
    static var adultConfirmed: Bool { TrainingMode.adultConfirmed }

    static func reset() {
        TrainingMode.store?.removeObject(forKey: TrainingMode.key)
        disconnect()
    }

    static func disconnect() {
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
        WorkoutControl.handler = nil
        AppNavigator.shared.request = nil
        ProfilePresenter.shared.close()
        clearTrainingSurfaces()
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

struct TrainingAccessView: View {
    @Binding var selection: String
    @State private var privacy = false
    @State private var timer = false
    @State private var unavailable = false
    @State private var confirmErase = false
    @State private var eraseStatus: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("BRUUT").font(.displaySection)
                    Text("How do you want to train?").font(.title.bold())
                    Text("Free workout log · 13+").font(.headline)
                    Text("Write down your own sets. No training suggestions, nutrition, Apple Health or purchases. If you’re 13–17, review this with a parent or guardian and train with qualified supervision.")
                    Button("I’m 13 or older · Open my log") { choose(.manual) }
                        .accessibilityIdentifier("manualAccess")
                    Divider()
                    if TrainingMode.plansAvailable {
                        Text("Training plans · 18+").font(.headline)
                        Text("Includes exercise suggestions and optional Apple Health features.")
                        Button("I’m 18 or older · Open training plans") { choose(.coached) }
                            .accessibilityIdentifier("adultAccess")
                        Divider()
                    }
                    Button("Use a stopwatch without saving data") { timer = true }
                    Button("Privacy policy") { privacy = true }
                    if !TrainingMode.plansAvailable {
                        Button("Erase all local data", role: .destructive) { confirmErase = true }
                            .accessibilityIdentifier("eraseLegacyData")
                        if let eraseStatus { Text(eraseStatus) }
                    }
                    if unavailable { Text("Storage is unavailable. Please try again after unlocking your device.") }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(24)
            }
            .buttonStyle(.bordered)
            .sheet(isPresented: $privacy) { PrivacyPolicyView { privacy = false } }
            .sheet(isPresented: $timer) { SessionTimer() }
            .confirmationDialog("Erase all local data?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) {
                    eraseStatus = DataEraser.eraseAll()
                        ? "Local erase finished. Check Apple Health separately."
                        : "Erase incomplete. Some files may already be gone. Unlock your phone and try again."
                }
            } message: {
                Text("This removes your manual log and data from earlier versions, including training plans, health logs, lab results, photos and settings. You cannot undo it. Apple Health records, exported files, backups, subscriptions and trial reminders are managed separately.")
            }
            .task {
                // Disable reminders from older builds before any adult feature is enabled.
                guard !ExternalAccess.adultConfirmed else { return }
                if !TrainingMode.plansAvailable, selection == TrainingMode.coached.rawValue {
                    selection = TrainingMode.choose.rawValue
                }
                ExternalAccess.clearTrainingSurfaces()
            }
        }
    }

    private func choose(_ mode: TrainingMode) {
        guard TrainingMode.plansAvailable || mode != .coached else { return }
        guard TrainingMode.store != nil else { unavailable = true; return }
        if mode == .coached { ProOffer.clear() }
        selection = mode.rawValue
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
    @Binding var selection: String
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
                    Button("Change training mode") { selection = TrainingMode.choose.rawValue }
                    Button("Erase manual log", role: .destructive) { confirmErase = true }
                } footer: {
                    Text("This log stays separate from training plans. Switching modes keeps the log on this phone.")
                }
            }
            .navigationTitle("Workout log")
            .toolbar {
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
            .onAppear {
                if !ExternalAccess.adultConfirmed { ExternalAccess.clearTrainingSurfaces() }
                read()
            }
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
