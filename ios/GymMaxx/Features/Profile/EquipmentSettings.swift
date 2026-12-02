import SwiftUI

/// The dumbbell rack, bar and plates, stacks and body weight. The plate
/// loader, the dumbbell strip and the +/− keys all read these.
struct EquipmentSettingsView: View {
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.platesKey) private var platesText = ""
    @AppStorage(Loading.dumbbellRackKey) private var rackText = ""
    @AppStorage(Loading.cableStepKey) private var cableStep = 5
    @AppStorage(Loading.machineStepKey) private var machineStep = 10
    @AppStorage(Loading.bodyweightKey) private var bodyweight = 184

    /// The size typed into Add a size, and what happened last time.
    @State private var newSize = ""
    @State private var addNote: String?
    @FocusState private var addFocused: Bool
    @ScaledMetric(relativeTo: .body) private var chipWidth: CGFloat = 58
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 64

    private var plates: [Double] { Loading.plates }

    /// The saved rack, or the one built from the old setting before the
    /// first save.
    private var rack: DumbbellRack { DumbbellRack(storageText: rackText) ?? Loading.dumbbellRack }

    private static let customID = "custom"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Only weights you can load", color: Sprint.coral)
                    Text("Equipment").tXL()
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                dumbbellSection

                barbellHero

                group("Cables and machines") {
                    Row {
                        TitleSub(title: "Cable stack", sub: "Weight per pin")
                    } trailing: {
                        Picker("Cable stack", selection: $cableStep) {
                            Text("5").tag(5); Text("10").tag(10); Text("15").tag(15)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                    Row(divider: false) {
                        TitleSub(title: "Machine stack", sub: "Weight per pin")
                    } trailing: {
                        Picker("Machine stack", selection: $machineStep) {
                            Text("5").tag(5); Text("10").tag(10); Text("20").tag(20)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                }

                group("Bodyweight lifts") {
                    Row(divider: false) {
                        TitleSub(title: "Your weight", sub: "Counts toward volume on pull-ups, dips and push-ups")
                    } trailing: {
                        Stepper("\(bodyweight) lb", value: $bodyweight, in: 80...400)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .fixedSize()
                    }
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: platesText)
        .sensoryFeedback(.selection, trigger: rackText)
        .onAppear {
            // Pins the rack built from the old setting, so it's saved as a list.
            if DumbbellRack(storageText: rackText) == nil, let text = Loading.dumbbellRack.storageText {
                rackText = text
            }
        }
    }

    private func toggle(_ p: Double) {
        var list = plates
        if let i = list.firstIndex(of: p) {
            guard list.count > 1 else { return }
            list.remove(at: i)
        } else {
            list.append(p)
        }
        Loading.storePlates(list)
        platesText = UserDefaults.standard.string(forKey: Loading.platesKey) ?? ""
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: title).accessibilityAddTraits(.isHeader)
            ListCard { content() }
        }
    }

    /// The bar, the plates on the floor, and the smallest jump they make.
    private var barbellHero: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "Your bar", color: Sprint.coral)
                    Menu {
                        Picker("Bar", selection: $bar) {
                            ForEach([45.0, 35.0, 33.0, 25.0, 15.0], id: \.self) { Text("\(Plates.text($0)) lb").tag($0) }
                        }
                    } label: {
                        HStack(alignment: .lastTextBaseline, spacing: Space.g1) {
                            Text(Plates.text(bar)).font(.display(56, .heavy)).monospacedDigit()
                                .foregroundStyle(.white)
                                .contentTransition(.numericText())
                                .padding(.trailing, 4)
                            Text("lb").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption.weight(.bold)).foregroundStyle(Sprint.coral)
                                .padding(.leading, 2)
                        }
                    }
                    .accessibilityLabel("Bar, \(Plates.text(bar)) pounds")
                    .accessibilityIdentifier("barPicker")
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 2) {
                    Caps(text: "Smallest jump")
                    Text("\(Plates.text((plates.min() ?? 2.5) * 2)) lb")
                        .font(.display(24, .heavy)).monospacedDigit()
                        .contentTransition(.numericText())
                }
                .padding(.top, Space.g1)
                .accessibilityElement(children: .combine)
            }

            VStack(alignment: .leading, spacing: Space.g2) {
                Caps(text: "Plates you have · tap to change")
                HStack(spacing: 6) {
                    ForEach(Loading.allPlates, id: \.self) { p in
                        plateChip(p)
                    }
                }
            }
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: Sprint.coral, ghost: .barbell) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
        .animation(Motion.brisk, value: bar)
        .animation(Motion.brisk, value: platesText)
    }

    private func plateChip(_ p: Double) -> some View {
        let on = plates.contains(p)
        return Button { toggle(p) } label: {
            Text(Plates.text(p))
                .font(.display(18, .heavy)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Sprint.coralInk : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(on ? Sprint.coral : Color.white.opacity(0.06), in: .rect(cornerRadius: Radius.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Plates.text(p)) lb plates")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plate-\(Plates.text(p))")
    }

    // MARK: Dumbbells

    private func save(_ new: DumbbellRack) {
        guard let text = new.storageText else { return }
        rackText = text
    }

    /// The rack's name and one-line summary with a preset menu, every size
    /// as a chip (filled when you have it, outlined when your gym is
    /// missing it), and a field to add a size of your own.
    private var dumbbellSection: some View {
        let rack = self.rack
        return VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .center, spacing: Space.g2) {
                Caps(text: "Dumbbells").accessibilityAddTraits(.isHeader)
                Spacer(minLength: Space.g2)
                // A small rendered pair from the middle of your rack: a
                // label for the section, not a hero.
                DumbbellArtView(weight: Self.headerSize(rack), pair: true)
                    .frame(width: 64)
                    .accessibilityHidden(true)
            }
            ListCard {
                Row {
                    TitleSub(title: rack.name, sub: rack.summary)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("dumbbellSummary")
                } trailing: {
                    presetMenu(rack)
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(rack.leavesOutHalfSizes
                         ? "Pounds per hand. Tap a size your gym is missing. Half sizes like 7.5 come with 2.5 lb logging."
                         : "Pounds per hand. Tap a size your gym is missing.")
                        .tCap()
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: chipWidth), spacing: 6)], spacing: 6) {
                        ForEach(rack.slots, id: \.self) { t in
                            sizeChip(t, in: rack)
                        }
                    }
                }
                .padding(.vertical, Space.g3)
                .overlay(alignment: .bottom) { Rectangle().fill(Sprint.line).frame(height: 1) }

                addRow
            }
        }
        .animation(Motion.brisk, value: rackText)
    }

    /// The size drawn in the section header: the middle of the sizes you have.
    static func headerSize(_ rack: DumbbellRack) -> Int {
        let p = rack.pounds
        return p.isEmpty ? 25 : p[p.count / 2]
    }

    private var presetBinding: Binding<String> {
        Binding(
            get: { rack.presetID ?? Self.customID },
            set: { id in
                if let preset = DumbbellRack.presets.first(where: { $0.id == id }) {
                    save(DumbbellRack(preset: preset))
                } else {
                    var custom = rack
                    custom.makeCustom()
                    save(custom)
                }
                addNote = nil
            }
        )
    }

    private func presetMenu(_ rack: DumbbellRack) -> some View {
        Menu {
            Picker("Rack", selection: presetBinding) {
                ForEach(DumbbellRack.presets) { preset in
                    Text(preset.name).tag(preset.id)
                }
                Text("Custom").tag(Self.customID)
            }
        } label: {
            HStack(spacing: Space.g1) {
                Text("Preset")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Sprint.coral)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Rack preset")
        .accessibilityValue(rack.name)
        .accessibilityIdentifier("dumbbellPreset")
    }

    private func sizeChip(_ tenths: Int, in rack: DumbbellRack) -> some View {
        let on = !rack.missing.contains(tenths)
        let text = DumbbellRack.text(tenths)
        let shape = RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
        return Button {
            var edited = rack
            edited.toggle(tenths)
            save(edited)
        } label: {
            Text(text)
                .font(.display(18, .heavy)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Sprint.coralInk : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        shape.fill(Sprint.coral)
                    } else {
                        shape.strokeBorder(Sprint.faint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove from list", systemImage: "trash", role: .destructive) {
                var edited = rack
                edited.remove(tenths)
                save(edited)
            }
        }
        .accessibilityLabel("\(text) lb per hand")
        .accessibilityValue(on ? "You have these" : "Missing")
        .accessibilityHint(on ? "Double-tap if your gym doesn't have this pair" : "Double-tap to add it back")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAction(named: "Remove from list") {
            var edited = rack
            edited.remove(tenths)
            save(edited)
        }
        .accessibilityIdentifier("dumbbell-\(text)")
    }

    private var addRow: some View {
        Row(divider: false) {
            TitleSub(title: "Add a size", sub: addNote ?? "A pair your gym has that isn't listed")
        } trailing: {
            HStack(spacing: Space.g2) {
                TextField("lb", text: $newSize)
                    .keyboardType(.numberPad)
                    .focused($addFocused)
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(width: fieldWidth)
                    .frame(minHeight: 44)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .accessibilityLabel("New size, pounds per hand")
                    .accessibilityIdentifier("dumbbellNewSize")
                Button("Add", action: addSize)
                    .buttonStyle(.sprint(.tint, .medium))
                    .disabled(Int(newSize) == nil)
                    .accessibilityLabel("Add size")
                    .accessibilityIdentifier("dumbbellAdd")
            }
        }
    }

    private func addSize() {
        guard let w = Int(newSize.trimmingCharacters(in: .whitespaces)) else { return }
        var edited = rack
        let had = edited.owns(w)
        if edited.add(pounds: w) {
            save(edited)
            addNote = "Added the \(w)s"
            newSize = ""
            addFocused = false
        } else {
            addNote = had ? "You already have the \(w)s" : "Pick a size from 1 to 300 lb"
        }
    }
}
