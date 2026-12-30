import SwiftUI

// Home's header and day card (the week strip is TrnDayStrip.swift's), drawn from `HomeBuild`'s models
// (mockups/app-v1 home.js: HEADER, WEEKPANEL, K1CARD, COACHLINE, LIFTROWS,
// STARTKEY, RECROW).

/// The header's line under the date: the program and its week, which is the
/// way to the program's page, or the greeting, which is only words.
nonisolated struct HomeHeaderLine: Equatable, Sendable {
    let text: String
    /// The program the line opens; nil and it isn't a button.
    var program: String? = nil

    /// "Push Pull Legs · week 3" on a program, else the greeting.
    static func make(program: String?, week: String?, greeting: String) -> HomeHeaderLine {
        guard let program, !program.isEmpty else { return HomeHeaderLine(text: greeting) }
        return HomeHeaderLine(text: [program, week?.lowercased()].compactMap { $0 }.joined(separator: " · "),
                              program: program)
    }
}

/// The header: the red mark, the date over the program's week, the avatar.
struct HomeHeader: View {
    let title: String
    let line: HomeHeaderLine
    let m: BruutMetrics
    /// The program's page.
    let openProgram: () -> Void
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
                if line.program != nil {
                    Button(action: openProgram) {
                        HStack(spacing: 4) {
                            words
                            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
                                .accessibilityHidden(true)
                        }
                        .hitSlop44()
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityLabel(line.text)
                    .accessibilityHint("Opens your program")
                    .accessibilityIdentifier("changeProgram")
                } else if !line.text.isEmpty {
                    words
                }
            }
            .splashArrival(.greeting)
            Spacer(minLength: 8)
            ProfileButton(size: m.avatar)
                .splashArrival(.avatar)
        }
        .frame(minHeight: m.header + 8)
    }

    private var words: some View {
        Text(line.text.replacingOccurrences(of: "week ", with: "week\u{00A0}"))
            .font(BruutFont.text(15, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .lineLimit(type.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.8)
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
    var quickLog: () -> Void = {}
    /// Another day's keys.
    var trainNow: () -> Void = {}
    var openProgram: () -> Void = {}
    /// VoiceOver's flick on the title: the day after (true) or before. Nil
    /// where the day can't be swiped.
    var turnDay: ((Bool) -> Void)? = nil

    /// The same, but a press does nothing while `takes` says no: a finger
    /// that swipes the card has pressed none of its keys.
    func unless(swiping takes: @escaping () -> Bool) -> HomeCardActions {
        func held(_ act: @escaping () -> Void) -> () -> Void { { if takes() { act() } } }
        var a = self
        a.start = held(start)
        a.resume = held(resume)
        a.anyway = held(anyway)
        a.openTitle = held(openTitle)
        a.openRecords = held(openRecords)
        let next = openNext
        a.openNext = { i in if takes() { next(i) } }
        a.why = held(why)
        a.pickProgram = held(pickProgram)
        a.openRoutines = held(openRoutines)
        a.quickLog = held(quickLog)
        a.trainNow = held(trainNow)
        a.openProgram = held(openProgram)
        return a
    }
}

/// The day's card, Home's one hero (build 32): the title, red over the Start
/// that opens it and white on any other day, and one quiet line at its right, the coach's line over a day to do, then every lift as a
/// named row (`HomeLiftRows`) and the key. No caps labels on it: the rows'
/// ticks and the done disc say what TODAY and DONE used to. A day with no
/// lifts (a day missed, a pause, no program) draws the coach's line or its
/// own rows instead.
struct HomeDayCard: View {
    let model: HomeCardModel
    let m: BruutMetrics
    /// The card's spaces. Onboarding's last step, which gives none, takes
    /// the drawing's or the small iPhone's.
    var grid: HomeGrid? = nil
    let actions: HomeCardActions
    var zoom: Namespace.ID? = nil
    /// The coach's pen writes the line once a launch (motion spec S9), on a
    /// day with no lifts. Over the rows the line is simply there.
    var pen = false
    /// The day on the card. Where one card shows every day (`HomeStillCard`)
    /// the hero stays where it is and what is on it fades to the next.
    var day = 0
    /// The card that counts: in the middle of the pager. Only it is the
    /// logger's zoom, plays a haptic and arrives with the splash.
    var front = true
    /// The pager the card is one of seven in, which gives it its height and
    /// its grey; nil for a card on its own.
    var pager: HomePager? = nil
    /// VoiceOver's focus goes by it (`HomeTitleTurn`), in the pager or not.
    var focus: HomePager? = nil
    /// The logger covers Home: a lift done there has had its own haptic.
    var covered = false

    var body: some View {
        let grid = self.grid ?? (m.small ? HomeGrid.small : HomeGrid.tall)
        ZStack(alignment: .topLeading) {
            HomeDayCardBody(model: model, m: m, grid: grid, actions: actions, zoom: zoom, pen: pen, day: day, front: front,
                            pager: pager, focus: focus, covered: covered)
                .id(day)
                .transition(.opacity)
        }
        .padding(grid.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { HomeCardGround(day: day, pager: pager) }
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
    var day = 0
    var front = true
    var pager: HomePager? = nil
    var focus: HomePager? = nil
    var covered = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabShown) private var tabShown
    @State private var written: CGFloat = 1
    private static var penPlayed = false

    /// Where this card's key grows into the logger from: the workout's own id
    /// on the card in the middle, one of its own on the others.
    private var zoomID: String { front ? WorkoutZoom.id : WorkoutZoom.id + "-\(day)" }

    var body: some View {
        // The key stands at the card's foot, however tall the pager makes it.
        // Over the lifts, or over Exercises, it is one of the other parts.
        let atFoot = HomeCardRules.keyAtFoot(model, large: type.isAccessibilitySize)
        let gap = HomeCardRules.overKey(model, grid)
        HomeCardFit(day: day, pager: pager, pad: grid.pad, gap: atFoot ? gap : 0, upper: upper(atFoot: atFoot), foot: foot(atFoot, gap))
            // A lift getting its tick while you watch: the success haptic. Not
            // under the logger, where finishing it has just played one.
            .onChange(of: model.liftsDone) { old, new in
                if new > old, front, tabShown, !covered { Feel.play(.done, ownTap: false) }
            }
    }

    @ViewBuilder
    private func foot(_ atFoot: Bool, _ gap: CGFloat) -> some View {
        if atFoot { key(top: gap) }
    }

    private func upper(atFoot: Bool) -> some View {
        let first = HomeCardRules.startsFirst(model, large: type.isAccessibilitySize)
        return VStack(alignment: .leading, spacing: 0) {
            header
            if first { key(top: grid.foot) }
            if case .resume = model.key {
                Text(quiet())
                    .font(BruutFont.text(15, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .monospacedDigit()
                    .padding(.top, grid.lead)
                    .accessibilityIdentifier("homeCardMeta")
                if let set = model.workingSet {
                    BruutColor.hair.frame(height: 1).padding(.vertical, grid.line)
                    HomeWorkingSetRow(set: set, names: HomeGrid.names)
                }
            } else if !model.lifts.isEmpty {
                HomeLiftRows(rows: model.lifts, grid: grid, front: front)
                    .padding(.top, first ? grid.lead : 0)
            } else if model.free {
                HomeFreeRows(routines: SavedRoutines.shown.map(\.name), programs: TrainingProgram.all.count,
                             hasLogs: !TrainingLog.logs.isEmpty, m: m, pickProgram: actions.pickProgram,
                             openRoutines: actions.openRoutines, quickLog: actions.quickLog)
                    .padding(.top, grid.block / 2)
            } else {
                legacy
            }
            if !first, !atFoot { key(top: HomeCardRules.overKey(model, grid)) }
            if case .resume = model.key, !model.lifts.isEmpty {
                DisclosureGroup("Exercises") {
                    HomeLiftRows(rows: model.lifts, grid: grid, all: true)
                        .padding(.top, grid.lead)
                }
                .font(BruutFont.text(14, .semibold, type))
                .foregroundStyle(BruutColor.grey1)
                .tint(BruutColor.grey1)
                .frame(minHeight: 44)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header

    /// The title and one quiet line at its right: "5 lifts · 29 min", the
    /// red clock while a workout runs, "31 min" when done, "Pull tomorrow ·
    /// 29 min" on a rest day. The line is never cut: beside a longer name
    /// ("Push Day") the title gives up a tenth of its size, and beside one
    /// that still doesn't fit ("Upper Body Strength") the line goes under
    /// it, the title at its full size. The coach's line is under both, and
    /// gives its place up to a quiet line that went under.
    @ViewBuilder
    private var header: some View {
        let size: CGFloat = m.small ? 34 : 40
        if type.isAccessibilitySize {
            over(coached: false) { stackedHeader(size, quiet(under: true, large: true)) }
        } else if model.liveSince != nil {
            // The clock is short, and its own width changes as it counts.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title(size)
                Spacer(minLength: 4)
                meta("")
            }
        } else {
            let coached = HomeCardRules.showsCoach(model, small: m.small)
            let words = quiet()
            if words.isEmpty {
                over(coached: coached) { title(size) }
            } else {
                ViewThatFits(in: .horizontal) {
                    over(coached: coached) { headerRow(size, words) }
                    over(coached: coached) { headerRow(size * Self.tighterTitle, words) }
                    over(coached: false) { stackedHeader(size, quiet(under: true)) }
                }
            }
        }
    }

    /// What stands over the lifts: the title's row, then the coach's line.
    private func over<Row: View>(coached: Bool, @ViewBuilder _ row: () -> Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            row()
            if coached {
                // The title's row alone says what fits: the line gives no
                // width of its own, and a caution wraps.
                coach
                    .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .padding(.top, grid.lead)
            }
        }
        .padding(.bottom, HomeCardRules.overLifts(model, grid, coached: coached, large: type.isAccessibilitySize))
    }

    /// How much of its size the title keeps to hold the quiet line beside it.
    static let tighterTitle: CGFloat = 0.9

    private func headerRow(_ size: CGFloat, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title(size)
            Spacer(minLength: 4)
            meta(words).fixedSize()
        }
    }

    private func stackedHeader(_ size: CGFloat, _ words: String) -> some View {
        // Clear of the tail of a "y" or a "p" in the title.
        VStack(alignment: .leading, spacing: type.isAccessibilitySize ? 14 : 8) {
            title(size)
            meta(words)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quiet(under: Bool = false, large: Bool = false) -> String {
        HomeCardRules.quiet(model, small: m.small, under: under, large: large)
    }

    @ViewBuilder
    private func meta(_ words: String) -> some View {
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
        } else if !words.isEmpty {
            Text(words)
                .font(BruutFont.text(15, .medium, type))
                .monospacedDigit()
                .foregroundStyle(BruutColor.grey1)
                .lineLimit(2)
                .accessibilityIdentifier("homeCardMeta")
        }
    }

    /// A day with no lifts to list (a day missed, a pause): the coach's
    /// line, the next workout or the record.
    @ViewBuilder
    private var legacy: some View {
        Group {
            if model.hasCoach {
                coach
                    .padding(.top, 12)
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
                .foregroundStyle(HomeCardRules.titleIsRed(model) ? BruutColor.red : BruutColor.text)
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
                .modifier(HomeTitleTurn(day: day, pager: focus, turn: actions.turnDay))
                .accessibilityIdentifier(model.titleID)
        } else {
            Button(action: actions.openTitle) { words.hitSlop44() }
                .buttonStyle(BruutPressStyle())
                .accessibilityHint(model.opens == .calendar ? "Opens the calendar" : "Opens the workout")
                .modifier(HomeTitleTurn(day: day, pager: focus, turn: actions.turnDay))
                .accessibilityIdentifier(model.titleID)
        }
    }

    /// The coach's line: the mark, the sentence, and Why at the right end
    /// when there's a reason to show. One line; a caution may take two.
    @ViewBuilder
    private var coach: some View {
        let large = type.isAccessibilitySize
        let hasWhy = !model.why.isEmpty
        // Its words start where the lifts' names do.
        let line = HStack(alignment: .firstTextBaseline, spacing: HomeGrid.names - HomeGrid.mark) {
            BruutLogoMark(width: HomeGrid.mark, color: BruutColor.grey2)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
                .accessibilityHidden(true)
            if large {
                VStack(alignment: .leading, spacing: 4) {
                    sentence
                    if hasWhy { whyWord }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    sentence
                    Spacer(minLength: 0)
                    if hasWhy { whyWord }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear(perform: write)
        if hasWhy {
            Button(action: actions.why) { line.hitSlop44() }
                .buttonStyle(BruutPressStyle())
                .accessibilityLabel(model.coachLead ?? "")
                .accessibilityHint("Shows why")
                .accessibilityIdentifier("homeCoach")
        } else {
            line
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("homeCoach")
        }
    }

    private var sentence: some View {
        Text(model.coachLead ?? "")
            .font(BruutFont.text(15, .medium, type))
            .foregroundStyle(BruutColor.grey1)
            .lineLimit(HomeCardRules.coachLines(model, type))
            .minimumScaleFactor(0.85)
            .fixedSize(horizontal: false, vertical: true)
            .mask(alignment: .leading) {
                GeometryReader { g in
                    Rectangle().frame(width: g.size.width * written)
                }
            }
    }

    private var whyWord: some View {
        HStack(spacing: 4) {
            Text("Why")
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .fixedSize()
            BruutEndChevron(size: 10, color: BruutColor.text)
        }
    }

    /// S9: the line writes in from the left over 0.4 s, once a launch.
    /// Silent: nobody has touched anything yet.
    private func write() {
        guard pen, front, model.lifts.isEmpty, !Self.penPlayed, !Motion.uiTesting else { return }
        Self.penPlayed = true
        if reduceMotion {
            return
        }
        written = 0
        withAnimation(.easeOut(duration: 0.4)) { written = 1 }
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
        // At the accessibility sizes the red key is taller and its word stops
        // growing where it still fits beside the triangle.
        let red = type.isAccessibilitySize ? HomeGrid.largeKey : BruutButton.primaryHeight
        let quiet = type.isAccessibilitySize ? 61 : BruutButton.secondaryHeight
        switch model.key {
        case .none:
            EmptyView()
        case .start(let label, let id):
            Button(action: actions.start) { BruutPlayLabel("Start") }
            .buttonStyle(BruutPrimaryStyle(height: red))
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .accessibilityLabel(label)
            // The workout grows out of the key (motion spec S3).
            .workoutZoomSource(zoom, id: zoomID)
            .accessibilityIdentifier(id)
            .padding(.top, top)
            .splashArrival(front ? .slot : nil)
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
            .buttonStyle(BruutPrimaryStyle(height: red))
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .accessibilityLabel(rest == nil ? "Resume workout" : "Resume workout, resting")
            .workoutZoomSource(zoom, id: zoomID)
            .accessibilityIdentifier("homeResume")
            .padding(.top, top)
        case .anyway:
            Button(action: actions.anyway) { Text("Train anyway") }
                .buttonStyle(BruutSecondaryStyle(height: quiet, onHero: true))
                .accessibilityLabel("Train anyway")
                .workoutZoomSource(zoom, id: zoomID)
                .accessibilityIdentifier("startWorkout")
                .padding(.top, top)
        case .see:
            Button(action: actions.openTitle) { Text("See workout") }
                .buttonStyle(BruutSecondaryStyle(height: quiet, onHero: true))
                .accessibilityLabel("See workout")
                .accessibilityIdentifier("homeSeeWorkout")
                .padding(.top, top)
        case .empty:
            // It opens the page where you pick the lifts first; the
            // logger grows out of that page's own Start.
            Button(action: actions.start) { BruutPlayLabel("Start empty") }
            .buttonStyle(BruutPrimaryStyle(height: red))
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .accessibilityLabel("Start empty workout")
            .accessibilityHint("Pick lifts first")
            .accessibilityIdentifier("startWorkout")
            .padding(.top, top)
            .splashArrival(front ? .slot : nil)
        case .trainNow:
            Button(action: actions.trainNow) { Text("Train now") }
                .buttonStyle(BruutSecondaryStyle(height: quiet, onHero: true))
                .accessibilityLabel("Train now: \(model.title)")
                .workoutZoomSource(zoom, id: zoomID)
                .accessibilityIdentifier("trainNow")
                .padding(.top, top)
        case .program:
            Button(action: actions.openProgram) { Text("View program") }
                .buttonStyle(BruutSecondaryStyle(height: quiet, onHero: true))
                .accessibilityIdentifier("trainViewProgram")
                .padding(.top, top)
        }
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
