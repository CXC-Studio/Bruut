import SwiftUI

/// Every lift Bruut knows: the count as the hero, search, a muscle chip
/// row, a kit and station chip row, then a tile per muscle. Picking (from
/// the workout or Edit), a row adds its lift; browsing (Train's Exercises,
/// pushed as a page), a row opens the lift's history, records and how to.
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
    @State private var query = ""
    @State private var kit: Equipment?
    @State private var station: Station?
    @State private var muscle: String?
    /// The lift a browse row opened.
    @State private var detail: Lift?
    /// Your own lift being made or changed.
    @State private var making: Making?
    /// One of yours to delete, after asking.
    @State private var deleting: CustomExercise?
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
    /// The chips: the big groups first; the rest are reached by search.
    private static let muscleChips = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Quads", "Hamstrings", "Glutes", "Core"]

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

    private var groups: [(muscle: String, lifts: [Exercise])] {
        let byMuscle = Dictionary(grouping: found, by: \.muscle)
        return Self.muscleOrder.compactMap { m in byMuscle[m].map { (muscle: m, lifts: $0) } }
    }

    /// The muscle chips with a count while searching ("Chest 7").
    private var chipCounts: [String: Int] {
        Dictionary(grouping: matching, by: \.muscle).mapValues(\.count)
    }

    var body: some View {
        if pushed {
            page
                .dayWash(rest: false)
                .bruutBackground()
                .statusFade(wash: false)
                .aheadPage()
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
                if pushed {
                    // train-pages.html, `?shot=library`: on the wash, the tool
                    // pills with Exercises lit, back top left.
                    BackHeader(title: "Exercises", onWash: true, date: Day.header(HomeDemo.now))
                    TrainTools(lit: .exercises, switchTo: switchTo)
                }
                searchField
                if !trimmed.isEmpty { searchLine }
                muscleChipRow
                kitChipRow
                createButton

                // Lazy, so only the tiles on screen are built: 100+ lifts
                // otherwise open slowly and swamp VoiceOver's tree.
                let bests = onPick == nil ? Self.bests() : [:]
                LazyVStack(alignment: .leading, spacing: Space.g3) {
                    ForEach(groups, id: \.muscle) { g in
                        VStack(spacing: 0) {
                            HStack {
                                TrainCaps(text: "\(g.muscle) · \(g.lifts.count) \(g.lifts.count == 1 ? "lift" : "lifts")")
                                Spacer()
                                if onPick == nil { TrainCaps(text: "Your best", color: TrainLook.second) }
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 16)
                            .padding(.bottom, 6)
                            ForEach(Array(g.lifts.enumerated()), id: \.element.id) { i, e in
                                row(e, best: bests[e.name.lowercased()], divider: i < g.lifts.count - 1)
                            }
                        }
                        .padding(.bottom, 6)
                        .background(TrainCardBackground())
                    }
                }
                .padding(.top, Space.g1)

                if found.isEmpty {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("No lift by that name yet").font(.headline)
                        Text("Try the muscle instead, like \"chest\" or \"glutes\", clear a filter, or make it yourself.").tSub()
                    }
                    .padding(.vertical, Space.g4)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, pushed ? 120 : Space.g8)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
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
        .confirmationDialog("Delete \(deleting?.name ?? "this lift")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete lift", role: .destructive) {
                if let d = deleting { CustomExercises.delete(id: d.id) }
                customData = CustomExercises.defaults.data(forKey: CustomExercises.key) ?? Data()
                deleting = nil
            }
        } message: {
            Text("It comes off the library and the add-a-lift list. Every set you logged with it stays in your history, under its name.")
        }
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

    /// "107 lifts, each with a how-to": the library's size is the hero.
    /// On the dumbbell filter it counts those ("51 lifts with dumbbells").
    private var hero: some View {
        let count = found.count
        let sub = kit == .dumbbell && muscle == nil && station == nil ? "with dumbbells" : kit == nil && muscle == nil && station == nil ? "each with a how-to" : "fit your filters"
        return HStack(alignment: .center, spacing: Space.g3) {
            Text("\(count)")
                .wide(.giant)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? "lift" : "lifts").wide(.tile)
                Text(sub).font(.subheadline.weight(.medium)).foregroundStyle(Color.white.opacity(0.86))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) lifts, \(sub)")
        .accessibilityIdentifier("libraryCount")
    }

    private var searchLine: some View {
        let n = found.count
        return Text("\(Text("\(n) \(n == 1 ? "lift has" : "lifts have")").fontWeight(.bold)) \u{201C}\(trimmed)\u{201D} in the name.")
            .font(.subheadline)
            .foregroundStyle(Color.white.opacity(0.86))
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
        .frame(height: 46)
        .background(pushed ? TrainLook.onWash : Sprint.s1, in: .capsule)
        .overlay(Capsule().strokeBorder(trimmed.isEmpty ? Color.white.opacity(0.08) : Color.white.opacity(0.9),
                                        lineWidth: trimmed.isEmpty ? 1 : 1.5))
    }

    private var muscleChipRow: some View {
        let counts = trimmed.isEmpty ? nil : chipCounts
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                chip("All", count: counts.map { _ in matching.count }, on: muscle == nil) { muscle = nil }
                ForEach(Self.muscleChips.filter { counts == nil || (counts?[$0] ?? 0) > 0 }, id: \.self) { m in
                    chip(m, count: counts?[m], on: muscle == m) { muscle = muscle == m ? nil : m }
                        .accessibilityIdentifier("muscle-\(m)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    /// Kit, then the rack, benches and machines a lift lives on.
    private var kitChipRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Equipment.filters) { e in
                    chip(e.rawValue, glyph: e.glyph, on: kit == e) { kit = kit == e ? nil : e }
                        .accessibilityIdentifier("kit-\(e.rawValue)")
                }
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 22).accessibilityHidden(true)
                ForEach(Station.chips) { st in
                    chip(st.title, glyph: st.glyph, on: station == st) { station = station == st ? nil : st }
                        .accessibilityIdentifier("station-\(st.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    /// A filter chip. Selected is white with dark text: a choice, not the
    /// screen's action, so never the primary.
    private func chip(_ title: String, glyph: EquipmentGlyph.Kind? = nil, count: Int? = nil, on: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let glyph { EquipmentIcon(kind: glyph, filled: on, size: 15) }
                Text(title)
                if let count {
                    Text("\(count)").foregroundStyle(on ? Color.black.opacity(0.55) : Sprint.muted)
                }
                if on, glyph != nil {
                    Image(systemName: "xmark").font(.caption2.weight(.heavy)).accessibilityHidden(true)
                }
            }
            .font(TrainLook.pill)
            .foregroundStyle(on ? Color.black : .white)
            .padding(.horizontal, Space.g3)
            .frame(height: 34)
            .background(on ? Color.white : (pushed ? TrainLook.onWash : Sprint.s2), in: .capsule)
            .overlay { if !on { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) } }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Picking, a row adds its lift; browsing, it opens the lift's detail.
    /// AD1's row: the kit tile, the name over its kit, and your best set
    /// from this phone (gold with the plate when it's from the last week,
    /// over the day), else a chevron.
    private func row(_ e: Exercise, best: LoggedSet?, divider: Bool) -> some View {
        let gap = HomeKit.missing(e)
        let recent = best.map { HomeDemo.now.timeIntervalSince($0.date) < 7 * 86_400 } ?? false
        return Button {
            if let onPick {
                onPick(e)
                dismiss()
            } else {
                // The library lift with its history from this phone, if any.
                detail = LiftHistory.apply(Lift.fresh(e))
            }
        } label: {
            HStack(spacing: 11) {
                LiftThumb(name: e.name, glyph: e.glyph, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(e.name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.85)
                        if e.isCustom {
                            StateTag(text: "Yours", tint: Color.white.opacity(0.14))
                                .fixedSize()
                                .accessibilityLabel("Your own lift")
                        }
                    }
                    Text(gap.map { "No \($0.title.lowercased()) at home" } ?? e.detail)
                        .font(TrainLook.rowScheme)
                        .foregroundStyle(gap == nil ? TrainLook.quietInk : Sprint.amber)
                        .lineLimit(1)
                }
                .opacity(gap == nil ? 1 : 0.75)
                Spacer(minLength: Space.g2)
                if onPick == nil, let best {
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 5) {
                            if recent { HomeGoldPlate(size: 14) }
                            Text(best.weight > 0 ? "\(Units.number(best.weight)) × \(best.reps)" : "\(best.reps) reps")
                                .font(TrainLook.libraryBest)
                                .tracking(-0.03 * 14)
                                .foregroundStyle(recent ? Sprint.gold : Color.white)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        Text(Self.day(best.date))
                            .font(TrainLook.rowScheme)
                            .foregroundStyle(TrainLook.quietInk)
                    }
                } else {
                    Image(systemName: onPick == nil ? "chevron.right" : swapping ? "arrow.left.arrow.right" : "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(onPick == nil ? TrainLook.chevron : .white)
                        .frame(width: onPick == nil ? nil : 30, height: onPick == nil ? nil : 30)
                        .background(onPick == nil ? Color.clear : Sprint.s2, in: .circle)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .pressFeel()
        .overlay(alignment: .bottom) { if divider { TrainRule().padding(.horizontal, 16) } }
        .contextMenu {
            if e.isCustom, let mine = CustomExercises.with(id: e.id) {
                Button("Edit lift", systemImage: "pencil") { making = Making(editing: mine) }
                Button("Delete lift", systemImage: "trash", role: .destructive) { deleting = mine }
            }
        }
        .accessibilityActions {
            if e.isCustom, let mine = CustomExercises.with(id: e.id) {
                Button("Edit lift") { making = Making(editing: mine) }
                Button("Delete lift") { deleting = mine }
            }
        }
        .accessibilityHint(onPick == nil ? "History, records and how to" : swapping ? "Swaps it in" : "Adds it to the workout")
        .accessibilityIdentifier("exercise-\(e.id)")
    }

    /// Your best set of each lift from this phone (the demo's under UI
    /// tests), heaviest then most reps, by lowercased name.
    private static func bests() -> [String: LoggedSet] {
        var out: [String: LoggedSet] = [:]
        for (key, rows) in Dictionary(grouping: PlateWall.currentSets(), by: { $0.lift.lowercased() }) {
            guard let name = rows.first?.lift, let e = ExerciseLibrary.named(name) else { continue }
            out[key] = LiftHistory.topComparable(rows, for: Lift.fresh(e))
        }
        return out
    }

    /// "Today", or "Dec 4".
    private static func day(_ date: Date) -> String {
        if TrainingLog.calendar.isDate(date, inSameDayAs: HomeDemo.now) { return "Today" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The last top set of a lift from this phone ("185 × 8", "Dec 4").
    private static func lastTop(_ name: String) -> (set: String, day: String)? {
        guard let e = ExerciseLibrary.named(name) else { return nil }
        let lift = Lift.fresh(e)
        let rows = LiftHistory.compatibleSets(for: lift)
        guard let date = rows.map(\.date).max(),
              let top = LiftHistory.topComparable(rows.filter { $0.date == date }, for: lift) else { return nil }
        let set = top.weight > 0 ? "\(Units.number(top.weight)) × \(top.reps)" : "\(top.reps) reps"
        return (set, top.date.formatted(.dateTime.month(.abbreviated).day()))
    }
}
