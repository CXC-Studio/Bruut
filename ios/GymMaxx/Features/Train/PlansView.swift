import SwiftUI

struct PlansView: View {
    /// The tool pills' switch (TrainTools).
    var switchTo: ((Route) -> Void)? = nil
    @Environment(WorkoutSession.self) private var session
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var creating = false
    @State private var scrolled = false
    /// Where the page rests when it appears (shared rules §7): chosen once.
    @State private var rest: CGFloat?
    @AppStorage(TodayWorkout.programKey) private var program = ""

    var body: some View {
        let _ = routinesData
        let plans = SavedRoutines.shown
        let now = HomeDemo.now
        let board = TrainBoardState.make(now: now, session: session, program: program, firstDone: true, restRecommended: false)
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let recent = PastWorkout.recent(limit: 3, sets: PlateWall.currentSets())
        VStack(spacing: 0) {
            LibraryHeader(title: "Routines", scrolled: scrolled) {
                Button("+ New routine") { creating = true }.frame(minHeight: 44).accessibilityIdentifier("newPlan")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(plans.count) routines · \(TrainingProgram.all.count) programs").trainCaps()
                        Text("Routines").font(TileType.number(28)).tracking(-1.12).accessibilityAddTraits(.isHeader)
                    }
                    let workout = board.todayWorkout
                    if let name = workout.program {
                        NavigationLink {
                            LibraryWorkout(title: name)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(TrainKit.week(workout).map { "Your program · Week \($0)" } ?? "Your program").trainCaps()
                                Text(name).font(TileType.number(22)).tracking(-0.88)
                                TrainWeekStrip(board: board, logs: logs, name: workout.title, compact: true)
                                    .allowsHitTesting(false).padding(.vertical, 8)
                                Text("Today: \(workout.title)").font(TrainKit.row)
                                Text(TrainKit.summary(workout.items.count, workout.setCount))
                                    .font(.caption.weight(.semibold)).foregroundStyle(TrainKit.muted)
                            }.trainPanel()
                        }.buttonStyle(.plain)
                    }
                    RoutinesList(plans: plans, logs: logs)
                    VStack(alignment: .leading, spacing: 0) {
                        NavigationLink(value: Route.programs) {
                            HStack { Text("Programs"); Spacer(); Text("All \(TrainingProgram.all.count)"); Image(systemName: "chevron.right") }
                                .trainCaps().frame(minHeight: 44)
                        }
                        ForEach(KitFit.ordered(TrainingProgram.all).prefix(3), id: \.id) { p in
                            NavigationLink(value: Route.program(p.name)) {
                                HStack {
                                    Text(p.name).font(.body.weight(.semibold))
                                    Spacer()
                                    Text("~\(p.minutes) min").foregroundStyle(TrainKit.muted)
                                    Image(systemName: "chevron.right").font(.caption.bold())
                                }.frame(minHeight: 54).overlay(alignment: .top) { TrainRule() }
                            }
                        }
                    }.trainPanel().buttonStyle(.plain)
                    if !recent.isEmpty && !session.isActive && !NotificationPlanner.isSuppressed { recentCard(recent) }
                }.padding(.horizontal, 17).padding(.top, max(4, 16 + (rest ?? 0)))
                    .padding(.bottom, BottomNav.floating(workout: session.isActive) + 24)
            }
            .progressRest($rest, gap: 20)
            .trackScrolled($scrolled, threshold: 70)
        }
        .bruutBackground()
        .sheet(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .aheadPage()
    }

    /// "REPEAT A RECENT WORKOUT": the disc, the day, the name (a gold plate
    /// when it set a record) over "54 min · 12,480 lb", and Repeat.
    private func recentCard(_ recent: [PastWorkout]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: "Repeat a recent workout")
                .padding(.bottom, 8)
            ForEach(Array(recent.enumerated()), id: \.element.id) { i, w in
                recentRow(w, index: i)
                    .overlay(alignment: .top) { if i > 0 { TrainRule() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recentWorkouts")
    }

    private func recentRow(_ w: PastWorkout, index: Int) -> some View {
        let log = TrainingLog.logs.first { $0.date == w.date }
        var bits: [String] = []
        if let end = log?.finished {
            let m = Int((end.timeIntervalSince(w.date) / 60).rounded())
            if (1...300).contains(m) { bits.append("\(m) min") }
        }
        if let v = log?.volume, v > 0 { bits.append("\(Units.total(v)) \(Units.current.symbol)") }
        if bits.isEmpty { bits.append("\(w.setCount) sets") }
        let record = !(log?.records.isEmpty ?? true)
        let day = "\(HomeWeek.names[(TrainingLog.calendar.component(.weekday, from: w.date) + 5) % 7].uppercased()) \(TrainingLog.calendar.component(.day, from: w.date))"
        return HStack(spacing: 11) {
            GreenTick(size: 20).frame(width: 30)
            Text(day)
                .font(TrainLook.rowCaps)
                .tracking(0.9)
                .foregroundStyle(TrainLook.quietInk)
                .frame(width: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(w.name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                    if record { HomeGoldPlate(size: 15) }
                }
                Text(bits.joined(separator: " · ")).font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { session.start(repeating: w) } label: {
                Text("Repeat")
                    .font(TrainLook.pill)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Sprint.s2, in: .capsule)
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Repeat \(w.name)")
            .accessibilityIdentifier("recent-\(index)")
        }
        .frame(minHeight: 52)
    }
}

struct RoutinesList: View {
    let plans: [SavedPlan]
    let logs: [WorkoutLog]
    var create: (() -> Void)? = nil
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Your routines · \(plans.count)").trainCaps()
                Spacer()
                if let create {
                    Button("+ New routine", action: create).font(TrainKit.chip).textCase(.uppercase)
                        .frame(minHeight: 44).buttonStyle(.plain)
                } else { Text("Last done").trainCaps() }
            }
            if plans.isEmpty {
                Text("Routines you save show up here.").font(.subheadline).foregroundStyle(TrainKit.muted).padding(.top, 12)
            }
            ForEach(Array(plans.enumerated()), id: \.element.name) { i, plan in
                let lifts = plan.liftList
                let mins = TrainPace.estimate(lifts)
                let last = TrainKit.last(plan.name, logs: logs)
                NavigationLink {
                    LibraryWorkout(title: plan.name, routine: plan)
                } label: {
                    HStack(spacing: 12) {
                        LiftThumb(name: lifts.first?.name ?? plan.name, glyph: lifts.first?.glyph ?? .barbell, size: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(plan.name).fixedSize(horizontal: false, vertical: true)
                            Text("\(lifts.count) lifts" + (mins.map { " · \($0) min" } ?? ""))
                                .font(.caption.weight(.semibold)).foregroundStyle(TrainKit.muted)
                        }
                        Spacer(minLength: 0)
                        Text(last.map { TrainKit.date($0) } ?? "Not yet").font(.caption.weight(.semibold))
                            .foregroundStyle(TrainKit.muted).fixedSize()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(TrainKit.label)
                    }.font(TrainKit.row).padding(.vertical, 10).frame(minHeight: 63).contentShape(.rect)
                }.buttonStyle(.plain).accessibilityIdentifier("routine-\(i)")
                    .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                    .contextMenu {
                        if i > 0 { Button("Move up") { failed = !SavedRoutines.move(plan, by: -1) } }
                        if i + 1 < plans.count { Button("Move down") { failed = !SavedRoutines.move(plan, by: 1) } }
                    }
            }
        }.trainPanel().accessibilityIdentifier("yourPlans")
            .alert("Couldn’t reorder routines", isPresented: $failed) { Button("Close", role: .cancel) {} }
    }
}

struct LibraryWorkout: View {
    let title: String
    var routine: SavedPlan? = nil
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var expanded = false
    @State private var scrolled = false
    @State private var editing = false
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        let _ = routinesData
        let saved = routine.flatMap { SavedRoutines.resolve($0.reference) }
        let workout = session.today
        let items = saved.map { TrainKit.routineItems($0) } ?? workout.items
        let name = saved?.name ?? title
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now)
        let matches = logs.filter { $0.name?.lowercased() == name.lowercased() }.sorted { $0.date > $1.date }
        let count = TrainKit.summary(items.count, items.reduce(0) { $0 + $1.sets.count })
        let isProgram = routine == nil
        let available = isProgram ? workout.program == title : saved != nil
        VStack(spacing: 0) {
            LibraryHeader(title: name, scrolled: scrolled) {
                if isProgram { NavigationLink("Switch", value: Route.programs) }
                else {
                    Button("Edit") {
                        guard let saved, SavedRoutines.resolve(saved.reference) != nil else { failed = true; return }
                        editing = true
                    }.frame(minHeight: 44).disabled(!available)
                }
            }
            GeometryReader { geo in
                let extra = TrainKit.width(name, size: 28) > geo.size.width - 34 ? CGFloat(35) : 0
                let room = geo.size.height - BottomNav.floating(workout: session.isActive) - 12 - 232 - extra
                let visible = expanded ? items.count : TrainLayout.visible(total: items.count, available: room, pitch: 63)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(isProgram ? "Your program" : "Routine" + (matches.first.map { " · Last done " + TrainKit.date($0.date) } ?? "")).trainCaps()
                                Text(name).font(TileType.number(28)).tracking(-1.12).accessibilityAddTraits(.isHeader)
                                Text(isProgram ? workout.title : count).font(.subheadline).foregroundStyle(TrainKit.muted)
                            }
                            if available {
                                preview(items, visible: visible, count: count, name: name, saved: saved)
                            } else { Text("This workout has changed. Reopen it to see the current lifts.") }
                            if isProgram {
                                programInfo(workout, logs: logs)
                            } else if let saved {
                                history(matches)
                                Button {
                                    if confirming {
                                        if SavedRoutines.remove(saved) { dismiss() } else { failed = true }
                                    } else { confirming = true }
                                } label: {
                                    HStack { Text(confirming ? "Tap again to delete" : "Delete routine") }
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .foregroundStyle(confirming ? Color.black : Color.white)
                                        .background(confirming ? TrainKit.red : TrainKit.key, in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(.plain)
                                if confirming { Button("Cancel") { confirming = false }.frame(minHeight: 44) }
                            }
                        }.padding(.horizontal, 17).padding(.top, 16)
                            .padding(.bottom, BottomNav.floating(workout: session.isActive) + 24)
                    }.trackScrolled($scrolled, threshold: 70)
                        .onChange(of: expanded) { _, value in
                            if value { withAnimation(still ? nil : Motion.glide) { proxy.scrollTo("preview", anchor: .bottom) } }
                        }
                }
            }
        }.bruutBackground().aheadPage()
            .sheet(isPresented: $editing) {
                if let saved { PlanEditorSheet(newPlan: true, existing: saved) }
            }
            .onChange(of: routinesData) {
                confirming = false
                if let routine, SavedRoutines.resolve(routine.reference) == nil { editing = false }
            }
            .alert("Routine changed or unavailable", isPresented: $failed) { Button("Close", role: .cancel) {} }
    }

    private func preview(_ items: [TodayWorkout.Item], visible: Int, count: String, name: String,
                         saved: SavedPlan?) -> some View {
        let isProgram = routine == nil
        return VStack(alignment: .leading, spacing: 0) {
            Text(isProgram ? "Today · " + count : count).trainCaps().padding(.bottom, 4)
            ForEach(Array(items.prefix(visible).enumerated()), id: \.offset) { _, item in
                NavigationLink(value: Route.lift(item.lift.name)) {
                    HStack(spacing: 6) {
                        TrainTarget(item: item, library: true)
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(TrainKit.muted)
                    }
                }.buttonStyle(.plain)
            }
            if visible < items.count {
                TrainFold(names: items.dropFirst(visible).map { $0.lift.name }, library: true) {
                    withAnimation(still ? nil : Motion.glide) { expanded = true }
                }
            }
            if !NotificationPlanner.isSuppressed && !session.hasStoppedWork {
                Button {
                    if session.isActive { session.showsLogger = true }
                    else if let saved {
                        guard let fresh = SavedRoutines.resolve(saved.reference) else { failed = true; return }
                        session.start(lifts: fresh.liftList, name: fresh.name)
                    } else if isProgram, session.today.program == title { session.start(session.today) }
                } label: { TrainKey(title: session.isActive ? "Resume" : "Start") }
                    .buttonStyle(.plain).accessibilityLabel(session.isActive ? "Resume workout" : "Start \(name)")
                    .padding(.top, 16)
            }
        }.trainPanel().padding(.bottom, BottomNav.floating(workout: session.isActive) + 12)
            .id("preview")
            .padding(.bottom, -(BottomNav.floating(workout: session.isActive) + 12))
    }

    private func programInfo(_ workout: TodayWorkout, logs: [WorkoutLog]) -> some View {
        let sessions = logs.filter { $0.programID == TodayWorkout.chosenProgram?.id && $0.programID != nil }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Where you are").trainCaps()
            Text(workout.weekText ?? workout.title).font(TileType.number(22))
            Text("\(sessions.count) workouts").foregroundStyle(TrainKit.muted)
            NavigationLink("All weeks") { TrainingWeeksPage(board: Dashboard(now: HomeDemo.now), time: false) }.frame(minHeight: 44)
            NavigationLink("Program details", value: Route.program(title)).frame(minHeight: 44)
            NavigationLink("Preview and edit", value: Route.workout).frame(minHeight: 44)
        }.trainPanel()
    }

    @ViewBuilder private func history(_ matches: [WorkoutLog]) -> some View {
        if !matches.isEmpty {
            if matches.count >= 2 {
                let recent = Array(matches.prefix(8).reversed())
                let values = recent.map { Double(Units.whole($0.volume)) }
                TrendChart(kind: .volume, points: TrendPoint.series(values, dates: recent.map(\.date)),
                           caption: "Last \(recent.count) workouts", context: "Volume in \(Units.current.symbol)",
                           contextTint: TrainKit.muted, height: 140, identifier: "routineVolume")
                    .trainPanel()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Last workouts").trainCaps()
                ForEach(matches.prefix(4), id: \.date) { log in
                    NavigationLink { TrainingVisitPage(date: log.date, exact: true) } label: {
                        HStack {
                            Text(TrainKit.date(log.date))
                            Spacer()
                            Text("\(Units.total(log.volume)) \(Units.current.symbol)")
                            Image(systemName: "chevron.right")
                        }.frame(minHeight: 48)
                    }
                }
            }.buttonStyle(.plain).trainPanel()
        }
    }
}
