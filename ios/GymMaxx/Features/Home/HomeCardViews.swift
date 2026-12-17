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
        HStack(alignment: .center, spacing: 10) {
            BruutLogoMark(width: m.small ? 28 : 33)
                .accessibilityLabel("Bruut")
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(BruutFont.text(m.small ? 17 : 19, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("homeGreeting")
                if let sub, !sub.isEmpty {
                    Text(sub)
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

/// The day's card: the eyebrow and its meta, the name, the coach's line,
/// the lifts, then the key or the record.
struct HomeDayCard: View {
    let model: HomeCardModel
    let m: BruutMetrics
    let actions: HomeCardActions
    var zoom: Namespace.ID? = nil
    /// The coach's pen writes the line once a launch (motion spec S9).
    var pen = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var written: CGFloat = 1
    private static var penPlayed = false

    var body: some View {
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            eyebrow(large: large)
            title
                .padding(.top, 6)
            if let first = model.first {
                // Build 27: the first lift, big, and the rest as icons.
                HomeFirstLiftBlock(first: first, m: m)
                    .padding(.top, 12)
                if !model.then.isEmpty {
                    HomeThenRow(label: model.thenLabel, lifts: model.then, m: m)
                        .padding(.top, 10)
                }
            } else if model.free {
                HomeFreeRows(routines: SavedRoutines.shown.map(\.name), programs: TrainingProgram.all.count, m: m,
                             pickProgram: actions.pickProgram, openRoutines: actions.openRoutines)
                    .padding(.top, 12)
            } else {
                legacy
            }
            key
        }
        .padding(.horizontal, m.pad)
        .padding(.top, m.pad + 2)
        .padding(.bottom, m.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutSurface()
        .splashArrival(.card)
    }

    /// The card's height for its key: 60 pt (round 3).
    private var keyHeight: CGFloat { 60 }

    /// A day with no lifts to show big (a day missed, a pause): the
    /// coach's line, the rows, the next workout or the record.
    @ViewBuilder
    private var legacy: some View {
        Group {
            if model.hasCoach {
                coach
                    .padding(.top, 6)
            }
            if !model.rows.isEmpty {
                HomeLiftList(rows: model.rows, limit: HomeLiftList.limit(small: m.small, keyed: hasKey), m: m,
                             openMore: actions.openTitle)
                    .padding(.top, 8)
            }
            if let next = model.next {
                nextRow(next)
                    .padding(.top, 10)
            }
            if let record = model.record {
                recordRow(record)
                    .padding(.top, 10)
            }
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func eyebrow(large: Bool) -> some View {
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        let meta = model.homeMeta ?? model.meta
        layout {
            HStack(spacing: 0) {
                BruutEyebrow(text: model.homeEyebrow ?? model.eyebrow, color: model.eyebrowColor)
                if let since = model.liveSince {
                    // "LIVE · 32:14": the time since Start, counting.
                    Text(" · ")
                        .font(BruutFont.text(11, .bold, type))
                        .foregroundStyle(model.eyebrowColor)
                    Text(since, style: .timer)
                        .font(BruutFont.text(11, .bold, type))
                        .monospacedDigit()
                        .foregroundStyle(model.eyebrowColor)
                }
            }
            if !large { Spacer(minLength: 4) }
            if !meta.isEmpty {
                Text(meta)
                    .font(BruutFont.text(13, .medium, type))
                    .monospacedDigit()
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    @ViewBuilder
    private var title: some View {
        let size: CGFloat = m.small ? 30 : 34
        let words = HStack(alignment: .center, spacing: 10) {
            Text(model.homeTitle ?? model.title)
                .font(BruutFont.wide(size, type))
                .tracking(-0.04 * size)
                .foregroundStyle(BruutColor.text)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
            if model.check {
                BruutDoneDisc(size: 22)
                    .accessibilityLabel("Done")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if model.opens == .nothing {
            words
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(model.titleID)
        } else {
            Button(action: actions.openTitle) { words.contentShape(.rect) }
                .buttonStyle(.plain)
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
                .buttonStyle(.plain)
                .accessibilityLabel(lead + (model.coachUp.map { " " + $0 } ?? "") + model.coachTail)
                .accessibilityHint("Shows why")
                .accessibilityIdentifier("homeCoach")
        } else {
            line
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("homeCoach")
        }
    }

    /// S9: the line writes in from the left over 0.4 s, once a launch, and
    /// Raise lands as it finishes.
    private func write() {
        guard pen, !Self.penPlayed, !Motion.uiTesting else { return }
        Self.penPlayed = true
        if reduceMotion {
            return
        }
        written = 0
        withAnimation(.easeOut(duration: 0.4)) { written = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(410))
            Feel.play(.raise, ownTap: false)
        }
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
                        BruutEyebrow(text: next.eyebrow)
                        Text("\(Text(next.name).foregroundStyle(BruutColor.text))\(Text(next.detail.isEmpty ? "" : " · " + next.detail).foregroundStyle(BruutColor.grey1))")
                            .font(BruutFont.text(15, .semibold, type))
                            .lineLimit(type.isAccessibilitySize ? 3 : 1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    if next.index != nil {
                        BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                    }
                }
                .padding(.top, 10)
                .frame(minHeight: m.row)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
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
                        BruutEyebrow(text: "New best · " + r.lift, color: BruutColor.gold)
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
                    BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                }
                .padding(.top, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens your records")
            .accessibilityIdentifier("homeRecord")
        }
    }

    @ViewBuilder
    private var key: some View {
        switch model.key {
        case .none:
            EmptyView()
        case .start(let label, let id):
            Button(action: actions.start) {
                HStack(spacing: 12) {
                    BruutGlyphView(glyph: .play, size: 15, color: BruutColor.ink)
                    Text("START")
                }
            }
            .buttonStyle(BruutRedKeyStyle(height: keyHeight))
            .accessibilityLabel(label)
            // The workout grows out of the key (motion spec S3).
            .workoutZoomSource(zoom)
            .accessibilityIdentifier(id)
            .padding(.top, 14)
            .refreshSlot()
            .splashArrival(.slot)
        case .resume(let rest):
            Button(action: actions.resume) {
                HStack(spacing: 12) {
                    BruutGlyphView(glyph: .play, size: 15, color: BruutColor.ink)
                    Text("RESUME")
                    if let rest {
                        Rectangle().fill(BruutColor.ink.opacity(0.35)).frame(width: 1, height: 22)
                        HStack(spacing: 4) {
                            Text("rest")
                            Countdown(start: .now, end: rest)
                        }
                        .font(BruutFont.text(16, .semibold, type))
                        .monospacedDigit()
                        .tracking(0)
                    }
                }
            }
            .buttonStyle(BruutRedKeyStyle(height: keyHeight))
            .accessibilityLabel(rest == nil ? "Resume workout" : "Resume workout, resting")
            .workoutZoomSource(zoom)
            .accessibilityIdentifier("homeResume")
            .padding(.top, 14)
        case .anyway:
            Button(action: actions.anyway) { greyWords("TRAIN ANYWAY") }
                .buttonStyle(BruutKeyStyle(height: keyHeight, ink: BruutColor.text))
                .accessibilityLabel("Train anyway")
                .workoutZoomSource(zoom)
                .accessibilityIdentifier("startWorkout")
                .padding(.top, 14)
        case .see:
            Button(action: actions.openTitle) { greyWords("SEE WORKOUT") }
                .buttonStyle(BruutKeyStyle(height: keyHeight, ink: BruutColor.text))
                .accessibilityLabel("See workout")
                .accessibilityIdentifier("homeSeeWorkout")
                .padding(.top, 14)
        case .empty:
            Button(action: actions.start) {
                HStack(spacing: 12) {
                    BruutGlyphView(glyph: .play, size: 15, color: BruutColor.ink)
                    Text("START EMPTY WORKOUT")
                }
            }
            .buttonStyle(BruutRedKeyStyle(height: keyHeight))
            .accessibilityLabel("Start empty workout")
            .workoutZoomSource(zoom)
            .accessibilityIdentifier("startWorkout")
            .padding(.top, 14)
            .refreshSlot()
            .splashArrival(.slot)
        }
    }

    /// A grey key's words, as the red key sets its own.
    private func greyWords(_ words: String) -> some View {
        Text(words)
            .font(BruutFont.text(17, .heavy, type))
            .tracking(17 * 0.12)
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
                        BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey2)
                    }
                    .frame(minHeight: m.more)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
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

/// One lift: its figure, name and sets, and the weight on the right.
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(large ? 3 : 1)
                        .minimumScaleFactor(0.8)
                    Text(row.detail)
                        .font(BruutFont.text(13, row.bright ? .semibold : .regular, type))
                        .foregroundStyle(row.bright ? BruutColor.text : BruutColor.grey1)
                        .lineLimit(large ? 3 : 1)
                        .minimumScaleFactor(0.8)
                }
                if !large { Spacer(minLength: 4) }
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
                        HStack(spacing: 4) {
                            ForEach(row.dots.indices, id: \.self) { i in
                                ZStack {
                                    if row.dots[i] {
                                        Circle().fill(BruutColor.green)
                                    } else {
                                        Circle().strokeBorder(BruutColor.grey2, lineWidth: 1.5)
                                    }
                                }
                                .frame(width: 8, height: 8)
                            }
                        }
                        .accessibilityHidden(true)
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
        .padding(.vertical, 7)
        .frame(minHeight: m.row, alignment: .top)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeLift-\(row.id)")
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
                        Text(l.lift)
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
