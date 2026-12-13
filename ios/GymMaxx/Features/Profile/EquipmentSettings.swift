import SwiftUI

/// The bar, the plates on the floor, the dumbbell rack, stacks and body
/// weight, as boards under the inline title. The plate loader, the dumbbell
/// strip and the +/− keys all read these. What you have is white; picking
/// is never the primary.
struct EquipmentSettingsView: View {
    @AppStorage(Loading.barKey) private var bar = 45.0
    @AppStorage(Loading.platesKey) private var platesText = ""
    @AppStorage(Loading.dumbbellRackKey) private var rackText = ""
    @AppStorage(Loading.cableStepKey) private var cableStep = 5
    @AppStorage(Loading.machineStepKey) private var machineStep = 10
    /// Whole pounds; 0 is not set (body weight is optional).
    @AppStorage(Loading.bodyweightKey) private var bodyweight = 0
    // The kilogram kit, kept apart so switching units loses neither.
    @AppStorage(Units.key) private var unitRaw = WeightUnit.lb.rawValue
    @AppStorage(Loading.barKgKey) private var barKg = KiloKit.bar
    @AppStorage(Loading.platesKgKey) private var platesKgText = ""
    @AppStorage(Loading.dumbbellRackKgKey) private var rackKgText = ""
    @AppStorage(Loading.cableStepKgKey) private var cableStepKg = KiloKit.cableStep
    @AppStorage(Loading.machineStepKgKey) private var machineStepKg = KiloKit.machineStep

    /// Your weight as typed, in your unit; empty when not set.
    @State private var weightText = ""
    /// The size typed into Add a size, and what happened last time.
    @State private var newSize = ""
    @State private var addNote: String?
    @FocusState private var addFocused: Bool
    @ScaledMetric(relativeTo: .body) private var chipWidth: CGFloat = 58
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 64

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lb }
    private var kilos: Bool { unit == .kg }
    private var u: String { unit.symbol }

    private var plates: [Double] {
        _ = kilos ? platesKgText : platesText
        return Loading.plates(unit)
    }

    /// The bar in the unit you lift in.
    private var shownBar: Double { kilos ? barKg : bar }

    /// The saved rack, or the one built from the old setting before the
    /// first save. In kilograms, the kilogram rack.
    private var rack: DumbbellRack {
        if kilos { return DumbbellRack(storageText: rackKgText).flatMap { $0.unit == .kg ? $0 : nil } ?? .standardKg }
        return DumbbellRack(storageText: rackText).flatMap { $0.unit == .lb ? $0 : nil } ?? Loading.dumbbellRack
    }

    /// Your body weight in your unit, as the field shows it: empty when not set.
    private var bodyweightText: String {
        guard bodyweight > 0 else { return "" }
        return kilos ? "\(Int(Units.value(bodyweight, .kg).rounded()))" : "\(bodyweight)"
    }

    /// A weight typed in your unit, kept as whole pounds once it's a body
    /// weight (80 to 400 lb, 36 to 181 kg). Cleared, it's not set again.
    private func saveWeight(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        // The field showing what's kept (on appearing, or a unit switch): no change.
        guard clean != bodyweightText else { return }
        guard !clean.isEmpty else { bodyweight = 0; return }
        guard let v = Double(clean), v.isFinite, (1...500).contains(v) else { return }
        let pounds = kilos ? Units.pounds(v, .kg) : Int(v.rounded())
        if (80...400).contains(pounds) { bodyweight = pounds }
    }

    private static let customID = "custom"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Check your plates and pin spacing. Choose the machine for each exercise before starting.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)

                barBoard

                platesBoard

                dumbbellSection

                NavigationLink {
                    MachineStations()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Machines by exercise").font(.headline)
                            Text("Choose a cable, stack or assisted machine").tSub()
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .padding(14)
                    .boardCard()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("machineStations")

                BoardGroup(title: "Cables and machines") {
                    if kilos {
                        BoardControlRow(title: "Cable stack", sub: "Kilograms per pin") {
                            SegmentedTrack(options: KiloKit.cableSteps, selected: cableStepKg, title: { Units.trim($0) }, label: "Cable stack") { cableStepKg = $0 }
                                .frame(width: 150)
                        }
                        BoardControlRow(title: "Machine stack", sub: "Kilograms per pin", divider: false) {
                            SegmentedTrack(options: KiloKit.machineSteps, selected: machineStepKg, title: { Units.trim($0) }, label: "Machine stack") { machineStepKg = $0 }
                                .frame(width: 150)
                        }
                    } else {
                        BoardControlRow(title: "Cable stack", sub: "Weight per pin") {
                            SegmentedTrack(options: [5, 10, 15], selected: cableStep, title: { "\($0)" }, label: "Cable stack") { cableStep = $0 }
                                .frame(width: 150)
                        }
                        BoardControlRow(title: "Machine stack", sub: "Weight per pin", divider: false) {
                            SegmentedTrack(options: [5, 10, 20], selected: machineStep, title: { "\($0)" }, label: "Machine stack") { machineStep = $0 }
                                .frame(width: 150)
                        }
                    }
                }

                BoardGroup(title: "Bodyweight lifts") {
                    BoardControlRow(title: "Your weight",
                                    sub: "Optional. Counts toward volume on pull-ups, dips and push-ups. Blank uses your weigh-ins.",
                                    divider: false) {
                        HStack(spacing: Space.g2) {
                            TextField("", text: $weightText, prompt: Text("Not set"))
                                .keyboardType(kilos ? .decimalPad : .numberPad)
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                                .multilineTextAlignment(.center)
                                .frame(width: fieldWidth + 16)
                                .frame(minHeight: 44)
                                .background(Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
                                .accessibilityLabel("Your weight, \(unit.spoken)")
                                .accessibilityIdentifier("bodyweightField")
                                .onChange(of: weightText) { _, text in saveWeight(text) }
                            Text(u).tSub()
                        }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .bruutBackground()
        .navigationTitle("Equipment")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: unitRaw) { weightText = bodyweightText }
        .onAppear {
            weightText = bodyweightText
            // Pins the rack built from the old setting, so it's saved as a list.
            if !kilos, rackText.isEmpty, Loading.hasValidRack(.lb), let text = Loading.dumbbellRack.storageText {
                rackText = text
            }
        }
    }

    private func toggle(_ p: Double) {
        var list = plates
        if let i = list.firstIndex(of: p) {
            guard list.count > 1 else { Feel.error(); return }
            list.remove(at: i)
        } else {
            list.append(p)
        }
        Loading.storePlates(list, unit: unit)
        if kilos {
            platesKgText = UserDefaults.standard.string(forKey: Loading.platesKgKey) ?? ""
        } else {
            platesText = UserDefaults.standard.string(forKey: Loading.platesKey) ?? ""
        }
        Feel.selection()
    }

    // MARK: Bar and plates

    private static let bars: [Double] = [45, 35, 33, 25, 15]
    private var bars: [Double] { kilos ? KiloKit.bars : Self.bars }

    /// The bar as chips, the picked one white.
    private var barBoard: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Your bar").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("\(Plates.text(shownBar)) \(u)").boardTag(14).foregroundStyle(Sprint.muted)
                    .contentTransition(.numericText())
            }
            ScrollView(.horizontal) {
                HStack(spacing: Space.g2) {
                    ForEach(bars, id: \.self) { b in
                        Chip(title: "\(Plates.text(b)) \(u)", selected: shownBar == b) {
                            guard shownBar != b else { return }
                            Feel.selection()
                            withAnimation(Motion.settle) {
                                if kilos { barKg = b } else { bar = b }
                            }
                        }
                        .accessibilityIdentifier("bar-\(Plates.text(b))")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g2)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Bar, \(Plates.text(shownBar)) \(unit.spoken)")
                .accessibilityIdentifier("barPicker")
            }
            .scrollIndicators(.hidden)
        }
        .boardCard()
    }

    /// The plates on the floor as keys: white with black numerals when you
    /// have them, grey with muted numerals when you don't. And the smallest
    /// jump they make.
    private var platesBoard: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Plates you own").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("per side").boardTag(14).foregroundStyle(Sprint.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g2), count: 3), spacing: Space.g2) {
                ForEach(Loading.platesOffered(unit), id: \.self) { p in
                    plateKey(p)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            HStack(alignment: .firstTextBaseline) {
                Text("Tap a missing size. Check pairs and sleeve space before loading.").tSub()
                Spacer(minLength: Space.g2)
                Text("Smallest jump \(Plates.text((plates.min() ?? 2.5) * 2)) \(u)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .accessibilityElement(children: .combine)
        }
        .boardCard()
        .animation(Motion.settle, value: kilos ? platesKgText : platesText)
    }

    private func plateKey(_ p: Double) -> some View {
        let on = plates.contains(p)
        return Button { toggle(p) } label: {
            Text(Plates.text(p))
                .font(.numeralStat)
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.black : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(on ? Color.white : Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
                .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("\(Plates.text(p)) \(u) plates")
        .accessibilityValue(on ? "You have these" : "Not on your floor")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("plate-\(Plates.text(p))")
    }

    // MARK: Dumbbells

    private func save(_ new: DumbbellRack) {
        guard let text = new.storageText, text != (kilos ? rackKgText : rackText) else { return }
        if kilos { rackKgText = text } else { rackText = text }
        Feel.selection()
    }

    /// The rack's name and one-line summary with a preset menu, every size
    /// as a key (white when you have it, dashed when your gym is missing
    /// it), and a field to add a size of your own.
    private var dumbbellSection: some View {
        let rack = self.rack
        let sizes = rack.pounds
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Dumbbells").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                if let low = sizes.min(), let high = sizes.max() {
                    let lo = Units.number(low, unit), hi = Units.number(high, unit)
                    Text(low == high ? "\(lo) \(u)" : "\(lo) – \(hi) \(u)").boardTag(14).foregroundStyle(Sprint.muted)
                }
            }

            HStack(spacing: Space.g3) {
                // A small rendered pair from the middle of your rack, where
                // a row's icon goes.
                DumbbellArtView(pounds: Self.headerSize(rack), unit: unit, pair: true)
                    .frame(width: 44)
                    .accessibilityHidden(true)
                TitleSub(title: rack.name, sub: rack.summary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("dumbbellSummary")
                Spacer(minLength: Space.g2)
                presetMenu(rack)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g2)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { BoardRule().padding(.leading, 14) }

            VStack(alignment: .leading, spacing: Space.g2) {
                if !Loading.hasValidRack(unit) {
                    Text("Check your rack. Saved sizes couldn’t be verified. Editing the displayed example replaces them.")
                        .font(.body).fixedSize(horizontal: false, vertical: true)
                }
                Text(kilos ? "Kilograms per hand. Tap a size your gym is missing."
                     : rack.leavesOutHalfSizes
                     ? "Pounds per hand. Tap a size your gym is missing. Only whole-pound pairs are supported."
                     : "Pounds per hand. Tap a size your gym is missing.")
                    .tCap()
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: chipWidth), spacing: 6)], spacing: 6) {
                    ForEach(rack.slots, id: \.self) { t in
                        sizeChip(t, in: rack)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .overlay(alignment: .bottom) { BoardRule().padding(.leading, 14) }

            addRow
        }
        .boardCard()
        .animation(Motion.settle, value: kilos ? rackKgText : rackText)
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
                if let preset = DumbbellRack.presets(for: kilos ? .kg : .lb).first(where: { $0.id == id }) {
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
                ForEach(DumbbellRack.presets(for: kilos ? .kg : .lb)) { preset in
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
            .foregroundStyle(Color.white)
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
        let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        return Button {
            var edited = rack
            edited.toggle(tenths)
            save(edited)
        } label: {
            Text(text)
                .font(.numeralMicro)
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Color.black : Sprint.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        shape.fill(Color.white)
                    } else {
                        shape.strokeBorder(Sprint.faint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .contentShape(shape)
        }
        .pressFeel()
        .contextMenu {
            Button("Remove from list", systemImage: "trash", role: .destructive) {
                var edited = rack
                edited.remove(tenths)
                save(edited)
            }
        }
        .accessibilityLabel("\(text) \(u) per hand")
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
        BoardControlRow(title: "Add a size", sub: addNote ?? "A pair your gym has that isn't listed", divider: false) {
            HStack(spacing: Space.g2) {
                TextField(u, text: $newSize)
                    .keyboardType(kilos ? .decimalPad : .numberPad)
                    .focused($addFocused)
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(width: fieldWidth)
                    .frame(minHeight: 44)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.key, style: .continuous))
                    .accessibilityLabel("New size, \(unit.spoken) per hand")
                    .accessibilityIdentifier("dumbbellNewSize")
                Button("Add", action: addSize)
                    .buttonStyle(.sprint(.secondary, .medium))
                    .disabled(kilos ? Double(newSize.replacingOccurrences(of: ",", with: ".")) == nil : Int(newSize) == nil)
                    .accessibilityLabel("Add size")
                    .accessibilityIdentifier("dumbbellAdd")
            }
        }
    }

    private func addSize() {
        guard let tenths = DumbbellRack.enteredSize(newSize, unit: unit) else {
            addNote = kilos ? "Pick a whole or half size up to 300 kg" : "Pick a whole size from 1 to 300 lb"
            return
        }
        var edited = rack
        let text = DumbbellRack.text(tenths)
        if edited.add(tenths) {
            save(edited)
            addNote = "Added the \(text)s"
            newSize = ""
            addFocused = false
        } else {
            addNote = "You already have the \(text)s"
        }
    }
}
