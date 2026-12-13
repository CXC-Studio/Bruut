import SwiftUI

/// The workout logger: every lift of the workout stacked down one page,
/// each with its drawing, name and sets, like a paper log. The lift you're
/// on is open as a board with its name big; finished lifts fold to one
/// slim row (Done, and what you did) and lifts to come to one row with
/// their sets × reps. Tap a folded row to open it. One bar at the
/// top holds minimise, the workout's lifts (tap one to jump to it) and
/// Finish; under it one line with the workout's name and clock (tap for
/// the whole workout). The lift you're on is the "current" one: its next
/// set is marked, and the dock at the bottom logs it with one tap, rest
/// runs there, and when the lift's sets are all in the page moves on to
/// the next lift by itself. Tap any weight or reps to bring up our own
/// number pad; it goes away once the set is in. Swipe a set left to
/// remove it, or long-press and drag it onto the set above to make it a
/// drop set; Add set ends every table. Never a popup over your sets:
/// changes that can be undone happen at once, with an Undo toast.
struct LoggerView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// The lift whose sheet is open: its name opens History, its drawing How to.
    @State private var detailLift: Lift?
    @State private var detailPane: LiftDetailSheet.Pane = .history
    /// The lift's sheet zooms out of the name or drawing that opened it.
    @Namespace private var detailZoom
    @State private var confirmFinish = false
    @State private var showStopHelp = false
    @State private var showsLive = false
    @State private var network = Connectivity.shared
    /// The number pad is up: a weight or reps cell was tapped.
    @State private var padShown = false
    /// Targets, from a lift's ••• menu.
    @State private var targetsLift: Lift?
    /// Lifts whose warm-up row is open. Closed by default.
    @State private var warmupsOpen: Set<String> = []
    /// The record opened from the dock's banner.
    @State private var openRecord: RecordMoment?
    /// The load sheet, from the dock's load strip.
    @State private var showsLoadDetail = false
    /// The exercise library, to add a lift (the strip's + tile, or the
    /// empty workout's prompt).
    @State private var showsLibrary = false
    /// The set row swiped open to Remove. One at a time.
    @State private var swiped: UUID?
    /// A row of another lift just made that lift current: the page stays
    /// where it is instead of jumping to the lift's top.
    @State private var quietSwitch = false
    /// The next place the page should scroll to.
    @State private var scrollRequest: ScrollRequest?
    /// The kit the library opens on: Barbell from the empty workout's
    /// route, else every lift.
    @State private var libraryKit: Equipment?
    /// A thumbnail being dragged over: it shows where the lift will land.
    @State private var dropTarget: String?
    /// The library is open to swap this lift (by id), not to add one.
    @State private var librarySwap: String?
    /// The dumbbell rack is open in the dock, under the weight being typed.
    @State private var rackOpen = false
    /// The opt-in 3-2-1 before the first set is playing.
    @State private var countingDown = false
    /// The note being written: on a set (its hold menu, or its note line)
    /// or on the whole workout (a lift's ••• menu, or its note line).
    @State private var noteTarget: NoteTarget?

    /// Where the page scrolls: a lift's top, or the least that shows a row.
    private struct ScrollRequest: Equatable {
        let id: String
        let anchor: UnitPoint?
        let animated: Bool
        let n: Int
    }

    /// The lift and set the dock acts on, watched together so a move to
    /// another lift scrolls once.
    private struct Spot: Equatable {
        let lift: Int
        let set: Int
    }

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The set the dock's button logs: the one you're on, or else the
    /// first one not ticked. Never a set that's already done.
    private var openSet: Int? { session.openSet }

    /// The pad shows only over a set (or warm-up) that can still change.
    private var padVisible: Bool {
        guard padShown else { return false }
        if session.warmupFocus != nil { return session.focusedWarmup?.done == false }
        if session.dropFocus != nil { return session.focusedDrop?.done == false }
        return session.currentSets[safe: session.activeSet]?.done == false
    }

    /// The last field of a set: Next on it logs the set. A warm-up has
    /// one reps box, whatever the lift.
    private var onLastField: Bool {
        if session.warmupFocus != nil { return session.editingField == .reps }
        if session.dropFocus != nil {
            return session.editingField == .repsRight || (session.editingField == .reps && !session.lift.unilateral)
        }
        return session.field == .repsRight || (session.field == .reps && !session.lift.unilateral)
    }

    /// What comes after this lift: the next lift with sets left.
    private var upNext: (index: Int, lift: Lift)? {
        let lifts = session.lifts
        let i = session.liftIndex
        let open: (Lift) -> Bool = { lift in session.hasOpenSets(lift.id) }
        if i + 1 < lifts.count, let later = ((i + 1)..<lifts.count).first(where: { open(lifts[$0]) }) {
            return (later, lifts[later])
        }
        if i > 0, let earlier = (0..<i).first(where: { open(lifts[$0]) }) {
            return (earlier, lifts[earlier])
        }
        return nil
    }

    /// The pad rises from the bottom on a spring; Reduce Motion fades it.
    private var padAnimation: Animation? {
        Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    private var padTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: AnyTransition.opacity)
    }

    /// The row the pad is filling in, so it can be scrolled clear of the pad.
    private var focusTarget: String? {
        guard padVisible else { return nil }
        if let f = session.warmupFocus { return LoggerID.warmup(f.lift, f.index) }
        if let d = session.dropFocus { return LoggerID.drop(d.lift, d.id) }
        return LoggerID.row(session.lift.id, session.activeSet)
    }

    /// The +/− keys move by whatever the kit moves by: 5 lb on a bar, the
    /// next pair you own on a dumbbell rack, the next bell, one pin on a
    /// stack. The go key reads Next until the set's last field, where it
    /// reads Log ✓ and logs the set.
    private var keys: [NumberPad.Key] {
        let step = session.weightStep
        let onWeight = session.editingField == .weight
        let kit = session.lift.equipment
        let walks = kit == .kettlebell || kit == .dumbbell
        let thing = kit == .dumbbell ? "pair" : "bell"
        let down = !onWeight ? "−1" : walks ? "Lighter" : "−\(step)"
        let up = !onWeight ? "+1" : walks ? "Heavier" : "+\(step)"
        let unit = Units.current
        let downSpoken = !onWeight ? "One rep fewer" : walks ? "Next \(thing) down" : "\(step) \(unit.spoken) less"
        let upSpoken = !onWeight ? "One rep more" : walks ? "Next \(thing) up" : "\(step) \(unit.spoken) more"
        // Kilograms take a half: on a weight, the point sits where Previous
        // does (last time's numbers are still a tap on the row).
        let point = onWeight && unit == .kg
        let third: NumberPad.Key = point
            ? .init(id: ".", label: ".", spoken: "Point")
            : .init(id: "last", label: "Previous", role: .fn, spoken: "Copy previous into set \(session.activeSet + 1)")
        let logs = onLastField
        let nextLabel: String = logs ? "Log" : "Next"
        let nextSymbol: String? = logs ? "checkmark" : nil
        let nextSpoken: String = !logs ? "Next"
            : session.warmupFocus != nil ? "Log warm-up"
            : session.dropFocus != nil ? "Log drop set"
            : "Log set \(session.activeSet + 1)"
        return [
            .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "−5", label: down, role: .fn, spoken: downSpoken),
            .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "+5", label: up, role: .fn, spoken: upSpoken),
            .init(id: "7"), .init(id: "8"), .init(id: "9"),
            third,
            .init(id: "hide", role: .fn, symbol: "keyboard.chevron.compact.down", spoken: "Hide number pad"),
            .init(id: "0"),
            .init(id: "⌫", role: .fn),
            .init(id: "next", label: nextLabel, role: .go, symbol: nextSymbol, spoken: nextSpoken, symbolAfter: true),
        ]
    }

    private var stationLine: String? {
        let lift = session.lift
        guard !session.isEmptyWorkout, StationBook.requires(lift.kit) else { return nil }
        guard let request = session.prescriptions[lift.id], request.hasCurrentStation,
              let station = StationBook.profiles(kit: lift.kit).first(where: { $0.id == request.stationID }) else {
            return "Unassigned · Log only. Choose a machine in Settings › Equipment before starting."
        }
        let setup = station.ratio.isEmpty ? "" : " · " + station.ratio
        return "Check machine · " + station.name + setup
    }

    private var stoppedWorkout: some View {
        StoppedWorkoutView()
            .safeAreaInset(edge: .top) {
                if let warning = session.draftNoteWarning {
                    Text(warning)
                        .font(.footnote.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("stoppedDraftNoteWarning")
                }
            }
            .padding(.horizontal, Space.gutter)
            .safeAreaInset(edge: .bottom) {
                Button("Help after stopping") { showStopHelp = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("stopHelp")
            }
            .alert("After stopping", isPresented: $showStopHelp) {
                Button("Close", role: .cancel) {}
            } message: {
                Text("Finish and save keeps completed sets on this phone, even offline. Unticked entries stay out of history. No one monitors your notes. Bruut can’t call for help. In an emergency, contact local emergency services.")
            }
    }

    @ViewBuilder private var saveWarning: some View {
        if let warning = session.saveWarning {
            Button {
                if session.draftSaveFailed { session.saveNow() }
                else { session.historySaveFailed = true }
            } label: {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("workoutSaveWarning")
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            if session.stoppedHere {
                stoppedWorkout
            } else {
                VStack(spacing: 10) {
                    VStack(spacing: 0) {
                        topBar
                        if let stationLine {
                            Text(stationLine).font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("loggerStation")
                        }
                        if let line = session.firstUp {
                            FirstUpLine(text: line)
                                .transition(AnyTransition.opacity)
                        }
                        if let note = session.workoutNote {
                            NoteLine(text: note, lines: 1) { noteTarget = .workout }
                                .padding(.horizontal, 4)
                                .frame(minHeight: 30)
                                .accessibilityIdentifier("workoutNoteLine")
                        }
                    }
                    .animation(still ? nil : Motion.glide, value: session.firstUp)
                    content
                    // Above the sets, so nothing on the page covers it. The Undo
                    // toast sits on top of it.
                    dock
                        .overlay(alignment: .top) { undoToast }
                        .animation(still ? nil : Motion.settle, value: session.undoOffer?.id)
                        .zIndex(1)
                }
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.g1)
                .onChange(of: scrollRequest) { _, request in
                    guard let request else { return }
                    withAnimation(request.animated && !still ? Motion.glide : nil) {
                        proxy.scrollTo(request.id, anchor: request.anchor)
                    }
                }
            }
        }
        .bruutBackground()
        .safeAreaInset(edge: .top, spacing: 0) { saveWarning }
        // A record set: the gold award falls over the whole logger, dock
        // and pad included, and lands with a hit. It takes no touches.
        .overlay {
            if let moment = session.recordBanner {
                RecordDropLayer(moment: moment)
                    .opacity(padVisible ? 0 : 1)
                    .id(moment.id)
                    .transition(.identity)
            }
        }
        // The opt-in 3-2-1 before the first set: over everything, tap to skip.
        .overlay {
            if countingDown && !session.hasStoppedWork {
                StartCountdown(line: session.firstUp ?? session.lift.name, still: still) {
                    withAnimation(still ? nil : Motion.fade) { countingDown = false }
                }
                .transition(AnyTransition.opacity)
            }
        }
        .animation(still ? nil : Motion.glide, value: network.online)
        .sheet(isPresented: $showsLive) { LiveWorkoutView().bruutSheet() }
        .sheet(isPresented: $showsLibrary, onDismiss: { librarySwap = nil }) {
            ExerciseLibraryView(onPick: { e in pickFromLibrary(e) }, title: libraryTitle, swapping: librarySwap != nil, startKit: libraryKit)
        }
        .sheet(item: $detailLift) { lift in
            LiftDetailSheet(lift: lift, restEndsAt: session.restEndsAt, startPane: detailPane)
                .navigationTransition(.zoom(sourceID: LiftSection.zoomID(lift, detailPane), in: detailZoom))
        }
        .sheet(item: $targetsLift) { lift in
            TargetsSheet(lift: lift)
                .bruutSheet([.medium, .large])
        }
        .sheet(item: $noteTarget) { target in
            noteSheet(target)
        }
        .sheet(item: $openRecord, onDismiss: { session.recordSheetClosed() }) { moment in
            RecordMomentView(moment: moment)
                .bruutSheet([.large])
        }
        // Opens at the medium detent; the sheet sets its own detents.
        .sheet(isPresented: $showsLoadDetail) {
            LoadDetailSheet(lift: session.lift, weight: session.activeWeight) { picked in
                session.pickWeight(picked)
            }
        }
        .onDisappear { ScreenStage.coverUp = false }
        .onAppear {
            ScreenStage.coverUp = true
            Feel.prepareLogger()
            // A record logged from the Lock Screen waited for this.
            session.resumeRecords()
            if session.claimCountdown() { countingDown = true }
            // The screenshot walk's "pad open" stop: the weight box of set 1,
            // opened as the logger appears (no wait: RootView.stageForScreens).
            if ScreenStage.screen == "loggerPad" {
                session.focus(session.activeSet, .weight)
                showPad()
                ScreenStage.ready("pad")
            }
            // The notes stop with set 1's note sheet open over the logger
            // (the notes themselves are staged with the workout).
            if ScreenStage.screen == "loggerNoteSheet", let row = session.currentSets.first {
                noteTarget = .onSet(lift: session.lift.id, row: row.id)
            }
            ScreenStage.ready("logger")
            // Opened partway through: straight to the lift you're on.
            guard session.liftIndex > 0 else { return }
            let id = LoggerID.section(session.lift.id)
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                scroll(to: id, anchor: .top, animated: false)
            }
        }
        // The dock moved to another lift (its last set went in, a lift was
        // picked, a superset swapped): its top comes up. Within a lift, the
        // page moves only as far as it takes to show the set you're on.
        .onChange(of: Spot(lift: session.liftIndex, set: session.activeSet)) { old, new in
            if old.lift != new.lift {
                if quietSwitch {
                    quietSwitch = false
                    return
                }
                guard let lift = session.lifts[safe: new.lift] else { return }
                scroll(to: LoggerID.section(lift.id), anchor: .top)
            } else if !padVisible {
                scroll(to: LoggerID.row(session.lift.id, new.set), anchor: nil)
            }
        }
        .onChange(of: focusTarget) { _, target in
            guard let target else { return }
            // After the pad has taken its room, so the row lands above it.
            Task {
                try? await Task.sleep(for: .milliseconds(still ? 50 : 140))
                scroll(to: target, anchor: nil)
            }
        }
        .onChange(of: padVisible) { _, visible in
            // The set it was on got ticked from its row: nothing left to type.
            if !visible {
                padShown = false
                rackOpen = false
                session.endWarmupEdit()
                session.endDropEdit()
            }
        }
        // Any log, from the pad, a row's check or the dock, puts the pad
        // away so the dock's log button and rest come back.
        // Back from the Lock Screen: a record logged there drops now.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.resumeRecords() }
            if phase == .background { session.interruptLiveTiming() }
        }
        .onChange(of: session.stoppedHere) { _, stopped in
            if stopped {
                countingDown = false
                padShown = false
                rackOpen = false
                openRecord = nil
                swiped = nil
                showsLive = false
                confirmFinish = false
            }
        }
        .onChange(of: session.setsDone) { _, _ in
            hidePad()
            swiped = nil
        }
        // Finish sits at the end of the bar, so a stray tap shouldn't end a
        // workout with sets still to do. Nothing ticked means nothing to
        // save: the only way out is Discard. Discard keeps nothing.
        .alert("Couldn’t confirm the save", isPresented: Binding(
            get: { session.historySaveFailed },
            set: { session.historySaveFailed = $0 }
        )) {
            if session.recoveryConflict {
                Button("Keep a copy and close") { session.archiveConflictedDraft() }
            }
            Button("OK", role: .cancel) {}
        } message: {
            if session.recoveryConflict {
                Text((session.saveWarning ?? "This workout is on hold.") + " Keep both versions on this phone. View the draft in Settings under Workout recovery. It can’t be resumed or counted there.")
            } else {
                Text((session.saveWarning ?? "Your workout is still open.") + " Check your phone’s date and time, storage and workout history before retrying. Discard removes the open copy.")
            }
        }
        .alert("Check the weight and unit", isPresented: Binding(
            get: { session.pendingLoadCheck != nil },
            set: { if !$0 { session.pendingLoadCheck = nil } }
        ), presenting: session.pendingLoadCheck) { check in
            Button("Log this weight") { session.confirmLoad(check) }
            Button("Stop this exercise") { session.stopExercise(check.liftID) }
            Button("Stop for pain or discomfort") { session.stopExercise(check.liftID, pain: true) }
            Button("Go back", role: .cancel) {}
        } message: { check in
            Text("You entered \(Units.text(check.row.weight)). The reference was \(Units.text(check.reference)). Only log work you actually completed.")
        }
        .confirmationDialog(session.finishTitle, isPresented: $confirmFinish, titleVisibility: .visible) {
            if session.hasLoggedWork {
                Button("Finish and save") { session.finish() }
            }
            Button("Discard workout", role: .destructive) { session.discard() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(session.finishMessage)
        }
    }

    // MARK: Top

    /// One 44 pt bar (train-pages.html): minimise top left, then "Sun, Dec 6
    /// · Pull · 12:48" (tap for the whole workout), offline when it is, and
    /// Finish. ⌄ and Finish are quiet grey: the only fill under the thumb is
    /// the white Log button.
    private var topBar: some View {
        HStack(spacing: Space.g2) {
            Button { session.showsLogger = false } label: {
                Image(systemName: "chevron.down")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(Sprint.s2, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel("Minimise workout")
            .accessibilityIdentifier("minimiseWorkout")
            workoutLine
            if !network.online {
                offlineIcon.transition(.opacity)
            }
            if !session.isEmptyWorkout {
                StopControl(liftID: session.stopCandidate)
                    .layoutPriority(1)
            }
            Button { finishTapped() } label: {
                Text("Finish")
                    .font(TrainLook.pill)
                    .lineLimit(1)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Sprint.s2, in: .capsule)
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .pressFeel()
            .fixedSize()
            .accessibilityIdentifier("finishWorkout")
        }
        .frame(minHeight: 44)
        .padding(.top, Space.g1)
    }

    /// "Push Day · 0:42 ›": the workout's name and its clock (paused shows
    /// a pause mark). The whole line opens the whole workout.
    private var workoutLine: some View {
        Button { showsLive = true } label: {
            HStack(spacing: 5) {
                Text("\(Day.header(HomeDemo.now)) · \(TrainBoardState.shortName(session.title)) ·")
                    .font(TrainLook.header)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if session.isPaused {
                    Image(systemName: "pause.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Sprint.muted)
                }
                WorkoutClock()
                    .font(TrainLook.header.monospacedDigit())
                    .foregroundStyle(session.isPaused ? Sprint.muted : Color.white.opacity(0.88))
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("Whole workout: \(session.title), \(session.setsDone) of \(session.setsTotal) sets\(session.isPaused ? ", paused" : "")")
        .accessibilityIdentifier("openLive")
    }

    /// Offline: logging works on the phone, so it's only a glyph.
    private var offlineIcon: some View {
        Image(systemName: "icloud.slash")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Sprint.muted)
            .frame(width: 22, height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You're offline. Logging works on this phone.")
            .accessibilityIdentifier("offlineBanner")
    }

    /// During a workout the nav pill becomes the lift switcher
    /// (train-pages.html): a 46 x 44 key per lift with its kit and a 3 pt
    /// line along its foot filling green with its sets, the lift you're on
    /// on #2A2A2F with a 2 pt white ring, a finished lift's glyph green, and
    /// + to add a lift. Tap to jump; hold and drag to reorder. Many lifts
    /// scroll sideways.
    private var liftSwitcher: some View {
        ViewThatFits(in: .horizontal) {
            switcherKeys(compact: false)
                .padding(.horizontal, 8)
                .frame(height: BottomNav.height)
                .background(switcherPill)
            // The smallest iPhone: six lifts and + fit on keys a little
            // narrower, rather than the last one half cut off.
            switcherKeys(compact: true)
                .padding(.horizontal, 6)
                .frame(height: BottomNav.height)
                .background(switcherPill)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    switcherKeys(compact: false).padding(.horizontal, 8)
                }
                .scrollIndicators(.hidden)
                .frame(height: BottomNav.height)
                .background(switcherPill)
                .clipShape(.capsule)
                .onAppear { proxy.scrollTo(session.liftIndex, anchor: .center) }
                .onChange(of: session.liftIndex) { _, now in
                    withAnimation(still ? nil : Motion.glide) { proxy.scrollTo(now, anchor: .center) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liftStrip")
    }

    /// The keys, 46 wide and 6 apart, or 41 and 4 apart (`compact`).
    private func switcherKeys(compact: Bool) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                liftThumb(i, lift, width: compact ? 41 : 46)
                    .id(i)
            }
            addLiftTile(width: compact ? 41 : 44)
        }
    }

    /// The nav's frosted pill.
    private var switcherPill: some View {
        ZStack {
            Capsule().fill(.ultraThinMaterial)
            Capsule().fill(BottomNav.fill)
        }
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 1) }
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    /// The switcher's last key: add a lift to this workout. In an empty
    /// workout it's the only one.
    private func addLiftTile(width: CGFloat) -> some View {
        Button { openLibrary(nil) } label: {
            Image(systemName: "plus")
                .font(.body.weight(.bold))
                .foregroundStyle(session.isEmptyWorkout ? Color.white : TrainLook.switcherIdle)
                .frame(width: width, height: 44)
                .overlay {
                    if session.isEmptyWorkout {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white, lineWidth: 2)
                    }
                }
                .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("Add a lift")
        .accessibilityIdentifier("stripAddLift")
    }

    private func liftThumb(_ i: Int, _ lift: Lift, width: CGFloat) -> some View {
        let list = session.sets[lift.id] ?? []
        let done = list.filter(\.done).count
        let fraction: CGFloat = list.isEmpty ? 0 : CGFloat(done) / CGFloat(list.count)
        let current = i == session.liftIndex
        let id = lift.id
        let finished = !list.isEmpty && done == list.count
        return Button { selectLift(i) } label: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(current ? Sprint.s3 : Color.clear)
                EquipmentIcon(kind: lift.glyph, filled: true, size: 20)
                    .foregroundStyle(finished ? Sprint.done : current ? Color.white : TrainLook.switcherIdle)
                    .frame(maxHeight: .infinity)
                    .padding(.bottom, 4)
                // The lift's sets: a 3 pt line filling green.
                Capsule()
                    .fill(TrainLook.switcherTrack)
                    .frame(width: 28, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Sprint.done)
                            .frame(width: 28 * fraction, height: 3)
                    }
                    .animation(still ? nil : Motion.settle, value: fraction)
                    .padding(.bottom, 5)
            }
            .frame(width: width, height: 44)
            .overlay {
                // The lift you're on: a 2 pt white ring.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 2)
                    .opacity(current ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .pressFeel()
        // A bar on the side it will land: shown while another lift is
        // dragged over this one.
        .overlay(alignment: .leading) {
            if dropTarget == id {
                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: 34)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        // Press and hold, then drag along the switcher to move the lift.
        .draggable(id)
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard let dragged = items.first else { return false }
            return moveLift(dragged, to: i)
        } isTargeted: { over in
            if over {
                dropTarget = id
            } else if dropTarget == id {
                dropTarget = nil
            }
        }
        .accessibilityLabel("\(lift.name), lift \(i + 1) of \(session.lifts.count), \(done) of \(list.count) sets done")
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("liftThumb-\(lift.id)")
        .accessibilityAction(named: "Move up") { _ = moveLift(id, to: i - 1) }
        .accessibilityAction(named: "Move down") { _ = moveLift(id, to: i + 1) }
    }

    // MARK: The lifts

    /// The lifts open on the page: the one you're on, and its superset
    /// partner so A1 and A2 don't fold back and forth every set.
    private var openLifts: Set<Int> {
        var out: Set<Int> = [session.liftIndex]
        if let p = session.partner(of: session.lift.id),
           let j = session.lifts.firstIndex(where: { $0.id == p.other }) {
            out.insert(j)
        }
        return out
    }

    /// The lift you're on as a board, 14 apart from the rest; the others
    /// folded into slim rows, a run of them sharing one board. A tap
    /// anywhere but the rows puts the pad away and closes a swiped row.
    private var content: some View {
        // The lift you're on as AD1's card (and its superset partner's);
        // the others are a tap away in the switcher.
        let open = openLifts.sorted()
        return ScrollView {
            VStack(spacing: 12) {
                if session.isEmptyWorkout {
                    emptyPrompt
                    startFrom
                }
                ForEach(open, id: \.self) { i in
                    if let lift = session.lifts[safe: i] {
                        liftSection(i, lift)
                    }
                }
            }
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g4)
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(.rect)
            .onTapGesture {
                hidePad()
                if swiped != nil { swiped = nil }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // Where the dock cuts the card (the smallest iPhone, a long lift)
        // its foot fades out rather than ending on a hard edge, so it reads
        // as a page that scrolls, not one clipped.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [Color.black, Color.black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: Space.g4)
            }
        }
    }

    @ViewBuilder
    private func groupView(_ group: LoggerLayout.Block) -> some View {
        if group.open, let i = group.lifts.first, let lift = session.lifts[safe: i] {
            liftSection(i, lift)
        } else {
            FoldedLifts(indices: group.lifts,
                        open: { i in selectLift(i) },
                        move: { id, to in _ = moveLift(id, to: to) })
        }
    }

    private func liftSection(_ i: Int, _ lift: Lift) -> some View {
        LiftSection(
            index: i,
            lift: lift,
            editing: padVisible,
            warmupsOpen: warmupsBinding(lift.id),
            swiped: $swiped,
            adopt: { adopt(i) },
            showPad: { showPad() },
            openDetail: { pane in
                detailPane = pane
                detailLift = lift
            },
            detailZoom: detailZoom,
            openTargets: { targetsLift = lift },
            remove: { n in removeSet(n, of: lift.id) },
            move: { by in _ = moveLift(lift.id, to: i + by) },
            makeDrop: { n in makeDrop(n, of: lift.id) },
            removeDrop: { d in removeDrop(d, of: lift.id) },
            swap: { openSwap(lift) },
            skip: { skipLift(lift.id) },
            editNote: { n in
                if let row = session.sets[lift.id]?[safe: n] {
                    noteTarget = .onSet(lift: lift.id, row: row.id)
                }
            },
            editDropNote: { row in noteTarget = .onSet(lift: lift.id, row: row) },
            editWorkoutNote: { noteTarget = .workout }
        )
        .id(LoggerID.section(lift.id))
    }

    /// An empty workout, before its first lift (train-pages.html, `?shot=
    /// empty`): one card saying what to do, the bare bar, and three ways
    /// into the library. "Add first lift" sits where Log set will be.
    private var emptyPrompt: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                TrainCaps(text: "First lift")
                Spacer()
                TrainCaps(text: "Nothing logged yet", color: TrainLook.second)
            }
            .frame(height: 14)
            TrainTitle(text: "Just the bar")
                .frame(height: 40, alignment: .leading)
                .padding(.top, 8)
            EmptyArtView(art: .bar)
                .frame(maxWidth: .infinity)
                .frame(height: 86)
            Text("Add your first lift, then the rest as you go. The workout is named after what you train.")
                .font(TrainLook.rowName.weight(.medium))
                .foregroundStyle(TrainLook.quietInk)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button { openLibrary(nil) } label: { emptyPill("Search lifts", icon: "magnifyingglass") }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("emptySearch")
                    Button { openLibrary(.barbell) } label: { emptyPill("Barbell", glyph: .barbell) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("emptyBarbell")
                    Button { openLibrary(.dumbbell) } label: { emptyPill("Dumbbell", glyph: .dumbbell) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("emptyDumbbell")
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyWorkout")
    }

    private func emptyPill(_ title: String, icon: String? = nil, glyph: EquipmentGlyph.Kind? = nil) -> some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(.caption.weight(.bold)) }
            if let glyph { EquipmentIcon(kind: glyph, filled: true, size: 15) }
            Text(title).font(TrainLook.pill).lineLimit(1).fixedSize()
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 13)
        .frame(height: 34)
        .background(Sprint.s2, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    /// "OR START FROM": today's plan, your plans and the last workout, each
    /// with Use. Before the first set the empty workout gives way to it.
    @ViewBuilder
    private var startFrom: some View {
        let today = session.todayBetweenWorkouts
        let plans = Array(SavedRoutines.shown.prefix(2))
        let recent = PastWorkout.recent(limit: 1, sets: PlateWall.currentSets())
        VStack(alignment: .leading, spacing: 0) {
            TrainCaps(text: "Or start from")
                .padding(.bottom, 6)
            startRow(name: TrainBoardState.shortName(today.name),
                     detail: "Today's plan · \(today.items.count) \(today.items.count == 1 ? "lift" : "lifts")",
                     glyph: today.items.first?.lift.glyph ?? .barbell, id: "useToday", first: true) {
                session.replaceEmpty { session.start(today) }
            }
            ForEach(Array(plans.enumerated()), id: \.element.name) { i, plan in
                startRow(name: plan.name, detail: "Your plan · \(plan.lifts.count) \(plan.lifts.count == 1 ? "lift" : "lifts")",
                         glyph: plan.liftList.first?.glyph ?? .barbell, id: "usePlan-\(i)", first: false) {
                    session.replaceEmpty { session.start(lifts: plan.liftList, name: plan.name) }
                }
            }
            ForEach(recent) { w in
                startRow(name: w.name, detail: "\(Day.header(w.date)) · \(w.setCount) sets",
                         glyph: ExerciseLibrary.named(w.items.first?.name ?? "")?.glyph ?? .barbell, id: "useRecent", first: false) {
                    session.replaceEmpty { session.start(repeating: w) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyStartFrom")
    }

    private func startRow(name: String, detail: String, glyph: EquipmentGlyph.Kind, id: String, first: Bool,
                          use: @escaping () -> Void) -> some View {
        HStack(spacing: 11) {
            LiftThumb(name: name, glyph: glyph, size: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(TrainLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                Text(detail).font(TrainLook.rowScheme).foregroundStyle(TrainLook.quietInk).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: use) {
                Text("Use")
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
            .accessibilityLabel("Use \(name)")
            .accessibilityIdentifier(id)
        }
        .frame(minHeight: 52)
        .overlay(alignment: .top) { if !first { TrainRule() } }
    }

    /// The library, on every lift or one kit, to add a lift.
    private func openLibrary(_ kit: Equipment?) {
        librarySwap = nil
        libraryKit = kit
        showsLibrary = true
    }

    /// The library, on the lift's kit, to swap it for another (its ••• menu).
    private func openSwap(_ lift: Lift) {
        hidePad()
        librarySwap = lift.id
        libraryKit = lift.equipment
        showsLibrary = true
    }

    private var libraryTitle: String {
        if let id = librarySwap, let lift = session.lifts.first(where: { $0.id == id }) { return "Swap \(lift.name)" }
        return session.isEmptyWorkout ? "First lift" : "Add a lift"
    }

    /// A lift picked in the library: it takes the swapped lift's place, or
    /// joins the workout.
    private func pickFromLibrary(_ e: Exercise) {
        if let id = librarySwap {
            Motion.perform(Motion.glide, reduceMotion: reduceMotion) { _ = session.swapLift(id, for: e) }
        } else {
            session.addLift(e)
        }
    }

    private func warmupsBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { warmupsOpen.contains(id) },
            set: { open in
                if open { warmupsOpen.insert(id) } else { warmupsOpen.remove(id) }
            }
        )
    }

    // MARK: Dock

    /// The foot of the logger (train-pages.html): the tile under the card
    /// (the record or the verdict on the last set, effort when it's on,
    /// rest or the plates, and what's up next), the white Log button in
    /// Start's slot, and the lift switcher in the nav's place. While a box
    /// is typed into, the pad rises over the slot and the switcher, on a
    /// tile with the plates (or the rack) on top. No state is a fill: the
    /// only colour surface is the Log button, or the pad's go key.
    @ViewBuilder
    private var dock: some View {
        if padVisible {
            padTile
                .transition(padTransition)
        } else {
            VStack(spacing: 10) {
                if !session.isEmptyWorkout { tile }
                primaryAction
                liftSwitcher
            }
            .transition(AnyTransition.opacity)
        }
    }

    /// The tile under the lift card, its sections over hairlines.
    private var tile: some View {
        VStack(spacing: 0) {
            if let decision = session.liveDecision {
                LiveDecisionRow(decision: decision)
            } else if let moment = session.recordBanner {
                RecordBanner(moment: moment) { openRecordBanner() }
                    .id(moment.id)
                    .transition(AnyTransition.opacity)
            } else if let note = session.upNote {
                UpOnLastTime(text: note.text, detail: note.detail)
                    .id(note.id)
                    .transition(AnyTransition.opacity)
            }
            // Only with Log effort on in Settings. It never stands between
            // you and the next set, and goes by itself.
            if let rating = session.ratingFor {
                EffortRow(set: rating.set).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // Rest when it runs; else the plates for the set (or when rest
            // starts). On a log the rest band rises into place.
            RestStrip(onLoad: { openLoad() }, next: restNext)
            if session.liveDecision == nil, let next = upNext {
                upNextLine(next.lift)
            }
        }
        .background(TrainCardBackground())
        .clipShape(.rect(cornerRadius: HomeLook.cardRadius, style: .continuous))
        .animation(still ? nil : Motion.glide, value: session.ratingFor != nil)
        .animation(still ? nil : Motion.glide, value: session.recordBanner?.id)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loggerTile")
    }

    /// "Up next · Barbell Row 4 × 8 · 155 lb".
    private func upNextLine(_ lift: Lift) -> some View {
        let w = TrainBoardState.weight(lift, top: session.plannedTop(lift))
        let list = session.sets[lift.id] ?? []
        // A top load and the last set's reps can belong to different rows.
        let varied = list.contains { row in
            row.weight != list.first?.weight || row.reps != list.first?.reps ||
                (row.repsRight ?? row.reps) != row.reps
        }
        let scheme = list.isEmpty ? lift.target :
            varied ? "\(list.count) sets · see targets" : "\(list.count) × \(list.last?.reps ?? lift.reps)"
        var tail = " \(scheme)"
        if !varied, w.value != "–" {
            let u = Units.current.symbol
            tail += " · \(w.value)\(w.unit == "EACH" ? " \(u) each" : w.unit == nil ? "" : " \(u)")"
        }
        return TileType.text(TileWords([.plain("Up next · "), .bold(lift.name), .plain(tail)]), size: TrainLook.tileLineSize,
                             plain: TrainLook.quietInk)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .accessibilityIdentifier("upNext")
    }

    /// The pad over the slot and the switcher: the record or how the number
    /// stands against last time, the plates (or the rack, or rest), then the
    /// keys.
    private var padTile: some View {
        VStack(spacing: 0) {
            if let decision = session.liveDecision {
                LiveDecisionRow(decision: decision)
            } else if let moment = session.recordBanner {
                RecordBanner(moment: moment) { openRecordBanner() }
                    .id(moment.id)
                    .transition(AnyTransition.opacity)
            } else if let line = session.editComparison {
                // While a box is typed into: against last time, every key.
                UpOnLastTime(text: line.text, live: line)
                    .transition(AnyTransition.opacity)
            }
            if !session.isEmptyWorkout {
                if rackShown {
                    // Dumbbells: the rack opens right here, over the pad.
                    DockRack { closeRack() }
                        .transition(AnyTransition.opacity)
                } else {
                    RestStrip(onLoad: { openLoad() }, next: restNext)
                }
            }
            if session.editingField == .weight && session.lift.equipment.hasWeight {
                Text(Units.current == .kg ? "Enter whole or half kilograms" : "Enter whole pounds")
                    .font(.caption)
                    .foregroundStyle(TrainLook.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 4)
                    .accessibilityIdentifier("weightPrecision")
            }
            NumberPad(keys: keys, height: 50) { key in padKey(key) }
                .padding(8)
        }
        .background(TrainCardBackground())
        .clipShape(.rect(cornerRadius: HomeLook.cardRadius, style: .continuous))
        .padding(.horizontal, -4)
        .animation(still ? nil : Motion.glide, value: rackShown)
        .animation(still ? nil : Motion.glide, value: session.recordBanner?.id)
    }

    /// The Undo toast, just above the dock, for a few seconds after a set is
    /// removed or made a drop set, or a lift is moved, swapped or skipped.
    @ViewBuilder
    private var undoToast: some View {
        if let offer = session.undoOffer {
            UndoToast(message: offer.message) {
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                    if session.undoChange(offerID: offer.id) { hidePad() }
                }
            }
            .id(offer.id)
            .alignmentGuide(.top) { [gap = Space.g2] d in d[.bottom] + gap }
            .transition(AnyTransition.opacity.combined(with: AnyTransition.offset(y: 6)))
        } else if let message = session.layoutUndoNotice {
            Text(message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g2)
                .background(Sprint.bg, in: .rect(cornerRadius: 12))
                .alignmentGuide(.top) { [gap = Space.g2] d in d[.bottom] + gap }
                .allowsHitTesting(false)
                .accessibilityIdentifier("layoutUndoNotice")
                .onAppear { AccessibilityNotification.Announcement(message).post() }
        }
    }

    /// The rack is open in the dock: a dumbbell lift's weight is being typed.
    private var rackShown: Bool {
        rackOpen && padVisible && session.editingField == .weight && session.lift.equipment == .dumbbell
    }

    /// The load strip was tapped: dumbbells open the rack in the dock,
    /// everything else the load sheet.
    private func openLoad() {
        if session.lift.equipment == .dumbbell {
            withAnimation(padAnimation) { rackOpen = true }
        } else {
            showsLoadDetail = true
        }
    }

    private func closeRack() {
        withAnimation(padAnimation) { rackOpen = false }
    }

    /// The banner gives way to the whole record, as a sheet.
    private func openRecordBanner() {
        guard let moment = session.openRecordBanner() else { return }
        openRecord = moment
    }

    /// Under the rest countdown: what comes next. "next · set 3 · 230 × 6",
    /// or the next lift once this one is done.
    private var restNext: String? {
        if let n = openSet, let set = session.currentSets[safe: n] {
            if session.liveDecision != nil { return nil }
            if set.origin == .carried || set.edited == true {
                return "entry · set \(n + 1) · \(setText(set))"
            }
            return "next · set \(n + 1) · \(setText(set))"
        }
        return upNext.map { "next · \($0.lift.name)" }
    }

    /// The lift you're on: sets ticked of its sets, for the ring in LOG SET.
    private var liftProgress: Double {
        let list = session.currentSets
        guard !list.isEmpty else { return 0 }
        return Double(list.filter(\.done).count) / Double(list.count)
    }

    /// LOG SET 2 · 230 × 6 ✓, with this lift's ring. When rest has just
    /// ended it reads GO · LOG SET 3 for as long as the session's go label
    /// is up. Once the lift is done it moves to the next one, and once the
    /// workout is done it finishes it. One primary element, always here.
    @ViewBuilder
    private var primaryAction: some View {
        if session.isEmptyWorkout {
            // No LOG SET until there's a lift to log.
            Button { openLibrary(nil) } label: {
                ActionButtonLabel(title: "Add first lift", trailing: .plus, flush: true)
            }
            .pressFeel()
            .accessibilityLabel("Add a lift")
            .accessibilityIdentifier("addFirstLift")
        } else if let n = openSet, let set = session.currentSets[safe: n] {
            Button { logFromDock(n) } label: {
                ActionButtonLabel(title: session.goLabel != nil ? "Go · Log set \(n + 1)" : "Log set \(n + 1)",
                                  note: dockText(set), trailing: .check, ring: liftProgress, dock: true, flush: true)
            }
            .pressFeel()
            .accessibilityLabel("Log set \(n + 1) of \(session.lift.name): \(spokenSet(set))")
            .accessibilityHint(session.entryComparison(set, for: session.lift) ?? "")
            .accessibilityIdentifier("logSet")
        } else if let next = upNext {
            Button { selectLift(next.index) } label: {
                ActionButtonLabel(title: "Next: \(HomeLiftName.shown(next.lift.name))", trailing: .play, dock: true, flush: true)
            }
            .pressFeel()
            .accessibilityLabel("Next: \(next.lift.name)")
            .accessibilityIdentifier("nextLift")
        } else {
            Button { finishTapped() } label: {
                ActionButtonLabel(title: "Finish workout", trailing: .check, dock: true, flush: true)
            }
            .pressFeel()
            .accessibilityLabel("Finish workout")
            .accessibilityIdentifier("dockFinish")
        }
    }

    /// A set the way its row reads: 230 × 6, 40 × 8/8, 12 reps, +25 × 6.
    private func setText(_ set: SetEntry) -> String {
        let lift = session.lift
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        let w = Units.number(set.weight)
        switch lift.equipment {
        case .bodyweight: return "\(reps) reps"
        case .weighted: return "+\(w) × \(reps)"
        case .assisted: return "\(w) assist × \(reps)"
        default: return "\(w) × \(reps)"
        }
    }

    /// The dock's words for a set: "185 lb × 8", "20 lb × 15", "12 reps".
    private func dockText(_ set: SetEntry) -> String {
        let lift = session.lift
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        let w = Units.text(set.weight)
        switch lift.equipment {
        case .bodyweight: return "\(reps) reps"
        case .weighted: return "+\(w) × \(reps)"
        case .assisted: return "\(w) assist × \(reps)"
        default: return "\(w) × \(reps)"
        }
    }

    private func spokenSet(_ set: SetEntry) -> String {
        let lift = session.lift
        let reps = lift.unilateral ? "\(set.reps) left, \(set.repsRight ?? set.reps) right" : "\(set.reps) reps"
        return lift.equipment.hasWeight ? "\(lift.weightText(set.weight)) for \(reps)" : reps
    }

    // MARK: Actions

    /// Every set ticked: finish straight away. Otherwise ask, with Discard.
    /// Right after a log the dock's Log button can turn into Finish under
    /// the finger, so the second tap of a double tap is dropped here too:
    /// it would end the workout and take the record's drop with it.
    private func finishTapped() {
        guard !session.logLocked else { return }
        if session.finishNeedsConfirm { confirmFinish = true } else { session.finish() }
    }

    /// A lift from the strip or the dock: it becomes current and its top
    /// comes up, even when it already was the current one.
    private func selectLift(_ i: Int) {
        hidePad()
        let same = i == session.liftIndex
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.select(i) }
        if same, let lift = session.lifts[safe: i] {
            scroll(to: LoggerID.section(lift.id), anchor: .top)
        }
    }

    /// Moves a lift to another place in the workout: from a drag along the
    /// strip, the ••• menu or VoiceOver. The page stays where it is even
    /// when the lift you're on changes position. False when there's nowhere
    /// to go (the first lift can't go up) or it isn't one of the workout's.
    @discardableResult
    private func moveLift(_ id: String, to target: Int) -> Bool {
        let ids = session.lifts.map(\.id)
        guard let from = ids.firstIndex(of: id), ids.indices.contains(target), from != target else { return false }
        let current = session.lift.id
        if WorkoutSession.moved(ids, from: from, to: target).firstIndex(of: current) != session.liftIndex {
            quietSwitch = true
        }
        withAnimation(still ? nil : Motion.glide) { session.moveLift(id, to: target) }
        return true
    }

    /// A row of another lift was used: that lift becomes the one the dock
    /// and pad act on, and the page stays where it is.
    private func adopt(_ i: Int) {
        guard i != session.liftIndex else { return }
        quietSwitch = true
        session.makeCurrent(i)
    }

    private func scroll(to id: String, anchor: UnitPoint?, animated: Bool = true) {
        scrollRequest = ScrollRequest(id: id, anchor: anchor, animated: animated, n: (scrollRequest?.n ?? 0) + 1)
    }

    /// The same tick as the row's check, but only ever on a set not yet done.
    /// Right after a log the button already reads the next set, so a second
    /// tap of a double tap is dropped until the first has landed.
    private func logFromDock(_ n: Int) {
        guard !session.logLocked, session.currentSets[safe: n]?.done == false else { return }
        Motion.perform(Motion.settle, reduceMotion: reduceMotion) { _ = session.log(n) }
    }

    /// Swipe to remove: the pad goes first, since the rows below move up.
    /// The Undo toast follows.
    private func removeSet(_ n: Int, of id: String) {
        hidePad()
        withAnimation(still ? nil : Motion.settle) { _ = session.removeSet(n, from: id) }
    }

    /// Set n dragged onto the set above (or its menu): a drop set of it.
    private func makeDrop(_ n: Int, of id: String) {
        hidePad()
        withAnimation(still ? nil : Motion.settle) { _ = session.makeDrop(n, of: id) }
    }

    private func removeDrop(_ drop: UUID, of id: String) {
        hidePad()
        withAnimation(still ? nil : Motion.settle) { session.removeDrop(drop, lift: id) }
    }

    /// Skip for today, from the lift's ••• menu. The Undo toast follows.
    private func skipLift(_ id: String) {
        hidePad()
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.skipLift(id) }
    }

    private func showPad() {
        guard !padShown else { return }
        withAnimation(padAnimation) { padShown = true }
    }

    private func hidePad() {
        guard padShown else { return }
        session.buffer = ""
        session.endWarmupEdit()
        session.endDropEdit()
        withAnimation(padAnimation) {
            padShown = false
            rackOpen = false
        }
    }

    /// The note sheet for a set or the workout.
    @ViewBuilder
    private func noteSheet(_ target: NoteTarget) -> some View {
        switch target {
        case .onSet(let id, let row):
            let lift = session.lifts.first { $0.id == id }
            let index = session.sets[id]?.firstIndex { $0.id == row }
            let drop = session.drops[id]?.first { $0.id == row }
            let set = index.flatMap { session.sets[id]?[safe: $0] } ?? drop?.asSet
            let title = index.map { "Note on set \($0 + 1)" } ?? (drop == nil ? "Set unavailable" : "Drop set note")
            let detail = lift.map { l in set.map { "\(l.name) · \(WorkoutSession.setLine($0, lift: l))" } ?? l.name }
            NoteSheet(title: title, detail: detail, initial: set?.note, stopID: id, draftOnly: set?.done != true) { text in
                session.setNote(text, lift: id, row: row)
            }
        case .workout:
            NoteSheet(title: "Workout note", detail: session.title, initial: session.workoutNote, stopID: session.stopCandidate) { text in
                session.setWorkoutNote(text)
            }
        }
    }

    private func padKey(_ key: String) {
        if let d = session.dropFocus {
            dropKey(key, d)
            return
        }
        // A warm-up: Next goes weight to reps, then ticks it. Previous has
        // nothing to copy.
        if let f = session.warmupFocus {
            switch key {
            case "hide": hidePad()
            case "last": Feel.error()
            case "next":
                guard session.focusedWarmup?.done == false else { hidePad(); return }
                if f.field == .weight {
                    Feel.entered()
                    session.focusWarmup(f.index, .reps, lift: f.lift)
                } else {
                    hidePad()
                    session.toggleWarmup(f.index, lift: f.lift)
                }
            default: session.key(key)
            }
            return
        }
        switch key {
        case "last": session.fillFromLast(session.activeSet)
        case "hide": hidePad()
        case "next":
            // Next never touches a set that's already in.
            guard session.currentSets[safe: session.activeSet]?.done == false else { hidePad(); return }
            switch session.field {
            case .weight:
                Feel.entered()
                session.focus(session.activeSet, .reps)
            case .reps where session.lift.unilateral:
                session.focus(session.activeSet, .repsRight)
            default:
                hidePad()
                session.log()
            }
        default: session.key(key)
        }
    }

    /// A drop set on the pad: Next goes weight to reps (then right reps on a
    /// one-side lift), then ticks it. Previous has nothing to copy.
    private func dropKey(_ key: String, _ d: WorkoutSession.DropFocus) {
        switch key {
        case "hide": hidePad()
        case "last": Feel.error()
        case "next":
            guard session.focusedDrop?.done == false else { hidePad(); return }
            let oneSide = session.lifts.first { $0.id == d.lift }?.unilateral == true
            switch d.field {
            case .weight:
                Feel.entered()
                session.focusDrop(d.id, .reps, lift: d.lift)
            case .reps where oneSide:
                session.focusDrop(d.id, .repsRight, lift: d.lift)
            default:
                hidePad()
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.toggleDrop(d.id, lift: d.lift) }
            }
        default: session.key(key)
        }
    }
}

/// Scroll ids on the logger's page.
private enum LoggerID {
    static func section(_ lift: String) -> String { "lift-\(lift)" }
    static func row(_ lift: String, _ n: Int) -> String { "row-\(lift)-\(n)" }
    static func warmup(_ lift: String, _ n: Int) -> String { "warmrow-\(lift)-\(n)" }
    static func drop(_ lift: String, _ id: UUID) -> String { "droprow-\(lift)-\(id.uuidString)" }
}

/// UI tests find the current lift's controls by their plain names
/// ("check-0", "liftTitle"); the other lifts' carry their id after it, so
/// no name is on the page twice.
private func tagged(_ base: String, _ lift: Lift, _ current: Bool) -> String {
    current ? base : "\(base)-\(lift.id)"
}

/// The lift you're on, as a board: a header (the drawing, tap for how to;
/// where you are, SET 2 OF 4; the name big, up to two lines, tap for
/// history; one line of kit and best; the ••• menu), then the set table
/// with its warm-ups folded above set 1 and each set's drop sets under it,
/// and Add set and Warm-up in its footer. Its next set is marked. A
/// superset partner is open the same way, its name a size down.
private struct LiftSection: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    let lift: Lift
    /// The pad is up over the current set.
    let editing: Bool
    @Binding var warmupsOpen: Bool
    @Binding var swiped: UUID?
    /// Before a row acts: this lift becomes the one the dock logs.
    let adopt: () -> Void
    let showPad: () -> Void
    let openDetail: (LiftDetailSheet.Pane) -> Void
    /// Where the lift's sheet zooms from.
    let detailZoom: Namespace.ID
    let openTargets: () -> Void
    let remove: (Int) -> Void
    /// Moves this lift one place: −1 up, +1 down.
    let move: (Int) -> Void
    /// Set n becomes a drop set of the set above it.
    let makeDrop: (Int) -> Void
    let removeDrop: (UUID) -> Void
    /// The ••• menu's Swap lift and Skip for today.
    let swap: () -> Void
    let skip: () -> Void
    /// A set's note (its hold menu, or its note line), and the workout's.
    let editNote: (Int) -> Void
    let editDropNote: (UUID) -> Void
    let editWorkoutNote: () -> Void
    /// The set row a dragged set is over, to show it will land there.
    @State private var dropOver: UUID?
    @State private var showShorter = false
    @State private var noTrialAvailable = false

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var current: Bool { index == session.liftIndex }
    private var list: [SetEntry] { session.sets[lift.id] ?? [] }

    /// The zoom source for a lift's sheet: its name for History, its
    /// drawing for How to.
    static func zoomID(_ lift: Lift, _ pane: LiftDetailSheet.Pane) -> String {
        "\(lift.id).\(pane.rawValue)"
    }

    /// The set the dock logs on this lift: the one you're on, else the first
    /// not ticked.
    private var nextSet: Int? {
        if let set = list[safe: session.activeSet], !set.done { return session.activeSet }
        return list.firstIndex { !$0.done }
    }

    private var finished: Bool { !list.isEmpty && !list.contains { !$0.done } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if current, let p = session.partner(of: lift.id) {
                SupersetSwitch(partner: p.other, isFirst: p.isFirst)
                    .padding(.horizontal, 14)
                    .padding(.top, Space.g1)
            }
            table
                .padding(.horizontal, 10)
                .padding(.top, 10)
            footer
            if let target = session.missingTarget(for: lift) {
                Button("Replace planned set \(target.number)") {
                    session.replacePlannedSet(target.id, for: lift)
                }
                .accessibilityHint("Adds the original target as an unlogged set. Extra sets stay separate.")
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            }
        }
        .disabled(!session.canLog(lift.id))
        .alert("No matching rest trial", isPresented: $noTrialAvailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("There isn’t enough comparable work for a trial with this setup. Your current timer stays the same.")
        }
        .sheet(isPresented: $showShorter) {
            ShorterTodaySheet().bruutSheet([.medium, .large])
        }
        // AD1's card, holding the lift (and a superset partner open beside it).
        .background(TrainCardBackground())
        .accessibilityElement(children: .contain)
    }

    // MARK: Header

    /// The card's head (train-pages.html): "LIFT 1 OF 5 · SET 2 OF 3",
    /// the best in caps and ••• on the right (Targets, How to, warm-ups,
    /// Swap, Skip, Move); then the name in the wide face, wrapping to a
    /// second line rather than shrinking (tap for history), and one line:
    /// why the weight is what it is before the first set, the kit after.
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: Space.g2) {
                liftState
                Spacer(minLength: Space.g2)
                if lift.best != 0 || lift.bestReps != 0 {
                    TrainCaps(text: lift.bestText, color: TrainLook.second)
                        .accessibilityIdentifier(tagged("liftBest", lift, current))
                }
                liftMenu
            }
            .frame(minHeight: 32)
            Button { openDetail(.history) } label: {
                Text(HomeLiftName.shown(lift.name))
                    .wide(current ? .screen : .lift)
                    .foregroundStyle(Color.white)
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .pressFeel()
            .matchedTransitionSource(id: Self.zoomID(lift, .history), in: detailZoom)
            .hitSlop44()
            .accessibilityLabel("\(lift.name): history, records and how to")
            .accessibilityIdentifier(tagged("liftTitle", lift, current))
            if current, RestPolicy.hints, session.canLog(lift.id), !session.skipped.contains(lift.id),
               !session.draftSaveFailed, !session.finishPending, let request = session.prescriptions[lift.id],
               let agreement = CoachFacts.totalAgreement(request) {
                Text(agreement)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(tagged("totalAgreement", lift, current))
            }
            // Explain the starting point before the first set. Nothing
            // needs an answer to continue logging.
            if !session.started(lift.id), let note = session.targetNotes[lift.id] {
                TileType.text(Self.sentence(note), size: TrainLook.sentenceSize, plain: TrainLook.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(tagged("targetReason", lift, current))
                if session.picks[lift.id] == .practice || session.picks[lift.id] == .repeatLast,
                   session.canSetTargets(lift) {
                    Button(action: openTargets) {
                        Label("Review targets", systemImage: "scope")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                    }
                    .hitSlop44()
                    .accessibilityIdentifier(tagged("practiceTargets", lift, current))
                }
            } else {
                subline
            }
            if current, TrainingMode.adultConfirmed {
                if session.prescriptions[lift.id]?.shortenedBy != nil {
                    Text("One fewer set today. Your original targets are saved.")
                        .font(.footnote).fixedSize(horizontal: false, vertical: true)
                    if session.canUndoShorter {
                        Button("Undo shorter day") { session.undoShorterToday() }
                            .frame(minHeight: 44)
                    }
                }
                RepStyleButton(lift: lift)
                if !session.started(lift.id), let help = session.plateauSuggestion(for: lift) {
                    PlateauActionView(session: session, lift: lift, help: help)
                } else if let trial = session.prescriptions[lift.id]?.plateau,
                          trial.choice == .accepted, trial.outcome == nil, session.trialIsCurrent(lift.id) {
                    ActiveTrialView(session: session, lift: lift, trial: trial)
                }
            }
            // Most recent working-set note on this lift, until today's first set.
            if !session.started(lift.id), let last = session.lastNote(for: lift) {
                NoteLine(text: "Previous set note: \(last)", lines: 2)
                    .accessibilityIdentifier(tagged("lastNote", lift, current))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .accessibilityAction(named: "Move up") { if index > 0 { move(-1) } }
        .accessibilityAction(named: "Move down") { if index < session.lifts.count - 1 { move(1) } }
    }

    /// "Up 5 lb. Last time was 180 × 8.": the first sentence white.
    static func sentence(_ note: String) -> TileWords {
        guard let cut = note.range(of: ". ") else { return TileWords([.bold(note)]) }
        return TileWords([.bold(String(note[..<cut.upperBound]).trimmingCharacters(in: .whitespaces)),
                          .plain(" " + String(note[cut.upperBound...]))])
    }

    /// The lift's state over its name: where the slot is on the lift you're
    /// on (its place in the workout and the set), the word Done in green
    /// once every set is in, else its sets × reps to come.
    @ViewBuilder
    private var liftState: some View {
        if !session.canLog(lift.id) {
            TrainCaps(text: "Stopped")
        } else if finished {
            HStack(spacing: 5) {
                GreenTick(size: 13)
                TrainCaps(text: "Done", color: Color.white)
            }
        } else if session.skipped.contains(lift.id) {
            TrainCaps(text: "Skipped")
        } else if current, let n = nextSet {
            TrainCaps(text: "Lift \(index + 1) of \(session.lifts.count) · Set \(n + 1) of \(list.count)")
        } else {
            TrainCaps(text: LoggerLayout.scheme(list, reps: lift.reps))
        }
    }

    /// The lift drawn on a 40 pt tile: the current one plays its rep, the
    /// others hold the middle pose. Lifts without a drawing show their kit.
    private var artTile: some View {
        Button { openDetail(.how) } label: {
            Group {
                if current, let slug = ExerciseArt.slug(for: lift.name) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 40 * 0.28, style: .continuous).fill(Sprint.s2)
                        ExerciseArtLoop(slug: slug, tint: Color.white.opacity(0.92), posesSideBySide: false)
                            .padding(3)
                    }
                    .frame(width: 40, height: 40)
                } else {
                    LiftThumb(name: lift.name, glyph: lift.glyph, size: 40)
                }
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .matchedTransitionSource(id: Self.zoomID(lift, .how), in: detailZoom)
        .hitSlop44()
        .accessibilityLabel("How to do \(lift.name)")
        .accessibilityIdentifier(tagged("liftArt", lift, current))
    }

    /// The kit, then the best, on one line: "Barbell · Best 245".
    private var subline: some View {
        let kit = lift.unilateral ? "\(lift.kitLabel) · left and right" : lift.isPair ? "Dumbbells · per hand" : lift.kitLabel
        // The best sits in the caps over the name.
        return HStack(spacing: 4) {
            Text(kit)
        }
        .font(.system(.footnote, weight: .medium))
        .foregroundStyle(TrainLook.quietInk)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(tagged("liftKit", lift, current))
    }

    /// The lift's options. Targets sets where its open sets start.
    private var liftMenu: some View {
        Menu {
            if TrainingMode.adultConfirmed {
                if session.canUndoShorter {
                    Button("Undo shorter day") { session.undoShorterToday() }
                } else if !session.shorterToday, !session.isProgramSession, !session.hasLoggedWork, !session.hasStoppedWork {
                    Button("Shorter today") { showShorter = true }
                }
                if session.canLog(lift.id), list.contains(where: { $0.done }),
                   let request = session.prescriptions[lift.id], !request.temporary {
                    Menu("Technique this visit") {
                        Button("Better control") { session.reportTechnique(.betterControl, for: lift.id) }
                        Button("Consistent range of motion") { session.reportTechnique(.consistentRange, for: lift.id) }
                        Button("Changed technique · skip comparison") { session.reportTechnique(.changedTechnique, for: lift.id) }
                        if let technique = request.technique {
                            Button("Clear · \(technique.observation)") { session.reportTechnique(nil, for: lift.id) }
                        }
                    }
                }
                if RestPolicy.hints, session.canLog(lift.id), !session.started(lift.id),
                   session.partner(of: lift.id) == nil, session.liveState.todayRest?[lift.id] == nil,
                   let request = session.prescriptions[lift.id], !request.program, !request.temporary,
                   request.plateau == nil, request.repStyle?.maintaining != true {
                    Button("Review rest trial") {
                        noTrialAvailable = !session.reopenPlateau(for: lift.id)
                    }
                    .accessibilityIdentifier("reviewRestTrial")
                }
                Toggle("Live hints for repeated rep drops", isOn: Binding(
                    get: { session.declineAdviceEnabled },
                    set: { session.declineAdviceEnabled = $0 }
                ))
                .accessibilityHint("Optional across workouts. Your targets stay the same.")
            }
            Button("Stop this exercise") { session.stopExercise(lift.id) }
            Button("Stop for pain or discomfort") { session.stopExercise(lift.id, pain: true) }
            Button {
                openTargets()
            } label: {
                Label("Targets", systemImage: "scope")
            }
            .disabled(!session.canSetTargets(lift))
            .accessibilityIdentifier(tagged("liftTargets", lift, current))
            Button {
                openDetail(.how)
            } label: {
                Label("How to", systemImage: "figure.strengthtraining.traditional")
            }
            .accessibilityIdentifier(tagged("liftArt", lift, current))
            // Warm-ups for this workout: added, taken off again, or (with
            // the suggestion on in Settings) hidden.
            let warm = session.warmupRows(for: lift)
            if session.warmupSets[lift.id] != nil {
                Button(role: .destructive) {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.removeWarmups(from: lift.id) }
                } label: {
                    Label("Remove warm-up sets", systemImage: "minus.circle")
                }
                .accessibilityIdentifier(tagged("removeWarmups", lift, current))
            } else if warm.suggested && !warm.rows.isEmpty {
                Button {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.removeWarmups(from: lift.id) }
                } label: {
                    Label("Hide warm-ups", systemImage: "eye.slash")
                }
                .accessibilityIdentifier(tagged("hideWarmupsMenu", lift, current))
            } else {
                Button {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.addWarmups(to: lift.id) }
                } label: {
                    Label("Add warm-up sets", systemImage: "flame")
                }
                .accessibilityIdentifier(tagged("addWarmups", lift, current))
            }
            // Another lift in its place, while nothing on it is logged.
            Button { swap() } label: {
                Label("Swap lift", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(!session.canSwap(lift.id))
            .accessibilityIdentifier(tagged("liftSwap", lift, current))
            if session.hasOpenSets(lift.id) {
                Button { skip() } label: {
                    Label("Skip for today", systemImage: "forward")
                }
                .accessibilityIdentifier(tagged("liftSkip", lift, current))
            }
            // The whole workout's note, from any lift's menu.
            Button { editWorkoutNote() } label: {
                Label(session.workoutNote == nil ? "Workout note" : "Edit workout note", systemImage: "square.and.pencil")
            }
            .accessibilityIdentifier(tagged("workoutNote", lift, current))
            // The same as dragging its thumbnail along the strip.
            if index > 0 {
                Button { move(-1) } label: { Label("Move up", systemImage: "arrow.up") }
                    .accessibilityIdentifier(tagged("liftMoveUp", lift, current))
            }
            if index < session.lifts.count - 1 {
                Button { move(1) } label: { Label("Move down", systemImage: "arrow.down") }
                    .accessibilityIdentifier(tagged("liftMoveDown", lift, current))
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .foregroundStyle(TrainLook.second)
                .frame(width: 32, height: 32)
                .background(Sprint.s2, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("\(lift.name) options")
        .accessibilityIdentifier(tagged("liftMenu", lift, current))
    }

    // MARK: Sets

    /// SET · PREVIOUS · LB · REPS · ✓, the warm-up row when there are
    /// warm-ups and no working set is in yet, then one row per set (swipe
    /// left to remove; long-press and drag onto the set above to make it a
    /// drop set), each set's drop sets right under it.
    private var table: some View {
        let sets = list
        let warm = session.warmupRows(for: lift)
        // The pad on a warm-up or a drop set outlines that, not the set the dock logs.
        let editingSets = editing && session.warmupFocus == nil && session.dropFocus == nil
        return VStack(spacing: 6) {
            SetHeader(lift: lift)
            if !warm.rows.isEmpty {
                WarmupSection(lift: lift, current: current, rows: warm.rows, suggested: warm.suggested,
                              open: $warmupsOpen, swiped: $swiped, editing: editing, adopt: adopt, onEdit: showPad)
                    .transition(.opacity)
            }
            ForEach(Array(sets.enumerated()), id: \.element.id) { i, set in
                setBlock(i, set, sets: sets, editing: editingSets && current)
            }
        }
        // Taps between the rows' controls keep the pad up.
        .contentShape(.rect)
        .onTapGesture {}
        .animation(still ? nil : Motion.settle, value: session.activeSet)
        .animation(still ? nil : Motion.settle, value: sets.count)
        .animation(still ? nil : Motion.settle, value: session.drops[lift.id]?.count ?? 0)
    }

    private var rowTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.move(edge: .leading).combined(with: AnyTransition.opacity)
    }

    /// One working set, then its drop sets.
    @ViewBuilder
    private func setBlock(_ i: Int, _ set: SetEntry, sets: [SetEntry], editing rowEditing: Bool) -> some View {
        SwipeToRemove(id: set.id, enabled: WorkoutSession.canRemove(from: sets), open: $swiped,
                      label: "Remove set \(i + 1)", onRemove: { remove(i) }) {
            SetRow(lift: lift, current: current, index: i, set: set, editing: rowEditing,
                   canDrop: DropSets.canMake(i, in: sets), landing: dropOver == set.id,
                   adopt: adopt, onEdit: showPad, makeDrop: { makeDrop(i) }, editNote: { editNote(i) })
        }
        .id(LoggerID.row(lift.id, i))
        .transition(rowTransition)
        // A set dragged here from the row below becomes a drop set of this one.
        .dropDestination(for: String.self) { items, _ in
            dropOver = nil
            return dropped(items.first, onto: i, in: sets)
        } isTargeted: { over in
            if over, DropSets.canMake(i + 1, in: sets) {
                dropOver = set.id
            } else if dropOver == set.id {
                dropOver = nil
            }
        }
        ForEach(Array(session.dropRows(of: set.id, lift: lift.id).enumerated()), id: \.element.id) { k, drop in
            SwipeToRemove(id: drop.id, enabled: true, open: $swiped, label: "Remove drop set \(DropSets.label(k))",
                          onRemove: { removeDrop(drop.id) }) {
                DropRow(lift: lift, current: current, parent: set, parentIndex: i, k: k, drop: drop,
                        editing: editing, adopt: adopt, onEdit: showPad)
            }
            .id(LoggerID.drop(lift.id, drop.id))
            .transition(rowTransition)
            if let note = drop.note {
                NoteLine(text: note, lines: 2) { editDropNote(drop.id) }
                    .padding(.horizontal, SetGrid.inset + Space.g3)
            }
        }
    }

    /// A set row was let go of over set i: it becomes a drop set of set i
    /// when it's the set right under it.
    private func dropped(_ payload: String?, onto i: Int, in sets: [SetEntry]) -> Bool {
        guard let payload, let id = SetRow.draggedSet(payload),
              let from = sets.firstIndex(where: { $0.id == id }), from == i + 1 else {
            return false
        }
        makeDrop(from)
        return true
    }

    /// The card's footer (train-pages.html): "+ Add set" (from the last
    /// set's numbers), "+ Warm-up" (a W row to fill in), and Swap at the
    /// right while nothing on the lift is logged. Grey pills, 34 tall.
    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(still ? nil : Motion.settle) { session.addSet(to: lift.id) }
            } label: {
                Label("Add set", systemImage: "plus")
                    .modifier(QuietKey())
            }
            .pressFeel()
            .accessibilityLabel("Add a set to \(lift.name)")
            .accessibilityIdentifier(tagged("addSet", lift, current))
            Button {
                withAnimation(still ? nil : Motion.settle) { session.addWarmup(to: lift.id) }
            } label: {
                Label("Warm-up", systemImage: "plus")
                    .modifier(QuietKey())
            }
            .pressFeel()
            .accessibilityLabel("Add a warm-up set to \(lift.name)")
            .accessibilityIdentifier(tagged("addWarmup", lift, current))
            Spacer(minLength: 0)
            if session.canSwap(lift.id) {
                Button { swap() } label: {
                    Text("Swap").modifier(QuietKey())
                }
                .pressFeel()
                .accessibilityLabel("Swap \(lift.name) for another lift")
                .accessibilityIdentifier(tagged("footerSwap", lift, current))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }
}

/// A grey pill on the card's footer: Inter Semibold 13.5, 34 tall,
/// #1D1D20 with a white 8% ring, tappable across 44.
private struct QuietKey: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(TrainLook.pill)
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(Sprint.s2, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
            .frame(minHeight: 44)
            .contentShape(MinHitShape())
    }
}

/// The set table's columns (train-pages.html, `COLS`): 40 / flex / 78 /
/// 58 / 44, 7 apart; one-side lifts split the weight and reps narrower.
/// Boxes, badge and check are 44 tall; a row is 56, so rows sit 62 apart.
private enum SetGrid {
    static let badge: CGFloat = 40
    static let check: CGFloat = 44
    /// The weight box.
    static let box: CGFloat = 78
    /// The reps box.
    static let reps: CGFloat = 58
    static let sideWeight: CGFloat = 60
    static let side: CGFloat = 48
    static let height: CGFloat = 44
    static let rowHeight: CGFloat = 56
    static let inset: CGFloat = 6

    static func gap(_ oneSide: Bool) -> CGFloat { oneSide ? 6 : 7 }
}

/// SET · PREVIOUS · LB · REPS · ✓ in small grey caps, with the unit said
/// once here instead of on every row: LB EACH for a pair, LB ASSIST, +LB,
/// and no weight column for plain bodyweight. At accessibility text sizes
/// the rows label their own boxes, so the header goes.
private struct SetHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift

    var body: some View {
        let one = lift.unilateral
        if !typeSize.isAccessibilitySize {
            HStack(spacing: SetGrid.gap(one)) {
                Text("SET").frame(width: SetGrid.badge)
                // Centred between SET and the weight box, like the rows' numbers.
                Text("PREVIOUS").frame(maxWidth: .infinity, alignment: .center)
                if lift.equipment.hasWeight {
                    Text(lift.weightHeader).frame(width: one ? SetGrid.sideWeight : SetGrid.box)
                }
                if one {
                    Text("L").frame(width: SetGrid.side)
                    Text("R").frame(width: SetGrid.side)
                } else {
                    Text("REPS").frame(width: SetGrid.reps)
                }
                Image(systemName: "checkmark").frame(width: SetGrid.check)
            }
            .font(TrainLook.columnCaps)
            .tracking(0.8)
            .foregroundStyle(Ahead.columnInk)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, SetGrid.inset)
            .frame(minHeight: 22)
            .accessibilityHidden(true)
        }
    }
}

/// One working set: the set number, last time's numbers (tap to copy them
/// in), weight and reps in outlined boxes, and the check. The set the dock
/// logs (the current lift's next set) is marked: its number in a white
/// square, a white-7% row and a white-55% outline. A logged set sweeps a
/// green 10% wash in from the left, its boxes lose their outline and its
/// numbers drop to white 62%, and the check tile goes solid green; a record
/// is a gold 14% wash, gold numbers and a gold tile with the plate. At
/// accessibility text sizes it takes two lines.
/// Any of it used on a lift that isn't current makes that lift current
/// first, so the pad and the dock follow the row you touched.
/// Press and hold the set number (or last time's numbers) and drag onto
/// the set above to make it a drop set of that one; the same is in the
/// hold menu and, for VoiceOver, an action on the set number.
private struct SetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    let lift: Lift
    /// This lift is the one the dock and pad act on.
    let current: Bool
    let index: Int
    let set: SetEntry
    /// The number pad is up, so the box it's filling in is outlined.
    let editing: Bool
    /// This set can become a drop set of the set above it.
    let canDrop: Bool
    /// The set below is being dragged over this one: it lands here.
    let landing: Bool
    /// Makes this row's lift current before the row acts.
    let adopt: () -> Void
    /// A box was tapped: bring the pad up.
    let onEdit: () -> Void
    /// Makes this set a drop set of the set above it.
    let makeDrop: () -> Void
    /// Opens the set's note.
    let editNote: () -> Void
    /// Press and hold the weight to see it as a percent of your max.
    @State private var percentShown = false

    /// What a dragged set carries: its id, marked so nothing else dropped
    /// on a row (a lift from the strip) is taken for a set.
    static func payload(_ id: UUID) -> String { "bruut-set:\(id.uuidString)" }

    static func draggedSet(_ payload: String) -> UUID? {
        let mark = "bruut-set:"
        guard payload.hasPrefix(mark) else { return nil }
        return UUID(uuidString: String(payload.dropFirst(mark.count)))
    }

    private var active: Bool { current && session.activeSet == index && !set.done }
    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var oneSide: Bool { lift.unilateral }

    var body: some View {
        VStack(spacing: 0) {
            row
            if let comparison = session.entryComparison(set, for: lift) {
                Text(comparison)
                    .font(.footnote)
                    .foregroundStyle(TrainLook.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SetGrid.inset)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier(tagged("planVsEntry-\(index)", lift, current))
            }
            // The set's note, under its numbers: tap to change it.
            if let note = set.note {
                NoteLine(text: note, lines: 1) { editNote() }
                    .padding(.leading, SetGrid.badge + SetGrid.inset + SetGrid.gap(oneSide))
                    .padding(.trailing, SetGrid.check + SetGrid.inset)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier(tagged("setNote-\(index)", lift, current))
            }
        }
    }

    private var row: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    HStack(spacing: SetGrid.gap(oneSide)) {
                        lead(prefix: "Previous ")
                        check
                    }
                    HStack(spacing: SetGrid.gap(oneSide)) {
                        if lift.equipment.hasWeight { weightCell(wide: true) }
                        repsCells(wide: true)
                    }
                }
                .padding(.vertical, 6)
            } else {
                HStack(spacing: SetGrid.gap(oneSide)) {
                    lead(prefix: "")
                    if lift.equipment.hasWeight { weightCell(wide: false) }
                    repsCells(wide: false)
                    check
                }
            }
        }
        .padding(.horizontal, SetGrid.inset)
        .frame(minHeight: SetGrid.rowHeight)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(active ? 0.05 : 0))
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(active ? 0.13 : 0), lineWidth: 1)
                // The sweep from the leading edge: a quick snap.
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill((set.isRecord && !session.recoveryConflict) ? Sprint.gold.opacity(0.13) : Sprint.done.opacity(0.07))
                    .mask(alignment: .leading) {
                        Rectangle().scaleEffect(x: set.done ? 1 : 0, anchor: .leading)
                    }
                    .animation(still ? nil : Motion.snap, value: set.done)
            }
        }
        // The set below is over this one: a dashed outline where it lands.
        .overlay {
            if landing {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Color.white, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(still ? nil : Motion.brisk, value: landing)
    }

    /// The set number and last time's numbers: what you hold to drag the
    /// set onto the one above, or to write the set's note.
    private func lead(prefix: String) -> some View {
        HStack(spacing: SetGrid.gap(oneSide)) {
            badge
            previous(prefix: prefix)
        }
        .modifier(SetDrag(enabled: canDrop, payload: Self.payload(set.id),
                          title: "Make a drop set of set \(index)", action: makeDrop,
                          noteTitle: set.note == nil ? "Add note" : "Edit note", note: editNote))
    }

    /// The set number in a rounded square; white with dark ink on the set
    /// the dock logs next.
    private var badge: some View {
        Text("\(index + 1)")
            .wide(.row)
            .foregroundStyle(active ? Sprint.bg : set.done ? Color.white.opacity(0.5) : TrainLook.quietInk)
            .frame(width: SetGrid.badge, height: SetGrid.height)
            .background(active ? Sprint.primary : Color.clear, in: .rect(cornerRadius: 12, style: .continuous))
            .accessibilityLabel(active ? "Set \(index + 1), next up" : "Set \(index + 1)")
            .accessibilityActions {
                if canDrop {
                    Button("Make a drop set of set \(index)") { makeDrop() }
                }
                Button(set.note == nil ? "Add a note to set \(index + 1)" : "Edit the note on set \(index + 1)") { editNote() }
            }
    }

    /// Last time's numbers in plain grey, centred between the set number
    /// and the weight. The whole cell copies them into the set; a lift never
    /// logged shows a dash, then Baseline once its first set is in. Stays
    /// on a record set.
    private func previous(prefix: String) -> some View {
        let align: Alignment = typeSize.isAccessibilitySize ? .leading : .center
        return Group {
            if !set.hasLast || (oneSide && set.prevRight == nil) {
                if set.done && index == (session.sets[lift.id] ?? []).firstIndex(where: \.done) {
                    Tag(text: "Baseline", tint: Sprint.muted)
                } else {
                    Text("–")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Sprint.faint)
                        .accessibilityLabel("No previous")
                }
            } else {
                Button {
                    adopt()
                    session.fillFromLast(index)
                } label: {
                    Text(prefix + previousText)
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(TrainLook.quietInk)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: SetGrid.height, alignment: align)
                        .contentShape(.rect)
                }
                .pressFeel()
                .accessibilityLabel("Previous, \(previousSpoken)")
                .accessibilityHint(set.done ? "" : "Copies it into set \(index + 1)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: SetGrid.height, alignment: align)
    }

    /// "70 × 10", "40 × 8/8", "12 reps". The unit lives in the header.
    private var previousText: String {
        let hasWeight = lift.equipment.hasWeight
        let w = hasWeight ? "\(Units.number(set.prevWeight)) × " : ""
        if oneSide { return "\(w)\(set.prevReps)/\(set.prevRight ?? set.prevReps)" }
        return hasWeight ? "\(w)\(set.prevReps)" : "\(set.prevReps) reps"
    }

    private var previousSpoken: String {
        let reps = oneSide ? "\(set.prevReps) left, \(set.prevRight ?? set.prevReps) right" : "\(set.prevReps) reps"
        return lift.equipment.hasWeight ? "\(lift.weightText(set.prevWeight)) for \(reps)" : reps
    }

    /// The weight box. Press and hold for the weight as a percent of your max.
    private func weightCell(wide: Bool) -> some View {
        let topMax = lift.e1rm
        // Kilograms being typed show as typed, point and all ("102.").
        let typing = editing && active && session.field == .weight && !session.buffer.isEmpty && Units.current == .kg
        return cell(typing ? session.buffer : Units.number(set.weight), field: .weight,
                    width: oneSide ? SetGrid.sideWeight : SetGrid.box, wide: wide, label: lift.weightHeader)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                guard topMax > 0, set.weight > 0 else { return }
                Feel.selection()
                percentShown = true
            })
            .popover(isPresented: $percentShown, arrowEdge: .top) {
                PercentOfMax(weight: set.weight, max: topMax)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Sprint.s2)
            }
            .accessibilityAction(named: "Percent of max") {
                if topMax > 0 { percentShown = true }
            }
    }

    /// Reps, or left and right reps for a one-side lift.
    @ViewBuilder
    private func repsCells(wide: Bool) -> some View {
        if oneSide {
            cell("\(set.reps)", field: .reps, width: SetGrid.side, wide: wide, label: "L")
            cell("\(set.repsRight ?? set.reps)", field: .repsRight, width: SetGrid.side, wide: wide, label: "R")
        } else {
            cell("\(set.reps)", field: .reps, width: SetGrid.reps, wide: wide, label: "REPS")
        }
    }

    /// Tap to log the set, tap again to undo it. Logged, the box fills green
    /// and the check draws itself; a record trades the check for the mark.
    private var check: some View {
        Button {
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) {
                adopt()
                _ = session.log(index)
            }
        } label: {
            ZStack {
                if set.done && (set.isRecord && !session.recoveryConflict) {
                    HomeGoldPlate(size: 22)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    CheckGlyph()
                        .stroke(Ahead.columnInk, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .opacity(set.done ? 0 : 1)
                    CheckGlyph()
                        .trim(from: 0, to: set.done ? 1 : 0)
                        .stroke(Sprint.done, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .animation(still ? nil : Motion.fade.delay(0.04), value: set.done)
                }
            }
            .frame(width: 22, height: 22)
            .frame(width: SetGrid.check, height: SetGrid.height)
            .background(set.done ? ((set.isRecord && !session.recoveryConflict) ? Sprint.gold.opacity(0.22) : Sprint.done.opacity(0.18)) : HomeLook.planned,
                        in: .rect(cornerRadius: 12, style: .continuous))
            .scaleEffect(set.done ? 1 : 0.94)
            .animation(still ? nil : Motion.settle, value: set.done)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.done ? "Set \(index + 1) of \(lift.name) logged" : "Log set \(index + 1) of \(lift.name)")
        .accessibilityHint(set.done ? "Tap to undo" : "")
        .accessibilityIdentifier(tagged("check-\(index)", lift, current))
    }

    /// An outlined box with the number centred. The box the pad is filling
    /// in gets a 2 pt white outline; a logged set's boxes lose theirs. At
    /// accessibility sizes the box fills half the row and says what it is.
    private func cell(_ text: String, field: WorkoutSession.Field, width: CGFloat, wide: Bool, label: String) -> some View {
        let focused = editing && active && session.field == field
        let rest: Color = contrast == .increased ? Sprint.dim : Color.clear
        let outline: Color = focused ? Color.white : set.done ? Color.clear : rest
        let fill: Color = set.done ? Color.clear : HomeLook.planned
        let name = field == .weight ? "weight" : field == .repsRight ? "repsRight" : "reps"
        // A logged set keeps its numbers: untick it to change them.
        return Button {
            guard !set.done else { return }
            adopt()
            session.focus(index, field)
            onEdit()
        } label: {
            HStack(spacing: 6) {
                if wide, !label.isEmpty {
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Sprint.muted)
                }
                Text(text)
                    .wide(.name)
                    .foregroundStyle(set.done ? ((set.isRecord && !session.recoveryConflict) ? Sprint.gold : Color.white.opacity(0.62)) : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(minWidth: wide ? 0 : width, maxWidth: wide ? .infinity : width,
                   minHeight: wide ? 52 : SetGrid.height, maxHeight: wide ? nil : SetGrid.height)
            .background(fill, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(outline, lineWidth: focused ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(tagged("\(name)-\(index)", lift, current))
        .accessibilityLabel(field == .weight ? lift.weightText(set.weight) : field == .repsRight ? "\(text) reps right" : oneSide ? "\(text) reps left" : "\(text) reps")
        .accessibilityHint(set.done ? "Logged. Untick the set to change it." : "Opens the number pad")
    }
}

/// Warm-ups above set 1, in the same grid, each with what to load where
/// Previous goes, its own boxes and check. Tick them as you go; they never
/// count toward volume, records or set numbers and start no rest.
/// - Suggested (Suggest warm-up sets on in Settings): folded into one row,
///   a W badge, "Warm-up · 3 sets" and a chevron, until opened. The ✕
///   hides them for this lift.
/// - Added for this workout (the ••• menu, or Add warm-up set): open.
/// Tap a box to type into it, the same pad as a set; swipe a row left to
/// remove it.
private struct WarmupSection: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lift: Lift
    /// The lift the dock is on: its controls keep their plain test names.
    let current: Bool
    let rows: [WarmupEntry]
    /// The suggestion, folded until opened; else rows added for this workout.
    let suggested: Bool
    @Binding var open: Bool
    @Binding var swiped: UUID?
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void

    var body: some View {
        let done = rows.filter(\.done).count
        let gap = SetGrid.gap(lift.unilateral)
        VStack(spacing: Space.g1) {
            if suggested {
                HStack(spacing: gap) {
                    Button {
                        withAnimation(reduceMotion || Motion.uiTesting ? nil : Motion.glide) { open.toggle() }
                    } label: {
                        HStack(spacing: gap) {
                            Text("W")
                                .font(.display(18, .heavy))
                                .foregroundStyle(Color.white)
                                .frame(width: SetGrid.badge, height: SetGrid.height)
                                .background(BoardPalette.steel, in: .rect(cornerRadius: Radius.small, style: .continuous))
                            Text(summary(done: done))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Sprint.muted)
                                .rotationEffect(.degrees(open ? 180 : 0))
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: SetGrid.height)
                        .contentShape(.rect)
                    }
                    .pressFeel()
                    .accessibilityLabel("Warm-up, \(rows.count) \(rows.count == 1 ? "set" : "sets"), \(done) done")
                    .accessibilityValue(open ? "Open" : "Closed")
                    .accessibilityHint(open ? "Hides the warm-up sets" : "Shows the warm-up sets")
                    .accessibilityIdentifier(tagged("warmupToggle", lift, current))
                    Button {
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.removeWarmups(from: lift.id) }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Sprint.muted)
                            .frame(width: SetGrid.check, height: SetGrid.height)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide warm-ups")
                    .accessibilityIdentifier(tagged("hideWarmups", lift, current))
                }
                .padding(.horizontal, SetGrid.inset)
            }
            if open || !suggested {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, w in
                    SwipeToRemove(id: w.id, enabled: true, open: $swiped, label: "Remove warm-up \(i + 1)",
                                  onRemove: { withAnimation(Motion.settle) { session.removeWarmup(i, from: lift.id) } }) {
                        WarmupSetRow(lift: lift, current: current, index: i, warmup: w, editing: editing,
                                     adopt: adopt, onEdit: onEdit)
                    }
                    .id(LoggerID.warmup(lift.id, i))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(tagged("warmupRow", lift, current))
    }

    private func summary(done: Int) -> String {
        let base = "Warm-up · \(rows.count) \(rows.count == 1 ? "set" : "sets")"
        return done > 0 ? "\(base) · \(done) done" : base
    }
}

/// One warm-up in the set grid: a W badge, what to load, its weight and
/// reps in boxes (tap one to type into it) and a check of its own. A
/// one-side lift's warm-up has one reps number for both sides.
private struct WarmupSetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift
    let current: Bool
    let index: Int
    let warmup: WarmupEntry
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var done: Bool { warmup.done }

    var body: some View {
        let oneSide = lift.unilateral
        HStack(spacing: SetGrid.gap(oneSide)) {
            Text("W\(index + 1)")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color.white)
                .frame(width: SetGrid.badge, height: 36)
                .background(BoardPalette.steel, in: .rect(cornerRadius: Radius.small, style: .continuous))
            Text(hint(lift))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
                // Centred under PREVIOUS, like the working sets.
                .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            if typeSize.isAccessibilitySize {
                HStack(spacing: 4) {
                    if lift.equipment.hasWeight {
                        box(Units.number(warmup.weight), field: .weight, width: SetGrid.box)
                        Text("×").foregroundStyle(Sprint.muted)
                    }
                    box("\(warmup.reps)", field: .reps, width: SetGrid.side)
                }
            } else {
                if lift.equipment.hasWeight {
                    box(Units.number(warmup.weight), field: .weight, width: oneSide ? SetGrid.sideWeight : SetGrid.box)
                }
                box("\(warmup.reps)", field: .reps, width: oneSide ? SetGrid.side * 2 + SetGrid.gap(oneSide) : SetGrid.reps)
            }
            Button { session.toggleWarmup(index, lift: lift.id) } label: {
                ZStack {
                    CheckGlyph()
                        .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .opacity(done ? 0 : 1)
                    CheckGlyph()
                        .trim(from: 0, to: done ? 1 : 0)
                        .stroke(Sprint.done, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                        .animation(still ? nil : Motion.fade, value: done)
                }
                .frame(width: 18, height: 18)
                .frame(width: SetGrid.check, height: 36)
                .background(done ? Sprint.done.opacity(0.18) : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .frame(height: SetGrid.height)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Warm-up \(index + 1): \(spoken(lift))")
            .accessibilityAddTraits(done ? .isSelected : [])
            .accessibilityIdentifier(tagged("warmup-\(index)", lift, current))
        }
        .padding(.horizontal, SetGrid.inset)
        .frame(minHeight: SetGrid.height)
    }

    /// Where Previous goes: the plates a side, or what to pick up.
    private func hint(_ lift: Lift) -> String {
        switch lift.equipment {
        case .barbell:
            if warmup.plates.isEmpty {
                return warmup.weight <= Loading.barPounds ? "Bar only" : "\(Plates.line(Loading.perSide(warmup.weight).list)) a side"
            }
            return warmup.plates == "Bar" ? "Bar only" : "\(warmup.plates) a side"
        case .dumbbell:
            let w = Units.number(warmup.weight)
            return lift.hands == 2 ? "Pair of \(w)s" : "One \(w)"
        case .kettlebell:
            let w = Units.number(warmup.weight)
            return lift.hands == 2 ? "Two \(w)s" : "The \(w) bell"
        case .cable, .machine:
            return "Pin at \(Units.number(warmup.weight))"
        default:
            return ""
        }
    }

    private func spoken(_ lift: Lift) -> String {
        let load = lift.equipment.hasWeight ? "\(lift.weightText(warmup.weight)) for \(warmup.reps)" : "\(warmup.reps) reps"
        let place = hint(lift)
        return place.isEmpty ? load : "\(load), \(place)"
    }

    /// A quiet box you can type into: the pad's 2 pt outline while it's
    /// filling this one in. A ticked warm-up keeps its numbers.
    private func box(_ text: String, field: WorkoutSession.Field, width: CGFloat) -> some View {
        let focused = editing && session.warmupFocus == WorkoutSession.WarmupFocus(lift: lift.id, index: index, field: field)
        return Button {
            guard !done else { return }
            adopt()
            session.focusWarmup(index, field, lift: lift.id)
            onEdit()
        } label: {
            Text(text)
                .font(.numeral(18))
                .contentTransition(.numericText())
                .foregroundStyle(done ? Color.white.opacity(0.62) : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width, height: 36)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(focused ? Color.white : Sprint.stroke, lineWidth: focused ? 2 : 1)
                }
                .frame(height: SetGrid.height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(field == .weight ? "Warm-up \(index + 1) weight, \(lift.weightText(warmup.weight))" : "Warm-up \(index + 1), \(text) reps")
        .accessibilityHint(done ? "Ticked. Untick it to change it." : "Opens the number pad")
        .accessibilityIdentifier(tagged("warmup\(field == .weight ? "Weight" : "Reps")-\(index)", lift, current))
    }
}

/// Targets for a lift, from its ••• menu: where its open sets start
/// today. The start the app picked is ticked; pick another and the open
/// sets follow, each from its own last value. Logged sets keep theirs.
private struct TargetsSheet: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let lift: Lift

    var body: some View {
        let options = session.targetOptions(for: lift)
        let current = session.picks[lift.id]
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Targets").tM()
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .hitArea44()
                        .accessibilityHint("Close without changing your targets")
                        .accessibilityIdentifier("targetsDone")
                }
                Text("Choose targets for \(lift.name). Logged sets stay as they are.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                if options.isEmpty {
                    Text("Check the setup or edit open sets individually.").tSub()
                } else if let request = session.prescriptions[lift.id] {
                    let original = request.targets.map(\.numbers)
                    Text("Original targets · \(description(original))")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("originalTargets")
                    Text("A different target applies only today and won’t earn an increase.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let mark = session.rotationOption(for: lift) {
                    Button("Every other week? You earned \(Units.text(mark)) last time. Try it today?") {
                        guard session.rotationOption(for: lift) == mark else { return }
                        session.chooseTarget(.progress, for: lift.id)
                        dismiss()
                    }
                    .hitArea44()
                    Text("For today only. Or keep the current targets.").tSub()
                }
                ForEach(options) { option in
                    row(option, selected: option.choice == current)
                }
                if let note = session.targetNotes[lift.id] {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Sprint.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Space.gutter)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func description(_ rows: [Progression.Numbers]) -> String {
        let line = CompletionReport.numbersText(rows, lift: lift)
        return Set(rows).count == 1 && rows.count > 1 ? "\(rows.count) sets of \(line)" : line
    }

    private func row(_ option: Progression.Option, selected: Bool) -> some View {
        let numbers = description(option.plan.sets)
        let detail = option.choice == .practice && lift.unilateral ?
            "One fewer rep on each side of the repeated short sets, just for today" : option.choice.detail
        return Button {
            session.chooseTarget(option.choice, for: lift.id)
            dismiss()
        } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.choice.title).tTitle()
                    Text(numbers).font(.body.monospacedDigit())
                    Text(detail).tSub()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.g2)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .opacity(selected ? 1 : 0)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, Space.g4)
            .padding(.vertical, Space.g2)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(selected ? Color.white : Sprint.stroke, lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("\(option.choice.title). \(numbers). \(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option.choice.identifier)
    }
}

/// The optional effort note after a set (Settings > Log effort, off by
/// default): 6 to 10 in half steps, each with the reps it leaves. It's
/// saved with the set and nothing else: no weight changes because of it.
/// It never blocks logging and goes by itself after a few seconds.
private struct EffortRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    /// The set it's asking about.
    let set: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("How hard was set \(set + 1)?").font(.footnote.weight(.semibold))
                Spacer()
                Button("Skip") { Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.dismissRating() } }
                    .buttonStyle(.sprint(.quiet, .small))
                    .fixedSize()
                    .accessibilityIdentifier("skipEffort")
            }
            HStack(spacing: 4) {
                ForEach(SmartSets.rpeValues, id: \.self) { v in
                    Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.rate(v) } } label: {
                        Text(SmartSets.rpeText(v))
                            .font(.footnote.weight(.bold)).monospacedDigit()
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 8, style: .continuous))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("RPE \(SmartSets.rpeText(v)), \(SmartSets.repsLeft(v))")
                    .accessibilityIdentifier("rpe-\(SmartSets.rpeText(v))")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("effortRow")
    }
}

/// A1/A2 switch shown while the current lift is in a superset.
private struct SupersetSwitch: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(WorkoutSession.self) private var session
    let partner: String
    let isFirst: Bool

    var body: some View {
        let first = isFirst ? session.lift.id : partner
        let second = isFirst ? partner : session.lift.id
        HStack(spacing: Space.g2) {
            chip("A1", id: first)
            chip("A2", id: second)
            Spacer(minLength: 0)
            if let r = session.supersetRound {
                Text("Round \(r.now) of \(r.of)").tCap()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supersetSwitch")
    }

    /// The lift you're on is white, like any picked chip.
    private func chip(_ tag: String, id: String) -> some View {
        let on = session.lift.id == id
        let name = session.lifts.first { $0.id == id }?.name ?? id
        return Chip(title: "\(tag) · \(name)", selected: on, small: true) {
            if let i = session.lifts.firstIndex(where: { $0.id == id }) {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.select(i) }
            }
        }
        .accessibilityLabel("\(tag), \(name)")
    }
}

/// Rest lives here, as the dock's section above the action. Idle, one 46 pt
/// row: the clock, REST, the time and when it starts (or Start rest).
/// Running, the kit's `RestBand`: no fill, steel-ink REST, white digits to
/// the end, −15, +15 and Skip as quiet keys, a steel drain line. While the
/// pad is on a weight, what to load. When rest is over the band sinks back
/// into LOG SET, which reads GO · LOG SET 3 for a moment.
///
/// On a log the band rises out of the button (one button below) into
/// place, a touch narrow, and at the end sinks back into it: a plain
/// offset, scale and fade. Reduce Motion cross-fades.
struct RestStrip: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tapping the load strip: the load sheet.
    var onLoad: (() -> Void)? = nil
    /// What comes after rest: "next · set 3 · 230 × 6".
    var next: String? = nil

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The band rising out of the Log button (under 0.35 s, and
    /// interruptible like any spring).
    private static let grow = Motion.settle

    var body: some View {
        ZStack(alignment: .leading) {
            if let end = session.restEndsAt, end > .now {
                RestBand(end: end, total: session.restTotal, next: next,
                         source: session.liveState.timerSource?.rawValue,
                         adjust: { seconds in session.adjustRest(seconds) },
                         skip: { session.skipRest() }) {
                    if let target = session.undoable { undoButton(target.id) }
                }
                .transition(restTransition)
            } else if showsLoad && !session.buffer.isEmpty {
                load
            } else if session.restPending {
                idle
            } else if showsLoad {
                load
            } else {
                idle
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Motion.animation(Self.grow, reduceMotion: reduceMotion), value: session.restEndsAt)
        .animation(still ? nil : Motion.settle, value: session.undoable?.set)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restStrip")
    }

    private var showsLoad: Bool { session.editingField == .weight && session.lift.equipment.hasWeight }

    /// The band starts where the Log button is and rises out of it into
    /// place; at the end it sinks back down into it. Reduce Motion fades.
    private var restTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.offset(y: Self.meltDrop)
            .combined(with: AnyTransition.scale(scale: 0.94, anchor: .bottom))
            .combined(with: AnyTransition.opacity)
    }

    /// From the rest band's place down to the Log button's: the 50 pt
    /// button and its 6 pt inset above and below.
    private static let meltDrop: CGFloat = 62

    /// What to load for the weight, tap for the load sheet.
    private var load: some View {
        LoadStrip()
            .contentShape(.rect)
            .onTapGesture { onLoad?() }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the weight picker")
            .accessibilityAction { onLoad?() }
    }

    /// Undo the set just ticked: a white-10% capsule where REST sits, for a
    /// few seconds after a tick. Where the row is short of room (the
    /// smallest iPhone, with REST, the clock and the three keys) it is the
    /// arrow alone, and with no room at all it gives way rather than
    /// push the dock wider than the screen. The layout toast is separate.
    private func undoButton(_ targetID: UUID) -> some View {
        ViewThatFits(in: .horizontal) {
            undoKey(words: true, targetID: targetID)
            undoKey(words: false, targetID: targetID)
            Color.clear.frame(width: 0, height: 24)
        }
        .transition(.opacity)
    }

    private func undoKey(words: Bool, targetID: UUID) -> some View {
        Button { Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.undoLast(targetID: targetID) } } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white)
                .labelStyle(UndoLabelStyle(words: words))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, words ? 10 : 7)
                .frame(height: 24)
                .background(Color.white.opacity(0.10), in: .capsule)
                .contentShape(MinHitShape())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Undo last set")
        .accessibilityIdentifier("undoSet")
    }

    /// 46 tall: the clock and REST (or Undo), the rest time, and when it
    /// starts, or Start rest when it waits for a tap.
    private var idle: some View {
        HStack(alignment: .center, spacing: Space.g2) {
            if let target = session.undoable {
                undoButton(target.id)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "timer").font(.system(size: 11, weight: .bold))
                    Text("Rest")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.8)
                        .textCase(.uppercase)
                }
                .foregroundStyle(Sprint.muted)
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rest")
            }
            let choice = session.restChoice(session.lift.id)
            let seconds = session.restPending ? session.restTotal : choice.seconds
            Menu {
                Text("\(choice.source.rawValue) · \(choice.seconds)s")
                Section("Future timers on this lift today") {
                    ForEach([90, 120, 150, 180, 240, 300], id: \.self) { value in
                        Button(RestPolicy.duration(value)) {
                            session.chooseRestToday(value, for: session.lift.id)
                        }
                    }
                    Button("Use usual rest") { session.chooseRestToday(nil, for: session.lift.id) }
                }
            } label: {
                Text(TimeInterval(seconds).clock)
                    .font(.numeralStat).foregroundStyle(Color.white)
                    .lineLimit(1).fixedSize().frame(minHeight: 44)
            }
            .disabled(session.inSuperset || session.restPending)
            .accessibilityLabel("Rest \(seconds) seconds")
            .accessibilityIdentifier("restToday")
            Spacer(minLength: Space.g2)
            if session.restPending {
                Button("Start rest") { session.startPendingRest() }
                    .buttonStyle(.sprint(.quiet, .small))
                    .fixedSize()
                    .accessibilityIdentifier("startRest")
            } else {
                Text(choice.source.rawValue + (session.autoRest ? " · Auto" : " · Manual"))
                    .tCap()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 46)
        .overlay(alignment: .bottom) { BoardRule() }
    }
}

/// Undo's capsule: the arrow and the word, or the arrow alone.
private struct UndoLabelStyle: LabelStyle {
    let words: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            if words { configuration.title }
        }
    }
}

/// What to load or grab for the weight being entered, as a 58 pt dock row.
/// Barbells get the plate loader; dumbbells say which pair to grab; bells
/// say which bell; cables and machines say where the pin goes; bodyweight
/// says what's added. The change from last time is a muted line, the kit a
/// steel tag, and the row opens the load sheet.
private struct LoadStrip: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let lift = session.lift
        let w = session.activeWeight
        // A lift never logged has no last time to compare with.
        let last: Int? = session.hasLast(lift) ? session.last(lift).weight : nil
        switch lift.equipment {
        case .barbell:
            PlateStrip()
        case .dumbbell:
            let rack = Loading.dumbbellRack
            let pair = rack.pair(for: w)
            let n: (Int) -> String = { Units.number($0) }
            strip(icon: "dumbbell.fill", count: lift.isPair ? 2 : 1,
                  title: lift.isPair ? "Grab the \(n(pair))s" : "Grab one \(n(pair))",
                  note: rack.owns(w) ? change(w, last, unit: lift.isPair ? "a hand" : "") : "No \(n(w))s on your rack. Closest is \(n(pair))",
                  badge: lift.isPair ? "\(Units.trim(Units.value(pair) * 2)) \(Units.current.symbol) total" : "Rack to \(n(rack.heaviest))")
        case .kettlebell:
            let bell = Loading.kettlebell(for: w)
            let n: (Int) -> String = { Units.number($0) }
            let kilos = Units.current == .kg
            strip(icon: "figure.strengthtraining.functional", count: lift.isPair ? 2 : 1,
                  title: lift.isPair ? "Grab two \(n(bell))s" : "Grab the \(Units.text(bell)) bell",
                  note: bell != w ? "Bells jump in sizes. Closest is \(n(bell))"
                      : kilos ? "About \(Units.number(bell, .lb)) lb" : "About \(Int((Double(bell) / 2.2046).rounded())) kg",
                  badge: lift.isPair ? "\(Units.trim(Units.value(bell) * 2)) \(Units.current.symbol) total" : nil)
        case .cable, .machine:
            let pin = Loading.pin(for: w, lift.equipment)
            strip(icon: lift.equipment.icon, count: 1,
                  title: "Pin at \(Units.number(pin))",
                  note: pin != w ? "Stack moves in \(Loading.stepText(lift.equipment))s. Closest is \(Units.number(pin))" : change(w, last, unit: ""),
                  badge: "Steps of \(Loading.stepText(lift.equipment))")
        case .weighted:
            strip(icon: "figure.core.training", count: 1,
                  title: w == 0 ? "Body weight only" : "Add \(Units.number(w)) on the belt",
                  note: Loading.bodyweight.map { "Moving \(Units.text($0 + w)) with your body weight" } ?? "On top of your body weight",
                  badge: nil)
        case .assisted:
            strip(icon: "figure.core.training", count: 1,
                  title: "Set the assist to \(Units.number(w))",
                  note: last.map { w < $0 } == true ? "Less help than last time" : "Less assist is harder",
                  badge: Loading.bodyweight.map { "You lift \(Units.number(max(0, $0 - w)))" })
        case .bodyweight:
            EmptyView()
        }
    }

    private func change(_ w: Int, _ last: Int?, unit: String) -> String {
        guard let last else { return "First time on this lift" }
        let per = unit.isEmpty ? "" : " \(unit)"
        if w == last { return "Same as last time" }
        return w > last ? "Up \(Units.gap(w, last))\(per) from last time" : "Down \(Units.gap(last, w))\(per) from last time"
    }

    private func strip(icon: String, count: Int, title: String, note: String, badge: String?) -> some View {
        HStack(spacing: Space.g3) {
            HStack(spacing: 2) {
                ForEach(0..<count, id: \.self) { _ in
                    Image(systemName: icon).font(.system(size: 18, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 56, height: 40)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.numeralRow).lineLimit(1).minimumScaleFactor(0.7)
                Text(note).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted).lineLimit(1).minimumScaleFactor(0.7)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if let badge {
                StateTag(text: badge).fixedSize()
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .accessibilityHidden(true)
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("loadStrip")
    }
}

/// While entering a barbell weight: the bar drawn in 3D with the plates
/// that go on each side (they slide on and off as the weight changes), the
/// plates as numbers with A SIDE beside them, one short muted line on what
/// changes from last time, and the bar as a steel tag. The line shrinks a
/// little before it would cut off.
private struct PlateStrip: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let lift = session.lift
        let weight = session.activeWeight
        let now = Loading.perSide(weight)
        let before = Loading.perSide(session.last(lift).weight)
        // A lift never logged has no last time to load from.
        let hasLast = session.hasLast(lift)
        let made = Loading.bar + 2 * now.list.reduce(0, +)
        let longStack = now.list.count > PlateStack.maxPerSide
        let details = now.list.isEmpty ? "Just the bar" : SmartSets.plateText(now.list)
        let note: String = now.left > 0.01
            ? "Can't make \(Units.number(weight)) · shown \(Units.trim(made))"
            : longStack || now.list.count == PlateStack.maxPerSide ? "Check pairs and sleeve space"
            : hasLast && before.left == 0 ? Plates.change(from: before.list, to: now.list)
            : hasLast ? "Check your plates" : "First time on this lift"
        HStack(spacing: Space.g3) {
            if !longStack {
                BarbellLoadView(perSide: now.list, barWeight: Int(Loading.bar), animated: true)
                    .frame(width: 64, height: 46)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(details)
                        .font(.numeralRow)
                        .fixedSize(horizontal: false, vertical: true)
                    if !now.list.isEmpty {
                        Text("A side")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(Sprint.muted)
                            .fixedSize()
                    }
                }
                Text(note)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            StateTag(text: "Bar \(Plates.text(Loading.bar))")
                .fixedSize()
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .accessibilityHidden(true)
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Bar \(Plates.text(Loading.bar)) \(Units.current.spoken). Plates per side: \(details). \(note)")
        .accessibilityIdentifier("plateStrip")
    }
}

/// One side of a loaded bar, flat: sleeve, collar, then plates by size.
/// The logger draws the 3D bar; Your Numbers still uses this one.
struct BarSide: View {
    let plates: [Double]

    var body: some View {
        HStack(spacing: 1.5) {
            Rectangle().fill(Sprint.faint).frame(width: 10, height: 4)
            Rectangle().fill(Sprint.muted).frame(width: 3, height: 12)
            ForEach(Array(plates.enumerated()), id: \.offset) { _, p in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(p >= 25 ? Color.white : Sprint.muted)
                    .frame(width: p >= 25 ? 6 : 4, height: 10 + 28 * CGFloat(min(p, 45) / 45))
            }
            Rectangle().fill(Sprint.faint).frame(height: 4)
        }
        .accessibilityHidden(true)
    }
}

/// The logger's check on a 24 grid, drawn as one stroke so it can trim on:
/// M5 12.5 l4.5 4.5 L19 7.5.
nonisolated struct CheckGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * k, oy = rect.midY - 12 * k
        var p = Path()
        p.move(to: CGPoint(x: ox + 5 * k, y: oy + 12.5 * k))
        p.addLine(to: CGPoint(x: ox + 9.5 * k, y: oy + 17 * k))
        p.addLine(to: CGPoint(x: ox + 19 * k, y: oy + 7.5 * k))
        return p
    }
}

/// Beat last time without a record: one quiet 36 pt row in the dock, a
/// green up mark and the line in white. Gold stays for all-time bests.
/// While a box is being typed into (`live`), the same row says how the
/// number stands against last time, key by key: "5 lb over last time" with
/// the mark and the word green, "10 lb under last time" in white, "Same as
/// last time" and "First time on this lift" muted.
private struct UpOnLastTime: View {
    let text: String
    var detail: String? = nil
    var live: LastTimeLine.Line? = nil

    private var tone: LastTimeLine.Tone { live?.tone ?? .over }

    var body: some View {
        HStack(spacing: Space.g2) {
            if tone == .over || tone == .under {
                Image(systemName: tone == .over ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(tone == .over ? Sprint.done : Sprint.muted)
                    .accessibilityHidden(true)
            }
            line
                .font(.footnote.weight(.semibold)).monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            if let detail {
                Text(detail)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 36)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(live == nil ? "upOnLastTime" : "lastTimeLine")
    }

    /// The sentence, its state word green when it's over.
    private var line: Text {
        guard let live else { return Text(text).foregroundStyle(Color.white) }
        switch live.tone {
        case .over:
            let word = Text(live.word).foregroundStyle(Sprint.done)
            return Text("\(live.lead) \(word) \(live.tail)").foregroundStyle(Color.white)
        case .under:
            return Text(live.text).foregroundStyle(Color.white)
        case .same, .first:
            return Text(live.text).foregroundStyle(Sprint.muted)
        }
    }
}

// MARK: - Drop sets

/// A set row's hold: its menu (Make a drop set of the set above) and the
/// drag that does the same, only where the set can become one.
private struct SetDrag: ViewModifier {
    let enabled: Bool
    let payload: String
    let title: String
    let action: () -> Void
    /// "Add note" or "Edit note": every set's hold menu has it.
    let noteTitle: String
    let note: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .contextMenu {
                    Button(action: note) {
                        Label(noteTitle, systemImage: "pencil.line")
                    }
                    Button(action: action) {
                        Label(title, systemImage: "arrow.turn.down.right")
                    }
                }
                .draggable(payload)
        } else {
            content
                .contextMenu {
                    Button(action: note) {
                        Label(noteTitle, systemImage: "pencil.line")
                    }
                }
        }
    }
}

/// A drop set under its set: indented, shorter (40), "↳ D1" where the set
/// number goes, how much lighter it is where Previous goes, its own boxes
/// and check. Ticking it starts no rest and never makes a record. Swipe it
/// left to remove it.
private struct DropRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lift: Lift
    let current: Bool
    /// The working set it hangs off, and that set's place.
    let parent: SetEntry
    let parentIndex: Int
    /// Its place among that set's drops.
    let k: Int
    let drop: DropEntry
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var name: String { DropSets.label(k) }
    private var oneSide: Bool { lift.unilateral }
    private static let height: CGFloat = 36

    var body: some View {
        HStack(spacing: SetGrid.gap(oneSide)) {
            Text("↳ \(name)")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: SetGrid.badge, height: Self.height)
                .background(Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .accessibilityLabel("Drop set \(name) of set \(parentIndex + 1)")
            Text(note)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .center)
            if lift.equipment.hasWeight {
                box(Units.number(drop.weight), field: .weight, width: oneSide ? SetGrid.sideWeight : SetGrid.box)
            }
            if oneSide {
                box("\(drop.reps)", field: .reps, width: SetGrid.side)
                box("\(drop.repsRight ?? drop.reps)", field: .repsRight, width: SetGrid.side)
            } else {
                box("\(drop.reps)", field: .reps, width: SetGrid.reps)
            }
            check
        }
        .padding(.leading, SetGrid.inset + Space.g3)
        .padding(.trailing, SetGrid.inset)
        .frame(minHeight: 40)
    }

    /// "20 lb lighter", or Drop set when it isn't lighter.
    private var note: String {
        let less = parent.weight - drop.weight
        guard lift.equipment.hasWeight, lift.equipment != .assisted, drop.weight > 0, less > 0 else { return "Drop set" }
        return "\(Units.gap(parent.weight, drop.weight)) \(Units.current.symbol) lighter"
    }

    private var check: some View {
        Button {
            adopt()
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.toggleDrop(drop.id, lift: lift.id) }
        } label: {
            ZStack {
                CheckGlyph()
                    .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .opacity(drop.done ? 0 : 1)
                CheckGlyph()
                    .trim(from: 0, to: drop.done ? 1 : 0)
                    .stroke(Sprint.done, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                    .animation(still ? nil : Motion.fade, value: drop.done)
            }
            .frame(width: 18, height: 18)
            .frame(width: SetGrid.check, height: Self.height)
            .background(drop.done ? Sprint.done.opacity(0.18) : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .frame(height: 40)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(drop.done ? "Drop set \(name) logged" : "Log drop set \(name)")
        .accessibilityHint(drop.done ? "Tap to undo" : "")
        .accessibilityIdentifier(tagged("dropCheck-\(parentIndex)-\(k)", lift, current))
    }

    /// A box you can type into, like a set's but shorter: the pad's 2 pt
    /// outline while it's filling this one in. A ticked drop keeps its numbers.
    private func box(_ text: String, field: WorkoutSession.Field, width: CGFloat) -> some View {
        let focused = editing && session.dropFocus == WorkoutSession.DropFocus(lift: lift.id, id: drop.id, field: field)
        let name = field == .weight ? "dropWeight" : field == .repsRight ? "dropRepsRight" : "dropReps"
        return Button {
            guard !drop.done else { return }
            adopt()
            session.focusDrop(drop.id, field, lift: lift.id)
            onEdit()
        } label: {
            Text(text)
                .font(.numeralStat)
                .contentTransition(.numericText())
                .foregroundStyle(drop.done ? Color.white.opacity(0.62) : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width, height: Self.height)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(focused ? Color.white : drop.done ? Color.clear : Sprint.stroke, lineWidth: focused ? 2 : 1)
                }
                .frame(height: 40)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(field == .weight ? "Drop set \(self.name) weight, \(lift.weightText(drop.weight))"
                            : field == .repsRight ? "Drop set \(self.name), \(text) reps right" : "Drop set \(self.name), \(text) reps")
        .accessibilityHint(drop.done ? "Logged. Untick it to change it." : "Opens the number pad")
        .accessibilityIdentifier(tagged("\(name)-\(parentIndex)-\(k)", lift, current))
    }
}

// MARK: - Folded lifts

/// How the logger's page is laid out, kept pure so it can be tested: which
/// lifts are open and which fold into rows, and what a folded row says.
enum LoggerLayout {
    /// A run of the page: one open lift, or folded lifts sharing a board.
    nonisolated struct Block: Identifiable, Equatable {
        let lifts: [Int]
        let open: Bool
        let id: String
    }

    /// The page from top to bottom: each open lift on its own, the lifts
    /// between them folded together.
    static func blocks(ids: [String], open: Set<Int>) -> [Block] {
        var out: [Block] = []
        var run: [Int] = []
        for i in ids.indices {
            if open.contains(i) {
                if let first = run.first {
                    out.append(Block(lifts: run, open: false, id: "fold-\(ids[first])"))
                    run = []
                }
                out.append(Block(lifts: [i], open: true, id: "open-\(ids[i])"))
            } else {
                run.append(i)
            }
        }
        if let first = run.first {
            out.append(Block(lifts: run, open: false, id: "fold-\(ids[first])"))
        }
        return out
    }

    /// Sets × reps to come: "3 × 8", "3 × 8–10" when the reps vary.
    static func scheme(_ list: [SetEntry], reps fallback: Int) -> String {
        guard let low = list.map(\.reps).min(), let high = list.map(\.reps).max() else { return "No sets" }
        let reps = low == high ? "\(low)" : "\(low)–\(high)"
        return "\(list.count) × \(low == 0 && high == 0 ? "\(fallback)" : reps)"
    }

    /// What a folded lift's row says on its right.
    nonisolated enum Fold: Equatable {
        /// Every set in: "4 sets · 230 × 6".
        case done(String)
        /// Skipped for today, with what was done first if anything: "2 of 4 sets".
        case skipped(String)
        /// Started, not finished: "2 of 4 sets".
        case partway(String)
        /// Nothing in yet: "3 × 8–10".
        case upcoming(String)
    }

    static func fold(_ list: [SetEntry], skipped: Bool, lift: Lift, drops: Int) -> Fold {
        let done = list.filter(\.done)
        let of = "\(done.count) of \(list.count) \(list.count == 1 ? "set" : "sets")"
        if skipped { return .skipped(done.isEmpty ? "" : of) }
        if !list.isEmpty, done.count == list.count {
            let count = WorkoutSession.countText(sets: done.count, drops: drops)
            guard let top = WorkoutSession.topSet(done, lift: lift) else { return .done(count) }
            return .done("\(count) · \(WorkoutSession.setLine(top, lift: lift))")
        }
        if !done.isEmpty { return .partway(of) }
        return .upcoming(scheme(list, reps: lift.reps))
    }
}

/// Lifts that aren't the one you're on, folded to slim rows on one board,
/// a hairline between them. Tap a row to make that lift current.
private struct FoldedLifts: View {
    @Environment(WorkoutSession.self) private var session
    let indices: [Int]
    let open: (Int) -> Void
    /// Moves a lift (by id) to a place.
    let move: (String, Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(indices.enumerated()), id: \.element) { n, i in
                if let lift = session.lifts[safe: i] {
                    if n > 0 { BoardRule() }
                    FoldedLiftRow(index: i, lift: lift, open: { open(i) }, move: { to in move(lift.id, to) })
                        .id(LoggerID.section(lift.id))
                }
            }
        }
        .boardCard()
    }
}

/// A folded lift, 48 tall: its thumbnail, its name (up to two lines), and
/// on the right Done in green with what you did, Skipped, how far it got,
/// or its sets × reps to come.
private struct FoldedLiftRow: View {
    @Environment(WorkoutSession.self) private var session
    let index: Int
    let lift: Lift
    let open: () -> Void
    let move: (Int) -> Void

    private var fold: LoggerLayout.Fold {
        let done = (session.drops[lift.id] ?? []).filter(\.done).count
        return LoggerLayout.fold(session.sets[lift.id] ?? [], skipped: session.skipped.contains(lift.id), lift: lift, drops: done)
    }

    var body: some View {
        let state = self.fold
        Button(action: open) {
            HStack(spacing: Space.g3) {
                LiftThumb(name: lift.name, glyph: lift.glyph, size: 34)
                Text(HomeLiftName.shown(lift.name))
                    .tTitle()
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.9)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing(state)
            }
            .padding(.horizontal, Space.g3)
            .padding(.vertical, Space.g1)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityLabel("\(lift.name), \(Self.spoken(state))")
        .accessibilityHint("Opens the lift")
        .accessibilityIdentifier("liftRow-\(lift.id)")
        .accessibilityAction(named: "Move up") { if index > 0 { move(index - 1) } }
        .accessibilityAction(named: "Move down") { if index < session.lifts.count - 1 { move(index + 1) } }
    }

    @ViewBuilder
    private func trailing(_ fold: LoggerLayout.Fold) -> some View {
        switch fold {
        case .done(let detail):
            VStack(alignment: .trailing, spacing: 1) {
                Text("Done").font(.caption2.weight(.bold)).textCase(.uppercase).foregroundStyle(Sprint.done)
                Text(detail).tCap().monospacedDigit().lineLimit(1)
            }
            .fixedSize()
        case .skipped(let detail):
            VStack(alignment: .trailing, spacing: 1) {
                Text("Skipped").boardTag(14).foregroundStyle(Sprint.muted)
                if !detail.isEmpty { Text(detail).tCap().lineLimit(1) }
            }
            .fixedSize()
        case .partway(let detail):
            Text(detail)
                .font(.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.white)
                .fixedSize()
        case .upcoming(let scheme):
            Text(scheme).boardTag(14).foregroundStyle(Sprint.muted).fixedSize()
        }
    }

    static func spoken(_ fold: LoggerLayout.Fold) -> String {
        switch fold {
        case .done(let d): "done, \(d.replacingOccurrences(of: "×", with: "for"))"
        case .skipped(let d): d.isEmpty ? "skipped" : "skipped, \(d) done"
        case .partway(let d): "\(d) done"
        case .upcoming(let s): s.replacingOccurrences(of: "×", with: "sets of").replacingOccurrences(of: "–", with: " to ")
        }
    }
}

// MARK: - Start

/// Under the workout's name while nothing is logged: "First up · Bench
/// Press, 4 sets".
private struct FirstUpLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Sprint.muted)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.g1)
            .padding(.bottom, Space.g1)
            .accessibilityIdentifier("firstUp")
    }
}

/// The opt-in 3-2-1 (Settings: `WorkoutSession.countdownKey`), 1.5 s over
/// the logger when a workout opens with nothing logged. Tap anywhere to
/// skip it.
private struct StartCountdown: View {
    let line: String
    let still: Bool
    let done: () -> Void
    @State private var count = 3

    var body: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            VStack(spacing: Space.g3) {
                Text("Starting workout").boardTag(14).foregroundStyle(Sprint.muted)
                Text("\(count)")
                    .font(.numeralHero)
                    .foregroundStyle(Color.white)
                    .contentTransition(.numericText(countsDown: true))
                Text(line).tSub().multilineTextAlignment(.center).lineLimit(2)
                Text("Tap to skip").tCap().padding(.top, Space.g4)
            }
            .padding(.horizontal, Space.g6)
        }
        .contentShape(.rect)
        .onTapGesture { done() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Starting in \(count). \(line)")
        .accessibilityHint("Skips the countdown")
        .accessibilityAction { done() }
        .accessibilityIdentifier("startCountdown")
        .task {
            Feel.selection()
            for next in [2, 1] {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                withAnimation(still ? nil : Motion.snap) { count = next }
                Feel.selection()
            }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            done()
        }
    }
}

// MARK: - Dock rack

/// The dumbbell rack in the dock, in place of the rest row while a
/// dumbbell weight is typed: flick to a size you own and it's the set's
/// weight. The pad stays under it; ⌄ closes it.
private struct DockRack: View {
    @Environment(WorkoutSession.self) private var session
    let close: () -> Void

    var body: some View {
        let lift = session.lift
        HStack(alignment: .center, spacing: 0) {
            DumbbellSelector(lift: lift, selection: Binding(
                get: { DumbbellSelector.start(for: session.activeWeight, in: Loading.dumbbellRack) },
                set: { w in session.pickWeight(w) }
            ), inline: true)
            Button(action: close) {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel("Close the rack")
            .accessibilityIdentifier("closeDockRack")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.g1)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dockRack")
    }
}
