import SwiftUI

// Home's "First lift" card (build 27, mockups/brainstorm-b27/round3
// board-home.png, notes.md section 2): the week as a letter over a short
// bar; the card's first lift big on s2 with the kit you set up for it (the
// dumbbell render, the bar loaded with the plates it takes, the machine
// stack), its weight in 32 pt Unbounded; the lifts after it as a row of
// 24 pt icons with a "+N" pill past what fits; a 60 pt red Start.

// MARK: - The model

/// What the first lift's art shows: the kit it is done with.
nonisolated enum HomeLiftKit: Equatable, Sendable {
    /// A dumbbell of this many stored pounds (the hero render, light,
    /// medium or heavy by its head).
    case dumbbell(pounds: Int)
    /// A bar loaded to this many stored pounds, on the lift's bar.
    case barbell(pounds: Int, bar: LiftBar)
    /// A pin-loaded stack.
    case machine
    /// No kit to draw: the lift's own figure.
    case figure(String)

    /// The kit for a lift done with `equipment` at `pounds`.
    static func of(equipment: Equipment, pounds: Int, bar: LiftBar, icon: String) -> HomeLiftKit {
        switch equipment {
        case .dumbbell where pounds > 0: .dumbbell(pounds: pounds)
        case .barbell where pounds > 0: .barbell(pounds: pounds, bar: bar)
        case .machine, .cable: .machine
        default: .figure(icon)
        }
    }
}

/// The first lift's block: "FIRST UP" and its note, the art, the lift and
/// its weight. The same block says NOW while a workout runs, BEST SET once
/// it's done and NEXT UP on a rest day.
nonisolated struct HomeFirstLift: Equatable, Sendable {
    nonisolated enum Note: Equatable, Sendable {
        case none
        /// "↑ +5 lb from last time", in green.
        case up(String)
        /// "Set 2 of 3", "46 min": grey.
        case plain(String)
        /// The gold medal and "New record" (gold only here).
        case record
        /// "Start light": the first workout ever.
        case startLight
    }

    var label: String
    var note: Note = .none
    var kit: HomeLiftKit
    var name: String
    var detail: String
    /// The weight; empty draws none (the first workout ever).
    var value: String
    var unit: String?

    /// What VoiceOver reads after the name.
    var spoken: String {
        var parts = [detail]
        if !value.isEmpty { parts.append([value, unit].compactMap { $0 }.joined(separator: " ")) }
        switch note {
        case .none: break
        case .up(let text): parts.append(text)
        case .plain(let text): parts.append(text)
        case .record: parts.append("New record")
        case .startLight: parts.append("Start light")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A lift in the "Then" row: its figure and, for VoiceOver, its name.
nonisolated struct HomeThenLift: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let icon: String
}

/// How many of the "Then" icons fit in a row: all of them when they do,
/// else as many as leave room for the "+N" pill after them.
nonisolated enum HomeThenFit {
    static let icon: CGFloat = 24
    static let gap: CGFloat = 16
    /// The "+N" pill's width.
    static let pill: CGFloat = 34

    static func fit(count: Int, width: CGFloat) -> (shown: Int, more: Int) {
        let n = max(0, count)
        guard n > 0 else { return (0, 0) }
        if CGFloat(n) * icon + CGFloat(n - 1) * gap <= width { return (n, 0) }
        let k = max(0, Int(((width - pill) / (icon + gap)).rounded(.down)))
        let shown = min(n - 1, k)
        return (shown, n - shown)
    }
}

/// "↑ +5 lb from last time": how much heavier than the last time.
nonisolated enum HomeUpWords {
    static func line(_ up: String, unit: String) -> String { "↑ +\(up) \(unit) from last time" }
}

// The first lift's block, its kit art and the "Then" row were Home's
// card in build 27. The card's rows (HomeLiftRows.swift) replace them; the
// model types above stay for the rules they keep.

// MARK: - No program

/// The free day's ways in, once each: Home leaves them out of the sections
/// under the card (`HomeSections`).
nonisolated enum HomeFreeRow: String, CaseIterable, Identifiable, Sendable {
    case program, routines, quickLog

    var id: Self { self }

    var title: String {
        switch self {
        case .program: "Pick a program"
        case .routines: "Your routines"
        case .quickLog: "Quick log"
        }
    }

    /// Under Your routines: the first two by name, or what its page does,
    /// since New routine is only there on a day like this.
    static func routines(_ names: [String], hasLogs: Bool) -> String {
        guard names.isEmpty else { return names.prefix(2).joined(separator: ", ") }
        return hasLogs ? "Make one, or repeat a recent workout" : "Make one"
    }
}

/// The free day's rows: a program, your routines, or a set logged by hand.
struct HomeFreeRows: View {
    let routines: [String]
    let programs: Int
    /// A workout is saved, so there is a recent one to repeat.
    let hasLogs: Bool
    let m: BruutMetrics
    let pickProgram: () -> Void
    let openRoutines: () -> Void
    let quickLog: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    /// A row, at the standard type size.
    static let row: CGFloat = 56

    var body: some View {
        VStack(spacing: 0) {
            ForEach(HomeFreeRow.allCases) { r in
                if r != .program {
                    Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, HomeGrid.names).accessibilityHidden(true)
                }
                switch r {
                case .program:
                    row(r, sub: "\(programs) to choose from", id: "homePickProgram", action: pickProgram) {
                        BruutLiftIcon(key: "generic", size: 22, color: BruutColor.grey1, centred: true)
                    }
                case .routines:
                    row(r, sub: HomeFreeRow.routines(routines, hasLogs: hasLogs), id: "homeRoutines", action: openRoutines) {
                        BruutLiftIcon(key: "push", size: 22, color: BruutColor.grey1, centred: true)
                    }
                case .quickLog:
                    row(r, sub: TrnWords.quickLog, id: TrnLibraryRow.quickLog.identifier, action: quickLog) {
                        TrnGlyph(kind: .log)
                    }
                }
            }
        }
        // Build 29: rows with a hairline on the hero, never a card inside it.
        .environment(\.rowGround, BruutColor.homeCard)
    }

    private func row(_ r: HomeFreeRow, sub: String, id: String, action: @escaping () -> Void,
                     @ViewBuilder icon: () -> some View) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                icon()
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(type.isAccessibilitySize ? 3 : 1)
                }
                Spacer(minLength: 4)
                BruutEndChevron(size: 11)
            }
            .frame(minHeight: Self.row)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

// MARK: - The Supplements tile

/// Home's Supplements tile: how many of today's are taken, the next to
/// take, and a segment for each.
struct HomeSupplementGlance: View {
    let m: BruutMetrics
    @State private var store = SupplementStore.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let items = SupplementSlot.allCases.flatMap { slot in store.items.filter { $0.slot == slot } }
        let taken = items.map { store.isTaken($0) }
        let count = taken.filter { $0 }.count
        let next = items.first { !store.isTaken($0) }
        let caption: Text = items.isEmpty ? Text("Nothing added yet")
            : next.map { Text("Next: \($0.name)") } ?? Text("All taken")
        BruutTile(label: "Supplements", height: m.mediumTile, pad: m.pad, caption: caption) {
            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
        } number: {
            if items.isEmpty {
                BruutNumber(value: "–", size: m.tileNumber, color: BruutColor.grey2)
            } else {
                BruutNumber(value: "\(count)", unit: "of \(items.count)", size: m.tileNumber)
            }
        } viz: {
            if !items.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(taken.enumerated()), id: \.offset) { _, on in
                        Capsule().fill(on ? BruutColor.green : BruutColor.track).frame(height: 5)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Supplements")
        .accessibilityValue(items.isEmpty ? "Nothing added yet" : "\(count) of \(items.count) taken")
    }
}
