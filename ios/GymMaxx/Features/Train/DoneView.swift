import SwiftUI

/// After the last set. Top to bottom: the workout's name and date, its key
/// numbers, the gold award for its best record (only when there is one),
/// each lift in a compact row against its last session, what progression
/// suggests next time, then the week and where the workout was saved.
/// Every number comes from the summary worked out when the workout was
/// finished; nothing is filled in when it's missing. No confetti, no glow,
/// nothing looping, and nothing to wait for: everything but the award is
/// there at once, and the award never blocks a tap.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sharing = false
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
    }

    private var current: Kept {
        if let kept { return kept }
        let summary = session.summary ?? .empty
        let report = CompletionReport.make(lifts: session.lifts, sets: session.sets,
                                           programLifts: session.programLifts)
        let story = StoryWorkout.finished(summary: summary, report: report, lifts: session.lifts, sets: session.sets)
        return Kept(summary: summary, report: report, story: story)
    }

    /// Numbers roll up once, together, in about half a second.
    private static let roll = Motion.glide

    var body: some View {
        let k = current
        VStack(spacing: Space.g3) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g4) {
                    header(k.summary)
                    numbers(k.summary)
                    if let plate = k.report.plate {
                        records(plate, others: k.report.otherRecords)
                    }
                    lifts(k.report)
                    if k.summary.sets > 0 { musclesLink }
                    if !k.report.next.isEmpty {
                        nextTime(k.report.next)
                    }
                    week
                    savedLine
                    if session.healthSave == .failed { notSavedCard }
                }
                .padding(.top, Space.g3)
                .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)

            actions
        }
        .sprintScreen()
        .bruutBackground()
        .fullScreenCover(isPresented: $sharing) { ShareCardView(workout: k.story) }
        .onAppear {
            if kept == nil { kept = k }
        }
        .task {
            await enter(hasPlate: k.report.plate != nil, short: k.summary.sets <= 2)
            badgesReady = true
        }
        .task { await markRolled() }
        // Badges this workout earned, after the screen (and its award) has
        // landed, and never over the share card.
        .badgeMoments(badgesReady ? LiftBadge.all.map(\.info) : [], ready: badgesReady && !sharing)
    }

    // MARK: Header

    /// The workout's real name, big, with the date. VoiceOver reads the
    /// whole summary here first.
    private func header(_ s: WorkoutSummary) -> some View {
        let short = s.sets <= 2
        return VStack(alignment: .leading, spacing: Space.g1) {
            Caps(text: eyebrow(s), color: short ? Sprint.muted : Sprint.green)
            Text(name(s))
                .font(.displayXL)
                .textCase(.uppercase)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color.white)
                // The one stamped title in Train. Lands after the summary is
                // up; silent, because the finish haptic is still playing.
                .stampIn(delay: .milliseconds(250), haptic: false)
            Text(dateLine(s)).tSub()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary(s))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("doneHeader")
    }

    /// One or two sets is a short session: said plainly, no celebration.
    private func eyebrow(_ s: WorkoutSummary) -> String {
        s.sets <= 2 ? "Short session saved" : "Workout complete"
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
        var out = "\(eyebrow(s)). \(name(s)), \(dateLine(s)). \(minutes), \(s.setsText), \(s.liftsText), \(s.volume.grouped) pounds lifted"
        if !s.records.isEmpty { out += ", \(s.recordsText)" }
        return out + "."
    }

    // MARK: Numbers

    /// Time and volume large, then sets, lifts and records. Each row folds
    /// to a column when it doesn't fit (large Dynamic Type).
    private func numbers(_ s: WorkoutSummary) -> some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Space.g6) {
                    mainStats(s)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: Space.g3) {
                    mainStats(s)
                }
            }
            Rectangle().fill(Sprint.line).frame(height: 1)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Space.g6) {
                    countStats(s)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: Space.g3) {
                    countStats(s)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("doneProgress")
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneTiles")
    }

    @ViewBuilder
    private func mainStats(_ s: WorkoutSummary) -> some View {
        let minutes = s.duration < 60 ? "under a minute" : "\(s.minutesText) minutes"
        stat(s.minutesText, unit: "min", label: "Time", font: .numeralL, gold: false,
             id: "doneTime", spoken: "Time, \(minutes)")
        stat(s.volume.grouped, unit: "lb", label: "Volume", font: .numeralL, gold: false,
             id: "doneVolume", spoken: "Volume, \(s.volume.grouped) pounds")
    }

    @ViewBuilder
    private func countStats(_ s: WorkoutSummary) -> some View {
        stat("\(s.sets)", unit: "", label: s.sets == 1 ? "Set" : "Sets", font: .numeralM, gold: false,
             id: "doneSets", spoken: s.setsText)
        stat("\(s.liftsDone)", unit: "of \(s.liftsPlanned)", label: s.liftsPlanned == 1 ? "Lift" : "Lifts",
             font: .numeralM, gold: false, id: "doneExercises", spoken: s.liftsText)
        if !s.records.isEmpty {
            stat("\(s.records.count)", unit: "", label: s.records.count == 1 ? "Record" : "Records",
                 font: .numeralM, gold: true, id: "doneRecords", spoken: s.recordsText)
        }
    }

    private func stat(_ value: String, unit: String, label: String, font: Font, gold: Bool,
                      id: String, spoken: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Caps(text: label, color: gold ? Sprint.gold : Sprint.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                RollNumber(value, from: rolled ? nil : RollNumber.zeroed(value), font: font,
                           color: gold ? Sprint.gold : Color.white, animation: Self.roll)
                if !unit.isEmpty { UnitText(unit) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
    }

    // MARK: Records

    /// The best record on the gold award, the rest as compact gold rows.
    /// Only drawn when the workout has a real record.
    private func records(_ plate: CompletionReport.RecordRow, others: [CompletionReport.RecordRow]) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .center, spacing: Space.g4) {
                // Sized by width; the art sets its own height.
                GoldPlateView(title: plate.lift, detail: plate.set)
                    .frame(width: 124)
                    .scaleEffect(x: 1 + (1 - plateSquash) * 0.6, y: plateSquash, anchor: .bottom)
                    .offset(y: plateDrop)
                    .opacity(plateOpacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Caps(text: "New record", color: Sprint.gold)
                    Text(plate.lift).tTitle().foregroundStyle(Color.white).lineLimit(2)
                    Text(plate.set)
                        .font(.numeralM)
                        .foregroundStyle(Sprint.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(plate.was).tSub().lineLimit(2)
                }
                .opacity(recordTextShown ? 1 : 0)
                Spacer(minLength: 0)
            }
            .card()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("New record: \(plate.lift), \(plate.set). \(plate.line)")
            .accessibilityIdentifier("donePlate")

            if !others.isEmpty {
                ListCard {
                    ForEach(Array(others.enumerated()), id: \.offset) { i, r in
                        otherRecord(r, last: i == others.count - 1)
                            .accessibilityIdentifier("doneRecordRow-\(i)")
                    }
                }
                .opacity(recordTextShown ? 1 : 0)
            }
        }
    }

    /// "Incline DB Press / 75 lb each × 10 · was 70 × 10", beside a small plate.
    private func otherRecord(_ r: CompletionReport.RecordRow, last: Bool) -> some View {
        HStack(spacing: Space.g3) {
            GoldPlateView(compact: true)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.lift).tTitle().foregroundStyle(Color.white).lineLimit(1)
                Text("\(Text(r.set).foregroundStyle(Sprint.gold).fontWeight(.semibold)) · \(r.was)").tSub()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Sprint.line).frame(height: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Record: \(r.lift), \(r.set). \(r.line)")
    }

    // MARK: Lifts

    /// One compact row per lift: sets done of planned, the best set, and how
    /// it went against the last real session. Skipped lifts come last.
    private func lifts(_ r: CompletionReport) -> some View {
        let firstRecord = r.rows.firstIndex(where: \.record)
        return VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Lifts")
            ListCard {
                ForEach(Array(r.rows.enumerated()), id: \.offset) { i, row in
                    liftRow(row, last: i == r.rows.count - 1)
                        .accessibilityIdentifier(i == firstRecord ? "doneRecord" : "doneLift-\(i)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneReceipt")
    }

    private func liftRow(_ row: CompletionReport.LiftRow, last: Bool) -> some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.lift)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(row.skipped ? Sprint.muted : Color.white)
                        .lineLimit(1)
                    if row.record { RecordMark(size: 16) }
                }
                if let best = row.best {
                    Text("\(row.setsText) · best \(best)").tSub().lineLimit(2)
                }
            }
            Spacer(minLength: Space.g2)
            if row.skipped {
                Text("Skipped").tCap()
            } else if let trend = row.trend {
                trendChip(trend)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(Sprint.line).frame(height: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(row))
    }

    /// "+5 lb" with an up arrow in green; same, down and baseline in grey.
    /// The words carry the meaning, not the colour.
    private func trendChip(_ t: CompletionReport.Trend) -> some View {
        let up = t.kind == .up
        let fill: Color = up ? Sprint.green.opacity(0.14) : Sprint.s2
        return HStack(spacing: 3) {
            if let icon = trendIcon(t.kind) {
                Image(systemName: icon).font(.system(size: 10, weight: .heavy))
            }
            Text(t.short).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .foregroundStyle(up ? Sprint.green : Sprint.muted)
        .padding(.horizontal, Space.g2)
        .frame(minHeight: 24)
        .background(fill, in: .capsule)
        .accessibilityHidden(true)
    }

    private func trendIcon(_ kind: CompletionReport.Trend.Kind) -> String? {
        switch kind {
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .same: return "equal"
        case .first: return nil
        }
    }

    private func spoken(_ row: CompletionReport.LiftRow) -> String {
        guard let best = row.best else { return "\(row.lift), skipped" }
        var out = row.lift
        if row.record { out += ", new record" }
        out += ", \(row.setsText), best \(best)"
        if let trend = row.trend { out += ", \(trend.spoken)" }
        return out
    }

    // MARK: Next time

    /// What progression will start each lift on next time. A suggestion,
    /// and only for lifts trained today that the progression rule covers.
    private func nextTime(_ lines: [CompletionReport.NextLine]) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: "Next time · suggested")
            ListCard {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, n in
                    Text("\(Text(n.lift).foregroundStyle(Color.white).fontWeight(.semibold)) · \(n.text)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            if i < lines.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) }
                        }
                        .accessibilityLabel("\(n.lift), suggested next time: \(n.text)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneNext")
    }

    // MARK: Muscles

    /// A quiet way to the muscle map: closes the Done screen and opens it.
    private var musclesLink: some View {
        Button {
            session.close()
            AppNavigator.shared.request = .muscles
        } label: {
            HStack(spacing: Space.g1) {
                Text("See what it worked")
                Image(systemName: "chevron.right").font(.caption.weight(.bold))
                Spacer(minLength: 0)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Sprint.muted)
            .frame(minHeight: 44)
            .padding(.horizontal, Space.g1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("See what it worked")
        .accessibilityHint("Closes this and opens the muscle map")
        .accessibilityIdentifier("doneMuscles")
    }

    // MARK: Week and saving

    /// Days trained this week against the target, said once.
    private var week: some View {
        let s = TrainingLog.summary()
        let done = s.current?.sessions ?? 0
        let target = s.current?.target ?? 0
        let left = max(0, target - done)
        let locked = session.lockedWeek
        let title = locked.map { "Week done · \($0)-week streak" } ?? "This week: \(done) of \(target) days"
        let detail: String
        if locked != nil {
            detail = "Anything more this week is a bonus."
        } else if left == 0 {
            detail = "Week's target already hit."
        } else if left == 1 {
            detail = "One more by Sunday keeps the streak going."
        } else {
            detail = "\(left) more by Sunday keeps the streak going."
        }
        return HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tTitle().foregroundStyle(Color.white)
                Text(detail).tSub()
            }
            Spacer(minLength: Space.g2)
            HStack(spacing: 4) {
                ForEach(0..<max(1, target), id: \.self) { i in
                    Capsule()
                        .fill(i < done ? Sprint.green : Sprint.track)
                        .frame(width: 12, height: 6)
                }
            }
            .accessibilityHidden(true)
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneStreak")
    }

    /// Where the workout went, in plain text. Apple Health's answer comes in
    /// after the screen shows, so it says so until it does.
    private var savedLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(session.healthSave == .saved ? Sprint.green : Sprint.muted)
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

    /// Shown when Apple Health didn't take the workout. The log itself is
    /// already safe on the phone.
    private var notSavedCard: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: Space.g3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Sprint.amber)
                    .frame(width: 28, height: 28)
                    .background(Sprint.amber.opacity(0.16), in: .circle)
                Text("Didn't reach Apple Health").tTitle()
            }
            Text("Your workout is safe in Bruut. Health didn't take it, so it won't count in Fitness until it does.").tSub()
            HStack(spacing: Space.g2) {
                Button { session.saveToHealth() } label: { Label("Try again", systemImage: "arrow.clockwise") }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("retryHealthSave")
                Button { UIPasteboard.general.string = session.summaryText; copied = true } label: {
                    Label(copied ? "Copied" : "Copy as text", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.sprint(.secondary, .small))
            }
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Sprint.amber.opacity(0.35), lineWidth: 1))
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityIdentifier("notSavedCard")
    }

    // MARK: Actions

    private var actions: some View {
        HStack(spacing: Space.g2) {
            Button { sharing = true } label: {
                Label("Share", systemImage: "square.and.arrow.up")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Space.g5)
                    .frame(minHeight: 52)
                    .contentShape(.rect(cornerRadius: Radius.control, style: .continuous))
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.control, style: .continuous))
            .accessibilityLabel("Share")
            .accessibilityIdentifier("shareWorkout")
            Button("Done") { session.close() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("saveWorkout")
        }
        .padding(.bottom, Space.g2)
    }

    // MARK: Entrance

    /// One haptic for finishing; then, with a record, the award drops into
    /// its slot, lands with one firm clunk, and its words appear. Everything
    /// else is already on screen and usable while it falls.
    private func enter(hasPlate: Bool, short: Bool) async {
        guard !entered else { settle(); return }
        entered = true
        if short { quietFinish() } else { Feel.finished() }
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
        // One small, heavily damped rebound, then still. The words follow.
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

    /// A short session gets one plain success tap, not the finish pattern.
    private func quietFinish() {
        guard Feel.hapticsOn, !Motion.uiTesting else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
