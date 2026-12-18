import SwiftUI

/// A finished workout (c-pages2.js P_WORKOUT): the date and the name, a
/// summary card (lifts done, time, sets and volume against the last one of
/// its kind, the record line), one row per lift that opens its sets, then
/// repeat, the note and share. Reads the workout log and the saved sets
/// only; nothing here changes a plan. Build 28: Edit (top right) opens the
/// workout on a full page to correct or delete it.
struct WorkoutDetailView: View {
    private let opened: CalendarWorkout
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false
    @State private var editing = false
    /// The workout as saved after an edit on this page.
    @State private var reloaded: CalendarWorkout?
    /// The edit page's workout and draft, while it's open.
    @State private var correcting: Correcting?
    /// Deleted on the edit page: this page closes once that one has.
    @State private var deleted = false
    @State private var revision = 0
    @State private var expanded: Set<String> = []
    @State private var record: RecordPlate?
    @State private var m = BruutMetrics.phone

    init(workout: CalendarWorkout) {
        opened = workout
    }

    private var workout: CalendarWorkout { reloaded ?? opened }

    private struct Correcting {
        let receipt: WorkoutLog
        let draft: WorkoutDraft
    }

    var body: some View {
        let _ = revision
        let _ = session.historyRevision
        let date = workout.start
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now).filter { $0.date <= date }
        let receipt = logs.first { $0.date == date }
        let sets = PlateWall.currentSets(now: HomeDemo.now).filter { $0.date <= date && $0.dropOf == nil }
        let visits = Dashboard.visits(logs, sets: sets, calendar: TrainingLog.calendar).values.flatMap { $0 }
        let previous = CalendarWorkout.lastTimes(visits)[date]
        let records = PlateWall.current(now: HomeDemo.now).filter { $0.date == date }
        let log = TrainingCalendar(visits: logs.map(\.date), now: date, calendar: TrainingLog.calendar)
        PrgPage(title: workout.title, identifier: "workoutDetail", action: {
            HStack(spacing: 4) {
                if canEdit(receipt) {
                    Button("Edit") { openEditor(at: date) }
                        .font(BruutFont.text(17, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                        .buttonStyle(.plain)
                        .accessibilityHint("Correct or delete this workout")
                        .accessibilityIdentifier("editWorkout")
                }
                PrgRoundKey(systemName: "square.and.arrow.up", label: "Share workout", action: { sharing = true })
                    .accessibilityIdentifier("sharePastWorkout")
            }
        }, content: {
            PrgTitleBlock(label: eyebrow(number: logs.count), title: workout.title, m: m)
                .padding(.horizontal, m.gutter)
            PrgNote(text: subLine(streak: log.streak))
                .padding(.horizontal, m.gutter)
                .padding(.top, 2)
            summary(previous: previous, records: records)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            if workout.liftSets.isEmpty {
                PrgCard(m: m) {
                    PrgCaption(workout.topSet ?? "Sets weren’t saved for this workout.")
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
            } else {
                lifts(sets: sets, records: records)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
            actions(sets: sets, receipt: receipt)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
        })
        .prgMetrics($m)
        // Build 29: Share is a full page with back.
        .navigationDestination(isPresented: $sharing) {
            ShareCardView(workout: StoryWorkout.past(workout).numbered(logs.count))
        }
        .sheet(item: $record) { plate in
            PlateDetailSheet(plate: plate)
        }
        .navigationDestination(isPresented: Binding(get: { correcting != nil }, set: { if !$0 { correcting = nil } })) {
            if let open = correcting {
                WorkoutEditPage(original: open.receipt, draft: open.draft, onSaved: { start in
                    reloaded = Self.load(at: start) ?? reloaded
                    revision += 1
                }, onDeleted: {
                    deleted = true
                })
            }
        }
        .onChange(of: correcting == nil) { _, closed in
            guard closed, deleted else { return }
            // One page at a time: the edit page's pop first, then this one.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                dismiss()
            }
        }
        .sheet(isPresented: $editing) {
            NoteSheet(title: "Workout note", detail: workout.title, initial: receipt?.note) { note in
                guard let receipt, TrainingLog.setNote(note, forWorkoutAt: date, sessionID: receipt.sessionID, previousNote: receipt.note) else { return false }
                revision += 1
                return true
            }
        }
    }

    // MARK: Edit

    /// A finished workout Bruut saved, not the one under way.
    private func canEdit(_ receipt: WorkoutLog?) -> Bool {
        guard let receipt else { return false }
        if let running = session.runningSessionID, receipt.sessionID == running { return false }
        return true
    }

    private func openEditor(at date: Date) {
        guard let lists = WorkoutEdit.current(), let receipt = WorkoutEdit.receipt(at: date) else { return }
        Feel.play(.tick)
        correcting = Correcting(receipt: receipt, draft: WorkoutEdit.draft(receipt, sets: lists.sets, drops: lists.drops))
    }

    /// The workout at `start` as it's saved now.
    private static func load(at start: Date) -> CalendarWorkout? {
        guard let log = TrainingLog.logs.first(where: { $0.date == start }) else { return nil }
        return CalendarWorkout(log: log, sets: PlateWall.currentSets(now: HomeDemo.now).filter { $0.date == start })
    }

    // MARK: Title

    /// "Tue, Dec 8 · workout 14".
    private func eyebrow(number: Int) -> String {
        let day = workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return number > 0 ? "\(day) · workout \(number)" : day
    }

    /// "6:42 PM – 7:40 PM · 5-week streak".
    private func subLine(streak: Int) -> String {
        streak > 1 ? "\(workout.timeLine) · \(streak)-week streak" : workout.timeLine
    }

    // MARK: Summary

    private func summary(previous: CalendarWorkout?, records: [RecordPlate]) -> some View {
        let lead = RecordPlate.lead(records, calendar: TrainingLog.calendar)
        let liftCount = workout.liftSets.count
        let label = liftCount > 0 ? "Done · \(countLabel(liftCount, "lift"))" : "Done"
        let against = previous.map { "vs \($0.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" }
        return PrgCard(m: m, bottom: lead == nil ? nil : 6) {
            PrgCardLabel(label: label, note: against, labelColor: BruutColor.green)
            HStack(alignment: .top, spacing: 10) {
                timeStat(previous: previous)
                setStat(previous: previous)
                volumeStat(previous: previous)
            }
            .padding(.top, 8)
            if let lead {
                recordLine(lead, more: records.count - 1)
            }
        }
    }

    private func minutes(_ w: CalendarWorkout) -> Int? {
        w.elapsed.map { Int(($0 / 60).rounded()) }
    }

    private func timeStat(previous: CalendarWorkout?) -> some View {
        let now = minutes(workout)
        let value: String
        if let now {
            value = now < 1 ? "<1" : String(now)
        } else {
            value = "—"
        }
        var sub = ""
        if let now, let before = previous.flatMap({ minutes($0) }) {
            let change = now - before
            sub = change == 0 ? "same" : "\(WorkoutText.signed(change)) min"
        } else if previous == nil {
            sub = "first one"
        }
        return stat("Time", value: value, unit: now == nil ? nil : "min", sub: sub, spoken: workout.durationText ?? "not saved")
    }

    private func setStat(previous: CalendarWorkout?) -> some View {
        let done = workout.liftSets.flatMap(\.sets)
        let planned = done.contains { $0.matchedTarget != nil }
        var sub = ""
        if planned {
            sub = "\(done.filter { $0.matchedTarget == true }.count) at target"
        } else if let previous, previous.sets > 0, workout.sets > 0 {
            let change = workout.sets - previous.sets
            sub = change == 0 ? "same" : WorkoutText.signed(change)
        } else if previous == nil {
            sub = "first one"
        }
        let value = workout.sets == 0 ? "—" : String(workout.sets)
        return stat("Sets", value: value, unit: nil, sub: sub, spoken: value)
    }

    private func volumeStat(previous: CalendarWorkout?) -> some View {
        var sub = ""
        var up = false
        if let previous {
            let change = Units.whole(workout.volume) - Units.whole(previous.volume)
            if change == 0 {
                sub = "same"
            } else {
                up = change > 0
                sub = (change > 0 ? "+" : "−") + Units.total(abs(workout.volume - previous.volume))
            }
        } else {
            sub = "first one"
        }
        let value = PrgVolume.short(workout.volume)
        return stat("Volume", value: value, unit: Units.current.symbol, sub: sub, subColor: up ? BruutColor.green : BruutColor.grey1,
                    spoken: "\(Units.total(workout.volume)) \(Units.current.spoken)")
    }

    /// One of the three: the caps label, Home's tile number, the change.
    private func stat(_ label: String, value: String, unit: String?, sub: String, subColor: Color = BruutColor.grey1,
                      spoken: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            BruutEyebrow(text: label, color: BruutColor.grey2)
            BruutNumber(value: value, unit: unit, size: m.tileNumber, color: BruutColor.text, unitSize: 12)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minHeight: 32, alignment: .leading)
            Text(sub.isEmpty ? " " : sub)
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(subColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(sub.isEmpty ? spoken : "\(spoken), \(sub)")
    }

    /// The record as a gold line in the card: the medal in the glyph
    /// column, the lift and the set, what it beat. Opens the record.
    private func recordLine(_ lead: RecordPlate, more: Int) -> some View {
        let extra = more > 0 ? " · +\(more) more" : ""
        return Button { record = lead } label: {
            HStack(spacing: m.prgTextGap) {
                BruutMedal(size: 20)
                    .frame(width: m.prgIcon)
                VStack(alignment: .leading, spacing: 2) {
                    BruutEyebrow(text: "New best · \(ProgressInk.name(lead.lift))\(extra)", color: BruutColor.gold)
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(lead.fullText)
                            .font(BruutFont.wide(17, type))
                            .foregroundStyle(BruutColor.gold)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if !lead.before.isEmpty, !m.small || !type.isAccessibilitySize {
                            Text("was \(lead.before)")
                                .font(BruutFont.text(13, .medium, type))
                                .foregroundStyle(BruutColor.grey1)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
            }
            .frame(minHeight: 56)
            .overlay(alignment: .top) {
                BruutColor.hair.frame(height: 1)
                    .padding(.leading, m.prgIcon + m.prgTextGap)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PrgRowButtonStyle())
        .padding(.top, 10)
        .accessibilityLabel("New best, \(ProgressInk.name(lead.lift)), \(lead.fullText)")
        .accessibilityHint("Opens the record")
        .accessibilityIdentifier("pastWorkoutRecord")
    }

    // MARK: Lifts

    private func lifts(sets: [LoggedSet], records: [RecordPlate]) -> some View {
        let summaries = workout.summaries
        return PrgCard(m: m, bottom: 4) {
            PrgCardLabel(label: "Lifts", note: "tap a lift for its sets")
            VStack(spacing: 0) {
                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, lift in
                    liftRow(lift, sets: sets, records: records, last: index == summaries.count - 1)
                }
            }
            .padding(.top, 4)
        }
    }

    private func liftRow(_ lift: LiftSummary, sets: [LoggedSet], records: [RecordPlate], last: Bool) -> some View {
        let open = expanded.contains(lift.id)
        let best = lift.record || records.contains { $0.lift.lowercased() == lift.id }
        let board = lift.board
        let unit: String? = board.number == "BW" || board.number == "–" ? nil : Units.current.symbol
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if open { expanded.remove(lift.id) } else { expanded.insert(lift.id) }
            } label: {
                HStack(spacing: m.prgTextGap) {
                    BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 20, color: BruutColor.grey1, centred: true)
                        .frame(width: m.prgIcon)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(ProgressInk.name(lift.name))
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .lineLimit(type.isAccessibilitySize ? 3 : 1)
                        Text(repsLine(lift))
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(.vertical, m.small ? 7 : 9)
                    .layoutPriority(1)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        BruutNumber(value: board.number, unit: unit, size: m.small ? 16 : 17,
                                    color: best ? BruutColor.gold : BruutColor.text, unitSize: 11)
                            .lineLimit(1)
                        chip(lift, sets: sets, best: best)
                    }
                    .fixedSize()
                }
                .frame(minHeight: m.prgRow2)
                .overlay(alignment: .bottom) {
                    if !(last && !open) {
                        BruutColor.hair.frame(height: 1)
                            .padding(.leading, m.prgIcon + m.prgTextGap)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("pastLift-" + lift.id)
            .accessibilityLabel(lift.spoken)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                table(lift, sets: sets, last: last)
            }
        }
    }

    /// "5 · 5 · 4", "5 · 5 · 5 · each hand", or the compact line when the
    /// weight changed between sets.
    private func repsLine(_ lift: LiftSummary) -> String {
        guard let first = lift.sets.first else { return "No sets" }
        let sameWeight = lift.sets.allSatisfy { $0.weight == first.weight }
        guard sameWeight, lift.sets.count <= 8 else { return lift.compact }
        let reps = lift.sets.map { LiftSummary.repsText($0) }.joined(separator: " · ")
        switch lift.style {
        case .pair: return reps + " · each hand"
        case .assisted: return reps + " · assist"
        case .bodyweight: return reps + " reps"
        case .load, .weighted: return reps
        }
    }

    /// Best for a record, the weight's rise since the last time, or how
    /// many sets reached a plan's target. Nothing when there's nothing to say.
    @ViewBuilder private func chip(_ lift: LiftSummary, sets: [LoggedSet], best: Bool) -> some View {
        let planned = lift.sets.filter { $0.matchedTarget != nil }
        if best {
            BruutChip(kind: .best)
        } else if let gain = gain(lift, sets: sets) {
            BruutChip(kind: .up(gain))
        } else if !planned.isEmpty {
            let full = planned.filter { $0.matchedTarget == true }.count
            if full == planned.count {
                BruutChip(kind: .neutral("All sets"))
            } else {
                Text("\(full) of \(planned.count) full")
                    .font(BruutFont.text(11, .semibold, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
            }
        }
    }

    /// "+5" when the top set is heavier than the last time on the same
    /// setup (lighter for an assisted lift).
    private func gain(_ lift: LiftSummary, sets: [LoggedSet]) -> String? {
        guard let top = lift.top, let before = previousTopSet(lift, sets: sets) else { return nil }
        switch lift.style {
        case .load, .pair, .weighted:
            return top.weight > before.weight ? "+" + Units.gap(top.weight, before.weight) : nil
        case .assisted:
            return top.weight < before.weight ? "+" + Units.gap(top.weight, before.weight) : nil
        case .bodyweight:
            return nil
        }
    }

    /// The last earlier top set, only for the same verified setup.
    private func previousTopSet(_ summary: LiftSummary, sets: [LoggedSet]) -> LoggedSet? {
        guard let lift = LiftKit.lift(named: summary.name),
              let current = summary.sets.first,
              LiftHistory.compatible(summary.sets, with: lift).count == summary.sets.count,
              summary.sets.allSatisfy({ $0.stationID == current.stationID && $0.exerciseID == current.exerciseID })
        else { return nil }
        let earlier = sets.filter {
            $0.date < workout.start && $0.lift.lowercased() == summary.id &&
            $0.exerciseID == current.exerciseID && $0.stationID == current.stationID &&
            $0.equipment == current.equipment && $0.gymKind == current.gymKind &&
            $0.unilateral == current.unilateral && $0.hands == current.hands
        }
        let same = LiftHistory.compatible(earlier, with: lift)
        guard let date = same.map(\.date).max() else { return nil }
        return LiftHistory.topComparable(same.filter { $0.date == date }, for: lift)
    }

    /// "Last time · Dec 1 · 185 lb × 5".
    private func previousTop(_ summary: LiftSummary, sets: [LoggedSet]) -> String? {
        guard let row = previousTopSet(summary, sets: sets) else { return nil }
        let day = row.date.formatted(.dateTime.month(.abbreviated).day())
        return "Last time · \(day) · " + AllLifts.savedLine(row, style: summary.style)
    }

    /// The lift's sets: number, what was done, the estimated max.
    private func table(_ lift: LiftSummary, sets: [LoggedSet], last: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let previous = previousTop(lift, sets: sets) {
                Text(previous)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.85)
                    .padding(.top, 6)
            }
            HStack(spacing: 0) {
                Text("SET").frame(width: 44, alignment: .leading)
                Text("DONE").frame(maxWidth: .infinity, alignment: .leading)
                Text("EST. MAX").frame(width: 64, alignment: .trailing)
            }
            .font(BruutFont.text(11, .bold, type))
            .tracking(0.9)
            .foregroundStyle(BruutColor.grey2)
            .frame(minHeight: 22)
            .padding(.top, 4)
            .accessibilityHidden(true)
            ForEach(lift.rows) { row in
                setRow(row, lift: lift)
            }
            NavigationLink { LiftPage(name: lift.name) } label: {
                HStack(spacing: 4) {
                    Text("\(ProgressInk.name(lift.name)) history")
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                    BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey1)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("pastLiftHistory-" + lift.id)
        }
        .padding(.leading, m.prgIcon + m.prgTextGap)
        .padding(.bottom, 2)
        .overlay(alignment: .bottom) {
            if !last {
                BruutColor.hair.frame(height: 1)
                    .padding(.leading, m.prgIcon + m.prgTextGap)
            }
        }
    }

    private func setRow(_ row: WorkoutSetRow, lift: LiftSummary) -> some View {
        let saved = lift.sets[row.number - 1]
        return HStack(spacing: 0) {
            Text(String(row.number))
                .foregroundStyle(BruutColor.grey2)
                .frame(width: 44, alignment: .leading)
            HStack(spacing: 6) {
                Text(row.text)
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(row.record ? BruutColor.gold : BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if row.record {
                    BruutMedal(size: 10)
                }
                if let rpe = row.rpe {
                    Text("RPE \(rpe)")
                        .font(BruutFont.text(11, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(estimate(saved, style: lift.style))
                .foregroundStyle(BruutColor.grey1)
                .frame(width: 64, alignment: .trailing)
        }
        .font(BruutFont.text(13, .medium, type))
        .monospacedDigit()
        .frame(minHeight: 28)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("pastSet-\(row.number)")
        .accessibilityLabel(Text(row.spoken))
    }

    /// The set's estimated max, for plain weight up to ten reps.
    private func estimate(_ s: LoggedSet, style: SetStyle) -> String {
        guard style == .load || style == .pair else { return "—" }
        let reps = LiftSummary.countedReps(s)
        guard s.weight > 0, (1...10).contains(reps) else { return "—" }
        let e = StrengthPreview.estimate(pounds: s.weight, reps: reps)
        return e > 0 ? Units.number(e) : "—"
    }

    // MARK: Actions

    private func actions(sets: [LoggedSet], receipt: WorkoutLog?) -> some View {
        let rows = sets.filter { $0.date == workout.start }
        let past = PastWorkout.recent(limit: 1, sets: rows).first
        let canRepeat = past != nil && !session.isActive && TrainingMode.canTrain
        return PrgCard(m: m, bottom: 2) {
            if let past, canRepeat {
                Button { session.start(repeating: past) } label: {
                    WorkoutActionRow(title: "Repeat this workout", m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("pastWorkoutRepeat")
            }
            if let receipt {
                Button { editing = true } label: {
                    WorkoutActionRow(title: receipt.note == nil ? "Add a note" : "Edit note", sub: receipt.note, m: m)
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityIdentifier("pastWorkoutNote")
            }
            Button { sharing = true } label: {
                WorkoutActionRow(title: "Share workout", last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("pastWorkoutShare")
        }
    }
}

/// A row in the actions card: the words, an optional quiet line, the
/// chevron, a hairline under it.
private struct WorkoutActionRow: View {
    let title: String
    var sub: String? = nil
    var last = false
    let m: BruutMetrics
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                if let sub, !sub.isEmpty {
                    Text(sub)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.vertical, sub == nil ? 0 : (m.small ? 7 : 9))
            Spacer(minLength: 4)
            BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
        }
        .frame(minHeight: sub == nil ? m.prgRow1 : m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1) }
        }
        .contentShape(.rect)
    }
}
