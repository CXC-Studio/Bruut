import SwiftUI

struct TrainView: View {
    @Binding var path: NavigationPath
    @State private var fixAdded = false
    @AppStorage("program") private var program = "Training Max Waves"
    @State private var browsing = false
    @State private var waveDone = ProcessInfo.processInfo.arguments.contains("-waveDone") || UserDefaults.standard.bool(forKey: "waveDonePending")
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var welcomeDays: Int? = {
        guard let d = TrainingLog.daysSinceLast(), d >= 7 else { return nil }
        return d
    }()

    private var onWaves: Bool { TrainingProgram.named(program)?.kind == .waves }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: program, title: "Train")

                if waveDone {
                    WaveDoneCard {
                        UserDefaults.standard.set(false, forKey: "waveDonePending")
                        withAnimation(Motion.calm) { waveDone = false }
                    }
                    .transition(.blurReplace)
                }
                if let days = welcomeDays, onWaves {
                    WelcomeBackCard(daysOff: days) { percent in
                        UserDefaults.standard.set(percent, forKey: "comebackPercent")
                        withAnimation(Motion.calm) { welcomeDays = nil }
                        path.append(Route.programDay)
                    }
                    .transition(.blurReplace)
                }
                if deload {
                    DeloadCard {
                        Feel.entered()
                        UserDefaults.standard.set(3, forKey: "waveWeek")
                        UserDefaults.standard.set(false, forKey: "deloadSuggested")
                        withAnimation(Motion.calm) { deload = false }
                    } notYet: {
                        UserDefaults.standard.set(false, forKey: "deloadSuggested")
                        withAnimation(Motion.calm) { deload = false }
                    }
                    .transition(.blurReplace)
                }

                if onWaves { todayCard }

                NavigationLink(value: Route.programs) {
                    HStack {
                        Text(onWaves ? "Wave \(ProgramState.wave) · week \(ProgramState.week + 1) of 4" : "Week 4 of 8").tCap()
                        Spacer()
                        Text("Change program").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.coral)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.bottom, -Space.g5)
                .accessibilityIdentifier("changeProgram")

                let weeks = onWaves ? 4 : 8
                let current = onWaves ? ProgramState.week : 3
                HStack(spacing: Space.g1) {
                    ForEach(0..<weeks, id: \.self) { i in
                        Capsule().fill(i < current ? Sprint.coral : i == current ? Sprint.coral.opacity(0.5) : Sprint.s2)
                            .frame(height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Program progress: week \(current + 1) of \(weeks)")

                if onWaves {
                    VStack(spacing: 0) {
                        ForEach(Array(MainLift.allCases.enumerated()), id: \.element.id) { i, lift in
                            waveRow(lift, index: i)
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(Mock.program.enumerated()), id: \.element.id) { i, day in
                            programRow(day, last: i == Mock.program.count - 1)
                        }
                    }
                }

                Button { browsing = true } label: {
                    Row(divider: false) {
                        HStack(spacing: Space.g3) {
                            Image(systemName: "dumbbell.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Sprint.coral)
                                .frame(width: 32, height: 32).background(Sprint.s1, in: .circle)
                            TitleSub(title: "Exercise library", sub: "\(ExerciseLibrary.all.count) lifts: barbell, dumbbells, bells, cables, machines, bodyweight")
                        }
                    } trailing: {
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("exerciseLibrary")

                muscleSets

                if TrainingLog.logs.contains(where: { $0.volume > 0 }) { volumeChart }

                VStack(alignment: .leading, spacing: Space.g2) {
                    SectionHead(title: "Records", link: "All lifts")
                    VStack(spacing: 0) {
                        ForEach(Array(Mock.records.enumerated()), id: \.element.id) { i, r in
                            Row(divider: i < Mock.records.count - 1) {
                                TitleSub(title: r.lift, sub: "Heaviest single · \(r.when)")
                            } trailing: {
                                VStack(alignment: .trailing, spacing: 2) {
                                    HStack(alignment: .firstTextBaseline, spacing: 3) { Text("\(r.weight)").nM(); UnitText("lb") }
                                    Text("+\(r.gain) lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.green)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .sheet(isPresented: $browsing) { ExerciseLibraryView() }
    }

    /// Today's program day: the lift, the top set at your training max,
    /// and the readiness call, one tap from the full day.
    private var todayCard: some View {
        let lift = ProgramState.lift
        let readiness = ProgramMath.Readiness(score: Recovery.shared.hasData ? Recovery.shared.readiness : Mock.readiness)
        let top = ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: lift.trainingMax, readiness: readiness).last
        return NavigationLink(value: Route.programDay) {
            HStack(spacing: Space.g4) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text("Today · Day \(ProgramState.day + 1)").tCap()
                    Text(lift.rawValue).tL()
                    if let top {
                        Text("Top set \(top.weight) \(top.repsText) · \(readiness.tag)").tSub()
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .panel()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("programToday")
    }

    /// Weight moved each week for the last 8 weeks. This week's bar is pale
    /// and marked "so far" until Sunday.
    private var volumeChart: some View {
        let cal = TrainingLog.calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let starts = (0..<8).reversed().map { cal.date(byAdding: .weekOfYear, value: -$0, to: thisWeek) ?? thisWeek }
        let logs = TrainingLog.logs
        let totals = starts.map { start -> Double in
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            return Double(logs.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.volume })
        }
        let last = starts.count >= 2 ? starts[starts.count - 2] : thisWeek
        return TrendChart(kind: .volume, points: TrendPoint.series(totals, dates: starts, partialLast: true),
                          caption: "Weekly volume",
                          context: "Last full week · \(last.formatted(.dateTime.month(.abbreviated).day()))",
                          contextTint: Sprint.muted, height: 140, identifier: "volumeChart")
            .panel()
    }

    private var muscleSets: some View {
        let scale = 20.0
        return VStack(alignment: .leading, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: Space.g1) {
                SectionHead(title: "Sets per muscle", link: "Map") { path.append(Route.muscles) }
                Text("Last 7 days. The outline is your target.").tSub()
            }
            HStack(spacing: Space.g3) {
                Text(fixAdded ? "Added two sets of RDLs to Tuesday." : "Hamstrings are short this week. Two sets of RDLs on Tuesday closes it.")
                    .tSub()
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !fixAdded {
                    Button { withAnimation(Motion.brisk) { fixAdded = true } } label: { Label("Add", systemImage: "plus") }
                        .buttonStyle(.sprint(.tint, .small))
                        .accessibilityIdentifier("addFix")
                }
            }
            .panel()
            VStack(spacing: 0) {
                ForEach(Array(MuscleVolume.week.enumerated()), id: \.element.id) { i, m in
                    let sets = m.name == "Hamstrings" && fixAdded ? m.sets + 2 : m.sets
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(m.name).tTitle()
                            Spacer()
                            if m.target.contains(sets) {
                                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Sprint.coral)
                            }
                            Text("\(sets)").nM()
                            Text("/ \(m.target.lowerBound)–\(m.target.upperBound)").font(.caption.weight(.semibold)).foregroundStyle(Sprint.faint)
                        }
                        GeometryReader { geo in
                            let w = geo.size.width
                            ZStack(alignment: .leading) {
                                Capsule().fill(Sprint.s2)
                                Capsule().fill(sets < m.target.lowerBound ? Sprint.faint : Sprint.coral)
                                    .frame(width: w * min(1, Double(sets) / scale))
                                RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5)
                                    .frame(width: w * Double(m.target.upperBound - m.target.lowerBound) / scale, height: 14)
                                    .offset(x: w * Double(m.target.lowerBound) / scale)
                            }
                        }
                        .frame(height: 8)
                        if !m.note.isEmpty { Text(m.note).tCap() }
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { if i < MuscleVolume.week.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(m.name): \(sets) sets, target \(m.target.lowerBound) to \(m.target.upperBound)")
                }
            }
        }
    }

    /// This week's four days: done, today, then what's next, each with its top set.
    @ViewBuilder private func waveRow(_ lift: MainLift, index i: Int) -> some View {
        let today = ProgramState.day
        let top = ProgramMath.day(ProgramMath.waveWeek(ProgramState.week), tm: lift.trainingMax, readiness: .green).last
        Row(divider: i < 3) {
            HStack(spacing: Space.g4) {
                Text("Day \(i + 1)").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted).frame(width: 44, alignment: .leading)
                Text(lift.rawValue).font(.display(22, .heavy)).textCase(.uppercase)
                    .foregroundStyle(i < today ? Sprint.muted : Color.white)
            }
        } trailing: {
            if i < today {
                Label("Done", systemImage: "checkmark").font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted)
            } else if i == today {
                Button("Start") { path.append(Route.programDay) }
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("waveStart")
            } else if let top {
                Text("\(top.weight) \(top.repsText)").tSub().monospacedDigit()
            }
        }
        .padding(.horizontal, i == today ? Space.g3 : 0)
        .background(i == today ? Sprint.s1 : Color.clear, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func programRow(_ day: Mock.ProgramDay, last: Bool) -> some View {
        Row(divider: !last) {
            HStack(spacing: Space.g4) {
                Text(day.day).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted).frame(width: 34, alignment: .leading)
                Text(day.name).font(.display(22, .heavy)).textCase(.uppercase)
                    .foregroundStyle(day.state == .past ? Sprint.muted : Color.white)
            }
        } trailing: {
            switch day.state {
            case .past:
                Label(day.note, systemImage: "checkmark").labelStyle(.titleAndIcon)
                    .font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted)
            case .today:
                Button("Start") { path.append(Route.workout) }
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("trainStart")
            case .upcoming:
                Text(day.note).tSub()
            }
        }
        .padding(.horizontal, day.state == .today ? Space.g3 : 0)
        .background(day.state == .today ? Sprint.s1 : Color.clear, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Today's lifts before you start. Tap a lift for its history and how to.
struct WorkoutPreview: View {
    @Environment(WorkoutSession.self) private var session
    @State private var detail: Lift?
    @State private var pairing: Lift?
    @State private var swapping: Stall?
    @State private var sharing = false
    @State private var kept: Set<String> = []
    @State private var swapped: [String: String] = [:]
    @State private var adding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(Mock.workoutName).tXL()
                    Text("Week 4 · 6 lifts · about 58 min · chest, shoulders, triceps").tSub()
                }
                VStack(spacing: Space.g2) {
                    ForEach(groups, id: \.first.id) { group in
                        if let second = group.second {
                            supersetBlock(group.first, second)
                        } else {
                            liftRow(group.first, tag: nil, divider: true)
                            if let stall = Stall.all[group.first.id], !kept.contains(stall.liftID), swapped[stall.liftID] == nil {
                                stallCard(stall, name: group.first.name)
                            }
                        }
                    }
                    Button { adding = true } label: {
                        Label("Add a lift", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Sprint.coral)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("previewAddLift")
                }
            }
            .sprintScreen()
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .safeAreaInset(edge: .bottom) {
            Button(session.isActive ? "Back to workout" : "Start push day") { session.start() }
                .buttonStyle(.sprint())
                .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
                .padding(.horizontal, Space.g3)
                .padding(.bottom, Space.g2)
                .accessibilityIdentifier("previewStart")
        }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
        }
        .sheet(isPresented: $adding) {
            ExerciseLibraryView { e in
                withAnimation(Motion.calm) {
                    session.addLift(e)
                    session.select(0)
                }
            }
        }
        .sheet(item: $swapping) { stall in
            SwapSheet(stall: stall, name: session.lifts.first { $0.id == stall.liftID }?.name ?? "") { pick in
                withAnimation(Motion.calm) { swapped[stall.liftID] = pick }
            }
        }
        .sheet(item: $pairing) { lift in
            PairSheet(lift: lift)
                .presentationDetents([.height(340)])
        }
        .sheet(isPresented: $sharing) {
            ShareRoutineSheet().presentationDetents([.large])
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.together) {
                    Label("Train together", systemImage: "person.2.fill")
                }
                .accessibilityIdentifier("trainTogether")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Share routine", systemImage: "square.and.arrow.up") { sharing = true }
                    .accessibilityIdentifier("shareRoutineButton")
            }
        }
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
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

    private func liftRow(_ lift: Lift, tag: String?, divider: Bool) -> some View {
        HStack(spacing: Space.g2) {
            if let tag {
                Text(tag).font(.caption.weight(.heavy)).foregroundStyle(Sprint.coral).frame(width: 24, alignment: .leading)
            }
            Button { detail = lift } label: {
                Row(divider: divider) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        HStack(spacing: Space.g1) {
                            Text(swapped[lift.id] ?? lift.name).tTitle()
                            if Stall.all[lift.id] != nil && swapped[lift.id] == nil {
                                Label("Stuck", systemImage: "arrow.right")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6).frame(height: 20)
                                    .background(Sprint.s2, in: .rect(cornerRadius: 6))
                            }
                        }
                        Text(swapped[lift.id].map { _ in "Swapped for 4 weeks. \(lift.name) comes back \(Stall.all[lift.id]?.retest ?? "")" } ?? lift.lastLine).tSub()
                    }
                } trailing: {
                    HStack(spacing: Space.g2) {
                        Text(lift.target).font(.display(20, .heavy)).monospacedDigit()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lift-\(lift.id)")
            if tag == nil {
                Button { pairing = lift } label: {
                    Image(systemName: "link").font(.system(size: 13, weight: .bold)).foregroundStyle(Sprint.muted)
                        .frame(width: 32, height: 32)
                        .background(Sprint.s2, in: .circle)
                }
                .buttonStyle(.plain)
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
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("seeSwaps")
                Button("Keep it") { withAnimation(Motion.calm) { _ = kept.insert(stall.liftID) } }
                    .buttonStyle(.sprint(.secondary, .small))
            }
            .padding(.top, Space.g1)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .padding(.vertical, Space.g2)
    }

    private func supersetBlock(_ a: Lift, _ b: Lift) -> some View {
        let rest = session.pairRest[a.id] ?? 90
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Superset · rest \(TimeInterval(rest).clock) after both").tCap()
                Spacer()
                Button("Break") { withAnimation(Motion.calm) { session.breakSuperset(a.id) } }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
                    .accessibilityIdentifier("break-\(a.id)")
            }
            .padding(.top, Space.g2)
            liftRow(a, tag: "A1", divider: true)
            liftRow(b, tag: "A2", divider: false)
        }
        .padding(.horizontal, Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Pick a neighbour to superset with and the rest after both.
private struct PairSheet: View {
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
                        Button(other.name) { partnerID = other.id }
                            .buttonStyle(.sprint(on ? .tint : .secondary, .medium))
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
                    withAnimation(Motion.calm) { session.makeSuperset(lift.id, with: other, rest: rest) }
                }
                dismiss()
            }
            .buttonStyle(.sprint())
            .disabled(neighbours.isEmpty)
            .accessibilityIdentifier("makeSuperset")
        }
        .padding(Space.g4)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Sprint.bg)
    }
}

extension Stall: Identifiable { var id: String { liftID } }

/// Three swaps that train the same thing, best fit first.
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
                                .strokeBorder(choice == i ? Sprint.coral : Sprint.s3, lineWidth: choice == i ? 7 : 2)
                                .frame(width: 22, height: 22)
                            VStack(alignment: .leading, spacing: Space.g1) {
                                HStack(spacing: Space.g1) {
                                    Text(s.name).tTitle()
                                    if i == 0 { Tag(text: "Best fit", tint: Sprint.coral) }
                                    if let lift = ExerciseLibrary.named(s.name) {
                                        HStack(spacing: 4) {
                                            EquipmentIcon(kind: lift.glyph, filled: choice == i, size: 13)
                                            Text(lift.stations.first(where: \.ownsIcon)?.title ?? lift.equipment.rawValue)
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(choice == i ? Sprint.coral : Sprint.muted)
                                        .padding(.horizontal, Space.g2).padding(.vertical, 3)
                                        .background((choice == i ? Sprint.coral : Sprint.muted).opacity(0.16) as Color, in: .capsule)
                                    }
                                }
                                Text(s.why).tSub()
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Space.g3)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(choice == i ? .isSelected : [])
                }
            }
            Text("\(name) comes back on \(stall.retest). If you beat 135 × 8, it stays.").tSub()
            Spacer()
            Button("Swap for 4 weeks") { onSwap(stall.swaps[choice].name); dismiss() }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("confirmSwap")
        }
        .padding(Space.g4)
        .background(Sprint.bg)
    }
}
