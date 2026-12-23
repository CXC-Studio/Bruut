import SwiftUI

/// Dark text on an amber chip.
enum TrainInk {
    static let amber = Color(red: 0.169, green: 0.09, blue: 0.0)
}

// MARK: - Workout preview

/// Today's workout as Start opens it (Route.workout), in Train's page kit:
/// the day's title and numbers, every lift with what it starts on (tap for
/// its history, records and how to), supersets as one block with Break, Add
/// a lift on your plan, Share, and START docked at the foot. Edit is the
/// header's word.
struct WorkoutPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.dynamicTypeSize) private var type
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var sharing: RoutineShareSelection?
    @State private var editing = false
    @State private var adding = false
    @State private var saveFailed = false
    /// A lift's sheet zooms out of the row that opened it.
    @Namespace private var zoom

    /// Today is a program day: the preview shows that day as the program
    /// sets it (its own supersets), the same as Train and Home.
    private var programDay: TodayWorkout? {
        guard !session.isActive else { return nil }
        let t = session.today
        return t.isProgramDay ? t : nil
    }

    private var reviewing: Bool { session.isActive && session.hasStoppedWork }
    private var editable: Bool { !session.isActive && (programDay?.editable ?? true) }

    /// A row of the card: a lift alone, or a superset's two.
    private struct LiftGroup: Identifiable {
        let first: Lift
        let second: Lift?
        let rest: Int
        var id: String { first.id }
    }

    var body: some View {
        let now = HomeDemo.now
        let preview = session.isActive ? nil : session.today
        let day = preview?.isProgramDay == true ? preview : nil
        let lifts = day?.items.map(\.shown) ?? session.lifts
        let groups = Self.groups(lifts, pairs: day?.pairs ?? session.pairs, rest: day?.pairRest ?? session.pairRest)
        let share = RoutineShareSelection(preview: preview, session: session)
        let onEdit: () -> Void = {
            Feel.selection()
            editing = true
        }
        TrnPage(title: reviewing ? "Review" : session.isActive ? "Under way" : "Today",
                action: editable ? "Edit" : nil, actionID: "previewEdit", onAction: editable ? onEdit : nil) {
            if reviewing {
                TrnTitle(label: "Stopped", title: "\(session.setsDone) completed sets")
                TrnNote(text: "Open your log to review completed work.")
                    .padding(.top, 8)
                    .accessibilityIdentifier("previewStopped")
            } else {
                title(day, lifts: lifts, now: now)
                liftsCard(day, lifts: lifts, groups: groups)
                    .padding(.top, 12)
            }
            // One note under the lifts: what the day asks you to know, else
            // when you'd be done.
            if let note = guidance(day) {
                TrnNote(text: note)
                    .padding(.top, 12)
                    .accessibilityIdentifier("previewProgramGuidance")
            } else if !NotificationPlanner.isSuppressed, let line = mathsLine(now: now) {
                TrnNote(text: line)
                    .padding(.top, 12)
                    .accessibilityIdentifier("previewMaths")
            }
            TrnSection(title: "More")
            Button {
                Feel.selection()
                sharing = share
            } label: {
                TrnRow(title: "Share this workout", sub: "A link or a code a friend can scan", last: true) {
                    TrnGlyph(kind: .share)
                }
            }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier("shareRoutineButton")
        } foot: {
            startKey(preview)
        }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
                .navigationTransition(.zoom(sourceID: lift.id, in: zoom))
        }
        .navigationDestination(isPresented: $adding) {
            ExerciseLibraryView(onPick: { e in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    session.addLift(e)
                    session.select(0)
                    keepPlan()
                }
            }, title: "Add a lift", pushed: true)
        }
        .alert("Plan couldn’t be saved", isPresented: $saveFailed) {
            Button("Close", role: .cancel) {}
        } message: {
            Text("This edit is only on screen. Check storage and save again in Edit.")
        }
        .navigationDestination(isPresented: $editing) { PlanEditorSheet() }
        .navigationDestination(item: $pairing) { lift in PairSheet(lift: lift) { keepPlan() } }
        .navigationDestination(item: $sharing) { selection in
            ShareRoutineSheet(selection: selection).id(selection.id)
        }
    }

    /// A lift added here, or a superset made or broken, is part of the plan
    /// Start opens next time too.
    private func keepPlan() {
        guard !session.isActive, !Motion.uiTesting else { return }
        saveFailed = !TodayPlan.save(name: session.title, lifts: session.lifts, pairs: session.pairs, pairRest: session.pairRest)
    }

    /// The day's own note, a sentence a line so none leaves a word behind,
    /// and why there's no Edit on a day that can't be edited.
    private func guidance(_ day: TodayWorkout?) -> String? {
        guard let day else { return nil }
        let words = [day.note?.replacingOccurrences(of: ". ", with: ".\n"),
                     day.isProgramDay && !day.editable ? "The program sets this day, so it isn’t edited here." : nil]
        let shown = words.compactMap { $0 }.filter { !$0.isEmpty }
        return shown.isEmpty ? nil : shown.joined(separator: "\n")
    }

    /// START, RESUME, or Review log once work has stopped.
    @ViewBuilder
    private func startKey(_ preview: TodayWorkout?) -> some View {
        let label = reviewing ? "Review log" : session.isActive ? "Resume workout" : "Start " + (preview?.title ?? session.title)
        if reviewing || NotificationPlanner.isSuppressed {
            Button {
                Feel.selection()
                if session.isActive { session.showsLogger = true } else { session.start() }
            } label: { Text(reviewing ? "Review log" : session.isActive ? "Resume" : "Start") }
                .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.text))
                .accessibilityLabel(label)
                .accessibilityIdentifier("previewStart")
        } else {
            Button {
                Feel.play(.start)
                if session.isActive { session.showsLogger = true } else { session.start() }
            } label: { BruutPlayLabel(session.isActive ? "Resume" : "Start") }
                .buttonStyle(BruutRedKeyStyle(height: BruutButton.primaryHeight))
                .workoutZoomSource(workoutZoom)
                .accessibilityLabel(label)
                .accessibilityIdentifier("previewStart")
        }
    }

    // MARK: The title and the lifts

    private func title(_ day: TodayWorkout?, lifts: [Lift], now: Date) -> some View {
        let cal = TrainingLog.calendar
        let weekday = (cal.component(.weekday, from: now) + 5) % 7
        let label = TrainCardWords.eyebrow(weekday: weekday, day: cal.component(.day, from: now),
                                           tail: session.isActive ? "Under way" : "Today")
        let sets = day?.setCount ?? session.setsTotal
        var note = "\(sets) \(sets == 1 ? "set" : "sets")"
        if let m = day.flatMap({ TrainPace.estimate($0) }) ?? TrainPace.estimate(lifts) { note = "\(m) min · " + note }
        return TrnTitle(label: label + (day.flatMap { TrainBoardState.weekCaps($0) }.map { " · " + $0 } ?? ""),
                        note: note, title: day?.title ?? session.title)
            .accessibilityIdentifier("previewTitle")
    }

    /// Every lift, supersets as one block, then Add a lift on your plan.
    private func liftsCard(_ day: TodayWorkout?, lifts: [Lift], groups: [LiftGroup]) -> some View {
        let readOnly = day != nil || session.isActive
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if let second = g.second {
                    supersetBlock(g.first, second, rest: g.rest, readOnly: readOnly, day: day,
                                  last: i == groups.count - 1 && readOnly)
                } else {
                    liftRow(g.first, day: day, linkable: !readOnly && lifts.count > 1,
                            last: i == groups.count - 1 && readOnly)
                }
            }
            if !readOnly {
                Button {
                    Feel.selection()
                    adding = true
                } label: {
                    TrnRow(title: "Add a lift", value: "\(ExerciseLibrary.everything.count)", valueColor: BruutColor.grey2,
                           last: true, inset: true) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("previewAddLift")
            }
        }
        .trnCard(top: 2, bottom: 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("previewCard")
    }

    /// The lifts in order, each superset folded into one group.
    private static func groups(_ lifts: [Lift], pairs: [String: String], rest: [String: Int]) -> [LiftGroup] {
        var out: [LiftGroup] = []
        var used: Set<String> = []
        for lift in lifts where !used.contains(lift.id) {
            used.insert(lift.id)
            if let id = pairs[lift.id], let b = lifts.first(where: { $0.id == id }), !used.contains(b.id) {
                used.insert(b.id)
                out.append(LiftGroup(first: lift, second: b, rest: rest[lift.id] ?? 90))
            } else {
                out.append(LiftGroup(first: lift, second: nil, rest: 0))
            }
        }
        return out
    }

    /// The scheme and top weight a lift starts on: the program day's sets,
    /// else what Start opens for the plan.
    private func planned(_ lift: Lift, day: TodayWorkout?) -> (scheme: String, top: Int) {
        if let item = day?.items.first(where: { $0.lift.id == lift.id }) {
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: item.topRow?.allOut ?? false,
                                          topReps: item.topRow?.reps, weights: item.sets.map(\.weight)), item.top)
        }
        let top = session.plannedTop(lift)
        if let item = session.plannedItem(lift) {
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: false, topReps: item.topRow?.reps,
                                          weights: item.sets.map(\.weight)), top)
        }
        return (lift.target, top)
    }

    /// A lift: its figure, name and scheme, the weight it starts on; tap
    /// for its history and how to. On your plan the link key pairs it.
    private func liftRow(_ lift: Lift, day: TodayWorkout?, linkable: Bool, last: Bool, tag: String? = nil) -> some View {
        let p = planned(lift, day: day)
        let weight = TrnWords.weight(lift, top: p.top)
        let large = type.isAccessibilitySize
        return HStack(spacing: 8) {
            Button {
                Feel.selection()
                detail = lift
            } label: {
                HStack(spacing: 12) {
                    TrnLiftGlyph(name: lift.name)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            if let tag {
                                Text(tag)
                                    .font(BruutFont.text(11, .bold, type))
                                    .foregroundStyle(BruutColor.grey2)
                            }
                            LiftNameText(lift.name)
                                .font(BruutFont.text(15, .semibold, type))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(large ? 3 : 1)
                        }
                        Text(lift.eachHand(p.scheme, top: p.top))
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .monospacedDigit()
                            .lineLimit(large ? 3 : 1)
                    }
                    Spacer(minLength: 4)
                    if let weight {
                        if weight.unit == nil {
                            BruutNumber(value: weight.value, size: 17)
                                .accessibilityLabel("Body weight")
                        } else {
                            BruutNumber(value: weight.value, unit: weight.unit, size: 17)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(BruutPressStyle())
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier(lift.id == "bb-bench-p0" ? "lift-bench" : "lift-\(lift.id)")
            if linkable {
                Button {
                    Feel.selection()
                    pairing = lift
                } label: {
                    BruutGlyphShape(d: "M6 8.5a3 3 0 0 1 3-3h1.5M8 5.5h-1a3 3 0 0 0 0 6h1M12.5 5.5h1a3 3 0 0 1 0 6h-1M9 8.5h4")
                        .stroke(BruutColor.grey1, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .frame(width: 14, height: 14)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(BruutColor.raised))
                        .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(BruutPressStyle())
                .padding(.trailing, -8)
                .accessibilityLabel("Superset \(HomeLiftName.shown(lift.name)) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 36) }
        }
    }

    /// A superset: its line and Break, then A1 and A2.
    private func supersetBlock(_ a: Lift, _ b: Lift, rest: Int, readOnly: Bool, day: TodayWorkout?, last: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                BruutEyebrow(text: "Superset · rest \(TimeInterval(rest).clock) after both")
                Spacer(minLength: 8)
                if !readOnly {
                    Button("Break") {
                        Feel.selection()
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) }
                        keepPlan()
                    }
                    .font(BruutFont.text(13, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(minHeight: 44)
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("break-\(a.id)")
                }
            }
            .padding(.leading, 36)
            .frame(minHeight: readOnly ? 30 : 44)
            liftRow(a, day: day, linkable: false, last: false, tag: "A1")
            liftRow(b, day: day, linkable: false, last: last, tag: "A2")
        }
    }

    /// "Done by 5:35 PM": now plus the minutes your pace gives (`TrainPace`,
    /// `TrainFinish`). The minutes and the first lift are already above.
    private func mathsLine(now: Date) -> String? {
        guard !session.isActive else { return nil }
        let minutes = programDay.flatMap { TrainPace.estimate($0) } ?? TrainPace.estimate(session.lifts)
        guard let minutes, minutes > 0 else { return nil }
        let end = TrainFinish.doneBy(now: now, minutes: minutes)
        return "Done by " + end.formatted(date: .omitted, time: .shortened)
    }
}

/// The page's side margin, read inside the page, which picks it.
private struct PageSides: ViewModifier {
    @Environment(\.trnMetrics) private var k

    func body(content: Content) -> some View { content.padding(.horizontal, k.gutter) }
}

/// Superset a lift with a neighbour, and the rest after both: a page.
private struct PairSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let lift: Lift
    /// The superset is in the session: the page under this one saves it.
    let onMade: () -> Void
    @State private var partnerID: String?
    @State private var rest = 90

    private var neighbours: [Lift] {
        guard let i = session.lifts.firstIndex(where: { $0.id == lift.id }) else { return [] }
        return [i + 1, i - 1]
            .filter { session.lifts.indices.contains($0) }
            .map { session.lifts[$0] }
            .filter { session.partner(of: $0.id) == nil }
    }

    var body: some View {
        TrnPage(title: "Superset") {
            TrnTitle(label: "Superset", title: HomeLiftName.shown(lift.name))
            TrnNote(text: "One set of each back to back, then rest once.")
                .padding(.top, 8)
            TrnSection(title: "With")
            if neighbours.isEmpty {
                TrnNote(text: "The lifts next to this one are already paired.")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(neighbours) { other in
                        TrnChip(text: other.name, on: (partnerID ?? neighbours.first?.id) == other.id,
                                id: "pairWith-\(other.id)") { partnerID = other.id }
                    }
                }
                .modifier(PageSides())
            }
            TrnSection(title: "Rest after both")
            TrnStepper(value: TimeInterval(rest).clock, canDown: rest > 15, canUp: rest < 600,
                       label: "Rest after both", id: "pairRest",
                       down: { rest = max(15, rest - 15) }, up: { rest = min(600, rest + 15) })
                .modifier(PageSides())
        } foot: {
            Button {
                if let other = partnerID ?? neighbours.first?.id {
                    Feel.selection()
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.makeSuperset(lift.id, with: other, rest: rest) }
                    onMade()
                }
                dismiss()
            } label: { Text("Make superset") }
                .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.text))
                .disabled(neighbours.isEmpty)
                .accessibilityIdentifier("makeSuperset")
        }
    }
}
