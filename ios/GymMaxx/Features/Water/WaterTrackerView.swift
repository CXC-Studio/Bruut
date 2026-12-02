import SwiftUI

/// The water tracker, pushed from Home's water card and Health's water
/// tile. The hero is one card: the bottle standing on the card's floor at
/// the leading edge and today against the goal beside it. The card is the
/// bottle's container: past the goal the bottle runs over and the water
/// floods the card from the bottom up, behind the bottle and the numbers
/// (a quarter full at 150%, half at 200%, to the top from 300%), leaning
/// and swishing as the phone tilts. The presets sit under the card, so
/// logging needs no scroll; today's drinks (tap to edit, swipe to delete)
/// and the last seven days sit below.
///
/// The card's height follows the space the screen has: about 300 pt on a
/// 375 x 667 phone and its 340 pt cap on a 393 x 852 one, leaving the
/// presets and Undo on screen and the list's heading peeking in.
struct WaterTrackerView: View {
    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var sheet: WaterEntrySheet.Mode?
    @State private var showsSettings = false
    @State private var undoShown = false
    /// Goes up with each add, restarting Undo's 5 s.
    @State private var undoToken = 0
    @State private var lastAdded: Double = 0
    /// Where the bottle stands in the hero card, for the scene behind.
    @State private var bottleFrame: CGRect = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Everything on the first screen that isn't the bottle card: the
    /// presets, Undo, spacing and the first section's insets.
    private static let reserved: CGFloat = 200

    /// The bottle card's height for the height the screen gives the list.
    static func bottleHeight(for available: CGFloat) -> CGFloat {
        min(340, max(240, available - reserved))
    }

    /// The bottle's leading inset in the card.
    private static let bottleInset: CGFloat = Space.g2

    private var undoVisible: Bool { undoShown && water.canUndo }

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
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
            bottleCard(height: height)

            presets
                .padding(.top, Space.g1)

            undoSlot
        }
        .padding(.top, Space.g2)
        .padding(.bottom, Space.g1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterTracker")
    }

    /// The bottle on the card's floor and the numbers beside it, over the
    /// scene that draws the bottle and, past the goal, floods the card.
    private func bottleCard(height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        let bottleWidth = height * WaterBottleGeometry.aspect
        return HStack(alignment: .top, spacing: Space.g2) {
            // The bottle itself is drawn by the scene behind; this holds its
            // place and speaks for it.
            Color.clear
                .frame(width: bottleWidth, height: height)
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named("waterHeroScene"))
                } action: { rect in
                    bottleFrame = rect
                }
                .accessibilityElement()
                .accessibilityLabel(water.accessibilitySummary)

            progress
                .padding(.top, Space.g4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.leading, Self.bottleInset)
        .padding(.trailing, Space.g3)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                Sprint.s1
                // The real share, past 1 over the goal: the bottle runs over
                // and the card floods.
                WaterSceneView(fill: water.progress, style: .hero,
                               disturbance: water.changeCount,
                               celebrate: moments.celebrations,
                               tiltEnabled: true,
                               bottle: bottleFrame)
            }
            .clipShape(shape)
        }
        .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
        .coordinateSpace(.named("waterHeroScene"))
    }

    /// Past the goal the card holds water.
    private var flooded: Bool { water.progress > 1.0005 }

    /// Secondary text: grey on the dry card, near-white on the water.
    private var ink: Color { flooded ? Color.white.opacity(0.82) : Sprint.muted }

    /// "64", "/ 100 OZ", "64% of daily goal", "36 oz remaining": each
    /// number once, beside the bottle.
    private var progress: some View {
        VStack(alignment: .leading, spacing: 2) {
            Caps(text: "Today", color: ink)
            Text(water.todayText)
                .font(.numeral(56, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: water.todayMilliliters))
            Text("/ " + water.goalText)
                .font(.numeral(20))
                .textCase(.uppercase)
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(water.percentText) of daily goal")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText(value: water.progress))
                .padding(.top, Space.g2)
            Text(statusText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(water.reachedGoal ? Sprint.positive : Sprint.muted)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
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
            EmptyState(art: .bottle,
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
                            .font(.numeral(20))
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                }
                .pressFeel()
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
            .animation(Motion.animation(Motion.snap, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
