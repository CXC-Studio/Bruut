import SwiftUI

/// Browse history or pick a lift without committing an unwanted workout edit.
struct ExerciseLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    /// Set when picking a lift for the workout. Browsing leaves it nil.
    var onPick: ((Exercise) -> Void)?
    /// The inline title; "Exercises" browsing, "Add a lift" picking.
    var title: String?
    /// Picking a lift to swap in for one in the workout, not to add.
    var swapping = false
    /// A page in a tab's stack (Train's Exercises), not a sheet.
    var pushed = false
    /// The tool pills' switch (TrainTools), on that page.
    var switchTo: ((Route) -> Void)?
    @State private var scrolled = false
    /// Where the page rests when it appears (shared rules §7): chosen once.
    @State private var rest: CGFloat?
    @State private var last: [String: LoggedSet] = [:]
    @State private var query = ""
    @State private var kit: Equipment?
    @State private var station: Station?
    @State private var muscle: String?
    /// The lift a browse row opened.
    @State private var detail: Lift?
    /// Your own lift being made or changed.
    @State private var making: Making?
    /// Redraws when your own lifts change.
    @AppStorage(CustomExercises.key) private var customData = Data()

    /// What the custom lift sheet is open for.
    private struct Making: Identifiable {
        var editing: CustomExercise?
        var name = ""
        var id: String { editing?.id ?? "new-\(name)" }
    }

    init(onPick: ((Exercise) -> Void)? = nil, title: String? = nil, swapping: Bool = false, startKit: Equipment? = nil,
         pushed: Bool = false, switchTo: ((Route) -> Void)? = nil) {
        self.onPick = onPick
        self.switchTo = switchTo
        self.title = title
        self.swapping = swapping
        self.pushed = pushed
        _kit = State(initialValue: startKit)
        _making = State(initialValue: ScreenStage.screen == "customExercise" ? Making(name: "Landmine Row") : nil)
        _query = State(initialValue: ScreenStage.screen == "libraryCustom" ? "Row" : "")
    }

    private static let muscleOrder = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Quads", "Hamstrings", "Glutes",
                                      "Calves", "Traps", "Forearms", "Core", "Grip", "Full body"]
    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    /// Every lift the search, kit and station allow, before the muscle chip.
    private var matching: [Exercise] {
        let q = trimmed.lowercased()
        _ = customData
        return ExerciseLibrary.everything.filter { e in
            (kit == nil || e.equipment.filterGroup == kit)
                && (station.map { e.stations.contains($0) } ?? true)
                && (q.isEmpty || e.name.lowercased().contains(q) || e.muscle.lowercased().contains(q))
        }
    }

    private var found: [Exercise] {
        matching.filter { muscle == nil || $0.muscle == muscle }
    }

    var body: some View {
        if pushed {
            VStack(spacing: 0) {
                LibraryHeader(title: "Exercises", scrolled: scrolled) { EmptyView() }
                page.trackScrolled($scrolled, threshold: 66)
            }.bruutBackground().aheadPage()
        } else {
            NavigationStack {
                page
                    .background(Sprint.bg)
                    .navigationTitle(title ?? (onPick == nil ? "Exercises" : "Add a lift"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { dismiss() }.accessibilityIdentifier("libraryDone")
                        }
                    }
            }
            .bruutSheet([.large])
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                let results = found
                let trained = results.filter { last[$0.name.lowercased()] != nil }
                    .sorted { (last[$0.name.lowercased()]?.date ?? .distantPast) > (last[$1.name.lowercased()]?.date ?? .distantPast) }
                let untrained = results.filter { last[$0.name.lowercased()] == nil }
                if pushed {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(ExerciseLibrary.everything.count) lifts · \(results.count) shown, \(trained.count) done").trainCaps()
                        Text("Exercises").font(TileType.number(28)).tracking(-1.12).accessibilityAddTraits(.isHeader)
                    }
                }
                searchField
                filters
                if !trimmed.isEmpty { searchLine }
                if !pushed { createButton }
                LazyVStack(alignment: .leading, spacing: 16) {
                    if !trained.isEmpty { section("Done before", exercises: trained, last: last) }
                    if !untrained.isEmpty { section(onPick == nil ? "Not tried" : "Exercises", exercises: untrained, last: last) }
                }.padding(.top, 12)
                if pushed { createButton }

                if found.isEmpty {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("No lift by that name yet").font(.headline)
                        Text("Try the muscle instead, like \"chest\" or \"glutes\", clear a filter, or make it yourself.").tSub()
                    }
                    .padding(.vertical, Space.g4)
                }
            }
            .sprintScreen()
            .padding(.top, max(0, (pushed ? 12 : 4) + (pushed ? rest ?? 0 : 0)))
            .padding(.bottom, pushed ? 120 : Space.g8)
        }
        .scrollIndicators(.hidden)
        .progressRest($rest, gap: 20)
        .scrollDismissesKeyboard(.immediately)
        .onAppear { if onPick == nil { last = Self.latest() } }
        .onChange(of: customData) { if onPick == nil { last = Self.latest() } }
        .animation(Motion.glide, value: kit)
        .animation(Motion.glide, value: station)
        .animation(Motion.glide, value: muscle)
        // Each filter change ticks through Feel, so the Haptics setting holds.
        .onChange(of: kit) { Feel.selection() }
        .onChange(of: station) { Feel.selection() }
        .onChange(of: muscle) { Feel.selection() }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
        }
        .sheet(item: $making) { m in
            CustomExerciseSheet(editing: m.editing, name: m.name, onSaved: { made in
                customData = CustomExercises.defaults.data(forKey: CustomExercises.key) ?? Data()
                // A new lift made while picking goes straight into the
                // workout or plan, as a picked row would.
                if m.editing == nil, let onPick {
                    onPick(made.exercise)
                    dismiss()
                }
            }, onDeleted: { _ in
                customData = CustomExercises.defaults.data(forKey: CustomExercises.key) ?? Data()
            })
        }
    }

    private func section(_ title: String, exercises: [Exercise], last: [String: LoggedSet]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            Text("\(title) · \(exercises.count)").trainCaps().padding(.bottom, 4)
            ForEach(exercises) { exercise in
                row(exercise, best: last[exercise.name.lowercased()], divider: exercise.id != exercises.last?.id)
            }
        }.trainPanel()
    }

    private var filters: some View {
        HStack(spacing: 8) {
            if let muscle {
                Button { self.muscle = nil } label: { filterLabel(muscle, selected: true) }
            } else {
                Menu {
                    ForEach(Self.muscleOrder, id: \.self) { m in
                        Button(m) { muscle = m }.accessibilityIdentifier("muscle-\(m)")
                    }
                } label: { filterLabel("All muscles", selected: false) }
            }
            if kit != nil || station != nil {
                Button { kit = nil; station = nil } label: { filterLabel(kit?.rawValue ?? station?.title ?? "", selected: true) }
                    .accessibilityIdentifier("libraryClearEquipment")
            } else {
                Menu {
                    ForEach(Equipment.filters) { value in
                        Button(value.rawValue) { kit = value }.accessibilityIdentifier("kit-\(value.rawValue)")
                    }
                    Section("Stations") {
                        ForEach(Station.chips) { value in
                            Button(value.title) { station = value }.accessibilityIdentifier("station-\(value.rawValue)")
                        }
                    }
                } label: { filterLabel("All equipment", selected: false) }
                .accessibilityIdentifier("libraryEquipmentMenu")
            }
        }.buttonStyle(.plain)
    }

    private func filterLabel(_ text: String, selected: Bool) -> some View {
        HStack {
            Text(text).font(TrainKit.row).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Image(systemName: selected ? "xmark" : "chevron.down").font(.caption.bold())
        }.padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(selected ? Color.black : Color.white)
            .background(selected ? Color.white : TrainKit.key, in: RoundedRectangle(cornerRadius: 14))
    }

    /// "Create your own lift", or "Create “…”" with the search's words.
    private var createButton: some View {
        Button {
            making = Making(name: CustomExercises.clean(trimmed).capitalized)
        } label: {
            Label(trimmed.isEmpty || ExerciseLibrary.named(trimmed) != nil ? "Create your own lift" : "Create \u{201C}\(CustomExercises.clean(trimmed).capitalized)\u{201D}",
                  systemImage: "plus")
                .font(TrainLook.pill)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .padding(.horizontal, Space.g3)
                .frame(height: 34)
                .background(pushed ? TrainLook.onWash : Sprint.s2, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Makes a lift of your own, with the muscles it works")
        .accessibilityIdentifier("createExercise")
    }

    private var searchLine: some View {
        Text("\(found.count) matching lifts").font(.footnote).foregroundStyle(TrainKit.muted)
            .accessibilityIdentifier("librarySearchLine")
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
            TextField(kit == .dumbbell ? "Search \(matching.count) dumbbell lifts" : "Search \(ExerciseLibrary.everything.count) lifts or a muscle",
                      text: $query)
                .font(.subheadline.weight(.medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("librarySearch")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Sprint.muted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, Space.g4)
        .frame(height: 48)
        .background(Sprint.s1, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(trimmed.isEmpty ? Color.white.opacity(0.08) : Color.white.opacity(0.9),
                                        lineWidth: trimmed.isEmpty ? 1 : 1.5))
    }

    private func row(_ e: Exercise, best: LoggedSet?, divider: Bool) -> some View {
        let gap = HomeKit.missing(e)
        let record = best?.record == true
        let caption = best.map { TrainKit.date($0.date) + (Lift.fresh(e).isPair ? " · each hand" : "") }
            ?? gap.map { "No \($0.title.lowercased()) at home" } ?? e.detail
        let label = HStack(spacing: 10) {
            LiftThumb(name: e.name, glyph: e.glyph, size: 40)
                .overlay(alignment: .topTrailing) {
                    if record { Circle().fill(Sprint.gold).frame(width: 12, height: 12).offset(x: 2, y: -3).accessibilityLabel("Record") }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(e.name).font(TrainKit.row)
                Text(caption + (e.isCustom ? " · Yours" : "")).font(.caption.weight(.semibold)).foregroundStyle(TrainKit.muted)
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let best { lastSet(best, equipment: e.equipment).foregroundStyle(record ? Sprint.gold : Color.white) }
            Image(systemName: onPick == nil ? "chevron.right" : swapping ? "arrow.left.arrow.right" : "plus")
                .font(.caption.bold()).foregroundStyle(TrainKit.muted)
        }.padding(.vertical, 8).frame(minHeight: 63).contentShape(.rect)
        return Group {
            if pushed && onPick == nil {
                NavigationLink(value: Route.lift(e.name)) { label }
            } else {
                Button {
                    if let onPick { onPick(e); dismiss() }
                    else { detail = LiftHistory.apply(Lift.fresh(e)) }
                } label: { label }
            }
        }.buttonStyle(.plain)
        .overlay(alignment: .bottom) { if divider { TrainRule() } }
        .contextMenu {
            if e.isCustom, let mine = CustomExercises.with(id: e.id) {
                Button("Edit lift", systemImage: "pencil") { making = Making(editing: mine) }
            }
        }
        .accessibilityActions {
            if e.isCustom, let mine = CustomExercises.with(id: e.id) {
                Button("Edit lift") { making = Making(editing: mine) }
            }
        }
        .accessibilityHint(onPick == nil ? "History, records and how to" : swapping ? "Swaps it in" : "Adds it to the workout")
        .accessibilityIdentifier("exercise-\(e.id)")
    }

    private func lastSet(_ set: LoggedSet, equipment: Equipment) -> some View {
        let unit = set.enteredLoad?.unit ?? Units.current
        let number = set.enteredLoad?.token ?? Units.number(set.weight)
        let reps = set.repsRight.map { "\(set.reps)/\($0)" } ?? String(set.reps)
        let loaded = RepPoint.load(set.weight, set.enteredLoad) > 0 || equipment == .assisted
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(loaded ? number : reps).font(TileType.number(15))
            Text(loaded ? unit.symbol + (equipment == .assisted ? " assist" : "") + " × " + reps : "reps")
                .font(.caption.weight(.semibold))
        }.fixedSize()
    }

    /// Compare within the most recent compatible workout, including one-sided and assisted lifts.
    private static func latest() -> [String: LoggedSet] {
        var out: [String: LoggedSet] = [:]
        for (key, rows) in Dictionary(grouping: PlateWall.currentSets(), by: { $0.lift.lowercased() }) {
            guard let name = rows.first?.lift, let e = ExerciseLibrary.named(name) else { continue }
            let lift = Lift.fresh(e)
            let eligible = LiftHistory.recordRows(Motion.uiTesting ? rows : LiftHistory.compatible(rows, with: lift))
            guard let date = eligible.filter({ $0.dropOf == nil }).map(\.date).max() else { continue }
            let latest = eligible.filter { $0.date == date }
            out[key] = LiftHistory.topComparable(latest.filter(\.record), for: lift)
                ?? LiftHistory.topComparable(latest, for: lift)
        }
        return out
    }
}
