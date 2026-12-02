import SwiftUI

/// Every lift Bruut knows, by muscle, with a chip per kind of equipment.
/// Opened from the workout to add a lift, or from Train to browse.
struct ExerciseLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    /// Set when picking a lift for the workout. Browsing leaves it nil.
    var onPick: ((Exercise) -> Void)? = nil
    @State private var query = ""
    @State private var kit: Equipment?
    @State private var station: Station?

    private var found: [Exercise] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return ExerciseLibrary.all.filter { e in
            (kit == nil || e.equipment.filterGroup == kit)
                && (station.map { e.stations.contains($0) } ?? true)
                && (q.isEmpty || e.name.lowercased().contains(q) || e.muscle.lowercased().contains(q))
        }
    }

    private var groups: [(muscle: String, lifts: [Exercise])] {
        let order = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Quads", "Hamstrings", "Glutes", "Calves", "Traps", "Forearms", "Core", "Grip", "Full body"]
        let byMuscle = Dictionary(grouping: found, by: \.muscle)
        return order.compactMap { m in byMuscle[m].map { (muscle: m, lifts: $0) } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "\(ExerciseLibrary.all.count) lifts · \(ExerciseLibrary.dumbbell.count) with dumbbells", color: Sprint.coral)
                        Text(onPick == nil ? "Exercises" : "Add a lift").tXL()
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                        TextField("Search lifts or muscles", text: $query)
                            .font(.subheadline.weight(.medium))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("librarySearch")
                    }
                    .padding(.horizontal, Space.g3)
                    .frame(height: 48)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))

                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            chip("All", on: kit == nil) { kit = nil }
                            ForEach(Equipment.filters) { e in
                                chip(e.rawValue, glyph: e.glyph, on: kit == e) { kit = kit == e ? nil : e }
                                    .accessibilityIdentifier("kit-\(e.rawValue)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    // Stations: the rack, benches and machines a lift lives on.
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(Station.chips) { st in
                                chip(st.title, glyph: st.glyph, on: station == st) { station = station == st ? nil : st }
                                    .accessibilityIdentifier("station-\(st.rawValue)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .padding(.top, -Space.g2)

                    // Lazy, so only the rows on screen are built: 100+ lifts
                    // otherwise open slowly and swamp VoiceOver's tree.
                    LazyVStack(alignment: .leading, spacing: Space.g5) {
                        ForEach(groups, id: \.muscle) { g in
                            VStack(alignment: .leading, spacing: Space.g2) {
                                HStack {
                                    Caps(text: g.muscle)
                                    Spacer()
                                    Text("\(g.lifts.count)").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(Sprint.faint)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isHeader)
                                ListCard {
                                    ForEach(Array(g.lifts.enumerated()), id: \.element.id) { i, e in
                                        row(e, divider: i < g.lifts.count - 1)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, Space.g2)

                    if found.isEmpty {
                        VStack(alignment: .leading, spacing: Space.g1) {
                            Text("No lift by that name yet").tTitle()
                            Text("Try the muscle instead, like \"chest\" or \"glutes\".").tSub()
                        }
                        .padding(.vertical, Space.g4)
                    }
                }
                .sprintScreen()
                .padding(.bottom, Space.g8)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("libraryDone")
                }
            }
            .animation(Motion.glide, value: kit)
            .animation(Motion.glide, value: station)
            .sensoryFeedback(.selection, trigger: kit)
            .sensoryFeedback(.selection, trigger: station)
        }
    }

    private func chip(_ title: String, glyph: EquipmentGlyph.Kind? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let glyph { EquipmentIcon(kind: glyph, filled: on, size: 15) }
                Text(title)
            }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(on ? Sprint.coralInk : .white)
                .padding(.horizontal, Space.g3)
                .frame(height: 34)
                .background(on ? Sprint.coral : Sprint.s2, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Picking, a row adds its lift and gives under the thumb; browsing, a
    /// tap does nothing, so it stays plain.
    @ViewBuilder
    private func row(_ e: Exercise, divider: Bool) -> some View {
        let gap = HomeKit.missing(e)
        let button = Button {
            guard let onPick else { return }
            onPick(e)
            dismiss()
        } label: {
            Row(divider: divider) {
                HStack(spacing: Space.g3) {
                    LiftThumb(name: e.name, glyph: e.glyph, size: 44)
                    if let gap {
                        TitleSub(title: e.name, sub: "No \(gap.title.lowercased()) at home")
                    } else {
                        TitleSub(title: e.name, sub: e.detail)
                    }
                }
                .opacity(gap == nil ? 1 : 0.5)
            } trailing: {
                if onPick != nil {
                    Image(systemName: "plus").font(.footnote.weight(.bold)).foregroundStyle(Sprint.coral)
                }
            }
        }
        if onPick != nil {
            button
                .pressFeel()
                .accessibilityIdentifier("exercise-\(e.id)")
        } else {
            button
                .buttonStyle(.plain)
                .accessibilityIdentifier("exercise-\(e.id)")
        }
    }
}
