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
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var swapping: Stall?
    @State private var sharing = false
    @State private var editing = false
    @State private var kept: Set<String> = []
    @State private var swapped: [String: String] = [:]
    @State private var adding = false
    /// A lift's sheet zooms out of the row that opened it.
    @Namespace private var zoom

    /// The demo's stuck lift exists only in the screenshot walk.
    private func stall(for lift: Lift) -> Stall? { Motion.uiTesting ? Stall.all[lift.id] : nil }

    /// Today is a program day: the preview shows that day as the program
    /// sets it (its own supersets), the same as Train and Home.
    private var programDay: TodayWorkout? {
        guard !session.isActive else { return nil }
        let t = session.today
        return t.isProgramDay ? t : nil
    }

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
        let day = programDay
        let lifts = day?.items.map(\.shown) ?? session.lifts
        let groups = Self.groups(lifts, pairs: day?.pairs ?? session.pairs, rest: day?.pairRest ?? session.pairRest)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(now)
                card(day, lifts: lifts, groups: groups, now: now)
                    .padding(.top, 10)
                if let line = mathsLine(now: now) {
                    TileType.text(line, size: TrainLook.sentenceSize, plain: Color.white.opacity(0.66))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .accessibilityIdentifier("previewMaths")
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Start right above the floating nav, as on Train.
            Button {
                session.start()
            } label: {
                TrainGoLabel(title: session.isActive ? "Back to workout" : startWord,
                             icon: session.isActive ? "arrow.uturn.forward" : "play.fill")
            }
            .buttonStyle(.plain)
            .pressFeel()
            .workoutZoomSource(workoutZoom)
            .padding(.horizontal, Space.gutter)
            // The nav floats over the page: Start ends 20 above it.
            .padding(.bottom, BottomNav.floating(workout: session.isActive) + HomeLook.navGap)
            .background { SlotBackdrop() }
            .accessibilityIdentifier("previewStart")
        }
        .dayWash(rest: false)
        .bruutBackground()
        .statusFade(DayKind.top(rest: false))
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
                .navigationTransition(.zoom(sourceID: lift.id, in: zoom))
        }
        .sheet(isPresented: $adding) {
            ExerciseLibraryView { e in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    session.addLift(e)
                    session.select(0)
                    if !session.isActive { TodayPlan.save(name: session.title, lifts: session.lifts) }
                }
            }
        }
        .sheet(isPresented: $editing) { PlanEditorSheet() }
        .sheet(item: $swapping) { stall in
            SwapSheet(stall: stall, name: session.lifts.first { $0.id == stall.liftID }?.name ?? "") { pick in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { swapped[stall.liftID] = pick }
            }
        }
        .sheet(item: $pairing) { lift in
            PairSheet(lift: lift)
        }
        .sheet(isPresented: $sharing) {
            ShareRoutineSheet()
        }
        .aheadPage()
    }

    /// "Start Pull", from the day's short name.
    private var startWord: String {
        let name = programDay?.name ?? session.title
        return "Start \(TrainBoardState.shortName(name))"
    }

    /// Back top left, "Sun, Dec 6 · Today", then Edit and Share as circles.
    private func header(_ now: Date) -> some View {
        BackHeader(title: session.isActive ? "Under way" : "Today", onWash: true, date: Day.header(now)) {
            HStack(spacing: Space.g2) {
                // Train together has no real friends yet: only the screenshot walk shows it.
                if Motion.uiTesting {
                    NavigationLink(value: Route.together) {
                        Image(systemName: "person.2.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Ahead.onWash, in: .circle)
                            .contentShape(MinHitShape())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Train together")
                    .accessibilityIdentifier("trainTogether")
                }
                if editable {
                    HeaderCircle(systemName: "slider.horizontal.3", label: "Edit", onWash: true) { editing = true }
                        .accessibilityIdentifier("previewEdit")
                }
                HeaderCircle(systemName: "square.and.arrow.up", label: "Share routine", onWash: true) { sharing = true }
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
        let title = TrainBoardState.shortName(day?.name ?? session.title)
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
            HStack(alignment: .lastTextBaseline, spacing: Space.g3) {
                TrainTitle(text: title)
                    .frame(height: 34, alignment: .leading)
                    .accessibilityIdentifier("previewTitle")
                Spacer(minLength: Space.g2)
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
                        if !readOnly, let stall = stall(for: g.first), !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                            stallCard(stall, name: g.first.name)
                        }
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
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background(TrainCardBackground())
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
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: item.sets.last?.allOut ?? false), w.value, w.unit)
        }
        let w = TrainBoardState.weight(lift, top: session.plannedTop(lift))
        if let item = session.plannedItem(lift) {
            return (TrainCardWords.scheme(reps: item.sets.map(\.reps), allOut: false), w.value, w.unit)
        }
        return (lift.target, w.value, w.unit)
    }

    /// AD1's row, 52 tall: tap for the lift's history and how to; the link
    /// circle pairs it with a neighbour.
    private func liftRow(_ lift: Lift, readOnly: Bool, day: TodayWorkout?, linkable: Bool) -> some View {
        let name = swapped[lift.id] ?? lift.name
        let p = planned(lift, day: day)
        return HStack(spacing: 10) {
            Button { detail = lift } label: {
                TrainLiftRow(name: name, glyph: lift.glyph, scheme: p.scheme, weight: p.weight, unit: p.unit, height: 52)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier("lift-\(lift.id)")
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

    private func stallCard(_ stall: Stall, name: String) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(CoachVoice.current.stalled(name, weeks: stall.weeks)).tTitle()
            Text(stall.detail).tSub()
            HStack(spacing: Space.g2) {
                Button { swapping = stall } label: { Label("See swaps", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityIdentifier("seeSwaps")
                Button("Keep it") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = kept.insert(stall.liftID) } }
                    .buttonStyle(.sprint(.secondary, .small))
            }
            .padding(.top, Space.g1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 16, style: .continuous))
        .padding(.vertical, 6)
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

extension Stall: Identifiable { var id: String { liftID } }

/// Three swaps that train the same thing, best fit first. The demo's stuck
/// lift only: UI tests.
private struct SwapSheet: View {
    @Environment(\.dismiss) private var dismiss
    let stall: Stall
    let name: String
    var onSwap: (String) -> Void
    @State private var choice = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Swap \(name)").tL()
                    Text("For 4 weeks, then you test it again").tSub()
                }
                Spacer()
                IconButton(systemName: "xmark", label: "Close") { dismiss() }
            }
            VStack(spacing: 0) {
                ForEach(Array(stall.swaps.enumerated()), id: \.offset) { i, s in
                    Button { choice = i } label: {
                        HStack(alignment: .top, spacing: Space.g3) {
                            Circle()
                                .strokeBorder(choice == i ? Color.white : Sprint.s3, lineWidth: choice == i ? 7 : 2)
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: Space.g1) {
                                HStack(spacing: Space.g1) {
                                    Text(s.name).tTitle()
                                    if i == 0 { Tag(text: "Best fit", tint: Sprint.muted) }
                                    if let lift = ExerciseLibrary.named(s.name) {
                                        HStack(spacing: 4) {
                                            EquipmentIcon(kind: lift.glyph, filled: choice == i, size: 13)
                                            Text(lift.stations.first(where: \.ownsIcon)?.title ?? lift.equipment.rawValue)
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(choice == i ? Color.white : Sprint.muted)
                                        .padding(.horizontal, Space.g2).padding(.vertical, 3)
                                        .background(Color.white.opacity(choice == i ? 0.16 : 0.08), in: .capsule)
                                    }
                                }
                                Text(s.why).tSub()
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Space.g3)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityAddTraits(choice == i ? .isSelected : [])
                }
            }
            Text("\(name) comes back on \(stall.retest).").tSub()
            Spacer()
            Button("Swap for 4 weeks") { onSwap(stall.swaps[choice].name); dismiss() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("confirmSwap")
        }
        .padding(Space.g4)
        .bruutSheet()
    }
}
