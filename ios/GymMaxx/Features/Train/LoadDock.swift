import SwiftUI

/// What to load, docked under the sets in the number pad's place: the bar
/// with one side's plates, or the dumbbells, for the weight being set. The
/// plates you have and the bar this lift uses are changed right here, and
/// the load is worked out again at once. "Use 230 lb" sets the weight.
///
/// The plates and dumbbells are the ones in Settings > Equipment. The bar
/// is remembered for the lift (`LiftBars`), so a curl stays on the EZ bar.
struct LoadDock: View {
    let lift: Lift
    /// "PLATES · SET 2".
    let title: String
    /// The small iPhone: a shorter panel, so the set after this one can
    /// still be read over it.
    let small: Bool
    let use: (Int) -> Void
    let close: () -> Void

    /// The weight asked for, as it's stored: whole pounds.
    @State private var weight: Int
    @State private var bar: LiftBar
    /// Preserve an explicitly chosen stack even when fewer plates
    /// would make the same total. All changes stay here until Use.
    @State private var manual: PlateStack?
    @State private var applied = false
    @State private var startingWeight: Int
    @State private var startingUnit: WeightUnit
    @State private var plates: [Double]
    @State private var rack: DumbbellRack
    /// Saying which plates or dumbbells you have, not loading the bar: the
    /// plate row shows, or the dumbbell row shows every size.
    @State private var editing = false
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    init(lift: Lift, weight: Int, title: String, small: Bool = false, use: @escaping (Int) -> Void,
         close: @escaping () -> Void) {
        self.lift = lift
        _startingWeight = State(initialValue: weight)
        _startingUnit = State(initialValue: Units.current)
        self.title = title
        self.small = small
        self.use = use
        self.close = close
        _weight = State(initialValue: max(0, weight))
        _bar = State(initialValue: LiftBars.bar(for: lift))
        _plates = State(initialValue: Loading.plates)
        _rack = State(initialValue: Loading.dumbbellRack)
    }

    /// The kit with something to load: a bar or dumbbells.
    static func docks(_ e: Equipment) -> Bool { e == .barbell || e == .dumbbell }

    static func title(_ e: Equipment) -> String { e == .dumbbell ? "Dumbbells" : "Plates" }

    /// The Use key: the primary's height, 50 on the small iPhone.
    static func keyHeight(small: Bool) -> CGFloat { small ? 50 : BruutButton.primaryHeight }

    private var unit: WeightUnit { Loading.unit }
    private var dumbbells: Bool { lift.equipment == .dumbbell }

    var body: some View {
        VStack(spacing: small ? 6 : 8) {
            header
            if dumbbells {
                dumbbellHero
                sizes
            } else {
                barHero
                bars
                if editing {
                    plateToggles.transition(.opacity)
                } else {
                    stackControls
                }
            }
            Button("Use \(Units.number(usable)) \(unit.symbol)") { applyLoad() }
                .disabled(applied || unit != startingUnit || session.activeWeight != startingWeight)
                .buttonStyle(LgrKey.primary(Self.keyHeight(small: small)))
                .accessibilityIdentifier("dockUse")
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, LgrLook.gutter)
        .padding(.top, 4)
        .padding(.bottom, small ? 8 : 12)
        .background(BruutColor.page)
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
        // Taps between the controls don't reach the list.
        .contentShape(.rect)
        .onTapGesture {}
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loadDock")
    }

    private var header: some View {
        HStack(spacing: 8) {
            BruutEyebrow(text: title).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if !dumbbells {
                Button(editing ? "Done" : "Plates you have") { toggleEditing() }
                    .buttonStyle(BruutPillStyle())
                    .accessibilityIdentifier("dockEditPlates")
            }
            LgrRoundKey(symbol: "chevron.down", label: "Close", size: 32, action: close)
                .padding(.trailing, -6)
                .accessibilityIdentifier("dockClose")
        }
    }

    /// The weight the button sets: what was asked, or the closest you can make.
    private var usable: Int {
        if dumbbells { return DumbbellSelector.start(for: weight, in: rack) }
        let total = manual?.total ?? load.made
        if abs(total - Units.value(startingWeight, unit)) < 0.001 { return startingWeight }
        return Units.pounds(total, unit)
    }

    private func saved() { session.kitRevision += 1 }

    private func applyLoad() {
        guard !applied, unit == startingUnit, session.activeWeight == startingWeight else { return }
        applied = true
        let newWeight = usable
        if !dumbbells, bar != LiftBars.bar(for: lift) {
            LiftBars.choose(bar, for: lift)
            saved()
        }
        use(newWeight)
    }

    private func toggleEditing() {
        Feel.selection()
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { editing.toggle() }
    }

    // MARK: Bar

    private var load: PlateLoad {
        PlateLoad(target: Units.value(weight), bar: bar.weight, plates: plates)
    }

    private var selectedStack: PlateStack {
        manual ?? PlateStack.fewest(for: Units.value(weight), bar: bar.weight, owned: plates)
    }

    private var barHero: some View {
        let stack = selectedStack
        let line = stack.perSide.isEmpty ? "Just the bar" : "\(Plates.line(stack.perSide)) a side"
        let note = manual == nil ? load.note : nil
        let shown = manual == nil ? Units.number(weight) : Plates.text(stack.total)
        return HStack(spacing: 12) {
            BarbellLoadView(perSide: stack.perSide, barWeight: Int(bar.weight), bar: drawn, animated: !reduceMotion)
                .aspectRatio(EquipmentGeometry.Bar.aspect, contentMode: .fit)
                .overlay {
                    GeometryReader { proxy in
                        Color.clear.contentShape(.rect)
                            .onTapGesture(coordinateSpace: .local) { point in
                                guard !editing, let i = BarTouch.plate(at: point, in: proxy.size,
                                    perSide: stack.perSide, sleeve: BarbellLoadView.art(drawn).sleeve) else { return }
                                removePair(i)
                            }
                    }
                }
                .frame(width: small ? 134 : 154, height: small ? 104 : 120)
                .accessibilityHidden(true)
            readout(number: shown, unit: unit.symbol, line: line, note: note,
                    spoken: "\(shown) \(unit.spoken), \(line)")
        }
    }

    private var stackControls: some View {
        let stack = selectedStack
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Remove").frame(width: 64, alignment: .leading)
                if stack.perSide.isEmpty {
                    Text("Bar only").foregroundStyle(BruutColor.grey2).frame(height: 44)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) {
                            ForEach(stack.perSide.indices, id: \.self) { index in
                                let plate = stack.perSide[index]
                                LoadDisc(text: Plates.text(plate), look: .picked) { removePair(index) }
                                    .accessibilityLabel(PlateStack.removeLabel(plate))
                                    .accessibilityIdentifier("dockRemove-\(index)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            HStack(spacing: 8) {
                Text("Add").frame(width: 64, alignment: .leading)
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(stack.owned, id: \.self) { plate in
                            LoadDisc(text: Plates.text(plate), look: .have) { addPair(plate) }
                                .accessibilityLabel(PlateStack.addLabel(plate))
                                .accessibilityIdentifier("dockAdd-\(Plates.text(plate))")
                                .disabled(!stack.canAdd(plate))
                                .opacity(stack.canAdd(plate) ? 1 : 0.45)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            Text("Each tap changes both sides.")
                .foregroundStyle(BruutColor.grey1)
        }
        .font(BruutFont.text(13, .semibold, type))
        .lineLimit(1).minimumScaleFactor(0.75)
    }

    private func removePair(_ index: Int) {
        var stack = selectedStack
        guard let plate = stack.remove(at: index) else { return }
        manual = stack
        weight = Units.pounds(stack.total, unit)
        EquipmentMotion.clunk(plate)
    }

    private func addPair(_ plate: Double) {
        var stack = selectedStack
        guard stack.add(plate) else { return }
        manual = stack
        weight = Units.pounds(stack.total, unit)
        EquipmentMotion.clunk(plate)
    }

    /// A bar of your own weight is drawn as the straight bar nearest to it.
    private var drawn: BarType {
        bar.type ?? (bar.weight < BarType.short.weight(unit) + 2 ? .short : .standard)
    }

    private var plateToggles: some View {
        VStack(alignment: .leading, spacing: 2) {
            BruutEyebrow(text: "Tap the ones you have")
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(Loading.platesOffered(unit), id: \.self) { plate in
                        let on = plates.contains(plate)
                        LoadDisc(text: Plates.text(plate), look: on ? .have : .missing) { toggle(plate) }
                            .accessibilityLabel("\(Plates.text(plate)) \(unit.spokenOne) plates")
                            .accessibilityValue(on ? "You have these" : "You don’t have these")
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .accessibilityIdentifier("dockPlate-\(Plates.text(plate))")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// The last size stays, as in Settings > Equipment.
    private func toggle(_ plate: Double) {
        var list = plates
        if let i = list.firstIndex(of: plate) {
            guard list.count > 1 else { Feel.error(); return }
            list.remove(at: i)
        } else {
            list.append(plate)
        }
        Loading.storePlates(list, unit: unit)
        plates = Loading.plates(unit)
        manual = nil
        EquipmentMotion.clunk(plate)
        saved()
    }

    private var bars: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(LiftBars.choices(unit)) { choice in
                    barChip(choice)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        // The row runs on to the screen's edges, so a chip that doesn't fit
        // leaves the screen instead of being cut at the margin.
        .contentMargins(.horizontal, LgrLook.gutter, for: .scrollContent)
        .padding(.horizontal, -LgrLook.gutter)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bar for \(HomeLiftName.shown(lift.name))")
    }

    private func barChip(_ choice: LiftBar) -> some View {
        let on = choice == bar
        return Button {
            guard !on else { return }
            bar = choice
            manual = nil
            Feel.selection()
        } label: {
            Text("\(choice.name) \(Plates.text(choice.weight))")
                .font(BruutFont.text(13, .bold, type)).monospacedDigit()
                .foregroundStyle(on ? BruutColor.ink : BruutColor.text)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(minHeight: 34)
                .background(Capsule().fill(on ? BruutColor.text : BruutColor.raised))
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel("\(choice.name), \(Plates.text(choice.weight)) \(unit.spoken)")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("dockBar-\(choice.id)")
    }

    // MARK: Dumbbells

    private var dumbbellHero: some View {
        let picked = usable
        let each = lift.hands >= 2 ? "Each hand" : "One dumbbell"
        return HStack(spacing: 12) {
            DumbbellArtView(pounds: picked, unit: unit, pair: lift.isPair)
                .frame(width: 164, height: small ? 104 : 110)
                .accessibilityHidden(true)
            readout(number: Units.number(picked), unit: unit.symbol, line: each,
                    note: picked == weight ? nil : "Closest to \(Units.number(weight))",
                    spoken: DumbbellSelector.spoken(weight: picked, hands: lift.hands, unit: rack.unit))
        }
    }

    private var sizes: some View {
        let picked = DumbbellSelector.start(for: weight, in: rack)
        let shown = editing ? rack.slots : rack.owned
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                BruutEyebrow(text: editing ? "Tap the ones you have" : "Dumbbells you have")
                Spacer(minLength: 0)
                Button(editing ? "Done" : "Edit") { toggleEditing() }
                .buttonStyle(BruutPillStyle())
                .accessibilityIdentifier("dockEditSizes")
            }
            .frame(minHeight: 34)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(shown, id: \.self) { tenths in
                            size(tenths, picked: picked).id(tenths)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, LgrLook.gutter, for: .scrollContent)
                .padding(.horizontal, -LgrLook.gutter)
                .onAppear { proxy.scrollTo(rack.tenths(forPounds: picked), anchor: .center) }
                .onChange(of: picked) { _, new in
                    withAnimation(EquipmentMotion.animation(EquipmentMotion.select, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(rack.tenths(forPounds: new), anchor: .center)
                    }
                }
            }
        }
    }

    private func size(_ tenths: Int, picked: Int) -> some View {
        let pounds = unit == .kg ? DumbbellRack.pounds(kiloTenths: tenths) : tenths / 10
        let owned = !rack.missing.contains(tenths)
        let on = owned && pounds == picked && !editing
        let text = DumbbellRack.text(tenths)
        return LoadDisc(text: text, look: on ? .picked : owned ? .have : .missing) {
            if editing { toggleSize(tenths) } else { pick(pounds) }
        }
        .accessibilityLabel("\(text) \(unit.spokenOne) dumbbells")
        .accessibilityValue(owned ? "You have these" : "You don’t have these")
        .accessibilityAddTraits(on || (editing && owned) ? .isSelected : [])
        .accessibilityIdentifier("dockSize-\(text)")
    }

    private func pick(_ pounds: Int) {
        guard pounds != weight else { return }
        weight = pounds
        EquipmentMotion.clunk(RackFeel.detent(for: pounds))
    }

    private func toggleSize(_ tenths: Int) {
        var changed = rack
        changed.toggle(tenths)
        guard changed != rack else { Feel.error(); return }
        rack = changed
        Loading.storeDumbbellRack(changed)
        EquipmentMotion.clunk(Double(tenths) / 10)
        saved()
    }

    // MARK: Number

    /// The weight, what it is on the bar, and − + to the next load.
    private func readout(number: String, unit: String, line: String, note: String?, spoken: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 3) {
                BruutNumber(value: number, unit: unit, size: 32)
                    .contentTransition(.numericText())
                Text(line)
                    .font(BruutFont.text(13, .semibold, type)).monospacedDigit()
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note)
                        .font(BruutFont.text(13, .bold, type)).monospacedDigit()
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([spoken, note].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier("dockReadout")
            HStack(spacing: 6) {
                step(up: false)
                step(up: true)
            }
            .padding(.leading, -2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(up: Bool) -> some View {
        let next = stepped(up: up)
        return LgrRoundKey(symbol: up ? "plus" : "minus", label: up ? "Heavier" : "Lighter", size: 38) {
            guard next != weight else { return }
            let now = PlateLoad(target: Units.value(next), bar: bar.weight, plates: plates)
            let moved = dumbbells ? RackFeel.detent(for: next)
                : BarLoad.heaviestChange(from: load.perSide, to: now.perSide) ?? 10
            manual = nil
            weight = next
            EquipmentMotion.clunk(moved)
        }
        .disabled(next == weight)
        .opacity(next == weight ? 0.35 : 1)
        .accessibilityIdentifier(up ? "dockPlus" : "dockMinus")
    }

    /// The next load your plates make, or the next pair you have. Stays put
    /// at the empty bar and past what a sleeve takes.
    private func stepped(up: Bool) -> Int {
        if dumbbells { return rack.step(from: weight, up: up) }
        let next = Loading.nudge(weight, up: up, .barbell, bar: bar.weight)
        return PlateLoad(target: Units.value(next), bar: bar.weight, plates: plates).exact ? next : weight
    }
}

/// A round size key: solid when you have it, an outline when you don't,
/// white when it's the one picked.
private struct LoadDisc: View {
    enum Look { case have, missing, picked }
    let text: String
    let look: Look
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(BruutFont.text(13, .bold, type)).monospacedDigit()
                .foregroundStyle(look == .picked ? BruutColor.ink : look == .have ? BruutColor.text : BruutColor.grey2)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 3)
                .frame(width: 40, height: 40)
                .background { Circle().fill(look == .picked ? BruutColor.text : look == .have ? BruutColor.key : Color.clear) }
                .overlay { Circle().strokeBorder(look == .picked ? Color.clear : BruutColor.rim2, lineWidth: 1) }
                .opacity(look == .missing ? 0.6 : 1)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
    }
}

/// A plate, or a dumbbell, beside the words that say what to load.
struct LoadGlyph: View {
    let equipment: Equipment
    var size: CGFloat = 17

    var body: some View {
        Group {
            if equipment == .dumbbell {
                LgrDumbbell().fill(BruutColor.grey1)
            } else {
                Circle().strokeBorder(BruutColor.grey1, lineWidth: size * 0.12)
                    .overlay { Circle().fill(BruutColor.grey1).padding(size * 0.36) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
