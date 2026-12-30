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
    @State private var healthChange: WorkoutEdit.Change?
    @State private var updatingHealth = false
    @State private var healthFailed = false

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
        let drops = PlateWall.currentDrops(now: HomeDemo.now).filter { $0.date == date }
        let visits = Dashboard.visits(logs, sets: sets, calendar: TrainingLog.calendar).values.flatMap { $0 }
        let previous = CalendarWorkout.lastTimes(visits)[date]
        let records = PlateWall.current(now: HomeDemo.now).filter { $0.date == date }
        // The streak as it stood then: weeks on target, Progress's rule.
        let streak = TrainingLog.summary(now: date).streak
        PrgPage(title: workout.title, identifier: "workoutDetail", action: {
            HStack(spacing: 6) {
                if canEdit(receipt) {
                    BruutHeaderAction(title: "Edit") { openEditor(at: date) }
                        .accessibilityHint("Correct or delete this workout")
                        .accessibilityIdentifier("editWorkout")
                }
                BruutHeaderKey(systemName: "square.and.arrow.up", label: "Share workout") { sharing = true }
                    .accessibilityIdentifier("sharePastWorkout")
            }
        }, content: {
            PrgPageTitle(title: workout.title, facts: facts(number: logs.count, streak: streak), m: m)
            summary(previous: previous, records: records, drops: drops)
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            if let healthChange {
                healthUpdate(healthChange)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
            if workout.liftSets.isEmpty && drops.isEmpty {
                PrgCard(m: m) {
                    PrgCaption(workout.topSet ?? "No set data")
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.gap)
            } else if !workout.liftSets.isEmpty {
                lifts(sets: sets, records: records)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.gap)
            }
            if !drops.isEmpty {
                dropSets(drops)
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
                WorkoutEditPage(original: open.receipt, draft: open.draft, onSaved: { change in
                    if let start = change.after?.date { reloaded = Self.load(at: start) ?? reloaded }
                    if change.changesHealth, HealthAccess.shared.canWriteWorkout {
                        healthChange = change
                        healthFailed = false
                    }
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
        // The deleted workout's page has gone: Undo's time starts.
        .onDisappear { if deleted { session.deletedPageClosed() } }
        .sheet(isPresented: $editing) {
            NoteSheet(title: "Workout note", detail: workout.title, initial: receipt?.note) { note in
                guard let receipt, TrainingLog.setNote(note, forWorkoutAt: date, sessionID: receipt.sessionID, previousNote: receipt.note) else { return false }
                revision += 1
                return true
            }
        }
    }

    // MARK: Edit

    /// Workout access is write-only. A versioned write can recreate a
    /// missing Health workout, so leave the decision with the lifter.
    private func healthUpdate(_ change: WorkoutEdit.Change) -> some View {
        PrgCard(m: m) {
            Text(healthFailed ? "Saved in Bruut. Apple Health couldn’t update." :
                 "Saved in Bruut. Updating Apple Health adds this workout if it’s missing.")
                .font(BruutFont.text(14, .medium, type))
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                guard !updatingHealth, let after = change.after, let id = after.sessionID,
                      let end = after.finished, let export = change.export else { return }
                // A retry may outlive a second change, deletion or undo.
                guard let current = WorkoutEdit.receipt(at: after.date), current.sessionID == id,
                      current.finished == end, WorkoutEdit.export(at: after.date) == export else {
                    healthChange = nil
                    return
                }
                updatingHealth = true
                Task {
                    let status = await WorkoutSaver.replace(id: id, start: after.date, end: end, export: export)
                    updatingHealth = false
                    healthFailed = status != .saved
                    if status == .saved { healthChange = nil }
                }
            } label: {
                WorkoutActionRow(title: updatingHealth ? "Updating Apple Health…" :
                                    (healthFailed ? "Try again" : "Update Apple Health"), m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("editUpdateHealth")
            Button { healthChange = nil } label: {
                WorkoutActionRow(title: "Keep changes in Bruut only", last: true, m: m)
            }
            .buttonStyle(PrgRowButtonStyle())
            .accessibilityIdentifier("editKeepLocal")
        }
        .disabled(updatingHealth)
    }

    /// A finished workout Bruut saved, not the one under way.
    private func canEdit(_ receipt: WorkoutLog?) -> Bool {
        guard let receipt, !updatingHealth else { return false }
        if let running = session.runningSessionID, receipt.sessionID == running { return false }
        return true
    }

    private func openEditor(at date: Date) {
        guard let lists = WorkoutEdit.current(), let receipt = WorkoutEdit.receipt(at: date) else { return }
        Feel.selection()
        correcting = Correcting(receipt: receipt, draft: WorkoutEdit.draft(receipt, sets: lists.sets, drops: lists.drops))
    }

    /// The workout at `start` as it's saved now.
    private static func load(at start: Date) -> CalendarWorkout? {
        guard let log = TrainingLog.logs.first(where: { $0.date == start }) else { return nil }
        return CalendarWorkout(log: log, sets: PlateWall.currentSets(now: HomeDemo.now).filter { $0.date == start })
    }

    // MARK: Title

    /// "Tue, Dec 8 · 6:42 PM – 7:40 PM", then "Workout 14 · 5-week streak".
    private func facts(number: Int, streak: Int) -> String {
        let day = workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        var place: [String] = []
        if number > 0 { place.append("Workout \(number)") }
        if streak > 1 { place.append("\(streak)-week streak") }
        return ["\(day) · \(workout.timeLine)", place.joined(separator: " · ")].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    // MARK: Summary

    private func summary(previous: CalendarWorkout?, records: [RecordPlate], drops: [LoggedSet]) -> some View {
        let lead = RecordPlate.lead(records, calendar: TrainingLog.calendar)
        let liftCount = Set(workout.liftSets.map(\.id) + drops.map { $0.lift.lowercased() }).count
        let label = liftCount > 0 ? "Done · \(countLabel(liftCount, "lift"))" : "Done"
        let against = previous.map { "vs \($0.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" }
        return PrgCard(m: m, bottom: lead == nil ? nil : 6) {
            PrgCardLabel(label: label, note: against, labelColor: BruutColor.green)
            let layout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                if let elapsed = workout.elapsed, elapsed > 0 { timeStat(elapsed: elapsed, previous: previous) }
                if workout.sets > 0 || !drops.isEmpty { setStat(previous: previous, drops: drops.count) }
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

    private func timeStat(elapsed: TimeInterval, previous: CalendarWorkout?) -> some View {
        let short = elapsed < 60
        let now = Int((elapsed / 60).rounded())
        let value = String(short ? max(1, Int(elapsed)) : now)
        var sub = ""
        if !short, let previous, let before = minutes(previous), (previous.elapsed ?? 0) >= 60 {
            let change = now - before
            sub = change == 0 ? "same" : "\(WorkoutText.signed(change)) min"
        } else if previous == nil {
            sub = "first one"
        }
        return stat("Time", value: value, unit: short ? "sec" : "min", sub: sub,
                    spoken: short ? "\(value) seconds" : "\(value) minutes")
    }

    private func setStat(previous: CalendarWorkout?, drops: Int) -> some View {
        let done = workout.liftSets.flatMap(\.sets)
        let planned = done.contains { $0.matchedTarget != nil }
        var sub = ""
        if drops > 0 {
            sub = "+ " + countLabel(drops, "drop")
        } else if planned {
            sub = "\(done.filter { $0.matchedTarget == true }.count) at target"
        } else if let previous, previous.sets > 0, workout.sets > 0 {
            let change = workout.sets - previous.sets
            sub = change == 0 ? "same" : WorkoutText.signed(change)
        } else if previous == nil {
            sub = "first one"
        }
        return stat("Sets", value: String(workout.sets), unit: nil, sub: sub, spoken: String(workout.sets))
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
                BruutEndChevron()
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

    /// Drops contribute to volume, but never enter the working rows used
    /// by Last, estimates, records or Repeat.
    private func dropSets(_ drops: [LoggedSet]) -> some View {
        let working = workout.liftSets.flatMap(\.sets)
        return PrgCard(m: m) {
            PrgCardLabel(label: "Drop sets")
            ForEach(Array(drops.enumerated()), id: \.offset) { index, drop in
                let parent = working.first { row in
                    if let id = drop.parentRowID { return row.rowID == id }
                    return row.occurrence == drop.occurrence && row.lift.lowercased() == drop.lift.lowercased()
                        && row.position == drop.dropOf
                }
                let place = (parent?.position ?? drop.dropOf).map { "Set \($0 + 1)" } ?? "Working set"
                VStack(alignment: .leading, spacing: 4) {
                    Text(ProgressInk.name(drop.lift))
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                    Text(parent == nil ? "\(place) · Not logged" : place)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                    Text("Drop \(drop.position + 1) · \(WorkoutEdit.savedLine(drop))")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                        .padding(.leading, 14)
                }
                .padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pastDrop-\(index)")
            }
        }
    }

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
        let timed = FullBodyRules.timedLifts.contains(lift.name)
        let unit: String? = timed ? "sec" : (board.number == "BW" || board.number == "–" ? nil : Units.current.symbol)
        let number = timed ? String(lift.top?.reps ?? 0) : board.number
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
                        BruutNumber(value: number, unit: unit, size: m.small ? 16 : 17,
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
            .accessibilityLabel(timed ? "\(lift.name), \(repsLine(lift))" : lift.spoken)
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
        if FullBodyRules.timedLifts.contains(lift.name) {
            return lift.sets.map { "\($0.reps) sec" }.joined(separator: " · ")
        }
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
        return "Last time · \(day) · " + WorkoutEdit.savedLine(row)
    }

    /// The lift's sets: number, what was done, the estimated max.
    private func table(_ lift: LiftSummary, sets: [LoggedSet], last: Bool) -> some View {
        let estimates = lift.sets.map { estimate($0, style: lift.style) }
        let showsEstimates = estimates.contains { $0 != nil }
        return VStack(alignment: .leading, spacing: 0) {
            if let previous = previousTop(lift, sets: sets) {
                Text(previous)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.85)
                    .padding(.top, 6)
            }
            if !type.isAccessibilitySize {
                HStack(spacing: 0) {
                    Text("Set").frame(width: 44, alignment: .leading)
                    Text("Done").frame(maxWidth: .infinity, alignment: .leading)
                    if showsEstimates { Text("Est. max").frame(width: 64, alignment: .trailing) }
                }
                .font(BruutFont.text(13, .medium, type))
                .foregroundStyle(BruutColor.grey2)
                .frame(minHeight: 22)
                .padding(.top, 4)
                .accessibilityHidden(true)
            }
            ForEach(lift.rows) { row in
                setRow(row, lift: lift, estimate: estimates[row.number - 1], showsEstimates: showsEstimates)
            }
            if showsEstimates && estimates.contains(nil) {
                Text("Estimates use 1 to 10 reps with weight.")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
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

    private func setRow(_ row: WorkoutSetRow, lift: LiftSummary, estimate: String?, showsEstimates: Bool) -> some View {
        let saved = lift.sets[row.number - 1]
        let timed = FullBodyRules.timedLifts.contains(lift.name)
        let description: String
        if timed || saved.enteredLoad != nil {
            let spoken = timed ? countLabel(saved.reps, "second") : WorkoutEdit.savedLine(saved)
            let effort = row.rpe.map { ", RPE " + $0 } ?? ""
            description = "Set \(row.number), " + spoken + effort + (row.record ? ", record" : "")
        } else {
            description = row.spoken
        }
        let estimateLabel = estimate.map { "Estimated max \($0) \(Units.current.spoken)" } ?? "No estimate"
        let stacked = type.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            Text(stacked ? "Set \(row.number)" : String(row.number))
                .foregroundStyle(BruutColor.grey2)
                .frame(width: stacked ? nil : 44, alignment: .leading)
            HStack(spacing: 6) {
                Text(WorkoutEdit.savedLine(saved))
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(row.record ? BruutColor.gold : BruutColor.text)
                    .lineLimit(stacked ? nil : 2)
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
            if stacked, let estimate {
                Text("Estimated max \(estimate) \(Units.current.symbol)")
                    .foregroundStyle(BruutColor.grey1)
            } else if showsEstimates && !stacked {
                Text(estimate ?? "")
                    .foregroundStyle(BruutColor.grey1)
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .font(BruutFont.text(13, .medium, type))
        .monospacedDigit()
        .frame(minHeight: 28)
        .padding(.vertical, stacked ? 6 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("pastSet-\(row.number)")
        .accessibilityLabel(Text(showsEstimates ? "\(description), \(estimateLabel)" : description))
    }

    /// The set's estimated max, for plain weight up to ten reps.
    private func estimate(_ s: LoggedSet, style: SetStyle) -> String? {
        guard style == .load || style == .pair else { return nil }
        let reps = LiftSummary.countedReps(s)
        guard s.weight > 0, (1...10).contains(reps) else { return nil }
        let e = StrengthPreview.estimate(pounds: s.weight, reps: reps)
        return e > 0 ? Units.number(e) : nil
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
            BruutEndChevron()
        }
        .frame(minHeight: sub == nil ? m.prgRow1 : m.prgRow2)
        .overlay(alignment: .bottom) {
            if !last { BruutColor.hair.frame(height: 1) }
        }
        .contentShape(.rect)
    }
}
