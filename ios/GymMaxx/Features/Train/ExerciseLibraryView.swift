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
    /// Swapping: the same movement on other kit, over the rest of the list
    /// until something is searched or filtered. Kept as it opened, so the
    /// pick doesn't redraw the page as it closes.
    @State private var suggested: [Exercise]
    /// Swapping: the lifts already there, the one going out among them. They
    /// are never offered (`ExerciseLibrary.offered`). Kept as it opened too.
    @State private var taken: [String]
    /// A page in a tab's stack (Train's Exercises), not a sheet.
    var pushed = false
    /// The tool pills' switch (TrainTools), on that page.
    var switchTo: ((Route) -> Void)?
    /// Picking several (t-lib "Add lifts"): a tap adds or takes away and the
    /// page stays; Done goes back. `isAdded` says what is in already;
    /// `onToggle` adds or takes away and answers whether it is in now.
    var isAdded: ((Exercise) -> Bool)?
    var onToggle: ((Exercise) -> Bool)?
    /// This visit's taps, over `isAdded`, so the marks follow at once.
    @State private var toggled: [String: Bool] = [:]
    @Environment(\.dynamicTypeSize) private var type
    @State private var last: [String: LoggedSet] = [:]
    /// The cover's height, safe areas in: it gives its rows this phone's
    /// sizes, as `TrnPage` does for the pages.
    @State private var height: CGFloat = 874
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
    struct Making: Identifiable, Hashable {
        var editing: CustomExercise?
        var name = ""
        var id: String { editing?.id ?? "new-\(name)" }
    }

    init(onPick: ((Exercise) -> Void)? = nil, title: String? = nil, swapping: Bool = false,
         suggested: [Exercise] = [], taken: [String] = [], startKit: Equipment? = nil,
         pushed: Bool = false, switchTo: ((Route) -> Void)? = nil,
         isAdded: ((Exercise) -> Bool)? = nil, onToggle: ((Exercise) -> Bool)? = nil) {
        self.onPick = onPick
        self.isAdded = isAdded
        self.onToggle = onToggle
        self.switchTo = switchTo
        self.title = title
        self.swapping = swapping
        _suggested = State(initialValue: suggested)
        _taken = State(initialValue: taken)
        self.pushed = pushed
        _kit = State(initialValue: startKit)
        _making = State(initialValue: ScreenStage.screen == "customExercise" ? Making(name: "Landmine Row") : nil)
        _query = State(initialValue: ScreenStage.screen == "libraryCustom" ? "Row" : "")
    }

    /// The muscle chips (t-lib): Arms and Legs hold their muscles.
    static let chips: [(title: String, muscles: Set<String>)] = [
        ("All", []), ("Chest", ["Chest"]), ("Back", ["Back"]), ("Shoulders", ["Shoulders"]),
        ("Arms", ["Biceps", "Triceps", "Forearms"]), ("Legs", ["Quads", "Hamstrings", "Glutes", "Calves"]),
        ("Core", ["Core"]), ("Traps", ["Traps"]), ("Grip", ["Grip"]), ("Full body", ["Full body"]),
    ]
    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    /// Every lift the search, kit and station allow, before the muscle chip,
    /// the best match to the search first.
    private var matching: [Exercise] {
        _ = customData
        let allowed = ExerciseLibrary.offered(ExerciseLibrary.everything, without: taken).filter { e in
            (kit == nil || e.equipment.filterGroup == kit)
                && (station.map { e.stations.contains($0) } ?? true)
        }
        return ExerciseSearch.results(trimmed, in: allowed)
    }

    private var found: [Exercise] {
        guard let muscle, let chip = Self.chips.first(where: { $0.title == muscle }), !chip.muscles.isEmpty else { return matching }
        return matching.filter { chip.muscles.contains($0.muscle) }
    }

    private var pageTitle: String { title ?? (multi ? "Add lifts" : onPick == nil ? "Exercises" : "Add a lift") }

    private var multi: Bool { onToggle != nil }

    private func added(_ e: Exercise) -> Bool { toggled[e.id] ?? isAdded?(e) ?? false }

    private func toggle(_ e: Exercise) {
        guard let onToggle else { return }
        Feel.selection()
        toggled[e.id] = onToggle(e)
    }

    /// What the sheets do with a lift made while picking.
    private var madeLift: ((Exercise) -> Void)? {
        if multi { return { e in if !added(e) { toggle(e) } } }
        return onPick
    }

    var body: some View {
        let done: (() -> Void)? = multi ? { dismiss() } : nil
        if pushed {
            TrnPage(title: pageTitle, action: multi ? "Done" : nil, actionID: multi ? "libraryDone" : nil,
                    onAction: done) { content }
                .modifier(LibrarySheets(detail: $detail, making: $making, customData: $customData, onPick: madeLift,
                                        stays: multi))
        } else {
            let k = TrnMetrics.pick(height: height)
            NavigationStack {
                ScrollView {
                    content
                        .padding(.top, 8)
                        .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .safeAreaInset(edge: .top, spacing: 0) { coverHeader(k) }
                .environment(\.trnMetrics, k)
                .background {
                    BruutColor.page
                        .ignoresSafeArea()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                }
                .toolbarVisibility(.hidden, for: .navigationBar)
                // Inside the stack: your own lift's page is pushed on it.
                .modifier(LibrarySheets(detail: $detail, making: $making, customData: $customData, onPick: madeLift,
                                        stays: multi))
            }
            .bruutSheet([.large])
        }
    }

    /// The cover's own top: what it is for, and the way out with nothing
    /// picked, as wide and as tall as a page's header.
    private func coverHeader(_ k: TrnMetrics) -> some View {
        ZStack {
            Text(pageTitle)
                .font(HomeType.font(17, .semibold, type, cap: .accessibility1))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 76)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                BruutHeaderAction(title: "Cancel") { dismiss() }
                    .accessibilityIdentifier("libraryDone")
            }
        }
        .frame(height: BruutPageLayout.target)
        .padding(.horizontal, BruutPageLayout.side(gutter: k.gutter))
        .padding(.bottom, BruutPageLayout.foot)
        .background(BruutColor.page.ignoresSafeArea(edges: .top))
    }

    @ViewBuilder
    private var content: some View {
        let results = found
        let plain = trimmed.isEmpty && kit == nil && station == nil && muscle == nil
        let first = plain ? suggested : []
        let rest = first.isEmpty ? results : results.filter { e in !first.contains { $0.id == e.id } }
        let done = rest.filter { last[$0.name.lowercased()] != nil }
        // Newest first; a search keeps its best match first.
        let trained = trimmed.isEmpty
            ? done.sorted { (last[$0.name.lowercased()]?.date ?? .distantPast) > (last[$1.name.lowercased()]?.date ?? .distantPast) }
            : done
        let untrained = rest.filter { last[$0.name.lowercased()] == nil }
        VStack(alignment: .leading, spacing: 0) {
            if pushed {
                TrnTitle(label: multi ? addedLabel : onPick == nil ? "\(ExerciseLibrary.everything.count) lifts · \(trained.count) done" : "Pick one",
                         title: pageTitle)
            }
            searchField
                .padding(.top, pushed ? 14 : 0)
            filters
                .padding(.top, 6)
            if !trimmed.isEmpty {
                TrnNote(text: "\(results.count) matching", size: 13)
                    .padding(.top, 4)
                    .accessibilityIdentifier("librarySearchLine")
            }
            if !first.isEmpty {
                // The machine is taken: the same movement on other kit.
                TrnSection(title: "Same movement", top: 16)
                rows(first)
            }
            if !trained.isEmpty {
                TrnSection(title: "Done before", note: "\(trained.count)", top: 16)
                rows(trained)
            }
            if !untrained.isEmpty {
                TrnSection(title: onPick == nil ? "Not tried" : (trained.isEmpty && first.isEmpty ? "Lifts" : "More"), note: "\(untrained.count)",
                           top: trained.isEmpty && first.isEmpty ? 16 : nil)
                rows(untrained)
            }
            if results.isEmpty {
                // Searching for a lift that can't be swapped in, by name.
                let there = trimmed.isEmpty ? nil : ExerciseSearch.results(trimmed, in: ExerciseLibrary.everything.filter { e in
                    taken.contains { $0.lowercased() == e.name.lowercased() }
                }).first
                VStack(alignment: .leading, spacing: 4) {
                    Text(there == nil ? "No lift by that name yet" : "Already in this workout")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(there.map { "\(HomeLiftName.shown($0.name)) is there. Pick another lift." }
                         ?? "Try a muscle, like chest or glutes, or clear a filter.")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                .trnGutter()
                .padding(.top, 20)
            }
            createButton
                .padding(.top, 16)
        }
        .onAppear { if onPick == nil { last = Self.latest() } }
        .onChange(of: customData) { if onPick == nil { last = Self.latest() } }
        // Each filter change ticks through Feel, so the Haptics setting holds.
        .onChange(of: kit) { Feel.selection() }
        .onChange(of: station) { Feel.selection() }
        .onChange(of: muscle) { Feel.selection() }
    }

    private func rows(_ list: [Exercise]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                row(e, best: last[e.name.lowercased()], isLast: i == list.count - 1)
            }
        }
        .padding(.top, 4)
    }

    /// The muscle chips, then the kit and station menu.
    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if kit != nil || station != nil {
                    TrnChip(text: (kit?.rawValue ?? station?.title ?? "") + "  ✕", on: true, id: "libraryClearEquipment") {
                        kit = nil
                        station = nil
                    }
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
                    } label: {
                        HStack(spacing: 6) {
                            Text("Equipment")
                            BruutGlyphView(glyph: .chevron, size: 8, color: BruutColor.grey1)
                                .rotationEffect(.degrees(90))
                        }
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(BruutColor.raised))
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel("Equipment")
                    .accessibilityIdentifier("libraryEquipmentMenu")
                }
                ForEach(Self.chips, id: \.title) { chip in
                    let on = (muscle ?? "All") == chip.title
                    TrnChip(text: chip.title, on: on, id: "muscle-\(chip.title)") {
                        muscle = chip.title == "All" ? nil : chip.title
                    }
                }
            }
            .trnGutter()
        }
        .scrollIndicators(.hidden)
    }

    /// "Make your own lift", or "Make “…”" with the search's words.
    private var createButton: some View {
        let words = CustomExercises.clean(trimmed).capitalized
        let plain = trimmed.isEmpty || ExerciseLibrary.named(trimmed) != nil
        return Button {
            Feel.selection()
            making = Making(name: words)
        } label: {
            TrnRow(title: plain ? "Make your own lift" : "Make \u{201C}\(words)\u{201D}", last: true) { TrnGlyph(kind: .plus) }
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityHint("Makes a lift of your own, with the muscles it works")
        .accessibilityIdentifier("createExercise")
    }

    /// The app's one search field.
    private var searchField: some View {
        BruutSearchField(prompt: kit == .dumbbell ? "Search \(matching.count) dumbbell lifts" : "Search a lift or a muscle",
                         text: $query, identifier: "librarySearch")
            .trnGutter()
    }

    private func row(_ e: Exercise, best: LoggedSet?, isLast: Bool) -> some View {
        let gap = HomeKit.missing(e)
        let record = best?.record == true
        let kitWords = e.equipment.rawValue == "Bodyweight" ? "Body weight" : e.equipment.rawValue
        let sub = gap.map { "No \($0.title.lowercased()) at home" }
            ?? "\(kitWords) · \(e.muscle)" + (e.isCustom ? " · yours" : "")
        let on = multi && added(e)
        let value: String = multi ? (on ? "\u{2713} Added" : "Add")
            : onPick != nil ? (swapping ? "Swap" : "Add") : best.map { lastSet($0, equipment: e.equipment) } ?? ""
        let face = TrnRow(title: HomeLiftName.shown(e.name), sub: sub, value: value,
                          valueColor: on ? BruutColor.green : record && !multi ? BruutColor.gold : BruutColor.grey1,
                          chevron: onPick == nil && !multi, last: isLast) {
            TrnLiftGlyph(name: e.name, record: record)
        }
        return Group {
            if multi {
                Button { toggle(e) } label: { face }
                    .accessibilityAddTraits(on ? .isSelected : [])
            } else if pushed && onPick == nil {
                NavigationLink(value: Route.lift(e.name)) { face }
            } else {
                Button {
                    if let onPick {
                        Feel.selection()
                        onPick(e)
                        dismiss()
                    } else {
                        detail = LiftHistory.apply(Lift.fresh(e))
                    }
                } label: { face }
            }
        }
        .buttonStyle(BruutPressStyle())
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
        .accessibilityHint(multi ? (on ? "Takes it out" : "Adds it") : onPick == nil ? "History, records and how to" : swapping ? "Swaps it in" : "Adds it")
        .accessibilityIdentifier("exercise-\(e.id)")
    }

    /// "3 added", "Tap a lift to add it".
    private var addedLabel: String {
        let n = ExerciseLibrary.everything.filter { added($0) }.count
        return n == 0 ? "Tap a lift to add it" : "\(n) added"
    }

    /// "165 × 5", "12 reps", "30 assist × 8".
    private func lastSet(_ set: LoggedSet, equipment: Equipment) -> String {
        if equipment == .bodyweight, FullBodyRules.timedLifts.contains(set.lift) { return "\(set.reps) sec" }
        let number = set.enteredLoad?.token ?? Units.number(set.weight)
        let reps = set.repsRight.map { "\(set.reps)/\($0)" } ?? String(set.reps)
        let loaded = RepPoint.load(set.weight, set.enteredLoad) > 0 || equipment == .assisted
        return loaded ? "\(number)\(equipment == .assisted ? " assist" : "") × \(reps)" : "\(reps) reps"
    }

    /// Compare within the most recent compatible workout, including one-sided and assisted lifts.
    private static func latest() -> [String: LoggedSet] {
        // Keep receipt, duplicate and station checks inside one verified read.
        // withSnapshot retries once if an input changes while building the list.
        let results: [(String, LoggedSet)] = LiftHistory.withSnapshot {
            var out: [(String, LoggedSet)] = []
            let now = Date.now
            let groups = Dictionary(grouping: PlateWall.currentSets(now: now), by: { $0.lift.lowercased() })
            for (key, rows) in groups {
                guard let name = rows.first?.lift, let e = ExerciseLibrary.named(name) else { continue }
                let lift = Lift.fresh(e)
                let eligible = LiftHistory.recordRows(Motion.uiTesting ? rows : LiftHistory.compatible(rows, with: lift, now: now))
                guard let date = eligible.filter({ $0.dropOf == nil }).map(\.date).max() else { continue }
                let latest = eligible.filter { $0.date == date }
                if let result = LiftHistory.topComparable(latest.filter(\.record), for: lift)
                    ?? LiftHistory.topComparable(latest, for: lift) {
                    out.append((key, result))
                }
            }
            return out
        }
        return Dictionary(uniqueKeysWithValues: results)
    }
}

/// The library's sheets: a lift's detail (browsing in a sheet) and your
/// own lift, made or changed.
private struct LibrarySheets: ViewModifier {
    @Binding var detail: Lift?
    @Binding var making: ExerciseLibraryView.Making?
    @Binding var customData: Data
    let onPick: ((Exercise) -> Void)?
    /// Picking several: a lift made goes in and the library stays.
    var stays = false
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .sheet(item: $detail) { lift in
                LiftDetailSheet(lift: lift, footer: "Close")
            }
            // Your own lift, made or changed: a page pushed on the library.
            // It leaves through here, so one tap never pops twice.
            .navigationDestination(item: $making) { m in
                CustomExerciseSheet(editing: m.editing, name: m.name, onSaved: { made in
                    customData = CustomExercises.defaults.data(forKey: CustomExercises.key) ?? Data()
                    // A new lift made while picking one goes straight into
                    // the workout or plan, as a picked row would, and the
                    // library closes with it. Picking several, it is added
                    // and the library stays.
                    if m.editing == nil, let onPick {
                        onPick(made.exercise)
                        if !stays {
                            dismiss()
                            return
                        }
                    }
                    making = nil
                }, onDeleted: { _ in
                    customData = CustomExercises.defaults.data(forKey: CustomExercises.key) ?? Data()
                    making = nil
                }, leaves: false)
            }
    }
}
