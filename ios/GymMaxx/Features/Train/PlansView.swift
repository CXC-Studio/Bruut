import SwiftUI

/// The tool pills on the pages Train's pills open (Programs, Plans,
/// Exercises): the same row as the tab's, the page you're on lit white.
/// The others switch to their page in its place (`switchTo`, from the tab's
/// stack), so going between them never stacks pages and Back goes straight
/// back to Train; with no stack to switch in, they push. Empty starts an
/// empty workout.
struct TrainTools: View {
    enum Page { case programs, plans, exercises }
    let lit: Page
    /// Puts a page in place of this one, in the stack this page is on.
    var switchTo: ((Route) -> Void)? = nil
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        HStack(spacing: 8) {
            pill("Programs", page: .programs, route: .programs, id: "toolPrograms")
            pill("Plans", page: .plans, route: .plans, id: "toolPlans")
            pill("Exercises", page: .exercises, route: .library(dumbbells: KitFit.dumbbellFirst), id: "toolExercises")
            Button { session.startEmpty() } label: { TrainToolPill(title: "Empty", icon: "plus") }
                .buttonStyle(.plain)
                .accessibilityLabel("Empty workout")
                .accessibilityIdentifier("toolEmpty")
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func pill(_ title: String, page: Page, route: Route, id: String) -> some View {
        if page == lit {
            TrainToolPill(title: title, lit: true)
                .accessibilityAddTraits(.isSelected)
                .accessibilityIdentifier(id)
        } else if let switchTo {
            Button { switchTo(route) } label: { TrainToolPill(title: title) }
                .buttonStyle(.plain)
                .accessibilityIdentifier(id)
        } else {
            NavigationLink(value: route) { TrainToolPill(title: title) }
                .buttonStyle(.plain)
                .accessibilityIdentifier(id)
        }
    }
}

/// Plans (train-pages.html, `?shot=plans`): your saved plans, each one tap
/// from the logger, and the last workouts to repeat. A start here trains
/// those lifts without changing today's plan. "New plan" builds one in the
/// editor and saves it here.
struct PlansView: View {
    /// The tool pills' switch (TrainTools).
    var switchTo: ((Route) -> Void)? = nil
    @Environment(WorkoutSession.self) private var session
    @AppStorage(SavedRoutines.key) private var routinesData = Data()
    @State private var creating = false
    @State private var saveFailed = false

    var body: some View {
        let _ = routinesData
        let plans = SavedRoutines.shown
        let recent = PastWorkout.recent(limit: 3, sets: PlateWall.currentSets())
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Plans", onWash: true, date: Day.header(HomeDemo.now))
                TrainTools(lit: .plans, switchTo: switchTo)
                    .padding(.top, 2)
                plansCard(plans)
                    .padding(.top, 14)
                if !recent.isEmpty {
                    recentCard(recent)
                        .padding(.top, 12)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, 180)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { creating = true } label: { TrainGoLabel(title: "New plan", primary: false, icon: "plus") }
                .buttonStyle(.plain)
                .pressFeel()
                .padding(.horizontal, Space.gutter)
                // The nav floats over the page: the slot ends 20 above it.
                .padding(.bottom, BottomNav.floating(workout: session.isActive) + HomeLook.navGap)
                .background { SlotBackdrop() }
                .accessibilityIdentifier("newPlan")
        }
        .dayWash(rest: false)
        .bruutBackground()
        .statusFade(wash: false)
        .alert("Plan couldn’t be saved", isPresented: $saveFailed) {
            Button("Close", role: .cancel) {}
        } message: {
            Text("Your current plan is unchanged. Check storage and try again.")
        }
        .sheet(isPresented: $creating) { PlanEditorSheet(newPlan: true) }
        .aheadPage()
    }

    /// "YOUR PLANS · 3", a row each: kit tile, name over "6 lifts · 45 min
    /// · last Nov 12", and Start.
    private func plansCard(_ plans: [SavedPlan]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                TrainCaps(text: "Your plans · \(plans.count)")
                Spacer()
                if !plans.isEmpty { TrainCaps(text: "Hold to edit", color: TrainLook.second) }
            }
            .padding(.bottom, 8)
            if plans.isEmpty {
                Text("No saved plans yet. Make one with New plan, or save today's from Edit as a routine.")
                    .font(TrainLook.rowScheme)
                    .foregroundStyle(TrainLook.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
            ForEach(Array(plans.enumerated()), id: \.element.name) { i, plan in
                planRow(plan, index: i)
                    .overlay(alignment: .top) { if i > 0 { TrainRule() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yourPlans")
    }

    private func planRow(_ plan: SavedPlan, index: Int) -> some View {
        let lifts = plan.liftList
        var bits = ["\(lifts.count) \(lifts.count == 1 ? "lift" : "lifts")"]
        if let m = TrainPace.estimate(lifts) { bits.append("\(m) min") }
        if let last = TrainingLog.logs.last(where: { $0.name?.lowercased() == plan.name.lowercased() }) {
            bits.append("last \(last.date.formatted(.dateTime.month(.abbreviated).day()))")
        }
        let glyph = lifts.first?.glyph ?? .barbell
        return HStack(spacing: 11) {
            LiftThumb(name: lifts.first?.name ?? plan.name, glyph: glyph, size: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                Text(bits.joined(separator: " · ")).font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { session.start(lifts: lifts, name: plan.name) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.caption2.weight(.bold))
                    Text("Start")
                }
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
            .accessibilityLabel("Start \(plan.name)")
            .accessibilityIdentifier("routine-\(index)")
        }
        .frame(minHeight: 52)
        .contextMenu {
            Button("Use as today's plan", systemImage: "calendar") { saveFailed = !session.makeTodaysPlan(lifts, name: plan.name) }
            Button("Delete plan", systemImage: "trash", role: .destructive) { SavedRoutines.delete(plan.name) }
        }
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
