import SwiftUI

// Home's "First lift" card (build 27, mockups/brainstorm-b27/round3
// board-home.png, notes.md section 2): the week as a letter over a short
// bar; the card's first lift big on s2 with the kit you set up for it (the
// dumbbell render, the bar loaded with the plates it takes, the machine
// stack), its weight in 32 pt Unbounded; the lifts after it as a row of
// 24 pt icons with a "+N" pill past what fits; a 60 pt red Start. Train
// keeps the full list with every weight.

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

// MARK: - The week strip

/// This week, small: a letter over a 6 pt bar, done solid emerald, today
/// white, planned grey, rest the track. A tap shows that day's card.
struct HomeWeekBars: View {
    let days: [HomeRowDay]
    let selected: Int
    let m: BruutMetrics
    let select: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var type

    static func barColor(_ look: BruutWeekTile.Look) -> Color {
        switch look {
        case .done: BruutColor.green
        case .today: BruutColor.text
        case .planned, .missed: BruutColor.grey3
        case .rest, .none: BruutColor.track
        }
    }

    var body: some View {
        HStack(spacing: m.small ? 6 : 8) {
            ForEach(days) { d in
                let lit = d.isToday || d.index == selected
                Button { select(d.index) } label: {
                    VStack(spacing: 5) {
                        Text(HomeWeek.letters[d.index])
                            .font(BruutFont.text(11, lit ? .bold : .semibold, type))
                            .foregroundStyle(lit ? BruutColor.text : BruutColor.grey2)
                            .lineLimit(1)
                        Capsule()
                            .fill(Self.barColor(d.look))
                            .frame(height: 6)
                            .overlay {
                                // The day in view when it isn't today: a
                                // white ring round its bar.
                                if d.index == selected, !d.isToday {
                                    Capsule().strokeBorder(BruutColor.text, lineWidth: 1.5).padding(-2)
                                }
                            }
                            .splashTarget { frame in SplashStage.shared.noteDay(d.index, frame) }
                            .splashArrival(.day(d.index))
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(d.spoken)
                .accessibilityAddTraits(d.index == selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("homeDayTile\(d.index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("This week")
    }
}

// MARK: - The block

/// The first lift on s2.
struct HomeFirstLiftBlock: View {
    let first: HomeFirstLift
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        let art: CGFloat = m.small ? 68 : 84
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BruutEyebrow(text: first.label)
                Spacer(minLength: 4)
                note
            }
            let layout = large
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                HomeKitArt(kit: first.kit, width: art)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(first.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(large ? 3 : 2)
                        .minimumScaleFactor(0.8)
                    Text(first.detail)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(large ? 4 : 2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                if !large { Spacer(minLength: 4) }
                if !first.value.isEmpty {
                    BruutNumber(value: first.value, unit: first.unit, size: 32)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BruutColor.raised))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(first.name)
        .accessibilityValue(first.spoken)
        .accessibilityIdentifier("homeLift-0")
    }

    @ViewBuilder
    private var note: some View {
        switch first.note {
        case .none:
            EmptyView()
        case .up(let text):
            Text(text)
                .font(BruutFont.text(13, .semibold, type))
                .foregroundStyle(BruutColor.green)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        case .plain(let text):
            Text(text)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .lineLimit(1)
        case .record:
            HStack(spacing: 4) {
                BruutMedal(size: 13)
                Text("New record")
            }
            .font(BruutFont.text(13, .semibold, type))
            .foregroundStyle(BruutColor.gold)
            .lineLimit(1)
        case .startLight:
            Text("Start light")
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(1)
        }
    }
}

/// The kit, drawn with the app's own equipment art at `width`.
struct HomeKitArt: View {
    let kit: HomeLiftKit
    let width: CGFloat

    var body: some View {
        switch kit {
        case .dumbbell(let pounds):
            DumbbellArtView(pounds: pounds)
                .frame(width: width)
                .frame(height: width * 0.62)
        case .barbell(let pounds, let bar):
            let load = PlateLoad(target: Units.value(pounds), bar: bar.weight, plates: Loading.plates)
            BarbellLoadView(perSide: load.perSide, barWeight: Int(bar.weight), bar: bar.type ?? .standard, animated: false)
                .frame(width: width, height: width / EquipmentGeometry.Bar.aspect)
                .frame(height: width * 0.62)
        case .machine:
            Image("MachineStack")
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: width * 0.92)
                .frame(width: width, height: width * 0.62)
        case .figure(let icon):
            BruutLiftIcon(key: icon, size: width * 0.42, color: BruutColor.grey1, centred: true)
                .frame(width: width, height: width * 0.62)
        }
    }
}

// MARK: - Then

/// "Then" and the lifts after the first as 24 pt icons, with "+N" past
/// what fits.
struct HomeThenRow: View {
    let label: String
    let lifts: [HomeThenLift]
    let m: BruutMetrics
    @State private var width: CGFloat = 280
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let fit = HomeThenFit.fit(count: lifts.count, width: width)
        HStack(spacing: 12) {
            Text(label)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .lineLimit(1)
                .fixedSize()
            HStack(spacing: HomeThenFit.gap) {
                ForEach(lifts.prefix(fit.shown)) { lift in
                    BruutLiftIcon(key: lift.icon, size: HomeThenFit.icon, color: BruutColor.grey1, centred: true)
                        .frame(width: HomeThenFit.icon, height: HomeThenFit.icon)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(lift.name)
                        .accessibilityIdentifier("homeLift-\(lift.id)")
                }
                if fit.more > 0 {
                    Text("+\(fit.more)")
                        .font(BruutFont.text(12, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minWidth: HomeThenFit.pill, minHeight: 22)
                        .background(Capsule().fill(BruutColor.raised))
                        .overlay(Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1))
                        .accessibilityLabel("\(fit.more) more \(fit.more == 1 ? "lift" : "lifts")")
                        .accessibilityIdentifier("homeLiftsMore")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - No program

/// The free day's two ways in: a program, or your routines.
struct HomeFreeRows: View {
    let routines: [String]
    let programs: Int
    let m: BruutMetrics
    let pickProgram: () -> Void
    let openRoutines: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            row(icon: "generic", title: "Pick a program", sub: "\(programs) to choose from",
                id: "homePickProgram", action: pickProgram)
            Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 48).accessibilityHidden(true)
            row(icon: "push", title: "Your routines",
                sub: routines.isEmpty ? "None yet" : routines.prefix(2).joined(separator: ", "),
                id: "homeRoutines", action: openRoutines)
        }
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BruutColor.raised))
    }

    private func row(icon: String, title: String, sub: String, id: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                BruutLiftIcon(key: icon, size: 22, color: BruutColor.grey1, centred: true)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
            }
            .frame(minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
