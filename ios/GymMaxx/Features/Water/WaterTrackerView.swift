import SwiftUI

/// Water (b-pages.js P_WATER): log a drink in one tap and see today against
/// the goal. The hero is today with the goal beside it and what's left at
/// the right; the tile's segments grown into glasses (tap the next empty
/// one to drink your glass); your glass as the solid key with the sizes
/// either side of it and Other (hold a size to make it your glass). Then
/// today's log, newest first (tap to edit, hold to delete), the last seven
/// days, and the settings. "Added 12 oz · Undo" for 5 seconds.
struct WaterTrackerView: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @State private var showsSettings = false
    @State private var showsDrink = Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "drink"
    @State private var showsOther = false
    @State private var confirmsReset = false
    @State private var showsAll = false
    @State private var toast: String?
    /// Goes up with each change, restarting the toast's 5 s.
    @State private var toastToken = 0
    @State private var m = BruutMetrics.phone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    var body: some View {
        PrgPage(title: "Water", identifier: "waterPage", action: {
            PrgTextAction(title: "Goal", identifier: "waterGoalKey") { showsSettings = true }
                .accessibilityHint("Opens the water settings")
        }, content: {
            PrgTitleBlock(label: "Today · \(water.drinkText) a glass", title: "Water", m: m)
                .padding(.horizontal, m.gutter)
            hero
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            drinksCard
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 14 : 16)
            WaterWeekBoard(water: water, m: m)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
            settingsBlock
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
        })
        .prgMetrics($m)
        .overlay(alignment: .bottom) {
            if let toast, water.canUndoLast {
                UndoToast(message: toast) { undo() }
                    .clearsNav()
                    .transition(.opacity)
            }
        }
        .confirmationDialog("Reset today?", isPresented: $confirmsReset, titleVisibility: .visible) {
            Button("Reset today", role: .destructive) { resetToday() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clears the \(water.format(water.todayMilliliters)) logged today. Undo can put it back.")
        }
        .sheet(item: $sheet) { mode in
            WaterEntrySheet(mode: mode, onAdded: { entry in note("Added " + water.format(entry.milliliters)) },
                            onRemoved: { ml in note("Removed " + water.format(ml)) })
        }
        .sheet(isPresented: $showsSettings) { WaterSettingsSheet() }
        .sheet(isPresented: $showsDrink) { YourDrinkSheet() }
        .sheet(isPresented: $showsOther) {
            OtherAmountSheet { ml in add(ml) }
        }
        .task(id: toastToken) {
            guard toastToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { toast = nil }
        }
    }

    // MARK: Hero

    /// How many glasses the goal is (8 with no goal), at most 12 so they fit.
    private var glassCount: Int {
        guard water.hasGoal, water.quickAddMilliliters > 0 else { return 8 }
        return min(12, max(1, Int((water.goalMilliliters / water.quickAddMilliliters).rounded())))
    }

    /// What one glass holds on the row: your drink, or the goal's share when
    /// the goal needs more than 12.
    private var glassMilliliters: Double {
        guard water.hasGoal else { return max(1, water.quickAddMilliliters) }
        return max(1, water.goalMilliliters / Double(glassCount))
    }

    private var hero: some View {
        let total = water.todayMilliliters
        let glasses = total / glassMilliliters
        let n = glassCount
        // At the large text sizes the words go under the number.
        let large = type.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BruutNumber(value: water.todayText, unit: water.hasGoal ? nil : "\(water.unit.label) today",
                                size: m.small ? 34 : 40, unitSize: 15)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    if !large { heroUnit }
                    Spacer(minLength: 4)
                    if !large { rightWords }
                }
                if large {
                    heroUnit
                    rightWords
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(water.accessibilitySummary)
            .accessibilityValue(!water.hasGoal ? "No goal set" : water.reachedGoal ? "Goal reached" : "\(water.unit.spoken(water.remainingMilliliters)) to go")
            .accessibilityIdentifier("waterProgress")
            glassRow(glasses: glasses, count: n)
                .padding(.top, 10)
            // The goal is said once, beside the number; the glasses need no
            // words under them.
            if !water.hasGoal {
                Text("\(countLabel(water.todayEntries.count, "drink")) · no goal set")
                    .font(BruutFont.text(11, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(minHeight: 14)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            keys
                .padding(.top, m.small ? 10 : 12)
        }
        .animation(fade, value: water.todayMilliliters)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterTracker")
    }

    @ViewBuilder private var heroUnit: some View {
        if water.reachedGoal {
            let over = water.todayMilliliters - water.goalMilliliters
            HStack(spacing: 3) {
                BruutGlyphView(glyph: .check, size: 12, color: BruutColor.green)
                Text(water.unit.rounded(over) > 0 ? water.format(over) + " over" : "goal met")
            }
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.green)
            .monospacedDigit()
        } else if water.hasGoal {
            Text("/ \(water.goalText)")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.grey2)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    @ViewBuilder private var rightWords: some View {
        if !right.isEmpty {
            Text(right)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    /// "42 oz to go", "Goal 100 oz", or nothing with no goal.
    private var right: String {
        guard water.hasGoal else { return "" }
        return water.reachedGoal ? "Goal \(water.goalText)" : "\(water.remainingText) to go"
    }

    /// The glasses: each fills from the bottom, blue (green at the goal);
    /// the next empty one adds your glass.
    private func glassRow(glasses: Double, count: Int) -> some View {
        let next = min(count - 1, Int((glasses + 1e-6).rounded(.down)))
        let height: CGFloat = m.small ? 40 : 48
        return HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                let fill = max(0, min(1, glasses - Double(i)))
                let tappable = !water.reachedGoal && i == next && fill < 1
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                // Every glass is a key, so a filling one keeps its place in
                // the row; only the next one answers.
                WaterKey(add: { if tappable { add(water.quickAddMilliliters) } }, hold: nil) {
                    ZStack(alignment: .bottom) {
                        shape.fill(BruutColor.track)
                        GeometryReader { g in
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                Rectangle()
                                    .fill(water.reachedGoal ? BruutColor.green : BruutColor.blue)
                                    .frame(height: g.size.height * CGFloat(fill))
                            }
                        }
                        .clipShape(shape)
                        if tappable && fill == 0 {
                            PrgGlyphView(glyph: .plus, size: 12, color: BruutColor.grey2)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(height: height)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .disabled(!tappable)
                .accessibilityHidden(!tappable)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Add your drink, \(water.drinkText)")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { add(water.quickAddMilliliters) }
                .accessibilityIdentifier(tappable ? "waterNextGlass" : "waterGlass-\(i)")
            }
        }
    }

    /// One size on the keys row.
    private struct Key: Identifiable {
        let milliliters: Double
        let cell: WaterGrid.Cell?
        let mine: Bool
        var id: String { cell.map { "preset-\($0.index)" } ?? "mine" }
    }

    /// Your glass with the size under it and the size over it, then Other.
    private var keys: some View {
        let cells = WaterGrid.cells(unit: water.unit, drinkMilliliters: water.quickAddMilliliters)
        var picked: [Key] = []
        if let u = cells.firstIndex(where: \.usual) {
            let start = min(max(0, u - 1), max(0, cells.count - 3))
            picked = cells[start..<min(cells.count, start + 3)].map { Key(milliliters: $0.milliliters, cell: $0, mine: $0.usual) }
        } else if cells.count >= 3 {
            picked = [Key(milliliters: cells[0].milliliters, cell: cells[0], mine: false),
                      Key(milliliters: water.quickAddMilliliters, cell: nil, mine: true),
                      Key(milliliters: cells[2].milliliters, cell: cells[2], mine: false)]
        }
        return HStack(spacing: 8) {
            ForEach(picked) { key in sizeKey(key) }
            Button { showsOther = true } label: {
                Text("Other")
                    .font(BruutFont.text(15, .semibold, min(type, .accessibility1)))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Capsule().fill(BruutColor.raised))
                    .contentShape(.capsule)
            }
            .buttonStyle(WaterPress())
            .accessibilityLabel("A different amount")
            .accessibilityIdentifier("waterCustom")
        }
        .accessibilityIdentifier("waterGrid")
    }

    private func sizeKey(_ key: Key) -> some View {
        let label = "+" + water.unit.drinkLabel(key.milliliters)
        // Your glass has nothing to hold for: a slow press still adds it.
        let hold: (() -> Void)? = key.mine ? nil : { if let cell = key.cell { makeUsual(cell) } }
        return WaterKey(add: { add(key.milliliters) }, hold: hold) {
            Text(label)
                .font(BruutFont.text(15, .bold, min(type, .accessibility1)))
                .foregroundStyle(key.mine ? BruutColor.ink : BruutColor.blueText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(key.mine ? BruutColor.blue : BruutColor.waterChip))
                .contentShape(.capsule)
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Add \(water.unit.spoken(key.milliliters, style: .preset))\(key.mine ? ", your drink" : "")")
            .accessibilityHint(key.cell == nil || key.mine ? "Adds it once." : "Adds it once. Touch and hold to make it your drink.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { add(key.milliliters) }
            .modifier(WaterKeyHold(cell: key.mine ? nil : key.cell) { makeUsual($0) })
            .accessibilityIdentifier(key.cell.map { "waterPreset-\($0.index)" } ?? "waterYourGlass")
    }

    // MARK: Today's log

    /// "37 drinks · avg 12 oz · first 7:05 AM", over the full list.
    static func summaryLine(_ totals: WaterDaySummary.Totals, water: WaterStore) -> String {
        guard totals.count > 0 else { return "No drinks yet" }
        var parts = ["\(totals.count) drink\(totals.count == 1 ? "" : "s")", "avg " + water.format(totals.average)]
        if let first = totals.first {
            parts.append("first " + first.formatted(date: .omitted, time: .shortened))
        }
        return parts.joined(separator: " · ")
    }

    private var drinksCard: some View {
        let all = water.todayEntries.sorted { $0.date > $1.date }
        let shown = showsAll ? all : Array(all.prefix(5))
        var running: [Double] = []
        var left = water.todayMilliliters
        for e in shown {
            running.append(left)
            left -= e.milliliters
        }
        let runs = running
        return PrgCard(m: m, bottom: all.isEmpty ? nil : 4) {
            PrgCardLabel(label: "Today’s log", note: all.isEmpty ? "nothing yet" : "\(countLabel(all.count, "drink")) · tap to edit")
            if all.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing logged yet today.")
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                    Text("Each tap is saved straight away, with its time.")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("waterEmpty")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, e in
                        drinkRow(e, soFar: runs[i], last: i == shown.count - 1 && all.count <= 5)
                    }
                    if all.count > 5 {
                        Button { withAnimation(fade) { showsAll.toggle() } } label: {
                            HStack {
                                Text(showsAll ? "Newest 5" : "\(all.count - 5) earlier")
                                    .font(BruutFont.text(13, .medium, type))
                                    .foregroundStyle(BruutColor.grey2)
                                Spacer(minLength: 4)
                                Text(showsAll ? "Show fewer" : "All \(all.count)")
                                    .font(BruutFont.text(15, .medium, type))
                                    .foregroundStyle(BruutColor.text)
                                BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
                                    .rotationEffect(.degrees(showsAll ? -90 : 90))
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(PrgRowButtonStyle())
                        .accessibilityIdentifier("waterShowAll")
                    }
                }
                .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterDrinks")
    }

    /// "7:05 PM" over "58 oz so far", the amount at the right. Tap to edit;
    /// hold to delete.
    private func drinkRow(_ e: WaterEntry, soFar: Double, last: Bool) -> some View {
        Button { sheet = .edit(e) } label: {
            HStack(spacing: m.prgTextGap) {
                PrgGlyphView(glyph: .drop, size: 18, color: BruutColor.blue)
                    .frame(width: m.prgIcon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.date.formatted(date: .omitted, time: .shortened))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                    Text("\(water.format(soFar)) so far")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                }
                .padding(.vertical, m.small ? 7 : 9)
                Spacer(minLength: 4)
                BruutNumber(value: water.number(e.milliliters), unit: water.unit.label, size: m.small ? 16 : 17, unitSize: 11)
            }
            .frame(minHeight: m.prgRow2)
            .overlay(alignment: .bottom) {
                if !last {
                    BruutColor.hair.frame(height: 1)
                        .padding(.leading, m.prgIcon + m.prgTextGap)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .contextMenu {
            Button(role: .destructive) { remove(entry: e) } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(water.unit.spoken(e.milliliters)) at \(e.date.formatted(date: .omitted, time: .shortened))")
        .accessibilityHint("Opens it to edit")
        .accessibilityAction(named: "Delete") { remove(entry: e) }
    }

    // MARK: Settings

    private var healthLine: (title: String, value: String) {
        if water.healthStatus == .on { return ("Drinks are saved as Water", "Saving") }
        if water.healthStatus == .denied { return ("Apple Health doesn’t allow it", "Off") }
        return ("Drinks stay in Bruut", "Off")
    }

    private var settingsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            PrgCard(m: m, bottom: 2) {
                Button { showsSettings = true } label: {
                    PrgRow(glyph: .drop, title: "Daily goal", value: water.goalText, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("waterGoalRow")
                Button { showsDrink = true } label: {
                    PrgRow(glyph: .plus, title: "Your drink", value: water.drinkText, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("yourDrinkRow")
                Button { showsSettings = true } label: {
                    PrgRow(glyph: .ruler, title: "Units", value: water.unit.label, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("waterUnitsRow")
                Button { showsSettings = true } label: {
                    PrgRow(glyph: .heart, title: "Apple Health", sub: healthLine.title, value: healthLine.value, last: true, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("waterHealthRow")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("waterSettingsRow")
            HStack(spacing: 16) {
                Button { removeDrink() } label: {
                    Text(WaterGrid.takeOffLabel(water))
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .disabled(!water.canRemove)
                .accessibilityHint("Takes it off today’s newest drinks")
                .accessibilityIdentifier("waterRemoveDrink")
                Spacer(minLength: 4)
                Button { confirmsReset = true } label: {
                    Text("Reset today")
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .disabled(!water.canRemove)
                .accessibilityIdentifier("waterReset")
            }
            .buttonStyle(PrgRowButtonStyle())
            .font(BruutFont.text(13, .semibold, type))
            .foregroundStyle(water.canRemove ? BruutColor.grey1 : BruutColor.grey3)
            .padding(.horizontal, 4)
        }
    }

    // MARK: Actions

    /// Saves at once, every tap its own entry.
    private func add(_ ml: Double) {
        let added: WaterEntry? = moments.perform({ WaterGrid.add(ml, store: water) })
        guard let entry = added else { return }
        note("Added " + water.unit.drinkLabel(entry.milliliters))
    }

    /// Hold on a size: it becomes your drink everywhere.
    private func makeUsual(_ cell: WaterGrid.Cell) {
        if WaterGrid.hold(cell, store: water) {
            Feel.entered()
        } else {
            Feel.error()
        }
    }

    private func removeDrink() {
        let removed: Double = moments.perform({ WaterGrid.takeOff(water) })
        guard removed > 0 else { return }
        note("Removed " + water.format(removed))
    }

    private func note(_ message: String) {
        withAnimation(fade) { toast = message }
        toastToken += 1
    }

    private func undo() {
        _ = moments.perform { water.undo() }
        withAnimation(fade) { toast = nil }
    }

    private func remove(entry: WaterEntry) {
        let total = water.todayMilliliters
        let removed: Bool = moments.perform({ water.remove(entry.id) })
        if removed { note("Removed " + water.format(max(0, total - water.todayMilliliters))) }
    }

    private func resetToday() {
        let total = water.todayMilliliters
        let cleared: Bool = moments.perform({ water.resetToday() })
        if cleared { note("Removed " + water.format(total)) }
    }
}

/// A key that adds water when it is let go, or does `hold` once it has been
/// down for 0.45 s. One press does one of the two: a hold that has done its
/// work leaves nothing for the finger lifting to add.
private struct WaterKey<Face: View>: View {
    let add: () -> Void
    let hold: (() -> Void)?
    @ViewBuilder let face: Face
    /// What this press has already done; cleared as the next one lands.
    @State private var held = false
    @State private var added = false

    var body: some View {
        Button {
            guard !held else {
                held = false
                return
            }
            added = true
            add()
        } label: {
            face
        }
        .buttonStyle(WaterPress(down: {
            held = false
            added = false
        }, hold: {
            guard let hold, !added else { return }
            held = true
            hold()
        }))
    }
}

/// A press on water's keys: in a little and back on the press spring, with
/// no tick of its own, because what the key does plays its own haptic.
/// Under Reduce Motion it dims and stays still.
struct WaterPress: ButtonStyle {
    /// The finger landed.
    var down: () -> Void = {}
    /// It has been down for 0.45 s.
    var hold: () -> Void = {}

    func makeBody(configuration: Configuration) -> some View {
        WaterPressFace(label: configuration.label, pressed: configuration.isPressed, down: down, hold: hold)
    }
}

private struct WaterPressFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let down: () -> Void
    let hold: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            // Nothing moves under Reduce Motion, so the press dims instead.
            .opacity(pressed && reduceMotion ? 0.6 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
            .onChange(of: pressed) { _, now in
                if now { down() }
            }
            // Lifting the finger, or a scroll taking the touch, ends the
            // press and cancels this.
            .task(id: pressed) {
                guard pressed else { return }
                try? await Task.sleep(for: .seconds(0.45))
                guard !Task.isCancelled else { return }
                hold()
            }
    }
}

/// Hold on a size other than your glass to make it your glass; VoiceOver
/// gets the same as a named action.
private struct WaterKeyHold: ViewModifier {
    let cell: WaterGrid.Cell?
    let hold: (WaterGrid.Cell) -> Void

    // One shape whether or not there is an action, so the key under a held
    // finger is still the same key once it has become your glass.
    func body(content: Content) -> some View {
        content.accessibilityActions {
            if let cell { Button("Make it your drink") { hold(cell) } }
        }
    }
}
