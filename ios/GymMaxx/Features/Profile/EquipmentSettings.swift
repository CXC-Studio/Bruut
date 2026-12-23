import SwiftUI

/// The bar, the plates on the floor, the dumbbell rack, stacks and body
/// weight (p-equip). The plate loader, the dumbbell strip and the +/− keys
/// all read these. White is on, for the bar you use and for the kit you
/// have alike; what's missing is a dashed outline with grey words.
struct EquipmentSettingsView: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        PrfPage(title: "Equipment", id: "equipmentPage") {
            PrfTitle(title: "Equipment")
            barBoard
            platesBoard
            dumbbellSection
            stacks
            PrfSection(title: "Body weight lifts")
            PrfControlRow(title: "Your weight", last: true) {
                HStack(spacing: 8) {
                    TextField("", text: $weightText, prompt: Text("Not set").foregroundStyle(BruutColor.grey2))
                        .keyboardType(kilos ? .decimalPad : .numberPad)
                        .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
                        .foregroundStyle(BruutColor.text)
                        .tint(BruutColor.red)
                        .multilineTextAlignment(.center)
                        .frame(width: fieldWidth + 16)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(BruutColor.raised))
                        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BruutColor.rim2, lineWidth: 1) }
                        .accessibilityLabel("Your weight, \(unit.spoken)")
                        .accessibilityIdentifier("bodyweightField")
                        .onChange(of: weightText) { _, text in saveWeight(text) }
                    Text(u)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            PrfNote(text: "For pull-ups, dips and push-ups. Blank uses your weigh-ins")
        }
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
            PrfSection(title: "Bar", note: "\(Plates.text(shownBar)) \(u)", top: 18)
            PrfFlow(spacing: 8) {
                ForEach(bars, id: \.self) { b in
                    PrfChip(title: Plates.text(b), on: shownBar == b) {
                        guard shownBar != b else { return }
                        Feel.selection()
                        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                            if kilos { barKg = b } else { bar = b }
                        }
                    }
                    .accessibilityLabel("\(Plates.text(b)) \(unit.spoken) bar")
                    .accessibilityIdentifier("bar-\(Plates.text(b))")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Bar, \(Plates.text(shownBar)) \(unit.spoken)")
            .accessibilityIdentifier("barPicker")
            .modifier(PrfGutter())
            .padding(.top, 6)
        }
    }

    /// The plates on the floor as chips: white when you have them, dashed
    /// when you don't. And the smallest jump they make.
    private var platesBoard: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Plates you have",
                       note: "smallest jump \(Plates.text((plates.min() ?? 2.5) * 2)) \(u)")
            PrfFlow(spacing: 8) {
                ForEach(Loading.platesOffered(unit), id: \.self) { p in
                    plateKey(p)
                }
            }
            .modifier(PrfGutter())
            .padding(.top, 6)
            PrfNote(text: "Check you have enough of each and they fit the bar")
        }
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: kilos ? platesKgText : platesText)
    }

    private func plateKey(_ p: Double) -> some View {
        let on = plates.contains(p)
        return PrfChip(title: Plates.text(p), on: on, owns: true) { toggle(p) }
            .accessibilityLabel("\(Plates.text(p)) \(u) plates")
            .accessibilityValue(on ? "You have these" : "You don’t have these")
            .accessibilityIdentifier("plate-\(Plates.text(p))")
    }

    /// Cable and machine pins, and the machine for each exercise.
    private var stacks: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "Stacks")
            if kilos {
                PrfControlRow(title: "Cable pin") {
                    PrfSegmented(options: KiloKit.cableSteps, selected: cableStepKg, title: { Units.trim($0) },
                                 label: "Cable pin, kilograms", width: 150) { cableStepKg = $0 }
                }
                PrfControlRow(title: "Machine pin") {
                    PrfSegmented(options: KiloKit.machineSteps, selected: machineStepKg, title: { Units.trim($0) },
                                 label: "Machine pin, kilograms", width: 150) { machineStepKg = $0 }
                }
            } else {
                PrfControlRow(title: "Cable pin") {
                    PrfSegmented(options: [5, 10, 15], selected: cableStep, title: { "\($0)" },
                                 label: "Cable pin, pounds", width: 150) { cableStep = $0 }
                }
                PrfControlRow(title: "Machine pin") {
                    PrfSegmented(options: [5, 10, 20], selected: machineStep, title: { "\($0)" },
                                 label: "Machine pin, pounds", width: 150) { machineStep = $0 }
                }
            }
            PrfLinkRow(title: "Machines by exercise", last: true, id: "machineStations") {
                MachineStations()
            }
        }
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
        return VStack(alignment: .leading, spacing: 0) {
            // The range is in the rack's own line under this, once.
            PrfSection(title: "Dumbbells")

            HStack(spacing: 12) {
                // A small rendered pair from the middle of your rack, where
                // a row's icon goes.
                DumbbellArtView(pounds: Self.headerSize(rack), unit: unit, pair: true)
                    .frame(width: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(rack.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(rack.summary)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("dumbbellSummary")
                Spacer(minLength: 8)
                presetMenu(rack)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { PrfHair() }
            .modifier(PrfGutter())

            VStack(alignment: .leading, spacing: 8) {
                if !Loading.hasValidRack(unit) {
                    Text("Check your rack. Saved sizes couldn’t be verified. Editing the displayed example replaces them.")
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(kilos ? "Kilograms in each hand. Tap a size your gym is missing."
                     : rack.leavesOutHalfSizes
                     ? "Pounds in each hand. Tap a size your gym is missing. Only whole-pound pairs are supported."
                     : "Pounds in each hand. Tap a size your gym is missing.")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: chipWidth), spacing: 6)], spacing: 6) {
                    ForEach(rack.slots, id: \.self) { t in
                        sizeChip(t, in: rack)
                    }
                }
            }
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { PrfHair() }
            .modifier(PrfGutter())

            addRow
        }
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: kilos ? rackKgText : rackText)
    }

    /// "5 – 100 lb", the rack's range; nil when it's empty.
    static func rangeText(_ sizes: [Int], unit: WeightUnit) -> String? {
        guard let low = sizes.min(), let high = sizes.max() else { return nil }
        let lo = Units.number(low, unit), hi = Units.number(high, unit)
        return low == high ? "\(lo) \(unit.symbol)" : "\(lo) – \(hi) \(unit.symbol)"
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
            HStack(spacing: 4) {
                Text("Preset")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
            }
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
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
                .font(BruutFont.text(15, .semibold, type))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? BruutColor.ink : BruutColor.grey2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        shape.fill(BruutColor.text)
                    } else {
                        shape.strokeBorder(BruutColor.grey3, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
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
        .accessibilityLabel("\(text) \(u) in each hand")
        .accessibilityValue(on ? "You have these" : "Missing")
        .accessibilityHint(on ? "Double-tap if your gym doesn’t have this pair" : "Double-tap to add it back")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAction(named: "Remove from list") {
            var edited = rack
            edited.remove(tenths)
            save(edited)
        }
        .accessibilityIdentifier("dumbbell-\(text)")
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrfControlRow(title: "Add a size", last: true) {
                addField
            }
            PrfNote(text: addNote ?? "A pair your gym has that isn’t listed", top: 0)
        }
    }

    private var addField: some View {
            HStack(spacing: 8) {
                TextField(u, text: $newSize)
                    .keyboardType(kilos ? .decimalPad : .numberPad)
                    .focused($addFocused)
                    .font(BruutFont.text(15, .semibold, type)).monospacedDigit()
                    .foregroundStyle(BruutColor.text)
                    .tint(BruutColor.red)
                    .multilineTextAlignment(.center)
                    .frame(width: fieldWidth)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(BruutColor.raised))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BruutColor.rim2, lineWidth: 1) }
                    .accessibilityLabel("New size, \(unit.spoken) in each hand")
                    .accessibilityIdentifier("dumbbellNewSize")
                let blank = kilos ? Double(newSize.replacingOccurrences(of: ",", with: ".")) == nil : Int(newSize) == nil
                Button(action: addSize) {
                    PrfGreyKeyLabel(title: "Add", height: 44)
                        .frame(width: 72)
                        .opacity(blank ? 0.45 : 1)
                }
                .buttonStyle(PrfPress())
                .disabled(blank)
                .accessibilityLabel("Add size")
                .accessibilityIdentifier("dumbbellAdd")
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
