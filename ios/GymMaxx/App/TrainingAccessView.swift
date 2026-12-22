import SwiftUI
import UserNotifications
import WidgetKit

enum ExternalAccess {
    static var featuresOn: Bool { TrainingMode.featuresOn }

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
        }
        // On the button itself: a style set around this view would reach
        // the sheet's own buttons too.
        .buttonStyle(BruutTertiaryStyle(chevron: false))
        .accessibilityIdentifier("quickLog")
        .sheet(isPresented: $shown) { ManualTrainingView() }
    }
}

private struct SessionTimer: View {
    @State private var started: Date?
    @State private var elapsed: TimeInterval = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 20) {
            Text("Rest stopwatch")
                .font(BruutFont.text(17, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .accessibilityAddTraits(.isHeader)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(elapsed + (started.map { max(0, context.date.timeIntervalSince($0)) } ?? 0))
                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .font(BruutFont.wide(56, type))
                    .tracking(-0.04 * 56)
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            HStack(spacing: 8) {
                Button(started == nil ? "Start" : "Pause") {
                    if let start = started {
                        elapsed += max(0, Date.now.timeIntervalSince(start))
                        started = nil
                    } else { started = .now }
                }
                Button("Reset") { elapsed = 0; started = nil }
            }
            .buttonStyle(.bruutSecondary)
            Button("Close") { dismiss() }
                .buttonStyle(BruutTertiaryStyle(chevron: false))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BruutColor.page.ignoresSafeArea())
        .presentationDetents([.medium])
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
                Section("Log a set") {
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
                            error = "Add an exercise and whole reps. Weight is optional, with up to three decimals."
                            return
                        }
                        if save([entry] + entries) { reps = ""; load = "" }
                    }
                    .disabled(!ready)
                    .accessibilityIdentifier("saveManualSet")
                    if let error { Text(error) }
                    if !ready { Button("Try again") { read() } }
                }
                .listRowBackground(BruutColor.surface)
                Section {
                    Button("Rest stopwatch") { timer = true }
                }
                .listRowBackground(BruutColor.surface)
                Section("History") {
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
                .listRowBackground(BruutColor.surface)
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
                .listRowBackground(BruutColor.surface)
            }
            .scrollContentBackground(.hidden)
            .background(BruutColor.page.ignoresSafeArea())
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
