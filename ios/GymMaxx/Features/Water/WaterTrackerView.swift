import SwiftUI

/// The water tracker, pushed from Home's water card and Health's water
/// tile, in the widget language (tag headers over hairlines, the number as
/// the hero, colour only for state) and short: everything that matters in
/// about a screen and a half, however many drinks the day has.
///
/// 1. The hero board: the bottle standing on the card's floor and today
///    against the goal beside it. The card is the bottle's container: past
///    the goal it runs over and floods the card from the bottom up, behind
///    the bottle and the numbers (a quarter full at 150%, half at 200%, to
///    the top from 300%), leaning and swishing as the phone tilts.
/// 2. The presets: + to add each, − under each to take the same off
///    today's newest drinks, Custom for any amount either way, and Undo
///    for the last change.
/// 3. Today by hour: 24 slim bars to scrub with a finger.
/// 4. Today's drinks: the newest few rows, runs of the same amount merged
///    ("12 oz × 6 · 2:10–2:40 PM"), and "Show all" for the full list, where
///    swipe-to-delete and Edit live.
/// 5. The last seven days against the goal, and the settings row.
/// The ••• menu holds Water settings and Reset today (with a confirmation;
/// Undo can put the day back).
struct WaterTrackerView: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @State private var showsSettings = false
    @State private var showsAll = false
    @State private var confirmsReset = false
    @State private var undoShown = false
    /// Goes up with each change, restarting Undo's 5 s.
    @State private var undoToken = 0
    @State private var lastAmount: Double = 0
    /// What Undo would take back: an add, or a removal.
    @State private var lastWasRemoval = false
    /// The hour being scrubbed in the strip.
    @State private var hour: Int?
    /// Where the bottle stands in the hero card, for the scene behind.
    @State private var bottleFrame: CGRect = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The bottle's height in the hero, and its leading inset.
    private static let bottleHeight: CGFloat = 236
    private static let bottleInset: CGFloat = Space.g2
    /// Rows of today's drinks before "Show all".
    private static let rowsShown = 5

    private var undoVisible: Bool { undoShown && water.canUndoLast }

    /// Past the goal the hero holds water.
    private var flooded: Bool { water.progress > 1.0005 }

    /// Secondary text in the hero: grey on the dry card, near-white on the
    /// water.
    private var ink: Color { flooded ? Color.white.opacity(0.82) : Sprint.muted }

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 10) {
                    heroCard
                    controls
                    undoSlot
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("waterTracker")

                hourCard
                todayCard
                weekCard
                settingsRow
            }
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .navigationTitle("Water")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showsSettings = true } label: {
                        Label("Water settings", systemImage: "gearshape")
                    }
                    Button(role: .destructive) { confirmsReset = true } label: {
                        Label("Reset today…", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(!water.canRemove)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Water options")
                .accessibilityIdentifier("waterSettings")
            }
        }
        .confirmationDialog("Reset today?", isPresented: $confirmsReset, titleVisibility: .visible) {
            Button("Reset today", role: .destructive) { resetToday() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clears the \(water.format(water.todayMilliliters)) logged today. Undo can put it back.")
        }
        .sheet(item: $sheet) { mode in
            WaterEntrySheet(mode: mode, onAdded: { entry in noteAdded(entry) },
                            onRemoved: { ml in noteRemoved(ml) })
        }
        .sheet(isPresented: $showsAll) { WaterDayListSheet() }
        .sheet(isPresented: $showsSettings) { WaterSettingsSheet() }
        .task(id: undoToken) {
            guard undoToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { undoShown = false }
        }
    }

    // MARK: Hero

    /// The tag header with the day on the right, then the bottle on the
    /// card's floor and the numbers beside it, over the scene that draws
    /// the bottle and, past the goal, floods the card.
    private var heroCard: some View {
        let bottleWidth = Self.bottleHeight * WaterBottleGeometry.aspect
        return VStack(spacing: 0) {
            BoardHeader {
                Text("Water")
                    .boardTag()
                    .foregroundStyle(.white)
            } trailing: {
                Text(Day.header(water.today))
                    .boardTag(14)
                    .foregroundStyle(ink)
            }
            HStack(alignment: .top, spacing: Space.g3) {
                // The bottle itself is drawn by the scene behind; this holds
                // its place and speaks for it.
                Color.clear
                    .frame(width: bottleWidth, height: Self.bottleHeight)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("waterHeroScene"))
                    } action: { rect in
                        bottleFrame = rect
                    }
                    .accessibilityElement()
                    .accessibilityLabel(water.accessibilitySummary)

                progress
                    .padding(.top, Space.g3)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(.leading, Self.bottleInset)
            .padding(.trailing, 14)
        }
        .background {
            // The real share, past 1 over the goal: the bottle runs over and
            // the card floods.
            WaterSceneView(fill: water.progress, style: .hero,
                           disturbance: water.changeCount,
                           celebrate: moments.celebrations,
                           tiltEnabled: true,
                           bottle: bottleFrame)
        }
        .coordinateSpace(.named("waterHeroScene"))
        .boardCard()
    }

    /// "64", "/ 100 OZ", "64% of daily goal", "36 oz remaining": each
    /// number once, beside the bottle. At the goal, GOAL REACHED in green
    /// with the closed ring sits over the number; the bottle stays the
    /// gauge, so there's no ring before it.
    private var progress: some View {
        VStack(alignment: .leading, spacing: 2) {
            if water.reachedGoal {
                HStack(alignment: .center, spacing: Space.g2) {
                    Text("Goal reached")
                        .font(.displaySection)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.done)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    MarkView(mark: .ring(progress: 1), size: .row)
                }
                .padding(.bottom, Space.g1)
            }
            Text(water.todayText)
                .font(.numeral(64, .black))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .contentTransition(.numericText(value: water.todayMilliliters))
            Text("/ " + water.goalText)
                .font(.numeral(20))
                .textCase(.uppercase)
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(water.percentText) of daily goal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: water.progress))
                .padding(.top, Space.g3)
            Text(statusText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(water.reachedGoal ? Sprint.positive : ink)
                .monospacedDigit()
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .animation(fade, value: water.todayMilliliters)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(water.accessibilitySummary)
        .accessibilityValue(water.reachedGoal ? "Goal reached" : "\(water.unit.spoken(water.remainingMilliliters)) remaining")
        .accessibilityIdentifier("waterProgress")
    }

    /// What is left, or past the goal how far over ("10 oz over"); GOAL
    /// REACHED itself is the line over the number.
    private var statusText: String {
        guard water.reachedGoal else { return "\(water.remainingText) remaining" }
        let over = water.todayMilliliters - water.goalMilliliters
        guard water.unit.rounded(over) > 0 else { return "Right on the goal" }
        return "\(water.format(over)) over"
    }

    // MARK: Presets

    /// Each preset as + to add it and − under it to take it off, the usual
    /// glass in coral, and Custom for any amount either way.
    private var controls: some View {
        HStack(spacing: Space.tile) {
            ForEach(Array(water.presetMilliliters.enumerated()), id: \.offset) { index, ml in
                VStack(spacing: Space.tile) {
                    presetButton(index, ml)
                    removeButton(index, ml)
                }
            }
            VStack(spacing: Space.tile) {
                Button { sheet = .add } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .heavy))
                        Text("Custom")
                            .font(.caption2.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(WaterPresetPress())
                .accessibilityLabel("Custom amount")
                .accessibilityIdentifier("waterCustom")

                Button { sheet = .remove } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(maxWidth: .infinity, minHeight: Space.minHit)
                        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .sprintStroke(radius: Radius.control)
                        .contentShape(.rect)
                }
                .buttonStyle(WaterPresetPress())
                .disabled(!water.canRemove)
                .opacity(water.canRemove ? 1 : 0.4)
                .accessibilityLabel("Remove a custom amount")
                .accessibilityIdentifier("waterRemoveCustom")
            }
        }
    }

    private func presetButton(_ index: Int, _ ml: Double) -> some View {
        let primary = abs(ml - water.quickAddMilliliters) < 0.5
        return Button { add(ml) } label: {
            VStack(spacing: 0) {
                Text("+" + water.unit.number(ml, style: .preset))
                    .font(.numeral(20))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(water.unit.label)
                    .font(.caption2.weight(.bold))
                    .textCase(.uppercase)
            }
            .foregroundStyle(primary ? Sprint.onAccent : Color.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(primary ? Sprint.coral : Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(WaterPresetPress())
        .accessibilityLabel("Add \(water.unit.spoken(ml, style: .preset))")
        .accessibilityIdentifier("waterPreset-\(index)")
    }

    /// − under a preset: the same amount off today, newest drinks first.
    private func removeButton(_ index: Int, _ ml: Double) -> some View {
        Button { remove(ml) } label: {
            Text("−" + water.unit.number(ml, style: .preset))
                .font(.numeral(17))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: Space.minHit)
                .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .sprintStroke(radius: Radius.control)
                .contentShape(.rect)
        }
        .buttonStyle(WaterPresetPress())
        .disabled(!water.canRemove)
        .opacity(water.canRemove ? 1 : 0.4)
        .accessibilityLabel("Remove \(water.unit.spoken(ml, style: .preset))")
        .accessibilityHint("Takes it off today's newest drinks")
        .accessibilityIdentifier("waterRemove-\(index)")
    }

    /// Keeps its height whether or not Undo shows, so nothing jumps.
    private var undoSlot: some View {
        HStack(spacing: Space.g3) {
            if undoVisible {
                Text((lastWasRemoval ? "Removed " : "Added ") + water.format(lastAmount))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
                WaterUndoButton(spoken: lastWasRemoval
                                ? "Undo removing \(water.unit.spoken(lastAmount))"
                                : "Undo \(water.unit.spoken(lastAmount))") { undo() }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 32)
        .transition(.opacity)
    }

    // MARK: Today by hour

    private var hourCard: some View {
        let hours = WaterDaySummary.hourly(water.todayEntries, calendar: water.calendar)
        let now = water.calendar.component(.hour, from: Date())
        return VStack(spacing: 0) {
            BoardHeader {
                Text("By hour")
                    .boardTag()
                    .foregroundStyle(.white)
            } trailing: {
                Text(hourReadout(hours))
                    .font(.numeral(15))
                    .textCase(.uppercase)
                    .foregroundStyle(hour == nil ? Sprint.muted : Color.white)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            WaterHourStrip(hours: hours, current: now, selected: $hour)
                .frame(height: 72)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
        }
        .boardCard()
    }

    /// The scrubbed hour, or the day's busiest hour.
    private func hourReadout(_ hours: [Double]) -> String {
        if let h = hour, hours.indices.contains(h) {
            return WaterHourStrip.label(h) + "M · " + water.format(hours[h])
        }
        guard let peak = hours.indices.max(by: { hours[$0] < hours[$1] }), hours[peak] > 0 else {
            return "Nothing yet"
        }
        return "Peak " + WaterHourStrip.label(peak) + "M · " + water.format(hours[peak])
    }

    // MARK: Today's drinks

    /// "37 drinks · avg 12 oz · first 7:05 AM".
    static func summaryLine(_ totals: WaterDaySummary.Totals, water: WaterStore) -> String {
        guard totals.count > 0 else { return "No drinks yet" }
        var parts = ["\(totals.count) drink\(totals.count == 1 ? "" : "s")", "avg " + water.format(totals.average)]
        if let first = totals.first {
            parts.append("first " + first.formatted(date: .omitted, time: .shortened))
        }
        return parts.joined(separator: " · ")
    }

    private var todayCard: some View {
        let all = water.todayEntries
        let runs = WaterDaySummary.runs(all)
        let shown = Array(runs.prefix(Self.rowsShown))
        let hidden = shown.count < runs.count || shown.contains { $0.count > 1 }
        return VStack(spacing: 0) {
            BoardHeader {
                Text("Today")
                    .boardTag()
                    .foregroundStyle(.white)
            } trailing: {
                Text(Self.summaryLine(WaterDaySummary.totals(all), water: water))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            if all.isEmpty {
                Text("Nothing logged today. Tap an amount above; each tap is saved straight away.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .accessibilityIdentifier("waterEmpty")
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, run in
                    runRow(run, index: index)
                    if index < shown.count - 1 || hidden { BoardRule().padding(.leading, 14) }
                }
                if hidden {
                    Button { showsAll = true } label: {
                        HStack {
                            Text("Show all (\(all.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer(minLength: Space.g2)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(Sprint.faint)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: Space.minHit)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("waterShowAll")
                }
            }
        }
        .boardCard()
    }

    /// One row: a drink, or a run of the same amount in a row. Tap edits
    /// the newest drink in it; the menu and VoiceOver can delete it.
    private func runRow(_ run: WaterDaySummary.Run, index: Int) -> some View {
        let time: String = {
            let last = run.latest.date.formatted(date: .omitted, time: .shortened)
            guard run.count > 1 else { return last }
            let first = run.first.date.formatted(.dateTime.hour().minute())
            return "\(first)–\(last)"
        }()
        let amount = water.format(run.milliliters).uppercased() + (run.count > 1 ? " × \(run.count)" : "")
        let spoken = run.count > 1
            ? "\(run.count) drinks of \(water.unit.spoken(run.milliliters)), \(time)"
            : "\(time), \(water.unit.spoken(run.milliliters))"
        return Button { sheet = .edit(run.latest) } label: {
            HStack(spacing: Space.g3) {
                Text(time)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Space.g2)
                Text(amount)
                    .font(.numeral(20))
                    .foregroundStyle(.white)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .contextMenu {
            Button { sheet = .edit(run.latest) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { remove(entry: run.latest) } label: {
                Label(run.count > 1 ? "Delete the last one" : "Delete", systemImage: "trash")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Edits the newest drink")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Delete") { remove(entry: run.latest) }
        .accessibilityIdentifier("waterEntry-\(index)")
    }

    // MARK: Last 7 days

    /// A bar a day against the goal, today brightest. A day at or past the
    /// goal is a full bar with a green tick under it.
    private var weekCard: some View {
        let days = water.days(7)
        let goal = max(water.goalMilliliters, 1)
        let met = days.filter { $0.milliliters >= goal }.count
        let barHeight: CGFloat = 52
        return VStack(spacing: 0) {
            BoardHeader {
                Text("Last 7 days")
                    .boardTag()
                    .foregroundStyle(.white)
            } trailing: {
                Text("\(met) of 7 at goal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(met > 0 ? Sprint.positive : Sprint.muted)
            }
            HStack(alignment: .bottom, spacing: Space.g2) {
                ForEach(days) { day in
                    let isToday = water.isToday(day.day)
                    let fraction = min(1, day.milliliters / goal)
                    VStack(spacing: Space.g1) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Sprint.track)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(isToday ? Sprint.info : Sprint.info.opacity(0.5))
                                .frame(height: fraction > 0 ? max(4, barHeight * fraction) : 0)
                        }
                        .frame(width: 16, height: barHeight)
                        Text(day.day, format: .dateTime.weekday(.narrow))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isToday ? Color.white : Sprint.muted)
                        Circle()
                            .fill(day.milliliters >= goal ? Sprint.positive : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Last 7 days")
            .accessibilityValue(days.map { day in
                "\(day.day.formatted(.dateTime.weekday(.wide))) \(water.unit.spoken(day.milliliters))"
            }.joined(separator: ", "))
            .accessibilityIdentifier("waterWeek")
        }
        .boardCard()
    }

    /// Settings, as a row at the foot of the page too.
    private var settingsRow: some View {
        Button { showsSettings = true } label: {
            HStack {
                Text("Water settings")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: Space.g2)
                Text(water.goalText + " · " + water.quickAddText)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: Space.minHit)
            .contentShape(.rect)
        }
        .pressFeel()
        .boardCard()
        .accessibilityIdentifier("waterSettingsRow")
    }

    // MARK: Actions

    /// Saves at once, every tap its own entry: nothing waits on the bottle.
    private func add(_ ml: Double) {
        let added: WaterEntry? = moments.perform({ water.add(ml, unit: .milliliters) })
        guard let entry = added else { return }
        noteAdded(entry)
    }

    /// Takes `ml` off today's newest drinks, never below zero.
    private func remove(_ ml: Double) {
        let removed: Double = moments.perform({ water.removeAmount(ml, unit: .milliliters) })
        guard removed > 0 else { return }
        noteRemoved(removed)
    }

    private func noteAdded(_ entry: WaterEntry) {
        lastAmount = entry.milliliters
        lastWasRemoval = false
        withAnimation(fade) { undoShown = true }
        undoToken += 1
    }

    private func noteRemoved(_ ml: Double) {
        lastAmount = ml
        lastWasRemoval = true
        withAnimation(fade) { undoShown = true }
        undoToken += 1
    }

    private func undo() {
        _ = moments.perform { water.undo() }
        withAnimation(fade) { undoShown = false }
    }

    private func remove(entry: WaterEntry) {
        let total = water.todayMilliliters
        let removed: Bool = moments.perform({ water.remove(entry.id) })
        if removed { noteRemoved(max(0, total - water.todayMilliliters)) }
    }

    private func resetToday() {
        let total = water.todayMilliliters
        let cleared: Bool = moments.perform({ water.resetToday() })
        if cleared { noteRemoved(total) }
    }
}

/// A preset key going down a touch under the finger.
private struct WaterPresetPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(Motion.animation(Motion.snap, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
