import SwiftUI

/// All your routines and the workouts you can do again (Train's "All"):
/// each routine opens its page; a recent workout repeats in one tap.
struct PlansView: View {
    /// The tool pills' switch (TrainTools).
    var switchTo: ((Route) -> Void)? = nil
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var creating = false
    @State private var open: RoutineReference?
    @State private var failed = false

    var body: some View {
        let _ = routinesData
        let plans = SavedRoutines.shown
        let now = HomeDemo.now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let recent = PastWorkout.recent(limit: 3, sets: PlateWall.currentSets())
        TrnPage(title: "Routines", action: "New", actionID: "newPlan", onAction: {
            Feel.selection()
            creating = true
        }) {
            TrnTitle(label: plans.isEmpty ? "None saved yet" : "\(plans.count) saved", title: "Routines")
            VStack(spacing: 0) {
                ForEach(Array(plans.enumerated()), id: \.offset) { i, plan in
                    let lifts = plan.liftList
                    let last = TrainKit.last(plan.name, logs: logs)
                    Button {
                        Feel.selection()
                        open = plan.reference
                    } label: {
                        TrnRow(title: plan.name, sub: TrnWords.liftsAndMinutes(lifts),
                               value: last.map { TrainKit.date($0) } ?? "Not yet", valueColor: BruutColor.grey2,
                               last: i == plans.count - 1) {
                            BruutLiftIcon(key: BruutIcons.key(lift: lifts.first?.name ?? plan.name), size: 22, color: BruutColor.grey1)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("routine-\(i)")
                    .contextMenu {
                        if i > 0 { Button("Move up") { failed = !SavedRoutines.move(plan, by: -1) } }
                        if i + 1 < plans.count { Button("Move down") { failed = !SavedRoutines.move(plan, by: 1) } }
                    }
                }
                if plans.isEmpty {
                    Button {
                        Feel.selection()
                        creating = true
                    } label: {
                        TrnRow(title: "New routine", last: true) { TrnGlyph(kind: .plus) }
                    }
                    .buttonStyle(BruutPressStyle())
                }
            }
            .padding(.top, 8)
            .accessibilityIdentifier("yourPlans")
            if !recent.isEmpty && !session.isActive && !NotificationPlanner.isSuppressed {
                TrnSection(title: "Repeat a recent workout")
                VStack(spacing: 0) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { i, w in
                        recentRow(w, index: i, last: i == recent.count - 1)
                    }
                }
                .padding(.top, 4)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("recentWorkouts")
            }
        }
        .navigationDestination(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .navigationDestination(item: $open) { ref in
            if let routine = SavedRoutines.resolve(ref) {
                LibraryWorkout(title: routine.name, routine: routine)
            } else {
                TrnPage(title: "Routine") { TrnNote(text: "This routine changed. Go back and open it again.") }
            }
        }
        .alert("Couldn’t reorder routines", isPresented: $failed) { Button("Close", role: .cancel) {} }
    }

    /// The day, the name (a medal when it set a record) over "54 min ·
    /// 12,480 lb", and Repeat.
    private func recentRow(_ w: PastWorkout, index: Int, last: Bool) -> some View {
        let log = TrainingLog.logs.first { $0.date == w.date }
        let minutes = log?.finished.map { Int(($0.timeIntervalSince(w.date) / 60).rounded()) }
        let volume = log.map { $0.volume > 0 ? "\(Units.total($0.volume)) \(Units.current.symbol)" : "" } ?? ""
        let words = TrnWords.recent(day: TrainKit.date(w.date), minutes: minutes,
                                    amount: volume.isEmpty ? "\(w.setCount) sets" : volume)
        let record = !(log?.records.isEmpty ?? true)
        // The row brings its own margin, which is the gap before Repeat.
        return HStack(spacing: 0) {
            TrnRow(title: w.name, sub: words.full, chevron: false, last: last, subShort: words.short) {
                TrnLiftGlyph(name: w.items.first?.name ?? w.name, record: record)
            }
            .allowsHitTesting(false)
            Button {
                Feel.play(.start)
                session.start(repeating: w)
            } label: {
                Text("Repeat")
            }
            .buttonStyle(BruutPillStyle())
            .frame(minHeight: 44)
            .contentShape(.rect)
            .workoutZoomSource(workoutZoom)
            .accessibilityLabel("Repeat \(w.name)")
            .accessibilityIdentifier("recent-\(index)")
            .trnGutter(.trailing)
        }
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
                        .frame(minHeight: 44).buttonStyle(BruutPressStyle())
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
                }.buttonStyle(BruutPressStyle()).accessibilityIdentifier("routine-\(i)")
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

/// A routine's page (mockups/app-v1 t-routine): its name, the routine's
/// progression, the lifts on the weights Start opens them on with START,
/// and the volume of its last few workouts. Edit opens the routine editor;
/// a lift opens its own progression. With no routine it shows today's
/// program workout.
struct LibraryWorkout: View {
    let title: String
    var routine: SavedPlan? = nil
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var editing = false
    @State private var routineSetup = false
    /// The lift whose progression is open, by its place in the routine.
    @State private var liftSetup: Int?
    @State private var visit: Date?
    @State private var failed = false
    /// The coach's pen plays on this visit (S9): once per change.
    @State private var penPlays = false

    var body: some View {
        let _ = routinesData
        let saved = routine.flatMap { SavedRoutines.resolve($0.reference) }
        let workout = session.today
        let items = saved.map { TrainKit.routineItems($0) } ?? workout.items
        let name = saved?.name ?? title
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now)
        let matches = logs.filter { $0.name?.lowercased() == name.lowercased() }.sorted { $0.date > $1.date }
        let isProgram = routine == nil
        let available = isProgram ? workout.program == title : saved != nil
        let lifts = items.map(\.lift)
        let label = isProgram ? "Your program" : (matches.first.map { "Routine · last done " + TrainKit.date($0.date) } ?? "Routine")
        let onEdit: () -> Void = {
            guard let saved, SavedRoutines.resolve(saved.reference) != nil else { failed = true; return }
            Feel.selection()
            editing = true
        }
        TrnPage(title: name, action: isProgram ? nil : "Edit", actionEnabled: available, actionID: "routineEdit",
                onAction: isProgram ? nil : onEdit) {
            TrnTitle(label: label, note: TrnWords.liftsAndMinutes(lifts), title: name)
            if available {
                if let saved {
                    Button {
                        Feel.selection()
                        routineSetup = true
                    } label: {
                        TrnRow(title: "Progression", sub: saved.progression.map { TrnWords.rule($0) } ?? "Each lift sets its own",
                               last: true) { TrnGlyph(kind: .ramp) }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier("routineProgression")
                    .padding(.top, 8)
                }
                liftsCard(items, saved: saved, name: name)
                    .padding(.top, 8)
                if isProgram {
                    programLinks()
                } else {
                    lastTimes(matches)
                }
            } else {
                TrnNote(text: "This workout has changed. Go back and open it again.")
                    .padding(.top, 16)
            }
        }
        .navigationDestination(isPresented: $editing) {
            if let saved { PlanEditorSheet(newPlan: true, existing: saved) }
        }
        .navigationDestination(isPresented: $routineSetup) {
            if let saved {
                RoutineProgressionSheet(initial: saved.progression, lifts: saved.liftList, useSuggestions: {
                    guard let fresh = SavedRoutines.resolve(saved.reference) else { failed = true; return }
                    if !SavedRoutines.edit(fresh, name: fresh.name, lifts: fresh.liftList.map { $0.takingSuggestion() },
                                           progression: fresh.progression) { failed = true }
                }) { value in
                    guard let fresh = SavedRoutines.resolve(saved.reference) else { failed = true; return }
                    let lifts = value.map { v in fresh.liftList.map { $0.following(v, previous: fresh.progression) } } ?? fresh.liftList
                    if !SavedRoutines.edit(fresh, name: fresh.name, lifts: lifts, progression: value) { failed = true }
                }
            }
        }
        .navigationDestination(item: $liftSetup) { i in
            if let saved, i < saved.liftList.count {
                ProgressionSheet(lift: saved.liftList[i], routineDefault: saved.progression, editRest: true,
                                 scope: "Saved to \(saved.name).", submit: "Done") { revised in
                    guard let fresh = SavedRoutines.resolve(saved.reference),
                          let j = fresh.liftList.firstIndex(where: { $0.id == revised.id }) else { return false }
                    var list = fresh.liftList
                    list[j] = revised
                    return SavedRoutines.edit(fresh, name: fresh.name, lifts: list, progression: fresh.progression)
                }
            }
        }
        .navigationDestination(item: $visit) { date in TrainingVisitPage(date: date, exact: true) }
        // Deleted (from its editor): the page goes too.
        .onChange(of: routinesData) {
            if let routine, SavedRoutines.resolve(routine.reference) == nil { dismiss() }
        }
        .alert("Routine changed or unavailable", isPresented: $failed) { Button("Close", role: .cancel) {} }
    }

    /// The lifts on the weights Start opens them on, then START.
    private func liftsCard(_ items: [TodayWorkout.Item], saved: SavedPlan?, name: String) -> some View {
        // Routines only: a program's weights are the program's own words.
        let pens = saved == nil ? [:] : TrnPenChange.changes(items)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                liftRow(item, index: i, count: items.count, saved: saved, pen: pens[i])
                    .contextMenu {
                        NavigationLink(value: Route.lift(item.lift.name)) { Text("History and records") }
                        NavigationLink(value: Route.howTo(item.lift.name)) { Text("How to") }
                    }
            }
            if items.isEmpty {
                Text("No lifts yet")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            if !NotificationPlanner.isSuppressed && !session.hasStoppedWork {
                Button {
                    if session.isActive {
                        Feel.selection()
                        session.showsLogger = true
                    } else if let saved {
                        guard let fresh = SavedRoutines.resolve(saved.reference) else { failed = true; return }
                        Feel.play(.start)
                        session.start(lifts: fresh.liftList, name: fresh.name)
                    } else if routine == nil, session.today.program == title {
                        Feel.play(.start)
                        session.start(session.today)
                    }
                } label: {
                    BruutPlayLabel(session.isActive ? "Resume" : "Start")
                }
                .buttonStyle(BruutRedKeyStyle(height: TrnMetrics(m: .phone).key))
                .workoutZoomSource(workoutZoom)
                .disabled(items.isEmpty && !session.isActive)
                .accessibilityLabel(session.isActive ? "Resume workout" : "Start \(name)")
                .accessibilityIdentifier("routineStart")
                .padding(.top, 6)
            }
        }
        .trnCard(top: 2, bottom: 14)
        .onAppear {
            guard let saved, !penPlays else { return }
            penPlays = TrnPenChange.takeTurn(routine: saved.reference.id?.uuidString ?? saved.name,
                                             signature: TrnPenChange.signature(pens))
        }
    }

    /// A routine's lift opens its progression; a program day's, its history.
    @ViewBuilder
    private func liftRow(_ item: TodayWorkout.Item, index i: Int, count: Int, saved: SavedPlan?,
                         pen: TrnPenChange?) -> some View {
        let lift = saved?.liftList[safe: i] ?? item.lift
        let row = TrnLiftRow(lift: lift, sets: item.sets.count, top: item.top, last: i == count - 1,
                             pen: pen, penPlays: penPlays)
        if saved != nil, TrainingMode.canTrain {
            Button {
                Feel.selection()
                liftSetup = i
            } label: { row }
                .buttonStyle(BruutPressStyle())
                .accessibilityHint("Its progression")
                .accessibilityIdentifier("lift-\(BruutIcons.key(lift: item.lift.name))")
        } else {
            NavigationLink(value: Route.lift(item.lift.name)) { row }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier("lift-\(BruutIcons.key(lift: item.lift.name))")
        }
    }

    /// The routine's last few workouts: their volume as bars, then each one.
    @ViewBuilder
    private func lastTimes(_ matches: [WorkoutLog]) -> some View {
        let recent = Array(matches.prefix(6).reversed())
        VStack(alignment: .leading, spacing: 0) {
            if recent.isEmpty {
                TrnLabel(text: "Last times")
                Text("Not done yet")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey1)
                    .padding(.top, 6)
            } else {
                TrnLabel(text: recent.count == 1 ? "Last time" : "Last \(recent.count) times", note: "volume, \(Units.current.symbol)")
                HStack(alignment: .firstTextBaseline) {
                    BruutNumber(value: TrnWords.volume(recent.last?.volume ?? 0), unit: Units.current.symbol, size: 26)
                    Spacer(minLength: 8)
                    Text(TrainKit.date(recent.last?.date ?? .now))
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
                .padding(.top, 6)
                if recent.count >= 2 {
                    TrnBars(values: recent.map { Double(Units.whole($0.volume)) },
                            first: recent.first.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? "",
                            last: recent.last.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? "")
                        .padding(.top, 10)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .trnCard()
        .padding(.top, 12)
        .accessibilityIdentifier("routineVolume")
        if !matches.isEmpty {
            TrnSection(title: "Past workouts")
            VStack(spacing: 0) {
                ForEach(Array(matches.prefix(4).enumerated()), id: \.offset) { i, log in
                    Button {
                        Feel.selection()
                        visit = log.date
                    } label: {
                        TrnRow(title: TrainKit.date(log.date), value: "\(Units.total(log.volume)) \(Units.current.symbol)",
                               last: i == min(4, matches.count) - 1) {
                            TrnGlyph(kind: .calendar)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                }
            }
            .padding(.top, 4)
        }
    }

    /// Today's program workout: where you are and what to open next.
    private func programLinks() -> some View {
        VStack(spacing: 0) {
            TrnSection(title: "Your program")
            NavigationLink(value: Route.program(title)) {
                TrnRow(title: "Program details", sub: session.today.weekText ?? "") { TrnGlyph(kind: .program) }
            }
            .buttonStyle(BruutPressStyle())
            NavigationLink {
                TrainingWeeksPage(board: Dashboard(now: HomeDemo.now), time: false)
            } label: {
                TrnRow(title: "All weeks") { TrnGlyph(kind: .calendar) }
            }
            .buttonStyle(BruutPressStyle())
            NavigationLink(value: Route.workout) {
                TrnRow(title: "Preview and edit", last: true) { TrnGlyph(kind: .log) }
            }
            .buttonStyle(BruutPressStyle())
        }
    }
}
