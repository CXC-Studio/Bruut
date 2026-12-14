import SwiftUI

// Train's own look (design/bruut-ahead/train-tab.html, AD1, and
// train-pages.html): the day card that swipes, its rows, the day initials,
// the tool pills, the program tile and the slot's dark strip. The sizes
// and colours live here, in the kit, so the Train pages name them instead
// of writing literals. The card's frame, radius, eyebrow and week colours
// are Home's (`HomeLook`), so Train reads as the same app.

/// Train's type and colour.
enum TrainLook {
    // MARK: Type

    /// The header line, "Sun, Dec 6 · Train": Inter Medium 15.
    static var header: Font { .system(size: 15, weight: .medium) }
    /// A tool pill's words, Inter Semibold 13.5.
    static var pill: Font { .system(size: 13.5, weight: .semibold) }
    /// A lit tool pill's words, Inter Bold 13.5.
    static var pillLit: Font { .system(size: 13.5, weight: .bold) }
    /// A day initial, Inter Bold 11.5.
    static var initial: Font { .system(size: 11.5, weight: .bold) }
    /// The day in view, Inter Heavy 11.5.
    static var initialLit: Font { .system(size: 11.5, weight: .heavy) }
    /// The card's title, Unbounded Bold 40.
    static let titleSize: CGFloat = 40
    static var title: Font { TileType.number(titleSize) }
    /// A stat's number on the card, Unbounded 16, and its word, Inter 12.5.
    static var statNumber: Font { TileType.number(16) }
    static var statWord: Font { .system(size: 12.5, weight: .medium) }
    /// A row's name, Inter Semibold 14.5, and its scheme, Inter Medium 12.
    static var rowName: Font { .system(size: 14.5, weight: .semibold) }
    static var rowScheme: Font { .system(size: 12, weight: .medium) }
    /// A row's weight, Unbounded 16, and "LB" / "EACH", Inter Semibold 9.5.
    static var rowWeight: Font { TileType.number(16) }
    static var rowUnit: Font { .system(size: 9.5, weight: .semibold) }
    /// "× 5" after a lifted weight, Inter Medium 13.
    static var rowReps: Font { .system(size: 13, weight: .medium) }
    /// The "Trained" chip, Inter Bold 12.
    static var chip: Font { .system(size: 12, weight: .bold) }
    /// A sentence on a card or tile, Inter Medium 13.5 (13 on the tile).
    static let sentenceSize: CGFloat = 13.5
    static let tileLineSize: CGFloat = 13
    /// "Change ›", Inter Semibold 12.5.
    static var change: Font { .system(size: 12.5, weight: .semibold) }
    /// A week bar's label, Inter Bold 9.5.
    static var barLabel: Font { .system(size: 9.5, weight: .bold) }
    /// The strip's words, Inter Semibold 15, and its chip, Inter Bold 13.5.
    static var stripWords: Font { .system(size: 15, weight: .semibold) }
    static var stripDetail: Font { .system(size: 15, weight: .medium) }
    static var stripChip: Font { .system(size: 13.5, weight: .bold) }
    /// The white button's words, Inter Bold 17.
    static var go: Font { .system(size: 17, weight: .bold) }
    /// The grey "Train anyway", Inter Semibold 16.
    static var quiet: Font { .system(size: 16, weight: .semibold) }
    /// A rest-day row's weekday caps, Inter Bold 10.5.
    static var rowCaps: Font { .system(size: 10.5, weight: .bold) }
    /// A rest-day row's top set, Inter Semibold 13.5.
    static var rowTop: Font { .system(size: 13.5, weight: .semibold) }
    /// "+ 2 more", Inter Semibold 13.
    static var more: Font { .system(size: 13, weight: .semibold) }
    /// The record tile's line: the lift and set Inter Semibold 15, what it
    /// beat Inter Medium 15.
    static var recordLift: Font { .system(size: 15, weight: .semibold) }
    static var recordWas: Font { .system(size: 15, weight: .medium) }
    /// The how-to's best set (Unbounded 17), a step's number (Unbounded 13)
    /// and its line (Inter 15).
    static var howToStat: Font { TileType.number(17) }
    static var howToNumber: Font { TileType.number(13) }
    static var howToLine: Font { .system(size: 15, weight: .regular) }
    /// A program row's name, Inter Semibold 16, and its days, Unbounded 20.
    static var programName: Font { .system(size: 16, weight: .semibold) }
    static var programDays: Font { TileType.number(20) }
    /// A library row's best set, Unbounded 14.
    static var libraryBest: Font { TileType.number(14) }
    /// The set table's column caps, Inter Bold 10.
    static var columnCaps: Font { .system(size: 10, weight: .bold) }
    /// A sheet's title, "Edit today": Inter Bold 17.
    static var sheetTitle: Font { .system(size: 17, weight: .bold) }
    /// A sets stepper's number, Unbounded 15.
    static var stepper: Font { TileType.number(15) }
    /// THE WEEK card (train-page-program.png): the day's caps Inter Bold
    /// 12.5, its name Inter Bold 17, its top set Inter Medium 15, and
    /// "TODAY" Inter Heavy 12.5.
    static var weekDay: Font { .system(size: 12.5, weight: .bold) }
    static var weekName: Font { .system(size: 17, weight: .bold) }
    static var weekTop: Font { .system(size: 15, weight: .medium) }
    static var weekToday: Font { .system(size: 12.5, weight: .heavy) }
    /// The program card's "4 days a week · 60 min", Inter 16.
    static let programStatSize: CGFloat = 16

    // MARK: Colour

    /// #B9B9BF: a right-hand caps ("WEEK 3 · 95%"), Change.
    static let second = Sprint.muted
    /// #8D8D94: captions.
    static let quietInk = TileInk.quiet
    /// #6D6D74: a bar label still to come.
    static let barInk = Ahead.columnInk
    /// Black 26%: a pill or circle on the wash.
    static let onWash = Color.black.opacity(0.26)
    /// #1BA85B: the done dot inside the white day pill.
    static let doneOnWhite = Color(red: 0.106, green: 0.659, blue: 0.357)
    /// #55555B: the strip's chevron.
    static let chevron = Color(red: 0.333, green: 0.333, blue: 0.357)
    /// White 6%: a hairline between rows.
    static let hairline = Color.white.opacity(0.06)
    /// #9A9AA1: a lift in the switcher that isn't the one you're on.
    static let switcherIdle = Color(red: 0.604, green: 0.604, blue: 0.631)
    /// #3A3A40: a switcher key's progress line before its sets.
    static let switcherTrack = Color(red: 0.227, green: 0.227, blue: 0.251)

    // MARK: Sizes

    /// The day card sits 30 in from each screen edge; its neighbours peek
    /// 20 at the edges, 10 apart.
    static let cardInset: CGFloat = 30
    static let cardGap: CGFloat = 10
    /// A row on the card, at its natural height and at its tightest.
    static let rowHeight: CGFloat = 44
    static let rowMin: CGFloat = 34
    /// Every row at 32 before any is dropped for "+ n more".
    static let rowTight: CGFloat = 32
    /// A day of three lifts or fewer grows its rows up to 84, with each
    /// set's weight on a third line from 66 (`rowSets`).
    static let rowTall: CGFloat = 84
    static let rowSets: CGFloat = 66
    /// A trained day's row.
    static let doneRowHeight: CGFloat = 42
    /// How much a row may grow past its natural height when a short day
    /// leaves the card room (44 to 58, the editor's row; 42 to 56).
    static let rowRoomy: CGFloat = 14
    /// THE WEEK card on the program page: a day's row, 30 tall.
    static let weekRowHeight: CGFloat = 30
    /// The program tile at its natural height, and without its foot line.
    static let tileHeight: CGFloat = 118
    static let tileShort: CGFloat = 86
}

// MARK: - Tool pills

/// A pill on the wash: 34 tall, black 26%, a 1 pt white 8% ring, Inter
/// Semibold 13.5; lit, white with dark words (the page you're on).
struct TrainToolPill: View {
    let title: String
    var icon: String? = nil
    var lit = false

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(lit ? TrainLook.pillLit : TrainLook.pill)
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(lit ? Sprint.onPrimary : Color.white)
        .padding(.leading, 12)
        .padding(.trailing, 13)
        .frame(height: 34)
        .background(lit ? Sprint.primary : TrainLook.onWash, in: .capsule)
        .overlay {
            if !lit { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        }
        .frame(minHeight: Space.minHit)
        .contentShape(.rect)
    }
}

// MARK: - The slot's backdrop

/// Behind a page's bottom slot (Start, or the program's "On it" strip, over
/// the floating nav): the page fades to the app's black from a little above
/// the slot down to the screen's foot, so what scrolls under the slot never
/// shows between it and the nav or either side of the nav (as Body's slot).
struct SlotBackdrop: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Sprint.bg.opacity(0), location: 0),
                               .init(color: Sprint.bg.opacity(0.92), location: 0.22),
                               .init(color: Sprint.bg, location: 0.4)],
                       startPoint: .top, endPoint: .bottom)
            .padding(.top, -24)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - The day initials

/// One day in the row of initials.
struct TrainInitial: Identifiable, Equatable {
    enum Dot: Equatable { case done, today, rest, toCome }
    let id: Int
    let letter: String
    /// "TODAY" or "FRI 4": the pill's words when it's the day in view.
    let label: String
    let dot: Dot
    let isToday: Bool
    /// The first day of next week: the divider goes before it.
    let opensNextWeek: Bool
    /// Read aloud: "Friday 4, trained".
    let spoken: String
}

/// The days that have a card, one initial each over a dot (green trained,
/// white today, a ring on today's rest day, white 32% to come), the day in
/// view a white pill, a divider between this week and next. Tap to swipe.
/// Every day is a 44 × 44 pt target at least. When they all fit, the row
/// spreads them across the width; when they don't (a 5- or 6-day program
/// shows up to 13 days), the row scrolls sideways and keeps the day in view
/// in the middle, so nothing sits under the pill or off the edge.
struct TrainInitials: View {
    let days: [TrainInitial]
    let selected: Int?
    let select: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The smallest tap target, and the width of an initial's column.
    static let target: CGFloat = 44

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(spread: true)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    row(spread: false)
                }
                .scrollIndicators(.hidden)
                .frame(height: Self.target)
                .onAppear {
                    if let selected { proxy.scrollTo(selected, anchor: .center) }
                }
                .onChange(of: selected) { _, now in
                    guard let now else { return }
                    withAnimation(reduceMotion || Motion.uiTesting ? nil : Motion.glide) {
                        proxy.scrollTo(now, anchor: .center)
                    }
                }
            }
        }
        .frame(height: 30)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trainDays")
    }

    /// The days in a line. Spread: each initial's column grows to share the
    /// width (never under 44). Scrolling: 44 each.
    private func row(spread: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(days) { d in
                if d.opensNextWeek {
                    Rectangle().fill(Color.white.opacity(0.22)).frame(width: 1, height: 18)
                        .padding(.horizontal, 2)
                        .accessibilityHidden(true)
                }
                let on = d.id == selected
                Button { select(d.id) } label: {
                    item(d, on: on)
                        .frame(minWidth: Self.target, maxWidth: spread && !on ? .infinity : nil, minHeight: Self.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(d.spoken)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("trainDay-\(d.id)")
                .id(d.id)
            }
        }
    }

    @ViewBuilder
    private func item(_ d: TrainInitial, on: Bool) -> some View {
        if on {
            HStack(spacing: 6) {
                if d.dot == .done {
                    Circle().fill(TrainLook.doneOnWhite).frame(width: 7, height: 7)
                }
                Text(d.label)
                    .font(TrainLook.initialLit)
                    .tracking(0.7)
                    .foregroundStyle(Sprint.onPrimary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Sprint.primary, in: .capsule)
        } else {
            VStack(spacing: 5) {
                Text(d.letter)
                    .font(TrainLook.initial)
                    .foregroundStyle(d.isToday ? Color.white : Color.white.opacity(0.66))
                dot(d.dot)
            }
            .frame(width: 22)
        }
    }

    @ViewBuilder
    private func dot(_ kind: TrainInitial.Dot) -> some View {
        switch kind {
        case .done: Circle().fill(Sprint.done).frame(width: 6, height: 6)
        case .today: Circle().fill(Color.white).frame(width: 6, height: 6)
        case .rest: Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5).frame(width: 6, height: 6)
        case .toCome: Circle().fill(Color.white.opacity(0.32)).frame(width: 6, height: 6)
        }
    }
}

// MARK: - The card's pieces

/// The card's eyebrow: caps, Inter Bold 10.5, 9% tracking, #8D8D94.
struct TrainCaps: View {
    let text: String
    var color: Color = TrainLook.quietInk

    var body: some View {
        Text(text.uppercased())
            .font(HomeLook.eyebrow)
            .tracking(HomeLook.eyebrowTracking)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

/// The card's title: Unbounded Bold 40, -4.5%, one line, shrinking to fit.
struct TrainTitle: View {
    let text: String
    var size: CGFloat = TrainLook.titleSize

    var body: some View {
        Text(text)
            .font(TileType.number(size))
            .tracking(-0.045 * size)
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One stat: "49 min", the number Unbounded 16, the word Inter 12.5 grey
/// (both gold for a record).
struct TrainStat: Identifiable, Equatable {
    let value: String
    let word: String
    var gold = false
    var id: String { "\(value)|\(word)" }
}

struct TrainStats: View {
    let stats: [TrainStat]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            ForEach(stats) { s in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(s.value)
                        .font(TrainLook.statNumber)
                        .tracking(-0.03 * 16)
                        .foregroundStyle(s.gold ? Sprint.gold : Color.white)
                    Text(s.word)
                        .font(TrainLook.statWord)
                        .foregroundStyle(TrainLook.quietInk)
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stats.map { "\($0.value) \($0.word)" }.joined(separator: ", "))
    }
}

/// The green "Trained" chip: 24 tall, green 13%, the disc and the word.
struct TrainedChip: View {
    var word = "Trained"

    var body: some View {
        HStack(spacing: 6) {
            GreenTick(size: 16)
            Text(word).font(TrainLook.chip).foregroundStyle(Sprint.done)
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .frame(height: 24)
        .background(Sprint.done.opacity(0.13), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}

/// A lift to do on the card: the kit tile (30), the name over its scheme,
/// and the weight with "LB" or "EACH" in small caps.
struct TrainLiftRow: View {
    let name: String
    let glyph: EquipmentGlyph.Kind
    let scheme: String
    let weight: String
    /// "LB", "EACH", "ASSIST", or nil for no unit (body weight).
    let unit: String?
    /// Done in a workout under way: the disc for the kit tile.
    var done = false
    var height: CGFloat = TrainLook.rowHeight
    /// Each set's weight and reps, "160 × 5 · 185 × 5 · 235 × 1+", shown
    /// under the scheme when the row is tall (a short day on Train).
    var sets: String? = nil

    var body: some View {
        HStack(spacing: 11) {
            if done {
                GreenTick(size: 20).frame(width: height >= 50 ? 40 : 30)
            } else {
                LiftThumb(name: name, glyph: glyph, size: height >= 50 ? 40 : 30)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(HomeLiftName.shown(name))
                    .font(TrainLook.rowName)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .progressLine()
                if height >= 38 {
                    Text(scheme)
                        .font(TrainLook.rowScheme)
                        .foregroundStyle(TrainLook.quietInk)
                        .lineLimit(1)
                        .progressLine()
                }
                if height >= TrainLook.rowSets, let sets {
                    Text(sets)
                        .font(TrainLook.rowScheme)
                        .foregroundStyle(TrainLook.quietInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(weight)
                    .font(TrainLook.rowWeight)
                    .tracking(-0.03 * 16)
                    .foregroundStyle(Color.white)
                if let unit {
                    Text(unit)
                        .font(TrainLook.rowUnit)
                        .tracking(0.66)
                        .foregroundStyle(TrainLook.quietInk)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(HomeLiftName.shown(name)), \(scheme), \(spokenWeight)\(sets.map { ". Sets, \($0)" } ?? "")\(done ? ", done" : "")")
    }

    private var spokenWeight: String {
        switch weight {
        case "BW": "body weight"
        case "–", "": "no weight yet"
        default: "\(weight) \(Units.current.spoken)\(unit == "EACH" ? " each" : unit == "ASSIST" ? " assistance" : "")"
        }
    }
}

/// A lift that was done: the green disc, the name over its scheme (or
/// "New record" in gold), and what was lifted, "385 × 5" (gold, with the
/// plate, on a record).
struct TrainDoneRow: View {
    let name: String
    let scheme: String
    let value: String
    /// "× 5", "× 10 ea", "reps".
    let tail: String
    let record: Bool
    var height: CGFloat = TrainLook.doneRowHeight

    var body: some View {
        HStack(spacing: 11) {
            GreenTick(size: 20).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(HomeLiftName.shown(name))
                    .font(TrainLook.rowName)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if height >= 36 {
                    Text(record ? "New record" : scheme)
                        .font(TrainLook.rowScheme)
                        .foregroundStyle(record ? Sprint.gold : TrainLook.quietInk)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            HStack(alignment: .center, spacing: 6) {
                if record { HomeGoldPlate(size: 16) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(TrainLook.rowWeight)
                        .tracking(-0.03 * 16)
                        .foregroundStyle(record ? Sprint.gold : Color.white)
                    Text(tail)
                        .font(TrainLook.rowReps)
                        .foregroundStyle(record ? Sprint.gold.opacity(0.8) : TrainLook.quietInk)
                }
            }
            .lineLimit(1)
            .fixedSize()
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(HomeLiftName.shown(name)), \(record ? "new record, " : "")\(value) \(tail)")
    }
}

/// The hairline between a card's rows: white 6%.
struct TrainRule: View {
    var body: some View {
        Rectangle().fill(TrainLook.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

/// The card's frame: #151517, radius 26, a 1 pt white 6% line, as Home's.
struct TrainCardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: HomeLook.cardRadius, style: .continuous)
            .fill(Sprint.s1)
            .overlay {
                RoundedRectangle(cornerRadius: HomeLook.cardRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
            }
    }
}

// MARK: - The program tile

/// One week (or day, or workout) on the program tile.
struct TrainBar: Identifiable, Equatable {
    enum State: Equatable { case done, now, toCome }
    let id: Int
    let label: String
    let state: State
}

/// The bars: 8 tall, 6 apart, green done, #F4F4F5 now, #2C2C31 to come,
/// labelled under them (Inter Bold 9.5, the current one white).
struct TrainBars: View {
    let bars: [TrainBar]

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(bars) { b in
                VStack(alignment: .leading, spacing: 8) {
                    Capsule()
                        .fill(b.state == .done ? Sprint.done : b.state == .now ? Sprint.primary : Ahead.toCome)
                        .frame(height: 8)
                    Text(b.label)
                        .font(TrainLook.barLabel)
                        .tracking(0.76)
                        .foregroundStyle(b.state == .now ? Color.white : TrainLook.barInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The slot

/// The slot's dark strip: #151517, a 1 pt white 8% ring, 56 tall; a caps
/// label, the words (the detail grey), and a chip or a chevron at the end.
struct TrainStrip: View {
    let label: String
    let words: String
    let detail: String
    /// "Today ›" or "‹ Today": a small white chip at the end.
    var chip: String? = nil
    var chevron = false

    var body: some View {
        HStack(spacing: 12) {
            TrainCaps(text: label)
            Text(line)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let chip {
                Text(chip)
                    .font(TrainLook.stripChip)
                    .foregroundStyle(Sprint.onPrimary)
                    .padding(.horizontal, 13)
                    .frame(height: 34)
                    .background(Sprint.primary, in: .capsule)
                    .fixedSize()
            } else if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(TrainLook.chevron)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Sprint.s1, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        .contentShape(.capsule)
    }

    /// The words white, " · the detail" grey.
    private var line: AttributedString {
        var head = AttributedString(words)
        head.font = TrainLook.stripWords
        head.foregroundColor = Color.white
        guard !detail.isEmpty else { return head }
        var tail = AttributedString(" · \(detail)")
        tail.font = TrainLook.stripDetail
        tail.foregroundColor = TrainLook.quietInk
        return head + tail
    }
}

/// The white button (or the grey one) in the slot, with the play mark:
/// "▶ Start Pull", "▶ Train anyway · Pull". Home's pill style, Train's type.
struct TrainGoLabel: View {
    let title: String
    var primary = true
    var icon: String = "play.fill"

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold))
            Text(title).font(primary ? TrainLook.go : TrainLook.quiet).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(primary ? Sprint.onPrimary : HomeLook.quietInk)
        .padding(.horizontal, Space.g5)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(primary ? Sprint.primary : Sprint.s2, in: .capsule)
        .overlay {
            if !primary { Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1) }
        }
        .contentShape(.capsule)
    }
}
