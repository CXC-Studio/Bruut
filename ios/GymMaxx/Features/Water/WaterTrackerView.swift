import SwiftUI

/// Water, B, the drink-size grid (design/bruut-ahead/DESIGN.md, "Water: B,
/// the drink-size grid"): flat black like the other Health pages, blue in
/// the water itself. The hero is today in ounces with the small bottle at
/// the right and what's left in one sentence; the 24 hours in the gauge's
/// place (drag along them); drinks, how many of your drink to go and the
/// last drink; then every size in one tap: tap adds it once, hold makes it
/// your drink (the one setting Home, the widgets, the Lock Screen and the
/// App Intents use). "Take off 12 oz" and "Other amount" under the grid,
/// today's drinks as chips (tap to edit, × to delete), then the last seven
/// days and Water settings. "Added 12 oz · Undo" for 5 seconds.
struct WaterTrackerView: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @State private var showsSettings = false
    @State private var showsDrink = Motion.uiTesting && UserDefaults.standard.string(forKey: "screen") == "drink"
    @State private var showsOther = false
    @State private var confirmsReset = false
    @State private var toast: String?
    /// Goes up with each change, restarting the toast's 5 s.
    @State private var toastToken = 0
    @State private var hour: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Water", date: Day.header(HomeDemo.now))
                // Health round 06's pattern: the title block, then one card.
                HealthTitleBlock(eyebrow: "Today", title: "Water",
                                 facts: water.hasGoal ? "Goal \(water.goalText) · \(water.unit.drinkLabel(water.quickAddMilliliters)) a tap" : "No goal set")
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    hourStrip
                        .padding(.top, 14)
                    StatsRow(stats: stats)
                        .padding(.top, 12)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .homeOpenSurface()
                .padding(.top, 16)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("waterTracker")
                grid
                    .padding(.top, 20)
                drinksTile
                    .padding(.top, 10)
                WaterWeekBoard(water: water)
                    .padding(.top, Space.g6)
                settingsBlock
                    .padding(.top, Space.g6)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .overlay(alignment: .bottom) {
            if let toast, water.canUndoLast {
                UndoToast(message: toast) { undo() }
                    .padding(.bottom, 96)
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

    /// "58oz" with the small bottle at the right, then "42 oz to go."
    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HomeNumberLine(number: water.todayText, unit: water.unit.label, size: 34)
                    .progressLine()
                sentence
                    .font(HomeType.font(15, .semibold, type))
                    .foregroundStyle(Color.white)
                    .progressLine()
            }
            Spacer(minLength: 0)
            WaterBottleView(fill: water.progress, style: .compact, disturbance: water.changeCount,
                            celebrate: moments.celebrations, tiltEnabled: false)
                .frame(width: 34, height: 34 / WaterBottleGeometry.aspect)
                .accessibilityHidden(true)
        }
        .animation(fade, value: water.todayMilliliters)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(water.accessibilitySummary)
        .accessibilityValue(!water.hasGoal ? "No goal set" : water.reachedGoal ? "Goal reached" : "\(water.unit.spoken(water.remainingMilliliters)) to go")
        .accessibilityIdentifier("waterProgress")
    }

    /// "42 oz to go.", "Goal reached." in green, "14 oz over."
    private var sentence: Text {
        guard water.hasGoal else { return Text("Logged today.") }
        let over = water.todayMilliliters - water.goalMilliliters
        if water.reachedGoal {
            guard water.unit.rounded(over) > 0 else { return Text("Goal reached.").foregroundStyle(BruutColor.green) }
            return Text("\(water.format(over)) over.")
        }
        return Text("\(water.remainingText) to go.")
    }

    /// The day's 24 hours, blue on blue 9%, the hour now dashed; drag along.
    private var hourStrip: some View {
        let hours = WaterDaySummary.hourly(water.todayEntries, calendar: water.calendar)
        let now = water.calendar.component(.hour, from: Date())
        return WaterHourStrip(hours: hours, current: now, selected: $hour, tint: Sprint.water)
            .frame(height: 64)
            .accessibilityIdentifier("waterHours")
    }

    /// "6 drinks · 3½ cans to go · 3:52 last drink".
    private var stats: [AheadStat] {
        let entries = water.todayEntries
        var out = [AheadStat(value: "\(entries.count)", word: entries.count == 1 ? "drink" : "drinks")]
        if let h = hour {
            let ml = WaterDaySummary.hourly(entries, calendar: water.calendar)[h]
            out = [AheadStat(value: water.number(ml), word: "\(water.unit.label) at \(WaterHourStrip.label(h))M")]
        }
        if let left = WaterGrid.toGo(remaining: water.remainingMilliliters, drink: water.quickAddMilliliters,
                                     name: water.drinkPresetIndex.map { water.unit.presetNames[$0] }) {
            out.append(AheadStat(value: left.count, word: left.words))
        }
        if let last = entries.max(by: { $0.date < $1.date }) {
            out.append(AheadStat(value: last.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()),
                                 word: "last drink"))
        }
        return out
    }

    // MARK: Tap to add

    /// Every size of your unit in a 3 × 2 grid: tap adds it once, hold makes
    /// it your drink. Then "Take off 12 oz" and "Other amount".
    private var grid: some View {
        let cells = WaterGrid.cells(unit: water.unit, drinkMilliliters: water.quickAddMilliliters)
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Tap to add", trailing: Text("Hold one to make it your usual"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(cells) { cell in sizeCell(cell) }
            }
            .padding(.top, 12)
            HStack(spacing: 8) {
                Button { removeDrink() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "minus").font(HealthLook.pill)
                        Text(WaterGrid.takeOffLabel(water)).font(HealthLook.pill)
                    }
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Sprint.s2, in: .capsule)
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .pressFeel()
                .disabled(!water.canRemove)
                .opacity(water.canRemove ? 1 : 0.4)
                .accessibilityHint("Takes it off today's newest drinks")
                .accessibilityIdentifier("waterRemoveDrink")
                Button { showsOther = true } label: {
                    Text("Other amount")
                        .font(HealthLook.pill)
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Sprint.s2, in: .capsule)
                        .overlay { Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .pressFeel()
                .accessibilityLabel("A different amount")
                .accessibilityIdentifier("waterCustom")
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 16)
        .aheadTile()
        .accessibilityIdentifier("waterGrid")
    }

    private func sizeCell(_ cell: WaterGrid.Cell) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 6) {
            DrinkPicture(index: cell.index)
                .frame(height: 28)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("+" + water.unit.number(cell.milliliters, style: .preset)).wide(.cell)
                Text(water.unit.label).font(HealthLook.change).foregroundStyle(Sprint.faint)
            }
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Text(cell.name)
                .font(HealthLook.change)
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(Sprint.s2, in: shape)
        .overlay {
            if cell.usual {
                shape.strokeBorder(Sprint.primary, lineWidth: 2)
            } else {
                shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
            }
        }
        .overlay(alignment: .topTrailing) {
            if cell.usual {
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(Sprint.onPrimary)
                    .frame(width: 20, height: 20)
                    .background(Sprint.primary, in: .circle)
                    .background(Circle().fill(Sprint.s1).padding(-3))
                    .offset(x: 5, y: -6)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(shape)
        .onTapGesture { add(cell.milliliters) }
        .onLongPressGesture(minimumDuration: 0.45) { makeUsual(cell) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cell.name), \(water.unit.spoken(cell.milliliters, style: .preset))\(cell.usual ? ", your drink" : "")")
        .accessibilityHint("Adds it once. Touch and hold to make it your drink.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { add(cell.milliliters) }
        .accessibilityAction(named: "Make it your drink") { makeUsual(cell) }
        .accessibilityIdentifier("waterPreset-\(cell.index)")
    }

    // MARK: Today's drinks

    /// "37 drinks · avg 12 oz · first 7:05 AM", over the full list.
    static func summaryLine(_ totals: WaterDaySummary.Totals, water: WaterStore) -> String {
        guard totals.count > 0 else { return "No drinks yet" }
        var parts = ["\(totals.count) drink\(totals.count == 1 ? "" : "s")", "avg " + water.format(totals.average)]
        if let first = totals.first {
            parts.append("first " + first.formatted(date: .omitted, time: .shortened))
        }
        return parts.joined(separator: " · ")
    }

    private var drinksTile: some View {
        let all = water.todayEntries.sorted { $0.date > $1.date }
        let totals = WaterDaySummary.totals(water.todayEntries)
        var trailing = ""
        if totals.count > 0 {
            trailing = "avg " + water.format(totals.average)
            if let first = totals.first { trailing += " · first " + first.formatted(date: .omitted, time: .shortened) }
        }
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Today's drinks", trailing: trailing.isEmpty ? nil : Text(trailing))
            if all.isEmpty {
                Text("Nothing logged today. Tap a size; each tap is saved straight away.")
                    .font(HealthLook.rowSub)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                    .accessibilityIdentifier("waterEmpty")
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(all) { e in drinkChip(e) }
                }
                .padding(.top, 10)
                .padding(.bottom, 14)
            }
        }
        .padding(.horizontal, 16)
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterDrinks")
    }

    /// "3:52 12 ×": the time grey, the amount, × to delete; tap to edit.
    private func drinkChip(_ e: WaterEntry) -> some View {
        HStack(spacing: 6) {
            Text(e.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                .font(HealthLook.rowNote)
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 2)
            Text(water.number(e.milliliters)).wide(.small).foregroundStyle(Color.white).lineLimit(1).fixedSize()
            Button { remove(entry: e) } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: .circle)
                    .frame(width: 30, height: 34)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(water.unit.spoken(e.milliliters)) at \(e.date.formatted(date: .omitted, time: .shortened))")
        }
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .frame(minHeight: 34)
        .background(Sprint.s2, in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { sheet = .edit(e) }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens it to edit")
    }

    // MARK: Settings

    private var settingsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                HealthTileHead(title: "Water settings").padding(.bottom, 4)
                settingRow("Daily goal", water.goalText, icon: "flag.fill", id: "waterGoalRow") { showsSettings = true }
                settingRow("Your drink", water.drinkText, icon: "drop.fill", id: "yourDrinkRow") { showsDrink = true }
                settingRow("Units", water.unit.label, icon: "ruler.fill", id: "waterUnitsRow", divider: false) { showsSettings = true }
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 4)
            .aheadTile()
            .accessibilityIdentifier("waterSettingsRow")
            Button { confirmsReset = true } label: {
                Text("Reset today")
                    .font(HealthLook.rowQuiet)
                    .foregroundStyle(Sprint.faint)
                    .frame(minHeight: Space.minHit)
            }
            .buttonStyle(.plain)
            .disabled(!water.canRemove)
            .opacity(water.canRemove ? 1 : 0.4)
            .accessibilityIdentifier("waterReset")
        }
    }

    private func settingRow(_ title: String, _ value: String, icon: String, id: String, divider: Bool = true,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HealthRow(icon: icon, title: title) {
                Text(value).font(HealthLook.pill.weight(.medium)).foregroundStyle(Sprint.faint).lineLimit(1)
            }
            .overlay(alignment: .bottom) { if divider { TileRule() } }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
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
