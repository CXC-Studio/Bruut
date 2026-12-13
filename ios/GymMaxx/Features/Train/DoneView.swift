import SwiftUI

/// A saved receipt. Keep the compact stopped and short paths independent
/// of record presentation, and retain the frozen report when closing.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The share sheet; up from the start on the screenshot walk's
    /// `-screen share` stop.
    @State private var sharing = ScreenStage.screen == "share"
    @State private var showsMuscles = false
    @State private var copied = false
    /// The summary worked out when the workout was finished
    /// (`WorkoutSession.doneSummary`), kept the first time the screen shows,
    /// so closing it (which loads the next plan into the session) can't
    /// change what's on screen while it goes.
    @State private var kept: DoneSummary?
    /// The entrance (haptic, award) has run. It runs once, not again when
    /// the share card closes.
    @State private var entered = false
    // The award's fall. UI tests start it where it lands.
    @State private var plateDrop: CGFloat = Motion.uiTesting ? 0 : -140
    @State private var plateSquash: CGFloat = 1
    @State private var plateOpacity: Double = Motion.uiTesting ? 1 : 0
    @State private var recordTextShown = Motion.uiTesting
    /// The entrance, and the award's landing when there is one, are done:
    /// only then may a newly earned badge's moment show, so it never
    /// covers the record plate.
    @State private var badgesReady = false
    /// The workout's note sheet.
    @State private var editingNote = ScreenStage.screen == "doneNote"

    /// Worked out once: by `finish()` as the workout is saved, or, if the
    /// screen ever shows without it, here on its first pass. Never per read:
    /// it runs the completion report and every badge rule over the log.
    private var current: DoneSummary {
        kept ?? session.doneSummary ?? DoneSummary.make(session: session)
    }

    var body: some View {
        let k = ScreenStage.timed("done summary") { current }
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g3) {
                    if session.planWriteFailed {
                        Text("Your workout was saved. Your plan for next time couldn’t be updated.").tSub()
                    }
                    if session.hasStoppedWork {
                        VStack(alignment: .leading, spacing: Space.g2) {
                            Text("Workout saved").tTitle()
                            Text("\(k.summary.setsText) · \(k.summary.liftsText)").tSub()
                            if session.programAdvancePending {
                                Text("Program day unconfirmed. Reopen Bruut to check your plan.").tSub()
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("doneStopped")
                        notes(k).disabled(session.programAdvancePending)
                    } else {
                        header(k)
                        if session.shorterToday {
                            Text("Shorter today. Your usual set counts are saved.").tSub()
                                .accessibilityIdentifier("doneShorterToday")
                        }
                        dayCard(k)
                        if session.programAdvancePending {
                            StateHeadline(kind: .caution, title: "Program day unconfirmed",
                                          line: "Your workout is saved. Note editing is off to protect recovery. Reopen Bruut before starting another workout.",
                                          size: .compact) {
                                cautionMark
                            }
                            .accessibilityIdentifier("doneProgramPending")
                        }
                        if !k.report.next.isEmpty && !session.programAdvancePending && k.summary.sets > 2 {
                            nextTime(k.report.next)
                        }
                        actions
                        notes(k).disabled(session.programAdvancePending)
                        lifts(k.report)
                        if k.summary.sets > 0 { muscles(k.story) }
                        if !k.badges.isEmpty { badges(k.badges) }
                        week(k.week)
                    }
                    if session.hasStoppedWork { actions }
                    savedLine
                    if session.healthSave == .failed { notSavedCard }
                }
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .sprintScreen().background(Sprint.bg)
        .fullScreenCover(isPresented: $sharing) {
            ShareCardView(workout: k.story)
                .bruutSheet()
        }
        .fullScreenCover(isPresented: $editingNote) {
            NoteSheet(title: "Workout note", detail: name(k.summary), initial: session.workoutNote) { text in
                session.setWorkoutNote(text)
            }
        }
        .fullScreenCover(isPresented: $showsMuscles) {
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
            ScreenStage.coverUp = true
            if kept == nil { kept = k }
            ScreenStage.ready("done")
        }
        .task {
            guard !session.hasStoppedWork else { return }
            await enter(hasPlate: k.report.plate != nil && k.summary.sets > 2, short: k.summary.sets <= 2)
            badgesReady = true
        }
        // Badges this workout earned, after the screen (and its award) has
        // landed, and never over the share card or the muscle map. Worked
        // out once with the summary, not on every pass.
        .badgeMoments(badgesReady && !session.hasStoppedWork ? k.allBadges : [], ready: badgesReady && !session.hasStoppedWork && !sharing && !showsMuscles)
    }

    // MARK: Header

    private func header(_ k: DoneSummary) -> some View {
        let s = k.summary
        let began = session.startedAt ?? s.finished.addingTimeInterval(-s.duration)
        let short = s.sets <= 2
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                HeaderCircle(systemName: "xmark", label: "Close") { session.close() }
                Spacer()
                HeaderCircle(systemName: "square.and.arrow.up", label: "Share") { sharing = true }
                    .accessibilityIdentifier("shareWorkout")
            }
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text((short ? "SAVED · " : "") + Day.header(s.finished).uppercased())
                        .font(LoggerStyle.caps).tracking(0.8).foregroundStyle(Sprint.muted)
                    Text(name(s)).font(.custom(AheadFont.bold, size: 34, relativeTo: .largeTitle))
                        .tracking(-1.36).fixedSize(horizontal: false, vertical: true)
                    if !s.muscles.isEmpty { Text(s.muscles).font(.callout.weight(.semibold)) }
                    Text("\(s.liftsText) · \(began.formatted(date: .omitted, time: .shortened)) to \(s.finished.formatted(date: .omitted, time: .shortened))")
                        .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    if k.week.streak > 0 {
                        Text("\(k.week.streak)-week streak").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenSummary(s))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("doneHeader")
                .frame(maxWidth: .infinity, alignment: .leading)
                if !short && !k.story.trainedMuscles.isEmpty {
                    Button { showsMuscles = true } label: {
                        HStack(spacing: 2) {
                            StoryMuscleFigure(side: .front, sets: k.story.muscles)
                            StoryMuscleFigure(side: .back, sets: k.story.muscles)
                        }
                        .frame(width: 116, height: 138)
                    }
                    .accessibilityLabel("View trained muscles")
                }
            }
        }
        .foregroundStyle(Color.white)
    }

    private func dayCard(_ k: DoneSummary) -> some View {
        let s = k.summary
        let minutes = Int((s.duration / 60).rounded())
        let short = s.sets <= 2
        let plate = short ? nil : k.report.plate
        let edge = plate == nil ? Sprint.green.opacity(0.45) : Sprint.gold.opacity(0.55)
        return VStack(alignment: .leading, spacing: 16) {
            if let plate {
                records(plate, others: k.report.otherRecords)
                BoardRule()
            } else if !short {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark").font(.title2.bold()).foregroundStyle(Sprint.green)
                        .frame(width: 52, height: 52).overlay { Circle().strokeBorder(Sprint.green, lineWidth: 3) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WORKOUT SAVED").font(LoggerStyle.caps).foregroundStyle(Sprint.muted)
                        Text("\(s.liftsText) completed").font(.callout.weight(.semibold))
                    }
                }
                BoardRule()
            }
            HStack(alignment: .top, spacing: 8) {
                resultStat("Time", "\(minutes)", "min")
                resultStat("Sets", "\(s.sets)", "")
                resultStat("Volume", Units.total(s.volume), Units.current.symbol)
            }
            .accessibilityIdentifier("doneProgress")
            if !short, let last = k.lastVolume {
                let delta = Units.whole(s.volume) - Units.whole(last)
                let amount = delta == 0 ? "Same volume" : "\(abs(delta).grouped) \(Units.current.symbol) \(delta > 0 ? "more" : "less")"
                Text("\(amount) vs your last \(name(s))")
                    .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    .accessibilityIdentifier("doneVolume")
            }
        }
        .foregroundStyle(Color.white).padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LoggerStyle.card, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(short ? LoggerStyle.line : edge) }
        .accessibilityElement(children: .contain).accessibilityIdentifier("doneTiles")
    }

    private func resultStat(_ title: String, _ number: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(LoggerStyle.caps).foregroundStyle(Sprint.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(number).font(.custom(AheadFont.bold, size: 22, relativeTo: .title2)).tracking(-0.88)
                if !unit.isEmpty { Text(unit).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted) }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func name(_ s: WorkoutSummary) -> String {
        s.name.isEmpty ? "Workout" : s.name
    }

    /// "Wed, Dec 2 · 6:42 PM"
    private func dateLine(_ s: WorkoutSummary) -> String {
        "\(Day.header(s.finished)) · \(s.finished.formatted(date: .omitted, time: .shortened))"
    }

    private func spokenSummary(_ s: WorkoutSummary) -> String {
        let minutes = s.duration < 60 ? "under a minute" : "\(Int((s.duration / 60).rounded())) minutes"
        let state = s.sets <= 2 ? "Short session saved" : "Trained"
        var out = "\(state). \(name(s)), \(dateLine(s)). \(minutes), \(s.setsText), \(s.liftsText), \(Units.total(s.volume)) \(Units.current.spoken) lifted"
        if !s.records.isEmpty { out += ", \(s.recordsText)" }
        return out + "."
    }

    // MARK: Notes

    /// The workout's note and the notes on its sets, under the day card; or
    /// "Add a note" when there are none. Tap to write or change the note.
    private func notes(_ k: DoneSummary) -> some View {
        let setNotes = k.setNotes
        return VStack(alignment: .leading, spacing: 8) {
            if let note = session.workoutNote {
                NoteLine(text: note, lines: 4) { editingNote = true }
                    .accessibilityIdentifier("doneWorkoutNote")
            }
            ForEach(Array(setNotes.enumerated()), id: \.offset) { _, line in
                NoteLine(text: line, lines: 2)
            }
            if session.workoutNote == nil {
                Button { editingNote = true } label: {
                    Label("Add a note", systemImage: "square.and.pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 13)
                        .frame(height: 34)
                        .background(Sprint.s2, in: .capsule)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .pressFeel()
                .accessibilityLabel("Add a note to this workout")
                .accessibilityIdentifier("doneAddNote")
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneNotes")
    }

    // MARK: Records

    /// The record tile: the gold plate (the award drops onto it), NEW
    /// RECORD in gold caps, the lift, and the set against the best it beat
    /// in gold; then the other records as rows. Only with a real record.
    private func records(_ plate: CompletionReport.RecordRow, others: [CompletionReport.RecordRow]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                GoldPlateView(compact: true)
                    .frame(width: 68, height: 68)
                    .scaleEffect(x: 1 + (1 - plateSquash) * 0.6, y: plateSquash, anchor: .bottom)
                    .offset(y: plateDrop)
                    .opacity(plateOpacity)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 6) {
                    TrainCaps(text: others.isEmpty ? "New record" : "New record · \(others.count + 1) today", color: Sprint.gold)
                    Text(plate.lift).font(.callout.weight(.semibold)).foregroundStyle(Color.white)
                    Text(plate.set.replacingOccurrences(of: " each ×", with: " each hand ×"))
                        .font(.custom(AheadFont.bold, size: 28, relativeTo: .title))
                        .tracking(-1.12).foregroundStyle(Sprint.gold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("New record: \(plate.lift), \(plate.set). \(plate.line)")
            .accessibilityIdentifier("donePlate")
            Text(plate.line).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12).accessibilityHidden(true)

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
            TileHead(title: "Each lift")
            ForEach(Array(r.rows.enumerated()), id: \.offset) { i, row in
                liftRow(row, divider: row.coach == nil && i < r.rows.count - 1)
                    .accessibilityIdentifier(i == firstRecord ? "doneRecord" : "doneLift-\(i)")
                if let coach = row.coach {
                    DisclosureGroup {
                        CoachDetail(facts: coach)
                    } label: {
                        Text(coach.compact)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(row.coachSpoken ?? row.lift)
                    }
                    .tint(Sprint.muted)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                    .accessibilityIdentifier("doneCoach-\(i)")
                    if i < r.rows.count - 1 { TileRule().padding(.leading, 56) }
                }
            }
        }
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneReceipt")
    }

    private func liftRow(_ row: CompletionReport.LiftRow, divider: Bool) -> some View {
        HStack(spacing: 0) {
            LoggerLiftResult(name: row.lift, glyph: row.glyph, scheme: row.scheme, weight: row.top, unit: row.unit,
                             record: row.record)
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

    // MARK: Week

    private func week(_ w: DoneSummary.Week) -> some View {
        Board("This week") {
            Text("\(w.streak)-week streak")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                WeekSquares(days: w.squares)
                Text(w.detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
            }
            .padding(16)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week, \(w.detail). \(w.streak)-week streak.")
        .accessibilityIdentifier("doneStreak")
    }

    // MARK: Next time

    /// What progression will start each lift on next time, as lift rows
    /// with the suggested weight. A suggestion, and only for lifts trained
    /// today that the progression rule covers.
    private func nextTime(_ lines: [CompletionReport.NextLine]) -> some View {
        let review = lines.contains(where: \.targetReview)
        return Board(review ? "Targets" : "Next time") {
            Text(review ? "Coach" : "Suggested")
                .boardTag(14)
                .foregroundStyle(Sprint.muted)
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, n in
                    LoggerLiftResult(name: n.lift, glyph: n.glyph, scheme: "\(n.verdict) · \(n.scheme)",
                                     weight: n.top, unit: n.unit)
                        .accessibilityLabel(n.spoken)
                    if !n.showDetail && i < lines.count - 1 { BoardRule().padding(.leading, 14) }
                    if n.showDetail {
                        Text(n.text)
                            .font(.subheadline)
                            .foregroundStyle(Sprint.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                            .accessibilityHidden(true)
                        if i < lines.count - 1 { BoardRule().padding(.leading, 14) }
                    }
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
        if session.healthSave == .localOnly { return "Saved on this iPhone" }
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

    private var actions: some View {
        Button { session.close() } label: {
            Text("DONE").font(.subheadline.bold()).foregroundStyle(Sprint.onRed)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Sprint.finishAction, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain).pressFeel()
        .accessibilityLabel("Done").accessibilityIdentifier("saveWorkout")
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

    /// The award at rest, with no motion: after UI tests, an interrupted
    /// fall, or coming back from the share card.
    private func settle() {
        plateDrop = 0
        plateSquash = 1
        plateOpacity = 1
        recordTextShown = true
    }
}

/// Everything the Done screen shows, worked out once when the workout is
/// finished (`WorkoutSession.finish()` keeps it as `doneSummary`), after the
/// workout is in the log. Done used to rebuild this on every read of its
/// body (the completion report, every badge rule over the whole log, the
/// week's summary) until its first `onAppear`: several times over before its
/// first frame.
struct DoneSummary {
    let summary: WorkoutSummary
    let report: CompletionReport
    /// What the Stories cards show, from the same summary and report.
    let story: StoryWorkout
    /// The volume of the last workout with the same name, when there is one.
    let lastVolume: Int?
    /// Lift badges this workout earned.
    let badges: [LiftBadge]
    /// Every lift badge, for the earn moment (`badgeMoments`).
    let allBadges: [BadgeInfo]
    /// What each lift did, as the day card shows it (`TrainDoneLift`).
    let done: [TrainDoneLift]
    /// Each lift's kit, for the switcher's keys, and its share of sets done.
    let glyphs: [EquipmentGlyph.Kind]
    let shares: [Double]
    /// The week, with this workout in it.
    let week: Week
    /// "Bench Press · set 2: felt fast", one per set with a note.
    var setNotes: [String] = []

    /// A single visit keeps a week in the displayed run.
    struct Week {
        let squares: [WeekSquare]
        let done: Int
        let target = 1
        let streak: Int
        let detail: String
    }

    static func make(session: WorkoutSession) -> DoneSummary {
        let summary = session.summary ?? .empty
        let began = session.startedAt ?? summary.finished.addingTimeInterval(-summary.duration)
        let report = CompletionReport.make(lifts: session.lifts, sets: session.sets,
                                           programLifts: session.programLifts, prescriptions: session.prescriptions,
                                           fromProgram: session.isProgramSession, finishedStart: began)
        let story = StoryWorkout.finished(summary: summary, report: report, lifts: session.lifts, sets: session.sets)
        let lists: [[SetEntry]] = session.lifts.map { (lift: Lift) -> [SetEntry] in session.sets[lift.id] ?? [] }
        // The ticked sets as the log keeps them, so the card reads as Train's.
        var logged: [LoggedSet] = []
        var position = 0
        for lift in session.lifts {
            for s in session.sets[lift.id] ?? [] where s.done {
                logged.append(LoggedSet(lift: lift.name, date: began, position: position, weight: s.weight, reps: s.reps,
                                        repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord, note: s.note,
                                        equipment: lift.kit))
                position += 1
            }
        }
        // The badge rules run once, for both lists.
        let all = LiftBadge.all
        return DoneSummary(summary: summary, report: report, story: story,
                           lastVolume: lastVolume(name: summary.name, before: began),
                           badges: earned(all, since: began),
                           allBadges: all.map(\.info),
                           done: TrainDoneLift.lifts(logged),
                           glyphs: session.lifts.map(\.glyph),
                           shares: lists.map { list in list.isEmpty ? 0 : Double(list.filter(\.done).count) / Double(list.count) },
                           week: week(logs: TrainingLog.logs, now: summary.finished, calendar: TrainingLog.calendar),
                           setNotes: setNotes(session))
    }

    /// The notes on the workout's sets, in order: "Bench Press · set 2: …".
    static func setNotes(_ session: WorkoutSession) -> [String] {
        var lines: [String] = []
        for lift in session.lifts {
            let children = Dictionary(grouping: session.drops[lift.id] ?? [], by: \.parent)
            for (i, row) in (session.sets[lift.id] ?? []).enumerated() {
                let label = "\(lift.name) · set \(i + 1)"
                if row.done, let note = row.note { lines.append("\(label): \(note)") }
                for (k, drop) in (children[row.id] ?? []).enumerated() where drop.done {
                    if let note = drop.note { lines.append("\(label) · drop \(DropSets.label(k)): \(note)") }
                }
            }
        }
        return lines
    }

    /// Lift badges earned from this workout on: the rules date a badge by
    /// the log entry that earned it, which for this workout is its start.
    static func earned(_ all: [LiftBadge], since began: Date) -> [LiftBadge] {
        let from = began.addingTimeInterval(-60)
        return all
            .filter { b in
                guard !b.locked, let on = b.earnedOn else { return false }
                return on >= from
            }
            .sorted { ($0.earnedOn ?? .distantPast) < ($1.earnedOn ?? .distantPast) }
    }

    /// The last workout with this name before this one, from the log.
    static func lastVolume(name: String, before began: Date) -> Int? {
        guard !name.isEmpty else { return nil }
        let cutoff = began.addingTimeInterval(-1)
        let last = TrainingLog.logs
            .filter { ($0.name == name) && ($0.date < cutoff) && TrainingLog.occurred($0, by: began) }
            .max { $0.date < $1.date }
        return last?.volume
    }

    /// Match the verified visits and Monday boundary on Profile and
    /// Progress. Session counts, days and consecutive weeks are distinct.
    static func week(logs: [WorkoutLog], now: Date, calendar: Calendar) -> Week {
        let visits = TrainingLog.verifiedVisits(logs, now: now)
        let history = TrainingCalendar(visits: visits.map(\.date), now: now, calendar: calendar)
        let count = history.visits.filter { $0 >= history.week }.count
        let done = history.days.filter { $0 >= history.week }.count
        let detail = "\(count) \(count == 1 ? "workout" : "workouts") · \(done) \(done == 1 ? "day" : "days")"
        let days = HomeWeekDay.week(logs: visits, restDays: [], now: now, calendar: history.calendar)
        let squares = days.enumerated().map { pair in
            WeekSquare(id: pair.offset, letter: pair.element.letter, kind: square(pair.element.kind),
                       isToday: pair.element.isToday)
        }
        return Week(squares: squares, done: done, streak: history.streak, detail: detail)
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
}

/// Explicit local disclosure only. No background reads, Health access,
/// share-card content or saved ratio. Read again after a local correction.
private struct CoachDetail: View {
    let facts: CoachFacts
    @State private var showRatio = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(facts.detail)
            if facts.blocks.count > 1 {
                DisclosureGroup("Compare time windows") {
                    ForEach(facts.blocks, id: \.days) { block in
                        Text("\(block.days) days · \(block.totals.count) visits · \(block.totals.first ?? 0) to \(block.totals.last ?? 0) reps")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if facts.canCompareRatio && ExternalAccess.adultConfirmed {
                Button(showRatio ? "Hide body-weight comparison" : "Compare with logged body weight") {
                    showRatio.toggle()
                }
                .foregroundStyle(Color.white)
                if showRatio {
                    Text(ratioText)
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(Sprint.muted)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var ratioText: String {
        let entries = BodyStore.shared.weights
        func latest(_ date: Date) -> WeightEntry? {
            guard let item = entries.last(where: { $0.date <= date }),
                  entries.filter({ $0.date == item.date }).count == 1 else { return nil }
            return item
        }
        guard let prior = facts.previous, let before = latest(prior.date), let after = latest(facts.today.date),
              let line = facts.ratio(previousKg: before.kilograms, previousAt: before.date,
                                     todayKg: after.kilograms, todayAt: after.date)
        else { return "This comparison needs a separate logged weigh-in within seven days before each visit." }
        return line
    }
}
