import SwiftUI

/// Water (design/bruut-ahead/DESIGN.md, "Water"): the one page with its own
/// colour, a blue wash behind the top. The only white button is the add.
///
/// 1. The hero tile: the bottle on the left is the gauge (past the goal it
///    runs over and floods the tile), today against the goal beside it, the
///    maths in one sentence, and the last drink.
/// 2. Three one-off sizes near your drink and Other, then − (takes your
///    drink off the newest drinks) and the white "Add 12 oz". Touch and hold
///    the add to change your drink. "Added 12 oz · Undo" for 5 seconds.
/// 3. By hour: 24 blue bars to drag along.
/// 4. Today's drinks, a row per hour, newest first: a dot per drink, the
///    hour's total, × on a single drink, and a group opens into chips.
/// 5. The last seven days, then Water settings: goal, your drink, units.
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
    @State private var scrolled = false
    /// The hero tile's width, which the bottle and the words scale with.
    @State private var heroWidth: CGFloat = 0
    @State private var openHours: Set<Int> = []
    @State private var showsEarlier = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Hours of today's drinks before "Show earlier hours".
    private static let hoursShown = 4

    private var flooded: Bool { water.progress > 1.0005 }

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    heroTile
                    chips
                    actionRow
                    undoSlot
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("waterTracker")
                .padding(.bottom, Space.g4)

                hourBlock
                    .padding(.bottom, Space.g6)
                drinksBlock
                    .padding(.bottom, Space.g6)
                WaterWeekBoard(water: water)
                    .padding(.bottom, Space.g6)
                settingsBlock
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, 60)
            .padding(.bottom, Space.g8 * 2)
            .background(alignment: .top) {
                LinearGradient(stops: [.init(color: HealthLook.waterWash, location: 0),
                                       .init(color: HealthLook.waterWash.opacity(0.45), location: 0.45),
                                       .init(color: Sprint.bg, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 520)
                    .padding(.top, -60)
                    .accessibilityHidden(true)
            }
        }
        .scrollIndicators(.hidden)
        .trackScrolled($scrolled, threshold: 200)
        .overlay(alignment: .top) {
            PinnedBackHeader(title: "Water", onWash: true, scrolled: scrolled) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(water.todayText).wide(.row).foregroundStyle(Color.white)
                    Text("of \(water.goalText)").font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .aheadPage()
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

    /// The hero as the mockup draws it (water-steps.html, `heroW`): a 308 x
    /// 314 tile with the bottle's 5:12 box 128 wide on its floor at the
    /// left (inset 8), the words from x 150. Scaled to the tile as drawn,
    /// so the bottle keeps its share of the tile on every phone.
    private var heroTile: some View {
        let k = heroWidth > 0 ? heroWidth / 308 : 1
        let bottleWidth = 128 * k
        let bottle = CGRect(x: 8 * k, y: -1.08 * k, width: bottleWidth, height: bottleWidth / WaterBottleGeometry.aspect)
        return numbers
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.leading, 150 * k)
            .padding(.trailing, Space.g3)
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g5)
            .frame(minHeight: 314 * k, alignment: .top)
            .background {
                WaterSceneView(fill: water.progress, style: .hero,
                               disturbance: water.changeCount,
                               celebrate: moments.celebrations,
                               tiltEnabled: true,
                               bottle: bottle)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                heroWidth = width
            }
            .aheadTile()
    }

    private var numbers: some View {
        let ink: Color = flooded ? Color.white.opacity(0.82) : Sprint.muted
        return VStack(alignment: .leading, spacing: 0) {
            if water.reachedGoal {
                Text("Goal reached")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Sprint.done)
                    .padding(.bottom, 2)
            }
            Text(water.todayText)
                .wide(.number)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: water.todayMilliliters))
            Text("of \(water.goalText)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ink)
                .padding(.bottom, Space.g4)
            Text(sentence)
                .font(HealthLook.sentence)
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Space.g1)
            Text(aside)
                .font(.footnote.weight(.medium))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.g4)
            if let last = water.todayEntries.max(by: { $0.date < $1.date }) {
                Text("Last drink")
                    .font(HealthLook.caps)
                    .tracking(0.9)
                    .textCase(.uppercase)
                    .foregroundStyle(ink)
                Text("\(last.date.formatted(date: .omitted, time: .shortened)) · \(water.format(last.milliliters))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.top, 2)
            }
        }
        .animation(fade, value: water.todayMilliliters)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(water.accessibilitySummary)
        .accessibilityValue(water.reachedGoal ? "Goal reached" : "\(water.unit.spoken(water.remainingMilliliters)) to go")
        .accessibilityIdentifier("waterProgress")
    }

    /// "42 oz to go." or "62 oz over.", the number bold white.
    private var sentence: AttributedString {
        let over = water.todayMilliliters - water.goalMilliliters
        if water.reachedGoal {
            guard water.unit.rounded(over) > 0 else { return AttributedString("Right on the goal.") }
            return Self.bold(water.format(over), " over.")
        }
        return Self.bold(water.remainingText, " to go.")
    }

    /// "That's 3½ of your 12 oz drinks." under the goal; past it, where
    /// the extra goes.
    private var aside: String {
        if water.reachedGoal { return flooded ? "The extra fills the tile." : "Every drink from here is extra." }
        let drink = max(water.quickAddMilliliters, 1)
        let halves = Int((water.remainingMilliliters / drink * 2).rounded(.up))
        // "12 oz" never breaks across two lines.
        let label = water.drinkText.replacingOccurrences(of: " ", with: "\u{00A0}")
        if halves <= 2 { return "About one more of your \(label) drinks." }
        let whole = halves / 2
        let count = halves % 2 == 1 ? "\(whole)½" : "\(whole)"
        return "That's \(count) of your \(label) drinks."
    }

    static func bold(_ strong: String, _ rest: String) -> AttributedString {
        var a = AttributedString(strong)
        a.font = HealthLook.sentence.weight(.heavy)
        a.foregroundColor = Color.white
        return a + AttributedString(rest)
    }

    // MARK: Adding

    /// The three presets nearest your drink, smallest first: one-off
    /// sizes that never change your drink.
    private var nearby: [Double] {
        let all = water.presetMilliliters
        let at = water.drinkPresetIndex ?? (all.indices.min { abs(all[$0] - water.quickAddMilliliters) < abs(all[$1] - water.quickAddMilliliters) } ?? 1)
        let others = all.indices.filter { abs(all[$0] - water.quickAddMilliliters) >= 0.5 }
        let near = others.sorted { (abs($0 - at), $0) < (abs($1 - at), $1) }.prefix(3)
        return near.sorted().map { all[$0] }
    }

    private var chips: some View {
        HStack(spacing: Space.g2) {
            ForEach(Array(nearby.enumerated()), id: \.offset) { i, ml in
                Button { add(ml) } label: {
                    AheadChip(title: "+" + water.unit.number(ml, style: .preset), unit: water.unit.label)
                }
                .buttonStyle(.plain)
                .pressFeel()
                .accessibilityLabel("Add \(water.unit.spoken(ml, style: .preset)) once")
                .accessibilityIdentifier("waterPreset-\(i)")
            }
            Button { showsOther = true } label: {
                Text("Other")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Sprint.s2, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .pressFeel()
            .accessibilityLabel("A different amount")
            .accessibilityIdentifier("waterCustom")
        }
    }

    /// − beside the one white button. Touch and hold the add for your drink.
    private var actionRow: some View {
        HStack(spacing: Space.g3) {
            Button { removeDrink() } label: {
                VStack(spacing: 1) {
                    Image(systemName: "minus").font(.headline.weight(.bold))
                    Text(water.drinkText).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Color.white)
                .frame(width: 56, height: 56)
                .background(Sprint.s2, in: .circle)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .pressFeel()
            .disabled(!water.canRemove)
            .opacity(water.canRemove ? 1 : 0.4)
            .accessibilityLabel("Take off \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
            .accessibilityHint("Takes it off today's newest drinks")
            .accessibilityIdentifier("waterRemoveDrink")

            HStack(spacing: Space.g2) {
                Image(systemName: "drop.fill").font(.subheadline.weight(.bold))
                Text("Add \(water.drinkText)").font(.headline.weight(.semibold))
            }
            .foregroundStyle(Sprint.onPrimary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Sprint.primary, in: .capsule)
            .contentShape(.capsule)
            .onTapGesture { add(water.quickAddMilliliters) }
            .onLongPressGesture(minimumDuration: 0.45) {
                Feel.selection()
                showsDrink = true
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset))")
            .accessibilityHint("Touch and hold to change your drink")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { add(water.quickAddMilliliters) }
            .accessibilityAction(named: "Change your drink") { showsDrink = true }
            .accessibilityIdentifier("addWater")
        }
    }

    /// Keeps its height whether or not the toast shows, so nothing jumps.
    private var undoSlot: some View {
        HStack {
            if let toast, water.canUndoLast {
                UndoToast(message: toast) { undo() }
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40)
    }

    // MARK: By hour

    private var hourBlock: some View {
        let entries = water.todayEntries
        let hours = WaterDaySummary.hourly(entries, calendar: water.calendar)
        let now = water.calendar.component(.hour, from: Date())
        let total = water.format(water.todayMilliliters)
        let trailing = hour.map { h in "\(WaterHourStrip.label(h))M · \(water.format(hours[h]))" }
            ?? "\(total) · \(entries.count) drink\(entries.count == 1 ? "" : "s")"
        return VStack(alignment: .leading, spacing: Space.g3) {
            HealthCaps(title: "By hour", trailing: trailing)
            WaterHourStrip(hours: hours, current: now, selected: $hour, tint: Sprint.water)
                .frame(height: 96)
            Text(sinceLast)
                .font(HealthLook.sheetSentence)
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "An hour since your last drink." in plain words.
    private var sinceLast: String {
        guard let last = water.todayEntries.map(\.date).max() else { return "Nothing yet today. Your first drink starts the chart." }
        let minutes = max(0, Int(Date().timeIntervalSince(last) / 60))
        switch minutes {
        case ..<10: return "You just had a drink."
        case ..<50: return "\(minutes) minutes since your last drink."
        case ..<90: return "An hour since your last drink."
        default: return "\(Int((Double(minutes) / 60).rounded())) hours since your last drink."
        }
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

    /// Today's drinks by hour, newest hour first.
    private var hourGroups: [(hour: Int, entries: [WaterEntry])] {
        let cal = water.calendar
        let grouped = Dictionary(grouping: water.todayEntries) { cal.component(.hour, from: $0.date) }
        return grouped.keys.sorted(by: >).map { h in
            (hour: h, entries: (grouped[h] ?? []).sorted { $0.date > $1.date })
        }
    }

    private var drinksBlock: some View {
        let all = water.todayEntries
        let totals = WaterDaySummary.totals(all)
        let groups = hourGroups
        let shown = showsEarlier ? groups : Array(groups.prefix(Self.hoursShown))
        let earlier = groups.dropFirst(Self.hoursShown)
        var trailing = ""
        if totals.count > 0 {
            trailing = "avg " + water.format(totals.average)
            if let first = totals.first { trailing += " · first " + first.formatted(date: .omitted, time: .shortened) }
        }
        return VStack(alignment: .leading, spacing: 0) {
            HealthCaps(title: "Today's drinks", trailing: trailing.isEmpty ? nil : trailing)
                .padding(.bottom, Space.g2)
            if all.isEmpty {
                Text("Nothing logged today. Tap Add; each tap is saved straight away.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, Space.g3)
                    .accessibilityIdentifier("waterEmpty")
            } else {
                if all.count >= 20 {
                    Text("\(all.count) drinks in \(groups.count) hours.")
                        .font(HealthLook.sheetSentence)
                        .foregroundStyle(Color.white.opacity(0.86))
                        .padding(.bottom, Space.g2)
                }
                ForEach(shown, id: \.hour) { g in
                    hourRow(g.hour, g.entries)
                }
                if !showsEarlier, !earlier.isEmpty {
                    let count = earlier.reduce(0) { $0 + $1.entries.count }
                    Button { withAnimation(fade) { showsEarlier = true } } label: {
                        HStack {
                            Text("Show \(earlier.count) earlier hour\(earlier.count == 1 ? "" : "s")")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                            Spacer(minLength: Space.g2)
                            Text("\(count) drink\(count == 1 ? "" : "s")")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Sprint.muted)
                        }
                        .frame(minHeight: Space.minHit)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("waterShowAll")
                }
            }
        }
    }

    /// One hour, 52 tall: AM or PM over the hour, a dot per drink, the
    /// hour's total. A single drink has its time and ×; a group says how
    /// many and opens into chips, two to a row, each with its own ×.
    private func hourRow(_ h: Int, _ entries: [WaterEntry]) -> some View {
        let total = entries.reduce(0) { $0 + $1.milliliters }
        let single = entries.count == 1
        let open = openHours.contains(h)
        return VStack(spacing: 0) {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(h < 12 ? "AM" : "PM").font(.caption2.weight(.bold)).foregroundStyle(Sprint.muted)
                    Text("\(h % 12 == 0 ? 12 : h % 12)").wide(.name).foregroundStyle(Color.white)
                }
                .frame(width: 40, alignment: .leading)
                HStack(spacing: 4) {
                    ForEach(0..<min(entries.count, 10), id: \.self) { _ in
                        Circle().fill(Sprint.water).frame(width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(water.number(total)).wide(.row)
                        Text(water.unit.label).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Color.white)
                    Text(single ? entries[0].date.formatted(date: .omitted, time: .shortened) : "\(entries.count) drinks")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
                if single {
                    Button { remove(entry: entries[0]) } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                            .frame(width: 28, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete the \(water.unit.spoken(total)) at \(entries[0].date.formatted(date: .omitted, time: .shortened))")
                } else {
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Sprint.faint)
                        .frame(width: 28, height: 44)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
            .onTapGesture {
                if single {
                    sheet = .edit(entries[0])
                } else {
                    withAnimation(fade) {
                        if open { openHours.remove(h) } else { openHours.insert(h) }
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            if open, !single {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.g2), GridItem(.flexible(), spacing: Space.g2)],
                          spacing: Space.g2) {
                    ForEach(entries) { e in drinkChip(e) }
                }
                .padding(.bottom, Space.g3)
            }
        }
        .overlay(alignment: .bottom) { TileRule() }
    }

    private func drinkChip(_ e: WaterEntry) -> some View {
        HStack(spacing: Space.g2) {
            Text(e.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.muted)
            Spacer(minLength: 2)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(water.number(e.milliliters)).wide(.chip)
                Text(water.unit.label).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(Color.white)
            Button { remove(entry: e) } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .frame(width: 24, height: 36)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(water.unit.spoken(e.milliliters)) at \(e.date.formatted(date: .omitted, time: .shortened))")
        }
        .padding(.leading, Space.g3)
        .frame(minHeight: 36)
        .background(Sprint.s2, in: .capsule)
        .onTapGesture { sheet = .edit(e) }
    }

    // MARK: Settings

    private var settingsBlock: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HealthCaps(title: "Water settings")
            VStack(spacing: 0) {
                settingRow("Daily goal", water.goalText, id: "waterGoalRow") { showsSettings = true }
                settingRow("Your drink", water.drinkText, id: "yourDrinkRow") { showsDrink = true }
                settingRow("Units", water.unit.label, id: "waterUnitsRow", divider: false) { showsSettings = true }
            }
            .aheadTile(radius: 22)
            .accessibilityIdentifier("waterSettingsRow")
            Button { confirmsReset = true } label: {
                Text("Reset today")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minHeight: Space.minHit)
            }
            .buttonStyle(.plain)
            .disabled(!water.canRemove)
            .opacity(water.canRemove ? 1 : 0.4)
            .accessibilityIdentifier("waterReset")
        }
    }

    private func settingRow(_ title: String, _ value: String, id: String, divider: Bool = true,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.g2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                Spacer(minLength: Space.g2)
                Text(value).font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { if divider { TileRule().padding(.leading, 16) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: Actions

    /// Saves at once, every tap its own entry.
    private func add(_ ml: Double) {
        let added: WaterEntry? = moments.perform({ water.add(ml, unit: .milliliters) })
        guard let entry = added else { return }
        note("Added " + water.unit.drinkLabel(entry.milliliters))
    }

    private func removeDrink() {
        let removed: Double = moments.perform({ water.removeQuick() })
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
