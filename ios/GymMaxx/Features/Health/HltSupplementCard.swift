import SwiftUI

// Supplements on Health, by time of day (build 27, round 3 variant B):
// the day's count large, then each time of day as a header line with its
// count, and its supplements under it with the dose and a tick. A single
// supplement is one row that says when, with no header over it. A time of
// day folds into its header once all of it is taken, and at most four rows
// are open, in order, so the card stays short.

// MARK: - The fold rules

/// Which times of day are open, worked out from the list alone so tests can
/// hand it any day.
nonisolated enum SupplementFold {
    /// At most this many rows are open on their own.
    static let openRows = 4

    struct Group: Equatable, Sendable {
        let slot: SupplementSlot
        let total: Int
        let taken: Int
        /// Its rows show.
        let open: Bool
        var done: Bool { total > 0 && taken == total }
    }

    /// - items: each supplement's time of day and whether it is taken today.
    /// - opened: headers tapped open; they stay open whatever the rules say.
    /// - holding: times of day just finished: their rows stay until they fold.
    ///
    /// A finished time of day folds. The others open in order while the open
    /// rows stay within four; the first one that would go past waits as its
    /// header line, and so does every one after it, so the list never skips
    /// ahead. The first unfinished time of day always opens, however long.
    static func groups(_ items: [(slot: SupplementSlot, taken: Bool)], opened: Set<SupplementSlot> = [],
                       holding: Set<SupplementSlot> = []) -> [Group] {
        var rows = 0
        var waiting = false
        var out: [Group] = []
        for slot in SupplementSlot.allCases {
            let mine = items.filter { $0.slot == slot }
            guard !mine.isEmpty else { continue }
            let taken = mine.filter(\.taken).count
            let finished = taken == mine.count && !holding.contains(slot)
            let open: Bool
            if opened.contains(slot) {
                open = true
            } else if finished || waiting {
                open = false
            } else if rows == 0 || rows + mine.count <= openRows {
                open = true
            } else {
                open = false
                waiting = true
            }
            if open { rows += mine.count }
            out.append(Group(slot: slot, total: mine.count, taken: taken, open: open))
        }
        return out
    }
}

// MARK: - The card

/// Supplements on Health: today's count, the times of day with their
/// supplements, and a tick each. The card's label opens the page.
struct HltSupplementCard: View {
    let m: BruutMetrics
    let open: () -> Void
    @State private var store = SupplementStore.shared
    @State private var adding: SupplementEntry?
    /// Headers tapped open (or shut, for one open by the rules).
    @State private var opened: Set<SupplementSlot> = []
    @State private var shut: Set<SupplementSlot> = []
    /// Just finished: the rows stay for 0.7 s, then fold.
    @State private var holding: Set<SupplementSlot> = []
    /// Just finished: the header keeps its count for 0.3 s, then says Done.
    @State private var lagging: Set<SupplementSlot> = []
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let items = store.items
        let groups = SupplementFold.groups(items.map { (slot: $0.slot, taken: store.isTaken($0)) }, opened: opened, holding: holding)
        PrgCard(m: m, bottom: items.isEmpty ? m.pad : m.pad - 6) {
            header(items)
            if items.isEmpty {
                empty
            } else {
                VStack(spacing: 0) {
                    ForEach(groups, id: \.slot) { group in
                        let showsRows = group.open && !shut.contains(group.slot)
                        // One supplement needs no header over it: its row
                        // says when. Opened by a tap, the header stays, to
                        // fold it again.
                        let alone = showsRows && group.total == 1 && !opened.contains(group.slot)
                        if !alone {
                            slotHeader(group, open: showsRows)
                                .transition(.opacity)
                        }
                        if showsRows {
                            ForEach(items.filter { $0.slot == group.slot }) { item in
                                // Taken rows dim only in a time of day that is
                                // done and tapped open again.
                                row(item, when: alone ? group.slot.title : nil, dims: group.done && !lagging.contains(group.slot))
                            }
                            .transition(.opacity)
                        }
                    }
                }
                .padding(.top, 6)
                .clipped()
            }
        }
        .onAppear { store.reload() }
        .sheet(item: $adding) { entry in SupplementEditor(draft: entry, isNew: true) }
    }

    // MARK: Header

    private func header(_ items: [SupplementEntry]) -> some View {
        let taken = store.takenToday
        let all = !items.isEmpty && taken == items.count
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                // Build 29: no caps label; the number says what it counts.
                HStack(alignment: .center, spacing: 8) {
                    if items.isEmpty {
                        Text("Supplements")
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(taken)")
                                .font(BruutFont.wide(m.tileNumber, type))
                                .tracking(-0.03 * m.tileNumber)
                                .foregroundStyle(BruutColor.text)
                                .contentTransition(.numericText(value: Double(taken)))
                                .animation(Motion.animation(Motion.roll, reduceMotion: reduceMotion), value: taken)
                            Text("of \(items.count) supplements taken")
                                .font(BruutFont.text(14, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        if all { BruutDoneDisc(size: 20) }
                    }
                    Spacer(minLength: 4)
                    BruutEndChevron(size: 9)
                }
                .frame(minHeight: 32)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Supplements")
        .accessibilityValue(items.isEmpty ? "Nothing added yet" : "\(taken) of \(items.count) taken")
        .accessibilityHint("Opens supplements")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthSupplements")
    }

    // MARK: Empty

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PrgGlyphView(glyph: .pill, size: 18, color: BruutColor.grey1)
                    .frame(width: 36, height: 36)
                    .background(BruutColor.raised, in: .rect(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing added yet")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text("Add what you take and when.")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                }
            }
            Button {
                adding = SupplementEntry(name: "", dose: "", slot: .morning)
            } label: {
                Label("Add supplement", systemImage: "plus.circle.fill")
            }
            .buttonStyle(BruutPillStyle(ink: BruutColor.text, fill: BruutColor.raised, outline: BruutColor.rim3))
            .accessibilityIdentifier("healthAddSupplement")
        }
        .padding(.top, 10)
    }

    // MARK: A time of day

    private func slotHeader(_ group: SupplementFold.Group, open: Bool) -> some View {
        let done = group.done && !lagging.contains(group.slot)
        return Button {
            Feel.selection()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { toggle(group, open: open) }
        } label: {
            HStack(spacing: 6) {
                Text(group.slot.title)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                Spacer(minLength: 8)
                if done {
                    SuppDoneMark(size: HomeType.size(14, type))
                    Text("Done")
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.green)
                } else {
                    Text("\(group.taken) of \(group.total)")
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                }
                if !open {
                    BruutGlyphView(glyph: .chevron, size: HomeType.size(10, type), color: BruutColor.grey2)
                        .rotationEffect(.degrees(90))
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: m.small ? 40 : 44)
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.slot.title)
        .accessibilityValue(done ? "Done" : "\(group.taken) of \(group.total) taken")
        .accessibilityHint(open ? "Folds it" : "Opens it")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("healthSlot-\(group.slot.rawValue)")
    }

    private func toggle(_ group: SupplementFold.Group, open: Bool) {
        if open {
            opened.remove(group.slot)
            if group.open { shut.insert(group.slot) }
        } else {
            shut.remove(group.slot)
            opened.insert(group.slot)
        }
    }

    // MARK: A supplement

    /// The whole row ticks it. The dose sits on the right, or under the name
    /// when it won't fit beside it; names never truncate.
    private func row(_ item: SupplementEntry, when: String?, dims: Bool) -> some View {
        let on = store.isTaken(item)
        return Button { tick(item, on: on) } label: {
            HStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            name(item)
                            if let when { note(when) }
                        }
                        .fixedSize()
                        Spacer(minLength: 8)
                        if !item.dose.isEmpty {
                            Text(item.dose)
                                .font(BruutFont.text(15, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                                .fixedSize()
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        name(item)
                            .fixedSize(horizontal: false, vertical: true)
                        let under = [item.dose, when ?? ""].filter { !$0.isEmpty }
                        // On one line with a dot, or a line each without it.
                        if !under.isEmpty {
                            ViewThatFits(in: .horizontal) {
                                note(under.joined(separator: " · ")).lineLimit(1)
                                VStack(alignment: .leading, spacing: 1) {
                                    ForEach(under, id: \.self) { words in
                                        note(words).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .opacity(on && dims ? 0.45 : 1)
                // The 36 pt square ends on the card's text edge.
                SuppTick(on: on)
                    .padding(.trailing, -4)
            }
            // Rows of two and three lines need more between them than in them.
            .padding(.vertical, type.isAccessibilitySize ? 8 : 2)
            .frame(maxWidth: .infinity, minHeight: m.small ? 44 : 48, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(SuppPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Taken today: \(item.name)")
        .accessibilityValue([item.dose, when ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("healthTake-\(item.name)")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey1)
            .multilineTextAlignment(.leading)
    }

    private func name(_ item: SupplementEntry) -> some View {
        Text(item.name)
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .multilineTextAlignment(.leading)
    }

    /// Tick: emerald, the check strokes in, impact.light. The last one in a
    /// time of day turns its header to Done 0.3 s later and folds its rows
    /// 0.4 s after that. Untick: the selection haptic, nothing folds.
    private func tick(_ item: SupplementEntry, on: Bool) {
        if on {
            Feel.selection()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
            return
        }
        Feel.supplementTaken()
        let slot = item.slot
        // Hold the rows before the tick lands, so they never fold at once.
        holding.insert(slot)
        lagging.insert(slot)
        Motion.perform(Motion.settle, reduceMotion: reduceMotion) { store.toggle(item.id) }
        let finished = store.items.filter { $0.slot == slot }.allSatisfy { store.isTaken($0) }
        guard finished else {
            holding.remove(slot)
            lagging.remove(slot)
            return
        }
        let calm = reduceMotion
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(calm ? nil : Motion.fade) { _ = lagging.remove(slot) }
            try? await Task.sleep(for: .seconds(0.4))
            withAnimation(calm ? Motion.fade : Motion.travel) {
                _ = holding.remove(slot)
                _ = opened.remove(slot)
                _ = shut.remove(slot)
            }
        }
    }
}

// MARK: - The tick

/// Passes a row's press to its tick, which sinks to 86%.
struct SuppPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.suppPressed, configuration.isPressed)
    }
}

extension EnvironmentValues {
    /// A supplement row is held down (`SuppPressStyle`).
    @Entry var suppPressed = false
}

/// A 36 pt square, radius 11: raised with a rim and empty until it's taken,
/// then solid emerald with the dark check stroked in over 0.2 s. A check
/// only ever means done, as in the logger.
struct SuppTick: View {
    let on: Bool
    @Environment(\.suppPressed) private var pressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        ZStack {
            shape.fill(on ? BruutColor.green : BruutColor.raised)
            if !on { shape.strokeBorder(BruutColor.rim3, lineWidth: 1) }
            SuppCheck()
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(BruutColor.onGreen, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 36, height: 36)
        .scaleEffect(pressed && !reduceMotion ? 0.86 : 1)
        .animation(reduceMotion ? nil : Motion.press, value: pressed)
        .animation(reduceMotion ? nil : Motion.fade, value: on)
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

/// The check, in a 36 pt box.
nonisolated struct SuppCheck: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.33, y: r.minY + r.height * 0.52))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.45, y: r.minY + r.height * 0.64))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.68, y: r.minY + r.height * 0.38))
        return p
    }
}

/// The small solid emerald tick by "Done".
struct SuppDoneMark: View {
    var size: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(BruutColor.green)
            .frame(width: size, height: size)
            .overlay {
                SuppCheck()
                    .stroke(BruutColor.onGreen, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round, lineJoin: .round))
                    .padding(-size * 0.1)
            }
            .accessibilityHidden(true)
    }
}
