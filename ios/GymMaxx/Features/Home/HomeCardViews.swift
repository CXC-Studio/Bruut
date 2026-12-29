import SwiftUI

// Home's header and day card (the week strip is HomeFirstLift.swift's), drawn from `HomeBuild`'s models
// (mockups/app-v1 home.js: HEADER, WEEKPANEL, K1CARD, COACHLINE, LIFTROWS,
// STARTKEY, RECROW).

/// The header: the red mark, the date and the program's week, the avatar.
struct HomeHeader: View {
    let title: String
    let sub: String?
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(alignment: .center, spacing: 12) {
            BruutLogoMark(width: m.small ? 28 : 33)
                .accessibilityLabel("Bruut")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(BruutFont.text(m.small ? 17 : 19, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("homeGreeting")
                if let sub, !sub.isEmpty {
                    Text(sub.replacingOccurrences(of: "Week ", with: "Week\u{00A0}"))
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(large ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
            }
            .splashArrival(.greeting)
            Spacer(minLength: 8)
            ProfileButton(size: m.avatar)
                .splashArrival(.avatar)
        }
        .frame(minHeight: m.header + 8)
    }
}

/// What the card's controls do.
struct HomeCardActions {
    var start: () -> Void = {}
    var resume: () -> Void = {}
    var anyway: () -> Void = {}
    var openTitle: () -> Void = {}
    var openRecords: () -> Void = {}
    var openNext: (Int) -> Void = { _ in }
    var why: () -> Void = {}
    var pickProgram: () -> Void = {}
    var openRoutines: () -> Void = {}
}

/// The day's card, Home's one hero (build 29, card F "Lineup"): the title
/// and one quiet line at its right, then the lifts as a lineup, a hairline,
/// the focus line and the key. No caps labels on it: the ring, the emerald
/// and the done disc say what TODAY, FIRST UP and DONE used to. A day with
/// no lifts to line up (a day missed, a pause, no program) draws the
/// coach's line and its rows instead.
struct HomeDayCard: View {
    let model: HomeCardModel
    let m: BruutMetrics
    /// The card's spaces. Onboarding's last step, which gives none, takes
    /// the drawing's or the small iPhone's.
    var grid: HomeGrid? = nil
    let actions: HomeCardActions
    var zoom: Namespace.ID? = nil
    /// The coach's pen writes the line once a launch (motion spec S9).
    var pen = false
    /// The day on the card. When it changes the hero stays where it is and
    /// only what is on it changes, as on Train.
    var day = 0
    /// How far to the side the new day comes in from: right for a later
    /// day, left for an earlier one. The old day leaves the other way, so
    /// set it a frame before `day` (`HomeView.select`).
    var slide: CGFloat = 0
    /// The logger covers Home: a lift done there has had its own haptic.
    var covered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var arrival: AnyTransition {
        guard !reduceMotion, slide != 0 else { return .opacity }
        return .asymmetric(insertion: .offset(x: slide).combined(with: .opacity),
                           removal: .offset(x: -slide).combined(with: .opacity))
    }

    var body: some View {
        let grid = self.grid ?? (m.small ? HomeGrid.small : HomeGrid.tall)
        ZStack(alignment: .topLeading) {
            HomeDayCardBody(model: model, m: m, grid: grid, actions: actions, zoom: zoom, pen: pen, covered: covered)
                .id(day)
                .transition(arrival)
        }
        .padding(grid.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutHero()
        .splashArrival(.card)
    }
}

/// What is on the card for one day (`HomeDayCard` draws the hero).
struct HomeDayCardBody: View {
    let model: HomeCardModel
    let m: BruutMetrics
    let grid: HomeGrid
    let actions: HomeCardActions
    var zoom: Namespace.ID? = nil
    var pen = false
    var covered = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabShown) private var tabShown
    @State private var written: CGFloat = 1
    private static var penPlayed = false
    /// The lift a tap is reading in the focus line (card F §4).
    @State private var preview: Int?

    /// How long a preview stays before the focus line goes back to the next.
    static let previewSeconds: Double = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if case .resume = model.key {
                Text(metaText)
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .padding(.top, 6)
                    .accessibilityIdentifier("homeCardMeta")
                if let set = model.workingSet {
                    BruutColor.hair.frame(height: 1).padding(.vertical, grid.line)
                    HomeWorkingSetRow(set: set)
                }
            } else if !model.lineup.isEmpty {
                HomeLineup(lifts: model.lineup, preview: preview, small: m.small, value: grid.value) { id in tapped(id) }
                    .padding(.top, grid.block)
                // A rest day has no lift in focus until one is tapped.
                if focusIndex != nil {
                    Rectangle()
                        .fill(BruutColor.hair)
                        .frame(height: 1)
                        .padding(.top, grid.line)
                        .accessibilityHidden(true)
                    focusLine
                        .padding(.top, grid.line)
                }
            } else if model.free {
                HomeFreeRows(routines: SavedRoutines.shown.map(\.name), programs: TrainingProgram.all.count, m: m,
                             pickProgram: actions.pickProgram, openRoutines: actions.openRoutines)
                    .padding(.top, grid.block / 2)
            } else {
                legacy
            }
            // The rows of a day with no program keep half that space
            // themselves.
            key(top: model.free ? grid.block / 2 : grid.block)
            if case .resume = model.key, !model.lineup.isEmpty {
                DisclosureGroup("Exercises") {
                    HomeLineup(lifts: model.lineup, preview: preview, small: m.small, value: grid.value) { id in tapped(id) }
                        .padding(.top, grid.line)
                    if preview != nil { focusLine.padding(.top, grid.line) }
                }
                .font(BruutFont.text(14, .semibold, type))
                .foregroundStyle(BruutColor.grey1)
                .tint(BruutColor.grey1)
                .frame(minHeight: 44)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A preview goes back to the next lift after 6 s, on leaving Home,
        // or on another tab.
        .task(id: preview) {
            guard preview != nil else { return }
            try? await Task.sleep(for: .seconds(Self.previewSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion)) { preview = nil }
        }
        .onDisappear { preview = nil }
        .onChange(of: tabShown) { _, shown in if !shown { preview = nil } }
        // A lift turning emerald while you watch: the success haptic. Not
        // under the logger, where finishing it has just played one.
        .onChange(of: model.lineup.filter(\.isDone).count) { old, new in
            if new > old, tabShown, !covered { Feel.play(.done, ownTap: false) }
        }
    }

    /// A tap on a glyph previews it; a second tap, or a tap on the lift
    /// already in focus, goes back to the next.
    private func tapped(_ id: Int) {
        Feel.selection()
        let next: Int? = preview == id ? nil : id
        withAnimation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion)) { preview = next }
    }

    /// The lift the focus line reads: the preview, else the model's.
    private var focusIndex: Int? {
        if let preview, model.lineup.indices.contains(preview) { return preview }
        return model.focus.flatMap { model.lineup.indices.contains($0) ? $0 : nil }
    }

    @ViewBuilder
    private var focusLine: some View {
        if let i = focusIndex {
            let lift = model.lineup[i]
            // A superset reads both: its partner beside it.
            let partner: HomeLineupLift? = lift.pair.flatMap { pair in
                model.lineup.first { $0.pair == pair && $0.id != lift.id }
            }
            let first = partner.map { $0.id < lift.id } ?? false
            let reading = i == model.focus && preview == nil
            HomeFocusLine(lift: first ? partner! : lift, partner: partner.map { first ? lift : $0 },
                          record: reading && model.focusRecord,
                          title: reading ? model.focusTitle : nil, small: m.small)
        }
    }

    // MARK: Header

    /// The title and one quiet line at its right: "5 lifts · 29 min", the
    /// red clock while a workout runs, "31 min" when done, "Pull tomorrow ·
    /// 29 min" on a rest day. The line is never cut: beside a longer name
    /// ("Push Day") the title gives up a tenth of its size, and beside one
    /// that still doesn't fit ("Upper Body Strength") the line goes under
    /// it, the title at its full size, as Train's card has it.
    @ViewBuilder
    private var header: some View {
        let size: CGFloat = m.small ? 34 : 40
        if type.isAccessibilitySize {
            stackedHeader(size)
        } else if model.liveSince != nil {
            // The clock is short, and its own width changes as it counts.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title(size)
                Spacer(minLength: 4)
                meta
            }
        } else if metaText.isEmpty {
            title(size)
        } else {
            ViewThatFits(in: .horizontal) {
                headerRow(size)
                headerRow(size * Self.tighterTitle)
                stackedHeader(size)
            }
        }
    }

    /// How much of its size the title keeps to hold the quiet line beside it.
    static let tighterTitle: CGFloat = 0.9

    private func headerRow(_ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title(size)
            Spacer(minLength: 4)
            meta.fixedSize()
        }
    }

    private func stackedHeader(_ size: CGFloat) -> some View {
        // Clear of the tail of a "y" or a "p" in the title.
        VStack(alignment: .leading, spacing: type.isAccessibilitySize ? 14 : 8) {
            title(size)
            meta
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The quiet line: the model's, or for a day with no lineup the old
    /// eyebrow's words in sentence case.
    private var metaText: String {
        if let home = model.homeMeta, !home.isEmpty { return home }
        if !model.meta.isEmpty { return model.meta }
        return model.lineup.isEmpty ? model.eyebrow : ""
    }

    @ViewBuilder
    private var meta: some View {
        if let since = model.liveSince {
            // The time since Start, counting, in red.
            Group {
                if let paused = model.frozenTime {
                    Text(paused)
                } else if Motion.uiTesting {
                    Text("12:40")
                } else {
                    Text(since, style: .timer)
                }
            }
            .font(BruutFont.text(15, .semibold, type))
            .monospacedDigit()
            .foregroundStyle(BruutColor.redText)
            .accessibilityLabel(model.frozenTime == nil ? "Under way" : "Paused")
            .accessibilityIdentifier("homeLiveClock")
        } else if !metaText.isEmpty {
            Text(metaText)
                .font(BruutFont.text(15, .medium, type))
                .monospacedDigit()
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(2)
                .accessibilityIdentifier("homeCardMeta")
        }
    }

    /// A day with no lifts to line up (a day missed, a pause): the coach's
    /// line, the rows, the next workout or the record.
    @ViewBuilder
    private var legacy: some View {
        Group {
            if model.hasCoach {
                coach
                    .padding(.top, 12)
            }
            if !model.rows.isEmpty {
                HomeLiftList(rows: model.rows, limit: HomeLiftList.limit(small: m.small, keyed: hasKey), m: m,
                             openMore: actions.openTitle)
                    .padding(.top, 8)
            }
            if let next = model.next {
                nextRow(next)
                    .padding(.top, 12)
            }
            if let record = model.record {
                recordRow(record)
                    .padding(.top, 12)
            }
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func title(_ size: CGFloat) -> some View {
        let name = model.homeTitle ?? model.title
        let words = HStack(alignment: .center, spacing: 12) {
            Text.tight(name, -0.03 * size)
                .font(BruutFont.wide(size, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .homeInk(HomeInk.title, size: size, type, from: name)
            if model.check {
                BruutDoneDisc(size: 22)
                    .accessibilityLabel("Done")
            }
        }
        .layoutPriority(1)
        if model.opens == .nothing {
            words
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(model.titleID)
        } else {
            Button(action: actions.openTitle) { words.hitSlop44() }
                .buttonStyle(BruutPressStyle())
                .accessibilityHint("Opens the workout")
                .accessibilityIdentifier(model.titleID)
        }
    }

    /// The coach's line: the mark, the sentence, and Why when there's a
    /// reason to show.
    private var sentence: Text {
        let lead = Text(model.coachLead ?? "").foregroundStyle(BruutColor.grey1)
        guard let up = model.coachUp else { return lead }
        return Text("\(lead) \(Text(up).foregroundStyle(BruutColor.green).fontWeight(.bold))\(Text(model.coachTail).foregroundStyle(BruutColor.grey1))")
    }

    @ViewBuilder
    private var coach: some View {
        let lead = model.coachLead ?? ""
        let sentence = self.sentence
        let hasWhy = !model.why.isEmpty
        let line = HStack(alignment: .firstTextBaseline, spacing: 8) {
            BruutLogoMark(width: 16, color: BruutColor.grey2)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                .accessibilityHidden(true)
            (hasWhy
                ? Text("\(sentence) \(Text("Why ›").foregroundStyle(BruutColor.text).fontWeight(.semibold))")
                : sentence)
                .font(BruutFont.text(15, .medium, type))
                .lineLimit(type.isAccessibilitySize ? 6 : 3)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .mask(alignment: .leading) {
                    GeometryReader { g in
                        Rectangle().frame(width: g.size.width * written)
                    }
                }
        }
        .onAppear(perform: write)
        if hasWhy {
            Button(action: actions.why) { line.contentShape(.rect) }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel(lead + (model.coachUp.map { " " + $0 } ?? "") + model.coachTail)
                .accessibilityHint("Shows why")
                .accessibilityIdentifier("homeCoach")
        } else {
            line
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("homeCoach")
        }
    }

    /// S9: the line writes in from the left over 0.4 s, once a launch.
    /// Silent: nobody has touched anything yet.
    private func write() {
        guard pen, !Self.penPlayed, !Motion.uiTesting else { return }
        Self.penPlayed = true
        if reduceMotion {
            return
        }
        written = 0
        withAnimation(.easeOut(duration: 0.4)) { written = 1 }
    }

    private var hasKey: Bool {
        if case .none = model.key { return false }
        return true
    }

    private var hairline: some View {
        Rectangle()
            .fill(BruutColor.hair)
            .frame(height: 1)
            .padding(.leading, m.textColumn)
            .accessibilityHidden(true)
    }

    private func nextRow(_ next: HomeCardNext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            hairline
            Button { if let i = next.index { actions.openNext(i) } } label: {
                HStack(alignment: .center, spacing: 0) {
                    BruutLiftIcon(key: next.icon, size: m.rowIcon, color: BruutColor.grey1)
                        .frame(width: m.textColumn, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(next.eyebrow)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .lineLimit(1)
                        Text("\(Text(next.name).foregroundStyle(BruutColor.text))\(Text(next.detail.isEmpty ? "" : " · " + next.detail).foregroundStyle(BruutColor.grey1))")
                            .font(BruutFont.text(15, .semibold, type))
                            .lineLimit(type.isAccessibilitySize ? 3 : 1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    if next.index != nil {
                        BruutEndChevron(size: 11)
                    }
                }
                .padding(.top, 10)
                .frame(minHeight: m.row)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .disabled(next.index == nil)
            .accessibilityIdentifier("homeNext")
        }
    }

    private func recordRow(_ r: HomeCardRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(BruutColor.hair).frame(height: 1).accessibilityHidden(true)
            Button(action: actions.openRecords) {
                HStack(alignment: .center, spacing: 12) {
                    BruutHangingMedal(size: 26, id: r.id)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New record · " + HomeLiftName.shown(r.lift))
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.gold)
                            .lineLimit(1)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(r.set)
                                .font(BruutFont.wide(22, type))
                                .tracking(-0.03 * 22)
                                .foregroundStyle(BruutColor.gold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if !r.before.isEmpty {
                                Text("was " + r.before)
                                    .font(BruutFont.text(15, .medium, type))
                                    .foregroundStyle(BruutColor.grey1)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        if r.more > 0 {
                            Text("+\(r.more) more \(r.more == 1 ? "record" : "records")")
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey2)
                        }
                    }
                    Spacer(minLength: 4)
                    BruutEndChevron(size: 11)
                }
                .padding(.top, 12)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens your records")
            .accessibilityIdentifier("homeRecord")
        }
    }

    /// The card's key: the red primary for Start and Resume (56 pt, more at
    /// the large sizes), the secondary on the hero for the rest.
    @ViewBuilder
    private func key(top: CGFloat) -> some View {
        let height = max(BruutButton.primaryHeight, type.isAccessibilitySize ? 61 : 56)
        switch model.key {
        case .none:
            EmptyView()
        case .start(let label, let id):
            Button(action: actions.start) { BruutPlayLabel("Start") }
            .buttonStyle(BruutPrimaryStyle(height: height))
            .accessibilityLabel(label)
            // The workout grows out of the key (motion spec S3).
            .workoutZoomSource(zoom)
            .accessibilityIdentifier(id)
            .padding(.top, top)
            .splashArrival(.slot)
        case .resume(let rest):
            Button(action: actions.resume) {
                HStack(spacing: 12) {
                    BruutPlayLabel("Resume")
                    if let rest {
                        Rectangle().fill(BruutColor.ink.opacity(0.35)).frame(width: 1.5, height: 22)
                        HStack(spacing: 4) {
                            Text("rest")
                            Countdown(start: .now, end: rest)
                        }
                        .font(BruutFont.text(16, .semibold, type))
                        .textCase(nil)
                        .monospacedDigit()
                        .tracking(0)
                    }
                }
            }
            .buttonStyle(BruutPrimaryStyle(height: height))
            .accessibilityLabel(rest == nil ? "Resume workout" : "Resume workout, resting")
            .workoutZoomSource(zoom)
            .accessibilityIdentifier("homeResume")
            .padding(.top, top)
        case .anyway:
            Button(action: actions.anyway) { Text("Train anyway") }
                .buttonStyle(BruutSecondaryStyle(height: type.isAccessibilitySize ? height : BruutButton.secondaryHeight, onHero: true))
                .accessibilityLabel("Train anyway")
                .workoutZoomSource(zoom)
                .accessibilityIdentifier("startWorkout")
                .padding(.top, top)
        case .see:
            Button(action: actions.openTitle) { Text("See workout") }
                .buttonStyle(BruutSecondaryStyle(height: type.isAccessibilitySize ? height : BruutButton.secondaryHeight, onHero: true))
                .accessibilityLabel("See workout")
                .accessibilityIdentifier("homeSeeWorkout")
                .padding(.top, top)
        case .empty:
            // A blank workout, and the key says so.
            Button(action: actions.start) { BruutPlayLabel("Start empty") }
            .buttonStyle(BruutPrimaryStyle(height: height))
            .accessibilityLabel("Start empty workout")
            .workoutZoomSource(zoom)
            .accessibilityIdentifier("startWorkout")
            .padding(.top, top)
            .splashArrival(.slot)
        }
    }
}

/// A workout's lifts, the same on Home's card and Train's: a row each with
/// a hairline between, then "+N more" past the limit.
struct HomeLiftList: View {
    let rows: [HomeLiftLine]
    /// Rows before "+N more".
    let limit: Int
    let m: BruutMetrics
    let openMore: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    static let shownRows = 6
    /// The small iPhone's rows under a key: START stays clear of the nav on open.
    static let compactRows = 3

    static func limit(small: Bool, keyed: Bool) -> Int { small && keyed ? compactRows : shownRows }

    var body: some View {
        let shown = Array(rows.prefix(limit))
        let more = rows.count - shown.count
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown) { row in
                if row.id > 0 { hairline }
                HomeLiftRow(row: row, m: m)
            }
            if more > 0 {
                hairline
                Button(action: openMore) {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: m.textColumn, height: 1)
                        Text("+\(more) more")
                            .font(BruutFont.text(13, .semibold, type))
                            .foregroundStyle(BruutColor.grey1)
                        Spacer(minLength: 4)
                        BruutEndChevron(size: 11)
                    }
                    .frame(minHeight: m.more)
                    .hitSlop44()
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel("\(more) more lifts")
                .accessibilityIdentifier("homeLiftsMore")
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(BruutColor.hair)
            .frame(height: 1)
            .padding(.leading, m.textColumn)
            .accessibilityHidden(true)
    }
}

/// One lift: its figure, name and sets, and the weight on the right. On
/// the small iPhone the sets sit on the name's line when both fit, so the
/// key under the rows stays clear of the nav.
struct HomeLiftRow: View {
    let row: HomeLiftLine
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let large = type.isAccessibilitySize
        HStack(alignment: .top, spacing: 0) {
            BruutLiftIcon(key: row.icon, size: m.rowIcon, color: BruutColor.grey1)
                .frame(width: m.textColumn, height: 20, alignment: .leading)
                .padding(.top, 1)
                .accessibilityHidden(true)
            let layout = large
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                if tight {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            name
                            detail
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            name
                            detail
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        detail
                    }
                    if !large { Spacer(minLength: 4) }
                }
                VStack(alignment: large ? .leading : .trailing, spacing: 4) {
                    HStack(spacing: 8) {
                        if row.best {
                            BruutChip(kind: .best)
                        } else if let up = row.up {
                            BruutChip(kind: .up(up))
                        }
                        BruutNumber(value: row.value, unit: row.unit, size: 17,
                                    color: row.best ? BruutColor.gold : BruutColor.text)
                    }
                    if !row.dots.isEmpty {
                        HomeSetDots(done: row.dots)
                            .frame(height: 8)
                    } else if let full = row.full {
                        HStack(spacing: 4) {
                            if row.fullMet { BruutGlyphView(glyph: .check, size: 10, color: BruutColor.green) }
                            Text(full)
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                        }
                    }
                }
            }
        }
        .padding(.vertical, tight ? 4 : 7)
        .frame(minHeight: m.row, alignment: tight ? .center : .top)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeLift-\(row.id)")
    }

    private var tight: Bool { m.small && !type.isAccessibilitySize }

    private var name: some View {
        LiftNameText(row.name)
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.text)
            .lineLimit(type.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(0.8)
    }

    private var detail: some View {
        Text(row.detail)
            .font(BruutFont.text(13, row.bright ? .semibold : .regular, type))
            .foregroundStyle(row.bright ? BruutColor.text : BruutColor.grey1)
            .lineLimit(type.isAccessibilitySize ? 3 : 1)
            .minimumScaleFactor(0.8)
    }
}

/// Why: each lift's target and the reason, as the engine gives it or as
/// the log shows it.
struct HomeWhySheet: View {
    let lines: [HomeWhyLine]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        NavigationStack {
            List {
                ForEach(lines) { l in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(HomeLiftName.shown(l.lift))
                            .font(BruutFont.text(17, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Text(l.target)
                            .font(BruutFont.text(15, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                        Text(l.reason)
                            .font(BruutFont.text(15, .regular, type))
                            .foregroundStyle(BruutColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(BruutColor.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BruutColor.page)
            .navigationTitle("Why these weights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("homeWhyDone")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
