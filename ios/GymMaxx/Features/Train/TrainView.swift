import SwiftUI

/// Dark text on an amber chip.
enum TrainInk {
    static let amber = Color(red: 0.169, green: 0.09, blue: 0.0)
}

// MARK: - Workout preview

/// The workout preview (train-pages.html, option A): the day card you
/// tapped, opened. Every lift with its target as AD1's row; on your plan a
/// link circle pairs a lift with its neighbour, a superset is one block
/// with Break, and "Add a lift" ends the card. Tap a lift for its history,
/// records and how to. Under the card the minutes and when you'd be done;
/// Edit and Share sit in the header, back top left; Start in the slot.
struct WorkoutPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @State private var scrolled = false
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var sharing: RoutineShareSelection?
    @State private var editing = false
    @State private var adding = false
    @State private var saveFailed = false
    /// Where the list rests under Start when the page appears (shared rules
    /// §3): Start may cut a row's box, never its letters. Chosen once.
    @State private var rest: CGFloat?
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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if reviewing {
                    Text("\(session.setsDone) completed sets").tTitle()
                        .padding(.top, 10)
                    Text("Open your log to review completed work.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Space.g2)
                        .accessibilityIdentifier("previewStopped")
                } else {
                    card(day, lifts: lifts, groups: groups, now: now)
                        .padding(.top, 10)
                }
                if let note = day?.note {
                    Text(note).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                        .accessibilityIdentifier("previewProgramGuidance")
                }
                if !NotificationPlanner.isSuppressed, let line = mathsLine(now: now) {
                    TileType.text(line, size: TrainLook.sentenceSize, plain: Color.white.opacity(0.66))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .accessibilityIdentifier("previewMaths")
                }
            }
            .sprintScreen()
            .padding(.top, max(0, Space.g1 + (rest ?? 0)))
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .progressRest($rest, gap: 20, above: HomeLook.navGap + 52)
        .trackScrolled($scrolled, threshold: 100)
        .safeAreaInset(edge: .top, spacing: 0) {
            header(now, share: RoutineShareSelection(preview: preview, session: session))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Start right above the floating nav, as on Train.
            Button {
                if session.isActive { session.showsLogger = true }
                else { session.start() }
            } label: {
                TrainKey(title: reviewing ? "Review log" : session.isActive ? "Resume" : "Start",
                         primary: !reviewing && !NotificationPlanner.isSuppressed)
                    .contentShape(.rect)
            }
            // Keep the accessibility target on the visible button. The
            // backdrop and the space for the floating tabs are outside it.
            .accessibilityIdentifier("previewStart")
            .accessibilityLabel(reviewing ? "Review log" : session.isActive ? "Resume workout" : "Start " + (preview?.title ?? session.title))
            .buttonStyle(.plain)
            .pressFeel()
            .workoutZoomSource(workoutZoom)
            .padding(.horizontal, Space.gutter)
            // The nav floats over the page: Start ends 20 above it.
            .padding(.bottom, BottomNav.floating(workout: session.isActive) + HomeLook.navGap)
            .background { SlotBackdrop() }
        }
        .bruutBackground()
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
                .navigationTransition(.zoom(sourceID: lift.id, in: zoom))
        }
        .sheet(isPresented: $adding) {
            ExerciseLibraryView { e in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    session.addLift(e)
                    session.select(0)
                    if !session.isActive && !Motion.uiTesting {
                        saveFailed = !TodayPlan.save(name: session.title, lifts: session.lifts)
                    }
                }
            }
        }
        .alert("Plan couldn’t be saved", isPresented: $saveFailed) {
            Button("Close", role: .cancel) {}
        } message: {
            Text("This edit is only on screen. Check storage and save again in Edit.")
        }
        .navigationDestination(isPresented: $editing) { PlanEditorSheet() }
        .sheet(item: $pairing) { lift in
            PairSheet(lift: lift)
        }
        .sheet(item: $sharing) { selection in
            ShareRoutineSheet(selection: selection).id(selection.id)
        }
        .aheadPage()
    }

    private func header(_ now: Date, share: RoutineShareSelection) -> some View {
        LibraryHeader(title: reviewing ? "Review" : session.isActive ? "Under way" : "Today", scrolled: scrolled) {
            HStack(spacing: Space.g2) {
                if editable {
                    HeaderCircle(systemName: "slider.horizontal.3", label: "Edit", onWash: false) { editing = true }
                        .accessibilityIdentifier("previewEdit")
                }
                HeaderCircle(systemName: "square.and.arrow.up", label: "Share routine", onWash: false) { sharing = share }
                    .accessibilityIdentifier("shareRoutineButton")
            }
        }
    }

    // MARK: The card

    /// The day card opened: its eyebrow and week, the title and its numbers,
    /// every lift, then Add a lift on your plan.
    private func card(_ day: TodayWorkout?, lifts: [Lift], groups: [LiftGroup], now: Date) -> some View {
        let cal = TrainingLog.calendar
        let weekday = (cal.component(.weekday, from: now) + 5) % 7
        let eyebrow = TrainCardWords.eyebrow(weekday: weekday, day: cal.component(.day, from: now),
                                             tail: session.isActive ? "Under way" : "Today")
        let title = day?.title ?? session.title
        let sets = day?.setCount ?? session.setsTotal
        var stats: [TrainStat] = []
        if let m = day.flatMap({ TrainPace.estimate($0) }) ?? TrainPace.estimate(lifts) {
            stats.append(TrainStat(value: "\(m)", word: "min"))
        }
        stats.append(TrainStat(value: "\(sets)", word: sets == 1 ? "set" : "sets"))
        let readOnly = day != nil || session.isActive
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                TrainCaps(text: eyebrow)
                Spacer(minLength: Space.g2)
                if let caps = day.flatMap({ TrainBoardState.weekCaps($0) }) {
                    TrainCaps(text: caps, color: TrainLook.second)
                }
            }
            .frame(height: 14)
            .padding(.horizontal, 2)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(TileType.number(28)).tracking(-1.12)
                    .accessibilityIdentifier("previewTitle")
                TrainStats(stats: stats)
            }
            .padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                    if let second = g.second {
                        supersetBlock(g.first, second, rest: g.rest, readOnly: readOnly, day: day)
                            .padding(.top, i == 0 ? 0 : 6)
                    } else {
                        liftRow(g.first, readOnly: readOnly, day: day, linkable: !readOnly && lifts.count > 1)
                            .overlay(alignment: .top) { if i > 0 && groups[i - 1].second == nil { TrainRule().padding(.trailing, readOnly ? 0 : 38) } }
                    }
                }
                if !readOnly {
                    Button { adding = true } label: {
                        HStack(spacing: 11) {
                            Image(systemName: "plus")
                                .font(.subheadline.weight(.bold))
                                .frame(width: 30)
                            Text("Add a lift").font(TrainLook.rowName)
                            Spacer()
                            Text("from \(ExerciseLibrary.all.count)").font(TrainLook.statWord).foregroundStyle(Ahead.columnInk)
                        }
                        .foregroundStyle(TrainLook.second)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .top) { TrainRule() }
                    .padding(.top, 6)
                    .accessibilityIdentifier("previewAddLift")
                } else if let day, day.isProgramDay {
                    Text(day.editable ? "The program's day. Edit changes it each time it comes round."
                                      : "The program's day, so it isn't edited here.")
                        .font(TrainLook.rowScheme)
                        .foregroundStyle(TrainLook.quietInk)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .overlay(alignment: .top) { TrainRule() }
                        .padding(.top, 6)
                }
            }
            .padding(.top, 20)
        }
        .trainPanel()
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
    private func planned(_ lift: Lift, day: TodayWorkout?) -> (scheme: String, weight: String, unit: String?) {
        if let item = day?.items.first(where: { $0.lift.id == lift.id }) {
            let w = TrainBoardState.weight(item.lift, top: item.top)
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: item.topRow?.allOut ?? false, topReps: item.topRow?.reps, weights: item.sets.map(\.weight)), w.value, w.unit)
        }
        let w = TrainBoardState.weight(lift, top: session.plannedTop(lift))
        if let item = session.plannedItem(lift) {
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: false, topReps: item.topRow?.reps, weights: item.sets.map(\.weight)), w.value, w.unit)
        }
        return (lift.target, w.value, w.unit)
    }

    /// AD1's row, 52 tall: tap for the lift's history and how to; the link
    /// circle pairs it with a neighbour.
    private func liftRow(_ lift: Lift, readOnly: Bool, day: TodayWorkout?, linkable: Bool) -> some View {
        let name = lift.name
        let p = planned(lift, day: day)
        return HStack(spacing: 10) {
            Button { detail = lift } label: {
                TrainLiftRow(name: name, glyph: lift.glyph, scheme: p.scheme, weight: p.weight, unit: p.unit, height: 52)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier(lift.id == "bb-bench-p0" ? "lift-bench" : "lift-\(lift.id)")
            if linkable {
                Button { pairing = lift } label: {
                    Image(systemName: "link")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(TrainLook.second)
                        .frame(width: 28, height: 28)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: 28, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Superset \(lift.name) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
    }

    /// A superset: one block on white 3.5%, its caps and Break, the A1 and
    /// A2 tags on a 2 pt bracket.
    private func supersetBlock(_ a: Lift, _ b: Lift, rest: Int, readOnly: Bool, day: TodayWorkout?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.g2) {
                TrainCaps(text: "Superset · rest \(TimeInterval(rest).clock) after both")
                Spacer(minLength: Space.g2)
                if !readOnly {
                    Button("Break") {
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) }
                    }
                    .font(TrainLook.chip)
                    .foregroundStyle(TrainLook.second)
                    .frame(minHeight: Space.minHit)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("break-\(a.id)")
                }
            }
            .padding(.leading, 32)
            .padding(.trailing, 2)
            .frame(minHeight: readOnly ? 30 : 36)
            HStack(alignment: .center, spacing: 6) {
                VStack(spacing: 0) {
                    Text("A1").font(TrainLook.rowCaps).foregroundStyle(TrainLook.quietInk).frame(height: 52)
                    Text("A2").font(TrainLook.rowCaps).foregroundStyle(TrainLook.quietInk).frame(height: 52)
                }
                .frame(width: 22)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.28)).frame(width: 2).padding(.vertical, 14).offset(x: -6)
                }
                VStack(spacing: 0) {
                    liftRow(a, readOnly: readOnly, day: day, linkable: false)
                    liftRow(b, readOnly: readOnly, day: day, linkable: false)
                        .overlay(alignment: .top) { TrainRule() }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .background(Color.white.opacity(0.035), in: .rect(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, -8)
    }

    /// "About 49 min. Done by 5:35 PM. Deadlift first.": the minutes from
    /// your pace (`TrainPace`), done by now plus them (`TrainFinish`).
    private func mathsLine(now: Date) -> TileWords? {
        guard !session.isActive else { return nil }
        let minutes = programDay.flatMap { TrainPace.estimate($0) } ?? TrainPace.estimate(session.lifts)
        let first = programDay?.items.first?.lift.name ?? session.lifts.first?.name
        var runs: [TileWords.Run] = []
        if let minutes, minutes > 0 {
            let end = TrainFinish.doneBy(now: now, minutes: minutes)
            runs += [.plain("About "), .bold("\(minutes) min"), .plain(". Done by "),
                     .bold(end.formatted(date: .omitted, time: .shortened)), .plain(".")]
        }
        if let first { runs.append(.plain("\(runs.isEmpty ? "" : " ")\(first) first.")) }
        return runs.isEmpty ? nil : TileWords(runs)
    }
}

/// Pick a neighbour to superset with and the rest after both.
private struct PairSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let lift: Lift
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
        VStack(alignment: .leading, spacing: Space.g4) {
            Text("Superset \(lift.name)").tM()
            Text("One set of each back to back, then rest once.").tSub()
            if neighbours.isEmpty {
                Text("The lifts next to this one are already paired.").tSub()
            } else {
                HStack(spacing: Space.g2) {
                    ForEach(neighbours) { other in
                        let on = (partnerID ?? neighbours.first?.id) == other.id
                        Button { partnerID = other.id } label: {
                            Label(other.name, systemImage: on ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.sprint(.secondary, .medium))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            HStack(spacing: Space.g3) {
                Text("Rest after both").tTitle()
                Spacer()
                Button("−15") { rest = max(15, rest - 15) }.buttonStyle(.sprint(.secondary, .small))
                Text(TimeInterval(rest).clock).nM().frame(width: 64)
                Button("+15") { rest = min(600, rest + 15) }.buttonStyle(.sprint(.secondary, .small))
            }
            Button("Make superset") {
                if let other = partnerID ?? neighbours.first?.id {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.makeSuperset(lift.id, with: other, rest: rest) }
                }
                dismiss()
            }
            .buttonStyle(.sprint())
            .disabled(neighbours.isEmpty)
            .accessibilityIdentifier("makeSuperset")
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .bruutSheet([.medium])
    }
}
