import SwiftUI

/// The water tracker, pushed from Home's water card and Health's water
/// tile. The bottle is the hero, with today against the goal and the
/// presets under it, so logging needs no scroll; today's drinks (tap to
/// edit, swipe to delete) and the last seven days sit below.
///
/// The bottle's height follows the space the screen has: about 280 pt on
/// a 375 x 667 phone and its 360 pt cap on a 393 x 852 one, leaving the
/// numbers, presets and Undo on screen and the list's heading peeking in.
struct WaterTrackerView: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @State private var showsSettings = false
    @State private var undoShown = false
    /// Goes up with each add, restarting Undo's 5 s.
    @State private var undoToken = 0
    @State private var lastAdded: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Everything on the first screen that isn't the bottle: the numbers,
    /// presets, Undo, spacing and the first section's insets.
    private static let reserved: CGFloat = 250

    /// The bottle's height for the height the screen gives the list.
    static func bottleHeight(for available: CGFloat) -> CGFloat {
        min(360, max(200, available - reserved))
    }

    private var undoVisible: Bool { undoShown && water.canUndo }

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return reduceMotion ? .easeOut(duration: 0.2) : Motion.brisk
    }

    var body: some View {
        GeometryReader { geo in
            List {
                Section {
                    hero(bottle: Self.bottleHeight(for: geo.size.height))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                Section {
                    entries
                } header: {
                    Caps(text: "Today")
                }

                Section {
                    week
                        .listRowBackground(Sprint.s1)
                } header: {
                    Caps(text: "Last 7 days")
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, Space.gutter, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
        .background(Sprint.bg)
        .navigationTitle("Water")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Water").font(.headline)
                    Text(Day.header(water.today))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Water settings")
                .accessibilityIdentifier("waterSettings")
            }
        }
        .sheet(item: $sheet) { mode in
            WaterEntrySheet(mode: mode) { entry in noteAdded(entry) }
        }
        .sheet(isPresented: $showsSettings) { WaterSettingsSheet() }
        .task(id: undoToken) {
            guard undoToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { undoShown = false }
        }
    }

    // MARK: Hero

    private func hero(bottle height: CGFloat) -> some View {
        VStack(spacing: Space.g3) {
            // The real share, past 1 over the goal: the bottle runs over.
            WaterBottleView(fill: water.progress, style: .hero,
                            disturbance: water.changeCount,
                            celebrate: moments.celebrations,
                            tiltEnabled: true)
                .bottleAccessibilityLabel(water.accessibilitySummary)
                .frame(height: height)
                .frame(maxWidth: .infinity)

            progress

            presets
                .padding(.top, Space.g1)

            undoSlot
        }
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterTracker")
    }

    /// "64 / 100 OZ", "64% of daily goal", "36 oz remaining": each number once.
    private var progress: some View {
        VStack(spacing: 2) {
            Text(water.progressText.uppercased())
                .font(.displayXL)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: water.todayMilliliters))
            Text("\(water.percentText) of daily goal")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText(value: water.progress))
            Text(statusText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(water.reachedGoal ? Sprint.positive : Sprint.muted)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .animation(fade, value: water.todayMilliliters)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(water.accessibilitySummary)
        .accessibilityValue(water.reachedGoal ? "Goal reached" : "\(water.unit.spoken(water.remainingMilliliters)) remaining")
        .accessibilityIdentifier("waterProgress")
    }

    /// "Goal reached", "Goal reached · 10 oz over" past it, or what is left.
    private var statusText: String {
        guard water.reachedGoal else { return "\(water.remainingText) remaining" }
        let over = water.todayMilliliters - water.goalMilliliters
        guard water.unit.rounded(over) > 0 else { return "Goal reached" }
        return "Goal reached · \(water.format(over)) over"
    }

    /// The four presets in the current unit and Custom. The preferred quick
    /// add is the coral one.
    private var presets: some View {
        HStack(spacing: Space.tile) {
            ForEach(Array(water.presetMilliliters.enumerated()), id: \.offset) { index, ml in
                presetButton(index, ml)
            }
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
        }
    }

    private func presetButton(_ index: Int, _ ml: Double) -> some View {
        let primary = abs(ml - water.quickAddMilliliters) < 0.5
        return Button { add(ml) } label: {
            VStack(spacing: 0) {
                Text("+" + water.unit.number(ml, style: .preset))
                    .font(.display(20, .heavy))
                    .monospacedDigit()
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

    /// Keeps its height whether or not Undo shows, so nothing jumps.
    private var undoSlot: some View {
        HStack(spacing: Space.g3) {
            if undoVisible {
                Text("Added \(water.format(lastAdded))")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .monospacedDigit()
                WaterUndoButton(spoken: "Undo \(water.unit.spoken(lastAdded))") { undo() }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 32)
        .transition(.opacity)
    }

    // MARK: Today's drinks

    @ViewBuilder
    private var entries: some View {
        let today = Array(water.todayEntries.reversed())
        if today.isEmpty {
            EmptyState(systemImage: "drop",
                       title: "Nothing logged today",
                       message: "Tap an amount above. Each tap is saved straight away.")
                .listRowBackground(Sprint.s1)
                .accessibilityIdentifier("waterEmpty")
        } else {
            ForEach(Array(today.enumerated()), id: \.element.id) { index, entry in
                Button { sheet = .edit(entry) } label: {
                    HStack(spacing: Space.g3) {
                        Text(entry.date, format: .dateTime.hour().minute())
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Spacer(minLength: Space.g2)
                        Text(water.format(entry.milliliters).uppercased())
                            .font(.display(20, .heavy))
                            .monospacedDigit()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(Sprint.s1)
                .listRowSeparatorTint(Sprint.line)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { remove(entry) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(entry.date.formatted(date: .omitted, time: .shortened)), \(water.unit.spoken(entry.milliliters))")
                .accessibilityHint("Edits this drink")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(named: "Delete") { remove(entry) }
                .accessibilityIdentifier("waterEntry-\(index)")
            }
        }
    }

    // MARK: Last 7 days

    /// A bar a day against the goal, today brightest. A day at or past the
    /// goal is a full bar.
    private var week: some View {
        let days = water.days(7)
        let goal = max(water.goalMilliliters, 1)
        let barHeight: CGFloat = 44
        return HStack(alignment: .bottom, spacing: Space.g2) {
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
                    .frame(width: 14, height: barHeight)
                    Text(day.day, format: .dateTime.weekday(.narrow))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isToday ? Color.white : Sprint.muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, Space.g2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(days.map { day in
            "\(day.day.formatted(.dateTime.weekday(.wide))) \(water.unit.spoken(day.milliliters))"
        }.joined(separator: ", "))
        .accessibilityIdentifier("waterWeek")
    }

    // MARK: Actions

    /// Saves at once, every tap its own entry: nothing waits on the bottle.
    private func add(_ ml: Double) {
        let added: WaterEntry? = moments.perform({ water.add(ml, unit: .milliliters) })
        guard let entry = added else { return }
        noteAdded(entry)
    }

    private func noteAdded(_ entry: WaterEntry) {
        lastAdded = entry.milliliters
        withAnimation(fade) { undoShown = true }
        undoToken += 1
    }

    private func undo() {
        _ = moments.perform { water.undoLastAdd() }
        withAnimation(fade) { undoShown = false }
    }

    private func remove(_ entry: WaterEntry) {
        _ = moments.perform { water.remove(entry.id) }
    }
}

/// A preset key going down a touch under the finger.
private struct WaterPresetPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(Motion.brisk, value: configuration.isPressed)
    }
}
