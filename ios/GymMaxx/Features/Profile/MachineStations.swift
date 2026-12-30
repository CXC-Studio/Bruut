import SwiftUI

/// Select the physical setup separately for each movement. The label is not
/// an exercise ID or a conversion between two different pulley systems.
struct MachineStations: View {
    @AppStorage(StationBook.key) private var storage = Data()
    @State private var search = ""

    private var exercises: [Exercise] {
        ExerciseLibrary.everything.filter { exercise in
            StationBook.requires(exercise.equipment.rawValue) &&
            (search.isEmpty || exercise.name.localizedCaseInsensitiveContains(search))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let _ = storage
        List {
            Section {
                Text("Choose the machine you’re using for each exercise. If you change gyms or attachments, select a different setup before starting. When you return, select your original machine again.")
                Text("Without a selection, you can log sets without earning machine records or automatic increases. Past sets stay in your log.")
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(BruutColor.surface)
            ForEach(exercises) { exercise in
                let kit = exercise.equipment.rawValue
                let selected = StationBook.currentID(kit: kit, exerciseID: exercise.id)
                let profile = StationBook.profiles(kit: kit).first { $0.id == selected }
                NavigationLink {
                    MachineStationEditor(exercise: exercise)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(HomeLiftName.shown(exercise.name))
                        Text(kit + " · " + (profile?.name ?? "Unassigned"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("stationList-" + exercise.id)
                .listRowBackground(BruutColor.surface)
            }
        }
        .bruutFormGround()
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 0).clearsNav(else: 0) }
        .navigationTitle("Machines")
        .searchable(text: $search, prompt: "Find an exercise")
    }
}

private struct MachineStationEditor: View {
    let exercise: Exercise
    @Environment(WorkoutSession.self) private var session
    @AppStorage(StationBook.key) private var storage = Data()
    @State private var name = ""
    @State private var detail = ""
    @State private var errorMessage: String?
    private var kit: String { exercise.equipment.rawValue }
    private var selection: UUID? {
        _ = storage
        return StationBook.currentID(kit: kit, exerciseID: exercise.id)
    }

    var body: some View {
        let _ = storage
        Form {
            if session.isActive {
                Text("Finish or discard the current workout before changing machines.")
                    .listRowBackground(BruutColor.surface)
            }
            Section {
                choice(nil)
                ForEach(StationBook.profiles(kit: kit)) { item in
                    choice(item)
                }
            } header: {
                Text("Use for " + HomeLiftName.shown(exercise.name))
            } footer: {
                Text("Selecting another machine keeps each setup’s history separate. Unassigning a machine does not delete its profile.")
            }
            .disabled(session.isActive)
            .listRowBackground(BruutColor.surface)
            Section {
                TextField("Machine name, e.g. North stack", text: $name)
                    .accessibilityIdentifier("newStationName")
                TextField("Setup, e.g. single pulley (optional)", text: $detail)
                    .accessibilityIdentifier("newStationDetail")
                Button("Save and select") {
                    guard !session.isActive else { return }
                    let saved = StationBook.create(name: name, ratio: detail, kit: kit, exerciseID: exercise.id)
                    if saved { name = ""; detail = "" }
                    finish(saved)
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("saveStation")
            } header: {
                Text("New machine")
            } footer: {
                Text("Use a distinct name up to 40 characters and at most 24 for the setup. Avoid personal details. Setup notes don’t convert loads. Check your stack increment under Equipment whenever you switch.")
            }
            .disabled(session.isActive)
            .listRowBackground(BruutColor.surface)
            if let errorMessage {
                Text(errorMessage).accessibilityIdentifier("stationError")
                    .listRowBackground(BruutColor.surface)
            }
        }
        .bruutFormGround()
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 0).clearsNav(else: 0) }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice(_ item: MachineStation?) -> some View {
        let selected = item?.id == selection
        return Button {
            guard !session.isActive else { return }
            finish(StationBook.select(item?.id, kit: kit, exerciseID: exercise.id))
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item?.name ?? "Unassigned")
                    if let item, !item.ratio.isEmpty {
                        Text(item.ratio).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(item.map { "stationChoice-" + $0.id.uuidString } ?? "stationUnassigned")
    }

    private func finish(_ saved: Bool) {
        guard saved else {
            errorMessage = "Couldn’t save this choice. Check the name, length and saved profiles. Your existing history is unchanged."
            return
        }
        errorMessage = nil
        // Refresh the plan and widget previews, never rebind an open workout.
        if !session.isActive, session.finishedAt == nil { session.reset() }
        WidgetSync.publish(session)
        HomeWidgets.refresh()
    }
}
