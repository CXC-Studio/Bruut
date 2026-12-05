import SwiftUI

/// After the last set, in the board language. Top to bottom: the header
/// board (the workout's name and time, TRAINED in green with the closed
/// ring, and the workout's set track), the totals, the records (the gold
/// plate drops onto NEW RECORD), every lift against last time, what it
/// worked, the badges it earned, the week, what's next time, and where it
/// was saved. A session of one or two sets says SAVED in steel instead, with
/// no celebration. DONE is the one primary action. Every number comes from
/// the summary worked out when the workout was finished; nothing is filled
/// in when it's missing. No confetti, no glow, nothing looping, and nothing
/// to wait for: everything but the award is there at once, and the award
/// never blocks a tap.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sharing = false
    @State private var showsMuscles = false
    @State private var copied = false
    /// The summary and the report, kept the first time the screen shows, so
    /// closing it (which loads the next plan into the session) can't change
    /// what's on screen while it goes.
    @State private var kept: Kept?
    /// The entrance (haptic, roll-up, award) has run. It runs once, not again
    /// when the share card closes.
    @State private var entered = false
    /// The numbers have rolled up once; they stay still after that.
    @State private var rolled = false
    // The award's fall. UI tests start it where it lands.
    @State private var plateDrop: CGFloat = Motion.uiTesting ? 0 : -140
    @State private var plateSquash: CGFloat = 1
    @State private var plateOpacity: Double = Motion.uiTesting ? 1 : 0
    @State private var recordTextShown = Motion.uiTesting
    /// The entrance, and the award's landing when there is one, are done:
    /// only then may a newly earned badge's moment show, so it never
    /// covers the record plate.
    @State private var badgesReady = false

    private struct Kept {
        let summary: WorkoutSummary
        let report: CompletionReport
        /// What the Stories cards show, from the same summary and report.
        let story: StoryWorkout
        /// The workout's shape: a segment per set, by lift.
        let track: SetTrack
        /// Sets ticked, and sets the workout had.
        let setsDone: Int
        let setsPlanned: Int
        /// The volume of the last workout with the same name, when there is one.
        let lastVolume: Int?
        /// Lift badges this workout earned.
        let badges: [LiftBadge]
    }

    private var current: Kept {
        if let kept { return kept }
        let summary = session.summary ?? .empty
        let report = CompletionReport.make(lifts: session.lifts, sets: session.sets,
                                           programLifts: session.programLifts)
        let story = StoryWorkout.finished(summary: summary, report: report, lifts: session.lifts, sets: session.sets)
        let lists: [[SetEntry]] = session.lifts.map { (lift: Lift) -> [SetEntry] in session.sets[lift.id] ?? [] }
        let track = SetTrack(lifts: lists.map { (list: [SetEntry]) -> [SetTrack.Segment] in
            list.map { (e: SetEntry) -> SetTrack.Segment in
                e.done ? (e.isRecord ? .record : .done) : .todo
            }
        })
        let planned = lists.reduce(0) { $0 + $1.count }
        let done = lists.reduce(0) { $0 + $1.filter(\.done).count }
        let began = session.startedAt ?? summary.finished.addingTimeInterval(-summary.duration)
        return Kept(summary: summary, report: report, story: story, track: track,
                    setsDone: done, setsPlanned: planned,
                    lastVolume: Self.lastVolume(name: summary.name, before: began),
                    badges: Self.earned(since: began))
    }

    /// Numbers roll up once, together, in about half a second.
    private static let roll = Motion.glide

    var body: some View {
        let k = current
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    header(k)
                    totals(k)
                    if let plate = k.report.plate {
                        records(plate, others: k.report.otherRecords)
                    }
                    lifts(k.report)
                    if k.summary.sets > 0 { muscles(k.story) }
                    if !k.badges.isEmpty { badges(k.badges) }
                    week
                    if !k.report.next.isEmpty {
                        nextTime(k.report.next)
                    }
                    savedLine
                    if session.healthSave == .failed { notSavedCard }
                }
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            actions(k)
        }
        .sprintScreen()
        // The red wash comes back to close the workout.
        .background { DayWash(rest: false, height: 520) }
        .bruutBackground()
        .sheet(isPresented: $sharing) {
            ShareCardView(workout: k.story)
                .bruutSheet()
        }
        .sheet(isPresented: $showsMuscles) {
            // Done is a cover outside the tab stacks: the map gets its own.
            NavigationStack {
                MusclesView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { showsMuscles = false }
                                .accessibilityIdentifier("doneMusclesClose")
                        }
                    }
            }
            .environment(session)
            .bruutSheet()
        }
        .onAppear {
            if kept == nil { kept = k }
        }
        .task {
            await enter(hasPlate: k.report.plate != nil, short: k.summary.sets <= 2)
            badgesReady = true
        }
        .task { await markRolled() }
        // Badges this workout earned, after the screen (and its award) has
        // landed, and never over the share card or the muscle map.
        .badgeMoments(badgesReady ? LiftBadge.all.map(\.info) : [], ready: badgesReady && !sharing && !showsMuscles)
    }

    // MARK: Header

    /// "Fri, Dec 4 · Push Day", then the state on a black-32% chip: a green
    /// disc and Trained (white) with "20 of 20 sets", or Saved in grey for a
    /// short session. VoiceOver reads the whole summary here first.
    private func header(_ k: Kept) -> some View {
        let s = k.summary
        let short = s.sets <= 2
        return VStack(alignment: .leading, spacing: Space.g3) {
            Text("\(Day.header(s.finished)) · \(name(s))")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(minHeight: Space.minHit, alignment: .leading)
            HStack(spacing: 6) {
                if short {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.white)
                        .frame(width: 16, height: 16)
                        .background(Color.white.opacity(0.2), in: .circle)
                    Text("Saved").font(.footnote.weight(.semibold)).foregroundStyle(Color.white)
                    Text("· \(shortLine(s))").font(.footnote.weight(.medium)).foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    GreenTick(size: 16)
                    Text("Trained").font(.footnote.weight(.semibold)).foregroundStyle(Color.white)
                    Text("· \(k.setsDone) of \(k.setsPlanned) \(k.setsPlanned == 1 ? "set" : "sets")")
                        .font(.footnote.weight(.medium)).foregroundStyle(Color.white.opacity(0.75))
                        .monospacedDigit()
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(height: 30)
            .background(Color.black.opacity(0.32), in: .capsule)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary(s))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("doneHeader")
    }

    private func name(_ s: WorkoutSummary) -> String {
        s.name.isEmpty ? "Workout" : s.name
    }

    /// "Wed, Dec 2 · 6:42 PM"
    private func dateLine(_ s: WorkoutSummary) -> String {
        "\(Day.header(s.finished)) · \(s.finished.formatted(date: .omitted, time: .shortened))"
    }

    private func liftsWord(_ s: WorkoutSummary) -> String {
        "\(s.liftsDone) \(s.liftsDone == 1 ? "lift" : "lifts")"
    }

    /// "2 sets, 6 min. Saved to your log."
    private func shortLine(_ s: WorkoutSummary) -> String {
        Voice.short(sets: s.sets, minutes: s.minutesText)
    }

    private func spokenSummary(_ s: WorkoutSummary) -> String {
        let minutes = s.duration < 60 ? "under a minute" : "\(Int((s.duration / 60).rounded())) minutes"
        let state = s.sets <= 2 ? "Short session saved" : "Trained"
        var out = "\(state). \(name(s)), \(dateLine(s)). \(minutes), \(s.setsText), \(s.liftsText), \(s.volume.grouped) pounds lifted"
        if !s.records.isEmpty { out += ", \(s.recordsText)" }
        return out + "."
    }

    // MARK: Totals

    /// The weight moved as the one huge number, how it compares with the
    /// last workout of the same name in a sentence, then minutes, sets,
    /// lifts and records (gold) in one row.
    private func totals(_ k: Kept) -> some View {
        let s = k.summary
        return VStack(alignment: .leading, spacing: Space.g3) {
            heroVolume(s, last: k.lastVolume)
            StatsRow(stats: stats(s))
                .accessibilityIdentifier("doneProgress")
        }
        .padding(.bottom, Space.g2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneTiles")
    }

    private func stats(_ s: WorkoutSummary) -> [AheadStat] {
        var out = [AheadStat(value: s.minutesText, word: "min"),
                   AheadStat(value: "\(s.sets)", word: s.sets == 1 ? "set" : "sets"),
                   AheadStat(value: "\(s.liftsDone)", word: s.liftsDone == 1 ? "lift" : "lifts")]
        if !s.records.isEmpty {
            out.append(AheadStat(value: "\(s.records.count)", word: s.records.count == 1 ? "record" : "records", gold: true))
        }
        return out
    }

    /// "21,340" rolling up once, then "lb moved. 1,120 lb more than last
    /// Push Day."
    private func heroVolume(_ s: WorkoutSummary, last: Int?) -> some View {
        let value = s.volume.grouped
        return VStack(alignment: .leading, spacing: Space.g1) {
            RollNumber(value, from: rolled ? nil : RollNumber.zeroed(value), font: .wide(.number),
                       color: Color.white, animation: Self.roll)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(volumeSentence(s, last: last))
                .font(.body.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenVolume(s, last: last))
        .accessibilityIdentifier("doneVolume")
    }

    private func volumeSentence(_ s: WorkoutSummary, last: Int?) -> String {
        guard let last else { return "lb moved." }
        let d = s.volume - last
        if d > 0 { return "lb moved. \(d.grouped) lb more than last \(name(s))." }
        if d < 0 { return "lb moved. \((-d).grouped) lb under last \(name(s))." }
        return "lb moved. The same as last \(name(s))."
    }

    private func spokenVolume(_ s: WorkoutSummary, last: Int?) -> String {
        var out = "Volume, \(s.volume.grouped) pounds"
        if let last {
            let d = s.volume - last
            if d > 0 { out += ", up \(d.grouped) on last time" }
            if d < 0 { out += ", \((-d).grouped) under last time" }
            if d == 0 { out += ", the same as last time" }
        }
        return out
    }

    // MARK: Records

    /// The record tile: the gold plate (the award drops onto it), NEW
    /// RECORD in gold caps, the lift, and the set against the best it beat
    /// in gold; then the other records as rows. Only with a real record.
    private func records(_ plate: CompletionReport.RecordRow, others: [CompletionReport.RecordRow]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.g3) {
                GoldPlateView(compact: true)
                    .frame(width: 48, height: 48)
                    .scaleEffect(x: 1 + (1 - plateSquash) * 0.6, y: plateSquash, anchor: .bottom)
                    .offset(y: plateDrop)
                    .opacity(plateOpacity)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: others.isEmpty ? "New record" : "New record · \(others.count + 1) today", color: Sprint.gold)
                    Text(plate.lift)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text("\(plate.set) · \(plate.was)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Sprint.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("New record: \(plate.lift), \(plate.set). \(plate.line)")
            .accessibilityIdentifier("donePlate")

            if !others.isEmpty {
                VStack(spacing: 0) {
                    TileRule()
                    ForEach(Array(others.enumerated()), id: \.offset) { i, r in
                        recordRow(r, divider: i < others.count - 1)
                            .accessibilityIdentifier("doneRecordRow-\(i)")
                    }
                }
                .opacity(recordTextShown ? 1 : 0)
            }
        }
        .aheadTile()
    }

    /// "Seated OHP · was 140 × 8 · 140 lb × 9", the plate on the left and
    /// the set in gold.
    private func recordRow(_ r: CompletionReport.RecordRow, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            BoardPlate(size: 16)
            Text(r.lift)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: Space.g2)
            Text(r.was)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(r.set)
                .wide(.small)
                .foregroundStyle(Sprint.gold)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Record: \(r.lift), \(r.set). \(r.line)")
    }

    // MARK: Lifts

    /// One lift row per lift: sets × reps, the top weight, and on the right
    /// how it went against the last real session. Skipped lifts come last.
    private func lifts(_ r: CompletionReport) -> some View {
        let firstRecord = r.rows.firstIndex(where: \.record)
        return VStack(spacing: 0) {
            TileHead(title: "Each lift against last time")
            ForEach(Array(r.rows.enumerated()), id: \.offset) { i, row in
                liftRow(row, divider: i < r.rows.count - 1)
                    .accessibilityIdentifier(i == firstRecord ? "doneRecord" : "doneLift-\(i)")
            }
        }
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneReceipt")
    }

    private func liftRow(_ row: CompletionReport.LiftRow, divider: Bool) -> some View {
        HStack(spacing: 0) {
            AheadLiftRow(name: row.lift, glyph: row.glyph, scheme: row.scheme, weight: row.top, unit: row.unit,
                         inline: true, record: row.record)
                .opacity(row.skipped ? 0.55 : 1)
            trendMark(row)
                .frame(minWidth: 40, alignment: .trailing)
                .padding(.trailing, 14)
        }
        .overlay(alignment: .bottom) {
            if divider { TileRule().padding(.leading, 56) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(row))
    }

    /// The change against last time: a green ▲ and "+5" when up, a muted
    /// ▼ when down, "=" when the same, FIRST the first time; the gold plate
    /// on a record lift. The words carry the meaning, not the colour.
    @ViewBuilder
    private func trendMark(_ row: CompletionReport.LiftRow) -> some View {
        if row.skipped {
            Text("skipped")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
                .fixedSize()
        } else if row.record {
            BoardPlate(size: 16)
        } else if let t = row.trend {
            switch t.kind {
            case .up:
                arrowed(t.short, up: true)
            case .down:
                arrowed(t.short, up: false)
            case .same:
                Text("Same")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
            case .first:
                StateTag(text: "First", tint: Color.white.opacity(0.12))
            }
        }
    }

    private func arrowed(_ short: String, up: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.system(size: 8, weight: .black))
            Text(short)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(up ? Sprint.done : Sprint.muted)
        .fixedSize()
    }

    private func spoken(_ row: CompletionReport.LiftRow) -> String {
        guard let best = row.best else { return "\(row.lift), skipped" }
        var out = row.lift
        if row.record { out += ", new record" }
        out += ", \(row.setsText), best \(best)"
        if let trend = row.trend { out += ", \(trend.spoken)" }
        return out
    }

    // MARK: Muscles

    /// The Home muscles board in small: this workout on the front and back
    /// figure, and the four muscles it worked most. Opens the muscle map in
    /// a sheet.
    private func muscles(_ story: StoryWorkout) -> some View {
        let top = Array(story.trainedMuscles.prefix(4))
        return Button { showsMuscles = true } label: {
            VStack(spacing: 0) {
                BoardHeader {
                    Text("See what it worked").boardTag()
                } trailing: {
                    HStack(spacing: 4) {
                        Text("Open map")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                }
                HStack(alignment: .center, spacing: Space.g4) {
                    HStack(spacing: Space.g2) {
                        StoryMuscleFigure(side: .front, sets: story.muscles)
                        StoryMuscleFigure(side: .back, sets: story.muscles)
                    }
                    .frame(height: 150)
                    VStack(alignment: .leading, spacing: Space.g2) {
                        ForEach(top.indices, id: \.self) { i in
                            muscleLine(top[i].muscle.name, sets: top[i].sets)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
            }
            .boardCard()
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenMuscles(top))
        .accessibilityHint("Opens the muscle map")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("doneMuscles")
    }

    private func muscleLine(_ name: String, sets: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: Space.g2)
            Text(MuscleShade.setsText(sets))
                .font(.numeralStat)
                .foregroundStyle(Color.white)
            Text(sets == 1 ? "set" : "sets")
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
        }
    }

    private func spokenMuscles(_ top: [(muscle: Muscle, sets: Double)]) -> String {
        guard !top.isEmpty else { return "See what it worked" }
        let list = top.map { "\($0.muscle.name) \(MuscleShade.setsText($0.sets)) sets" }.joined(separator: ", ")
        return "See what it worked: \(list)"
    }

    // MARK: Badges

    /// A row per lift badge this workout earned, with its medal. The earn
    /// moment itself comes from `.badgeMoments` above.
    private func badges(_ list: [LiftBadge]) -> some View {
        Board("Badges") {
            Text("Earned today")
                .boardTag(14)
                .foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, b in
                    badgeRow(b, divider: i < list.count - 1)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneBadges")
    }

    private func badgeRow(_ b: LiftBadge, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            LiftMedal(badge: b, size: 44, showsProgress: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(b.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                if let earned = b.earned {
                    Text(earned)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(b.info.spoken)
    }

    /// Lift badges earned from this workout on: the rules date a badge by
    /// the log entry that earned it, which for this workout is its start.
    private static func earned(since began: Date) -> [LiftBadge] {
        let from = began.addingTimeInterval(-60)
        return LiftBadge.all
            .filter { b in
                guard !b.locked, let on = b.earnedOn else { return false }
                return on >= from
            }
            .sorted { ($0.earnedOn ?? .distantPast) < ($1.earnedOn ?? .distantPast) }
    }

    /// The last workout with this name before this one, from the log.
    private static func lastVolume(name: String, before began: Date) -> Int? {
        guard !name.isEmpty else { return nil }
        let cutoff = began.addingTimeInterval(-1)
        let last = TrainingLog.logs
            .filter { ($0.name == name) && ($0.date < cutoff) }
            .max { $0.date < $1.date }
        return last?.volume
    }

    // MARK: Week

    /// The week as squares, then the days trained against the target.
    private var week: some View {
        let s = TrainingLog.summary()
        let done = s.current?.sessions ?? 0
        let target = max(1, s.current?.target ?? TrainingLog.target)
        let left = max(0, target - done)
        let locked = session.lockedWeek
        // "Week done." or "Record week." once the target's met (and the
        // streak it locked), "Two more by Sunday." until then.
        let detail: String
        if left == 0 {
            let verdict = Voice.weekVerdict(done: done, target: target, records: Self.recordsThisWeek())
            detail = locked.map { "\(verdict) \(Voice.streak($0))." } ?? verdict
        } else {
            detail = Voice.bySunday(left: left)
        }
        return Board("This week") {
            Text(Voice.streak(s.streak))
                .boardTag(14)
                .foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                WeekSquares(days: weekSquares)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(done) of \(target)")
                        .font(.numeralStat)
                        .foregroundStyle(Color.white)
                    Text(detail)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(left == 0 ? Sprint.done : Sprint.muted)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week, \(done) of \(target) days. \(detail)")
        .accessibilityIdentifier("doneStreak")
    }

    /// Records set this calendar week, from the log.
    private static func recordsThisWeek() -> Int {
        let cal = TrainingLog.calendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return 0 }
        return TrainingLog.logs.filter { week.contains($0.date) }.reduce(0) { $0 + $1.records.count }
    }

    /// The same week Home shows: trained, record and rest days, today outlined.
    private var weekSquares: [WeekSquare] {
        let rest = (TrainingLog.defaults.array(forKey: TrainingLog.restDaysKey) as? [Double] ?? [])
            .map { Date(timeIntervalSince1970: $0) }
        let days = HomeWeekDay.week(logs: TrainingLog.logs, restDays: rest, now: .now, calendar: TrainingLog.calendar)
        return days.enumerated().map { (pair: (offset: Int, element: HomeWeekDay)) -> WeekSquare in
            WeekSquare(id: pair.offset, letter: pair.element.letter, kind: Self.square(pair.element.kind),
                       isToday: pair.element.isToday)
        }
    }

    private static func square(_ k: HomeWeekDay.Kind) -> WeekSquare.Kind {
        switch k {
        case .trained: .trained
        case .record: .record
        case .rest: .rest
        case .open: .open
        case .today: .today
        case .future: .future
        }
    }

    // MARK: Next time

    /// What progression will start each lift on next time, as lift rows
    /// with the suggested weight. A suggestion, and only for lifts trained
    /// today that the progression rule covers.
    private func nextTime(_ lines: [CompletionReport.NextLine]) -> some View {
        Board("Next time") {
            Text("Suggested")
                .boardTag(14)
                .foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, n in
                    LiftRow(name: n.lift, glyph: n.glyph, scheme: "\(n.verdict) · \(n.scheme)", weight: n.top,
                            unit: n.unit, divider: i < lines.count - 1,
                            spoken: "\(n.lift), suggested next time: \(n.text)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneNext")
    }

    // MARK: Saving

    /// Where the workout went, in plain text. Apple Health's answer comes in
    /// after the screen shows, so it says so until it does.
    private var savedLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
            Image(systemName: "checkmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(session.healthSave == .saved ? Sprint.done : Sprint.muted)
                .accessibilityHidden(true)
            Text(healthText)
                .font(.footnote)
                .foregroundStyle(Sprint.muted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneSaved")
    }

    private var healthText: String {
        if session.healthSave == .saved { return "Saved on this iPhone and in Apple Health" }
        if session.healthSave == .failed { return "Saved on this iPhone · not in Apple Health" }
        return "Saved on this iPhone · sending to Apple Health"
    }

    /// Shown when Apple Health didn't take the workout: a caution headline
    /// in amber, with the way out. The log itself is already safe on the
    /// phone.
    private var notSavedCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            StateHeadline(kind: .caution, title: "Didn't reach Apple Health",
                          line: "Your workout is safe in Bruut. Health didn't take it, so it won't count in Fitness until it does.",
                          size: .compact) {
                cautionMark
            }
            HStack(spacing: Space.g2) {
                Button { session.saveToHealth() } label: { Label("Try again", systemImage: "arrow.clockwise") }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("retryHealthSave")
                Button {
                    UIPasteboard.general.string = session.summaryText
                    copied = true
                    Feel.success()
                } label: {
                    Label(copied ? "Copied" : "Copy as text", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.sprint(.secondary, .small))
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notSavedCard")
    }

    /// Caution is never colour alone: the warning glyph on amber at 14%.
    private var cautionMark: some View {
        ZStack {
            Circle().fill(StateTone.disc(.caution))
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(StateTone.tint(.caution))
        }
        .frame(width: MarkSize.row.diameter, height: MarkSize.row.diameter)
        .accessibilityHidden(true)
    }

    // MARK: Actions

    /// The footer: Share as a grey pill and Done, the one white button.
    private func actions(_ k: Kept) -> some View {
        _ = k
        // The primary button keeps its own 12 pt inset; the row is pulled
        // out by as much, so both buttons line up with the tiles.
        HStack(spacing: 0) {
            Button { sharing = true } label: {
                Label("Share", systemImage: "square.and.arrow.up")
                    .labelStyle(.titleAndIcon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 112, height: 56)
                    .background(Sprint.s2, in: .capsule)
                    .contentShape(.capsule)
            }
            .pressFeel()
            .accessibilityLabel("Share")
            .accessibilityIdentifier("shareWorkout")
            .padding(.leading, 12)
            .padding(.top, 4)
            .padding(.bottom, 12)
            ActionButton(title: "Done", trailing: .check) { session.close() }
                .accessibilityIdentifier("saveWorkout")
        }
        .padding(.horizontal, -12)
        .padding(.top, Space.g1)
    }

    // MARK: Entrance

    /// One haptic for finishing; then, with a record, the award drops into
    /// its slot, lands with one firm clunk, and the other records appear.
    /// Everything else is already on screen and usable while it falls.
    private func enter(hasPlate: Bool, short: Bool) async {
        guard !entered else { settle(); return }
        entered = true
        // A short session gets one plain success tap, not the finish pattern.
        if short { Feel.success() } else { Feel.finished() }
        guard hasPlate else { return }
        if Motion.uiTesting { settle(); return }
        if reduceMotion {
            // No fall: a fade in place, with the same single haptic.
            plateDrop = 0
            withAnimation(EquipmentMotion.fade) {
                plateOpacity = 1
                recordTextShown = true
            }
            EquipmentMotion.clunk(45)
            return
        }
        // The award's fall is its own choreography (fall, squash, one damped
        // rebound), tuned with the clunk, so it keeps its timings rather than
        // the motion tokens.
        // Let the screen finish coming up, then fall, faster as it goes.
        try? await Task.sleep(for: .milliseconds(450))
        if Task.isCancelled { settle(); return }
        withAnimation(.easeOut(duration: 0.1)) { plateOpacity = 1 }
        withAnimation(.easeIn(duration: 0.45)) { plateDrop = 0 }
        try? await Task.sleep(for: .milliseconds(450))
        if Task.isCancelled { settle(); return }
        // Contact: one firm clunk and a slight squash.
        EquipmentMotion.clunk(45)
        withAnimation(.easeOut(duration: 0.06)) { plateSquash = 0.95 }
        try? await Task.sleep(for: .milliseconds(60))
        if Task.isCancelled { settle(); return }
        // One small, heavily damped rebound, then still. The rows follow.
        withAnimation(.spring(duration: 0.3, bounce: 0.15)) { plateSquash = 1 }
        withAnimation(.easeOut(duration: 0.1)) { plateDrop = -5 }
        withAnimation(EquipmentMotion.fade) { recordTextShown = true }
        try? await Task.sleep(for: .milliseconds(100))
        withAnimation(.easeIn(duration: 0.1)) { plateDrop = 0 }
    }

    /// After the one roll-up (about 0.56 s), numbers drawn again, like on
    /// coming back from the share card, start where they are.
    private func markRolled() async {
        guard !rolled else { return }
        try? await Task.sleep(for: .milliseconds(700))
        rolled = true
    }

    /// The award at rest, with no motion: after UI tests, an interrupted
    /// fall, or coming back from the share card.
    private func settle() {
        plateDrop = 0
        plateSquash = 1
        plateOpacity = 1
        recordTextShown = true
    }
}
