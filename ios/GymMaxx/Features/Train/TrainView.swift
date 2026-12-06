import SwiftUI

/// Dark text on an amber chip.
enum TrainInk {
    static let amber = Color(red: 0.169, green: 0.09, blue: 0.0)
}

// MARK: - Workout preview

/// Today's lifts before you start, as a board: tap a lift for its history
/// and how to, superset neighbours, add a lift, or Edit to reorder, remove
/// and swap. START is pinned to the bottom.
struct WorkoutPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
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

    /// Today is a program day: the preview shows that day, read only (it's
    /// the program's), the same as Train and Home.
    private var programDay: TodayWorkout? {
        guard !session.isActive else { return nil }
        let t = session.today
        return t.isProgramDay ? t : nil
    }

    private var editable: Bool { !session.isActive && (programDay?.editable ?? true) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                header
                if let day = programDay {
                    titleBlock(day.title, stats: dayStats(day), note: day.ownDays ? day.note : "The program's day, so it isn't edited here.")
                    programDayTile(day)
                } else {
                    titleBlock(session.title == TodayPlan.defaultName ? "Today's workout" : session.title,
                               stats: sessionStats, note: nil)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.first.id) { group in
                            if let second = group.second {
                                supersetBlock(group.first, second)
                            } else {
                                liftRow(group.first, tag: nil)
                                if let stall = stall(for: group.first), !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                                    stallCard(stall, name: group.first.name)
                                }
                            }
                            TileRule()
                        }
                        Button { adding = true } label: {
                            Label("Add a lift", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .pressFeel()
                        .accessibilityIdentifier("previewAddLift")
                    }
                    .aheadTile()
                }
                if let line = mathsLine {
                    Text(line)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("previewMaths")
                }
                // Start right under the maths, above the floating tab bar.
                Button {
                    session.start()
                } label: {
                    HStack(spacing: Space.g2) {
                        if !session.isActive { Image(systemName: "play.fill").imageScale(.small) }
                        Text(session.isActive ? "Back to workout" : startWord)
                    }
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("previewStart")
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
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

    /// "Start push day", from the day's real name.
    private var startWord: String {
        let title = programDay?.title ?? session.title
        if Motion.uiTesting && programDay == nil { return "Start push day" }
        return title == TodayPlan.defaultName || title.isEmpty ? "Start workout" : "Start \(title.lowercased())"
    }

    /// Back, "Fri, Dec 4 · Today", then Edit and Share as circles.
    private var header: some View {
        BackHeader(title: session.isActive ? "Under way" : "Today", onWash: true) {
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

    /// The day's name in the wide face, its numbers, and a line under them.
    private func titleBlock(_ title: String, stats: [AheadStat], note: String?) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text(title)
                .wide(.title)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("previewTitle")
            StatsRow(stats: stats)
            if let note {
                Text(note).font(.footnote.weight(.medium)).foregroundStyle(Color.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, Space.g2)
    }

    private var sessionStats: [AheadStat] {
        let lifts = session.lifts
        var out: [AheadStat] = []
        if let m = TrainPace.estimate(lifts) { out.append(AheadStat(value: "\(m)", word: "min")) }
        out.append(AheadStat(value: "\(lifts.count)", word: lifts.count == 1 ? "lift" : "lifts"))
        out.append(AheadStat(value: "\(session.setsTotal)", word: session.setsTotal == 1 ? "set" : "sets"))
        return out
    }

    private func dayStats(_ t: TodayWorkout) -> [AheadStat] {
        var out: [AheadStat] = []
        if let m = TrainPace.estimate(t) { out.append(AheadStat(value: "\(m)", word: "min")) }
        out.append(AheadStat(value: "\(t.items.count)", word: t.items.count == 1 ? "lift" : "lifts"))
        out.append(AheadStat(value: "\(t.setCount)", word: t.setCount == 1 ? "set" : "sets"))
        return out
    }

    /// "About 48 min. Done by 7:30 PM. Bench Press first."
    private var mathsLine: String? {
        guard !session.isActive else { return nil }
        let minutes = programDay.flatMap { TrainPace.estimate($0) } ?? TrainPace.estimate(session.lifts)
        let first = programDay?.items.first?.lift.name ?? session.lifts.first?.name
        var bits: [String] = []
        if let minutes, (minutes > 0) {
            bits.append("About \(minutes) min.")
            let end = Date.now.addingTimeInterval(TimeInterval(minutes * 60))
            bits.append("Done by \(end.formatted(date: .omitted, time: .shortened)).")
        }
        if let first { bits.append("\(first) first.") }
        return bits.isEmpty ? nil : bits.joined(separator: " ")
    }

    /// A program day: the day's lifts, set for set as Start opens them.
    private func programDayTile(_ t: TodayWorkout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TileHead(title: "Day \((t.day ?? 0) + 1) · \(t.program ?? "")",
                     trailing: t.deload ? "Lighter week" : t.weekText)
            ForEach(Array(t.items.enumerated()), id: \.element.lift.id) { i, item in
                let w = item.lift.boardWeight(item.top)
                Button { detail = item.lift } label: {
                    AheadLiftRow(name: item.lift.name, glyph: item.lift.glyph, scheme: item.scheme, weight: w.value,
                                 unit: w.unit, inline: true)
                }
                .pressFeel()
                .matchedTransitionSource(id: item.lift.id, in: zoom)
                .accessibilityIdentifier("lift-\(item.lift.id)")
                if i < t.items.count - 1 { TileRule().padding(.leading, 56) }
            }
        }
        .aheadTile()
    }

    private struct LiftGroup { let first: Lift; let second: Lift? }

    /// Lifts in order, with each superset folded into one group.
    private var groups: [LiftGroup] {
        var out: [LiftGroup] = []
        var used: Set<String> = []
        for lift in session.lifts where !used.contains(lift.id) {
            used.insert(lift.id)
            if let id = session.pairs[lift.id], let b = session.lifts.first(where: { $0.id == id }) {
                used.insert(b.id)
                out.append(LiftGroup(first: lift, second: b))
            } else {
                out.append(LiftGroup(first: lift, second: nil))
            }
        }
        return out
    }

    private func liftRow(_ lift: Lift, tag: String?, first: Bool = true) -> some View {
        let name = swapped[lift.id] ?? lift.name
        let w = lift.boardWeight(session.plannedTop(lift))
        let scheme = session.plannedItem(lift)?.scheme ?? lift.target
        return HStack(spacing: 0) {
            if let tag { SupersetTag(tag: tag, first: first) }
            Button { detail = lift } label: {
                AheadLiftRow(name: name, glyph: lift.glyph, scheme: scheme, weight: w.value, unit: w.unit, inline: true)
            }
            .pressFeel()
            .matchedTransitionSource(id: lift.id, in: zoom)
            .accessibilityHint("History, records and how to")
            .accessibilityIdentifier("lift-\(lift.id)")
            if tag == nil {
                Button { pairing = lift } label: {
                    Image(systemName: "link").font(.caption.weight(.bold)).foregroundStyle(Sprint.muted)
                        .frame(width: 30, height: 30)
                        .background(Sprint.s2, in: .circle)
                        .frame(width: 44, height: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
                .accessibilityLabel("Superset \(lift.name) with another lift")
                .accessibilityIdentifier("pair-\(lift.id)")
            }
        }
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
        .background(Color.white.opacity(0.04))
    }

    private func supersetBlock(_ a: Lift, _ b: Lift) -> some View {
        let rest = session.pairRest[a.id] ?? 90
        return VStack(alignment: .leading, spacing: 0) {
            SupersetHead(rest: rest, breakID: "break-\(a.id)") {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(a.id) }
            }
            liftRow(a, tag: "A1", first: true)
            liftRow(b, tag: "A2", first: false)
        }
        .background(Color.white.opacity(0.02))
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
