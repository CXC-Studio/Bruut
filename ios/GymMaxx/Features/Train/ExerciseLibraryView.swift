import SwiftUI

/// Every lift Bruut knows: search, a muscle chip row, a kit and station chip
/// row, then a board per muscle. Picking (from the workout or Edit), a row
/// adds its lift; browsing (from Train), a row opens the lift's history,
/// records and how to.
struct ExerciseLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    /// Set when picking a lift for the workout. Browsing leaves it nil.
    var onPick: ((Exercise) -> Void)?
    /// The inline title; "Exercises" browsing, "Add a lift" picking.
    var title: String?
    /// Picking a lift to swap in for one in the workout, not to add.
    var swapping = false
    @State private var query = ""
    @State private var kit: Equipment?
    @State private var station: Station?
    @State private var muscle: String?
    /// The lift a browse row opened.
    @State private var detail: Lift?

    init(onPick: ((Exercise) -> Void)? = nil, title: String? = nil, swapping: Bool = false, startKit: Equipment? = nil) {
        self.onPick = onPick
        self.title = title
        self.swapping = swapping
        _kit = State(initialValue: startKit)
    }

    private static let muscleOrder = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Quads", "Hamstrings", "Glutes",
                                      "Calves", "Traps", "Forearms", "Core", "Grip", "Full body"]
    /// The chips: the big groups first; the rest are reached by search.
    private static let muscleChips = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Quads", "Hamstrings", "Glutes", "Core"]

    private var found: [Exercise] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return ExerciseLibrary.all.filter { e in
            (kit == nil || e.equipment.filterGroup == kit)
                && (station.map { e.stations.contains($0) } ?? true)
                && (muscle == nil || e.muscle == muscle)
                && (q.isEmpty || e.name.lowercased().contains(q) || e.muscle.lowercased().contains(q))
        }
    }

    private var groups: [(muscle: String, lifts: [Exercise])] {
        let byMuscle = Dictionary(grouping: found, by: \.muscle)
        return Self.muscleOrder.compactMap { m in byMuscle[m].map { (muscle: m, lifts: $0) } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                        TextField("Search \(ExerciseLibrary.all.count) lifts or a muscle", text: $query)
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
                    .padding(.leading, Space.g3)
                    .frame(height: 46)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))

                    // Muscles.
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            chip("All muscles", on: muscle == nil) { muscle = nil }
                            ForEach(Self.muscleChips, id: \.self) { m in
                                chip(m, on: muscle == m) { muscle = muscle == m ? nil : m }
                                    .accessibilityIdentifier("muscle-\(m)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    // Kit, then the rack, benches and machines a lift lives on.
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(Equipment.filters) { e in
                                chip(e.rawValue, glyph: e.glyph, on: kit == e) { kit = kit == e ? nil : e }
                                    .accessibilityIdentifier("kit-\(e.rawValue)")
                            }
                            Rectangle().fill(BoardPalette.rule).frame(width: 1, height: 22).accessibilityHidden(true)
                            ForEach(Station.chips) { st in
                                chip(st.title, glyph: st.glyph, on: station == st) { station = station == st ? nil : st }
                                    .accessibilityIdentifier("station-\(st.rawValue)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    // Lazy, so only the boards on screen are built: 100+ lifts
                    // otherwise open slowly and swamp VoiceOver's tree.
                    LazyVStack(alignment: .leading, spacing: Space.g3) {
                        ForEach(groups, id: \.muscle) { g in
                            VStack(spacing: 0) {
                                BoardHeader {
                                    Text(g.muscle).boardTag()
                                } trailing: {
                                    Text("\(g.lifts.count)").boardTag(14).foregroundStyle(Sprint.muted)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isHeader)
                                ForEach(Array(g.lifts.enumerated()), id: \.element.id) { i, e in
                                    row(e, divider: i < g.lifts.count - 1)
                                }
                            }
                            .boardCard()
                        }
                    }
                    .padding(.top, Space.g1)

                    if found.isEmpty {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            Text("No lift by that name yet").tTitle()
                            Text("Try the muscle instead, like \"chest\" or \"glutes\", or clear a filter.").tSub()
                        }
                        .padding(.vertical, Space.g4)
                    }
                }
                .sprintScreen()
                .padding(.top, Space.g1)
                .padding(.bottom, Space.g8)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(Sprint.bg)
            .navigationTitle(title ?? (onPick == nil ? "Exercises" : "Add a lift"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("libraryDone")
                }
            }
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
        }
        .bruutSheet([.large])
    }

    /// A filter chip. Selected is white with dark text: a choice, not the
    /// screen's action, so never the primary.
    private func chip(_ title: String, glyph: EquipmentGlyph.Kind? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let glyph { EquipmentIcon(kind: glyph, filled: on, size: 15) }
                Text(title)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(on ? Color.black : .white)
            .padding(.horizontal, Space.g3)
            .frame(height: 34)
            .background(on ? Color.white : Sprint.s2, in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Picking, a row adds its lift; browsing, it opens the lift's detail.
    private func row(_ e: Exercise, divider: Bool) -> some View {
        let gap = HomeKit.missing(e)
        return Button {
            if let onPick {
                onPick(e)
                dismiss()
            } else {
                // The library lift with its history from this phone, if any.
                detail = LiftHistory.apply(Lift.fresh(e))
            }
        } label: {
            HStack(spacing: Space.g3) {
                LiftThumb(name: e.name, glyph: e.glyph, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(gap.map { "No \($0.title.lowercased()) at home" } ?? e.detail)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(gap == nil ? Sprint.muted : Sprint.amber)
                }
                .opacity(gap == nil ? 1 : 0.75)
                Spacer(minLength: Space.g2)
                Image(systemName: onPick == nil ? "chevron.right" : "plus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(onPick == nil ? Sprint.faint : .white)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { if divider { BoardRule().padding(.leading, 14) } }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityHint(onPick == nil ? "History, records and how to" : swapping ? "Swaps it in" : "Adds it to the workout")
        .accessibilityIdentifier("exercise-\(e.id)")
    }
}
