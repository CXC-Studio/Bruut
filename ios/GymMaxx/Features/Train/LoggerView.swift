import SwiftUI

/// Single workout scroll. An active row's tick is the only logging control.
struct LoggerView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The lift whose sheet is open: its name opens History, its drawing How to.
    @State private var detailLift: Lift?
    @State private var detailPane: LiftDetailSheet.Pane = .history
    /// The lift's sheet zooms out of the name or drawing that opened it.
    @Namespace private var detailZoom
    @State private var confirmFinish = false
    /// Discard, from the workout's "···": it asks first.
    @State private var confirmDiscard = false
    @State private var staged = false
    @State private var announcedRecord: UUID?
    @State private var showsLive = false
    @State private var network = Connectivity.shared
    /// The number pad is up: a weight or reps cell was tapped.
    @State private var padShown = false
    @AppStorage(Units.key) private var preferredUnit = Units.current.rawValue
    /// Targets, from a lift's ••• menu.
    @State private var targetsLift: Lift?
    /// Lifts whose warm-up row is open. Closed by default.
    @State private var warmupsOpen: Set<String> = []
    /// The record opened from the dock's banner.
    @State private var openRecord: RecordMoment?
    /// The load sheet, from the dock's load strip.
    @State private var showsLoadDetail = false
    /// Reorder lifts, from a lift's ••• page.
    @State private var showsReorder = false
    /// The exercise library, to add a lift (the strip's + tile, or the
    /// empty workout's prompt).
    @State private var showsLibrary = false
    /// The set row swiped open to Remove. One at a time.
    @State private var swiped: UUID?
    /// A row of another lift just made that lift current: the page stays
    /// where it is instead of jumping to the lift's top.
    @State private var quietSwitch = false
    @State private var listPosition = ScrollPosition(edge: .top)
    @State private var viewport: CGFloat = 0
    /// Every row's place in the list. Held, not observed: only settling
    /// reads it, so a row that is growing doesn't redraw the whole page.
    @State private var places = LoggerPlaces()
    /// The foot of the current lift's name, for the header's title.
    @State private var nameBottom: CGFloat?
    /// The row of the record just set, in the list, and whether its words
    /// are out of sight: then, and only then, the dock says it too.
    @State private var recordRow: CGRect?
    @State private var recordHidden = false
    @State private var settleSequence = 0
    /// Whether a change of height may still move the list (LoggerScroll).
    @State private var follow = LoggerFollow()
    /// The current lift's name has scrolled under the top bar, which then
    /// says it in the workout's place.
    @State private var nameHidden = false
    /// The kit the library opens on: Barbell from the empty workout's
    /// route, else every lift.
    @State private var libraryKit: Equipment?
    @State private var doneOpen = false
    @State private var expandedLift: String?
    /// The screen's height, safe areas in: under 700 is the SE's pad.
    @State private var screenHeight: CGFloat = 874
    @State private var expiredRest: Date?
    @State private var panelHeight: CGFloat = 0
    /// The library is open to swap this lift (by id), not to add one.
    @State private var librarySwap: String?
    /// The plates (or dumbbells) panel is open in the dock, in the pad's place.
    @State private var loadOpen = false
    /// It was opened from the lift's Plates row, not from the pad: closing
    /// it puts the dock away.
    @State private var loadFromRow = false
    /// The opt-in 3-2-1 before the first set is playing.
    @State private var countingDown = false
    /// Bumped to make the next set's tick breathe once (LgrTick).
    @State private var breathe = 0
    /// The row the pad's wide key logged last (`PadLog`).
    @State private var padLog: PadLog?
    /// The note being written: on a set (its hold menu, or its note line)
    /// or on the whole workout (a lift's ••• menu, or its note line).
    @State private var noteTarget: NoteTarget?

    /// The active lift and set, watched together so a move to
    /// another lift scrolls once.
    private struct Spot: Equatable {
        let lift: Int
        let set: Int
    }

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The pad shows only over a set (or warm-up) that can still change.
    private var padVisible: Bool {
        guard padShown else { return false }
        if session.warmupFocus != nil { return session.focusedWarmup?.done == false }
        if session.dropFocus != nil { return session.focusedDrop?.done == false }
        return session.currentSets[safe: session.activeSet]?.done == false
    }

    /// The last field of a row, where the pad's wide key logs it. A warm-up
    /// has one reps box, whatever the lift.
    private var onLastField: Bool {
        if session.warmupFocus != nil { return session.editingField == .reps }
        if session.dropFocus != nil {
            return session.editingField == .repsRight || (session.editingField == .reps && !session.lift.unilateral)
        }
        return session.field == .repsRight || (session.field == .reps && !session.lift.unilateral)
    }

    /// The pad rises from the bottom with no bounce, on the rest bar's own
    /// spring; Reduce Motion fades it.
    private var padAnimation: Animation? {
        BruutSpring.pick(BruutSpring.sheet, reduceMotion: reduceMotion)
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

    private var keypadTitle: String {
        let field: String
        switch session.editingField {
        case .weight: field = "WEIGHT"
        case .repsRight: field = "RIGHT REPS"
        case .reps: field = session.lift.isTimedHold ? "SECONDS" : session.warmupFocus == nil && session.lift.unilateral ? "LEFT REPS" : "REPS"
        }
        if let warm = session.warmupFocus {
            return "\(field) · WARM-UP \(warm.index + 1)"
        }
        if let focus = session.dropFocus {
            guard let drop = session.focusedDrop,
                  let parent = session.sets[focus.lift]?.firstIndex(where: { $0.id == drop.parent }),
                  let index = session.dropRows(of: drop.parent, lift: focus.lift).firstIndex(where: { $0.id == drop.id })
            else { return "\(field) · DROP SET" }
            return "\(field) · SET \(parent + 1) · DROP \(index + 1)"
        }
        return "\(field) · SET \(session.activeSet + 1)"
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

    private var workoutSurface: some View {
        Group {
            if session.stoppedHere {
                stoppedWorkout
            } else {
                VStack(spacing: 0) {
                    topBar
                    // Constrain the actual scroll viewport above the dock.
                    // On a short screen the inset could cover the edited row.
                    content
                    dock
                        .layoutPriority(1)
                        .overlay(alignment: .top) { undoToast }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
                }
            }
        }
        .environment(\.lgrBreathe, breathe)
        .environment(\.padLog, padLog)
        .bruutBackground(BruutColor.page)
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
            screenHeight = $0
        }
        .safeAreaInset(edge: .top, spacing: 0) { saveWarning }
        // The opt-in 3-2-1 before the first set: over everything, tap to skip.
        .overlay {
            if countingDown && !session.hasStoppedWork {
                StartCountdown(line: session.firstUp ?? HomeLiftName.shown(session.lift.name), still: still) {
                    withAnimation(still ? nil : Motion.fade) { countingDown = false }
                }
                .transition(AnyTransition.opacity)
            }
        }
        .animation(still ? nil : Motion.glide, value: network.online)
    }

    private var workoutCovers: some View {
        workoutSurface
        .fullScreenCover(isPresented: $showsLive) { LiveWorkoutView().bruutSheet() }
        .fullScreenCover(isPresented: $showsLibrary, onDismiss: { librarySwap = nil }) {
            ExerciseLibraryView(onPick: { e in pickFromLibrary(e) }, title: libraryTitle, swapping: librarySwap != nil,
                                suggested: swapSuggestions, taken: librarySwap == nil ? [] : session.lifts.map(\.name),
                                startKit: libraryKit)
                .onAppear { ScreenStage.ready("library") }
        }
        .fullScreenCover(item: $detailLift) { lift in
            LiftDetailSheet(lift: lift, restEndsAt: session.restEndsAt, startPane: detailPane, workout: session)
                .navigationTransition(.zoom(sourceID: LiftSection.zoomID(lift, detailPane), in: detailZoom))
        }
        .fullScreenCover(item: $targetsLift) { lift in
            TargetsSheet(lift: lift)
                .bruutSheet([.medium, .large])
        }
        .fullScreenCover(item: $noteTarget) { target in
            noteSheet(target)
        }
        .fullScreenCover(item: $openRecord, onDismiss: { session.recordSheetClosed() }) { moment in
            RecordMomentView(moment: moment)
                .bruutSheet([.large])
        }
        .fullScreenCover(isPresented: $showsReorder) {
            LgrReorderPage { id, to in _ = moveLift(id, to: to) }
                .environment(session)
        }
        .fullScreenCover(isPresented: $showsLoadDetail) {
            // Every set in: there's nothing to set, only to look at.
            if LoadDock.docks(session.lift.equipment), session.currentSets[safe: session.activeSet]?.done != false {
                LoadDetailSheet(lift: session.lift, weight: session.activeWeight)
            } else {
                LoadDetailSheet(lift: session.lift, weight: session.activeWeight) { picked in
                    session.pickWeight(picked)
                }
            }
        }
    }

    private var workoutLifecycle: some View {
        workoutCovers
        .modifier(KeepsScreenAwake())
        .onDisappear { ScreenStage.coverUp = false }
        .onAppear {
            ScreenStage.coverUp = true
            Feel.prepareLogger()
            // A record logged from the Lock Screen waited for this.
            session.resumeRecords()
            guard !staged else { return }
            staged = true
            if session.claimCountdown() { countingDown = true }
            // The screenshot walk's "pad open" stop: the weight box of set 1,
            // opened as the logger appears (no wait: RootView.stageForScreens).
            // Build 29: the reps box, rest under the pad, a bodyweight lift
            // and kilograms (`-weightUnit kg`) too.
            let padStops = ["loggerPad", "loggerPadReps", "loggerRestPad", "loggerBodyweight", "loggerKgPad"]
            if let stop = ScreenStage.screen, padStops.contains(stop) {
                let reps = stop == "loggerPadReps" || stop == "loggerBodyweight" || !session.lift.equipment.hasWeight
                session.focus(session.activeSet, reps ? .reps : .weight)
                showPad()
                ScreenStage.ready("pad")
            }
            // The plate and dumbbell stops: the panel open on the next set.
            if ["loggerPlates", "loggerPlatesOdd", "loggerEZ", "loggerDumbbells"].contains(ScreenStage.screen) {
                openLoad(row: session.liftIndex)
            }
            // The notes stop with set 1's note sheet open over the logger
            // (the notes themselves are staged with the workout).
            if ScreenStage.screen == "loggerNoteSheet", let row = session.currentSets.first {
                noteTarget = .onSet(lift: session.lift.id, row: row.id)
            }
            // The library to swap the lift, its "Same movement" lifts first.
            if ScreenStage.screen == "loggerSwap" { openSwap(session.lift) }
            ScreenStage.ready("logger")
            revealSet()
            if session.setsDone == 0, !still {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(620))
                    breathe += 1
                }
            }
        }
        .onChange(of: Spot(lift: session.liftIndex, set: session.activeSet)) { _, _ in
            if quietSwitch { quietSwitch = false } else { revealSet() }
        }
        .onChange(of: focusTarget) { _, _ in revealSet() }
        .onChange(of: loadShown) { _, _ in revealSet() }
        .onChange(of: panelHeight) { _, _ in keepSettled() }
        .onChange(of: expandedLift) { _, _ in revealSet() }
        .onChange(of: padVisible) { _, visible in
            // The set it was on got ticked from its row: nothing left to type.
            if !visible {
                padShown = false
                loadOpen = false
                loadFromRow = false
                session.endWarmupEdit()
                session.endDropEdit()
            }
        }
    }

    private var workoutEdits: some View {
        workoutLifecycle
        // Back from the Lock Screen: a record logged there drops now.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.resumeRecords() }
            if phase == .background { session.interruptLiveTiming() }
        }
        .onChange(of: session.stoppedHere) { _, stopped in
            if stopped {
                countingDown = false
                padShown = false
                loadOpen = false
                loadFromRow = false
                openRecord = nil
                swiped = nil
                showsLive = false
                confirmFinish = false
            }
        }
        .onChange(of: preferredUnit) { _, _ in
            // A typed token and an open plate stack both belong to the
            // original display unit. Keep stored pounds, drop stale controls.
            hidePad()
        }
        .onChange(of: session.editingField) { _, field in
            // Reps were tapped: back to the pad for them.
            if field != .weight {
                loadOpen = false
                loadFromRow = false
            }
        }
        .onChange(of: session.restEndsAt) { old, new in
            if new == nil, let old, old <= Date.now {
                expiredRest = old
                breathe += 1
            } else {
                expiredRest = nil
            }
        }
        .onChange(of: session.dropsDone) { _, _ in
            hidePad()
            swiped = nil
            if session.openSet == nil, !session.stoppedHere,
               let next = session.lifts.firstIndex(where: { session.hasOpenSets($0.id) }) {
                session.select(next)
            }
            doneOpen = false
            expandedLift = nil
            revealSet()
        }
        .onChange(of: session.setsDone) { _, _ in
            expiredRest = nil
            revealSet()
            doneOpen = false
            expandedLift = nil
            hidePad()
            swiped = nil
        }
    }

    private var workoutSaveAlert: some View {
        workoutEdits
        // Finish sits at the end of the bar, so a stray tap shouldn't end a
        // workout with sets still to do. Nothing ticked means nothing to
        // save: the only way out is Discard. Discard keeps nothing.
        .alert("Couldn’t confirm the save", isPresented: Binding<Bool>(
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
    }

    var body: some View {
        workoutSaveAlert
        .alert("Check the weight and unit", isPresented: Binding<Bool>(
            get: { session.pendingLoadCheck != nil },
            set: { if !$0 { session.pendingLoadCheck = nil } }
        ), presenting: session.pendingLoadCheck) { check in
            Button("Log this weight") { session.confirmLoad(check) }
            Button("End exercise") { session.stopExercise(check.liftID) }
            Button("End workout") { session.stopExercise(check.liftID, wholeWorkout: true) }
            Button("Go back", role: .cancel) {}
        } message: { check in
            Text("You entered \(Units.text(check.row.weight)). The reference was \(Units.text(check.reference)). Only log work you actually completed.")
        }
        .fullScreenCover(isPresented: $confirmFinish) {
            LoggerFinishPage()
        }
    }

    // MARK: Top

    /// The pinned top (build 29, notes §1): ⌄ to put the workout away, the
    /// workout's name (the whole workout), the workout's "···" and FINISH,
    /// the one way out; under it one quiet line, time, volume and sets, then
    /// a hairline. End and Discard live in the menus.
    private var topBar: some View {
        let large = typeSize >= .xxxLarge
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { session.showsLogger = false } label: {
                    BruutGlyphView(glyph: .chevron, size: 13, color: BruutColor.text)
                        .rotationEffect(.degrees(90))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(BruutColor.raised))
                        .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                        // The circle sits on the margin and the title starts
                        // over the lifts' names; the tap area runs under it.
                        .frame(width: 44, height: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .padding(.trailing, -8)
                .accessibilityLabel("Minimize workout")
                .accessibilityIdentifier("minimiseWorkout")
                if large {
                    Spacer(minLength: 0)
                } else {
                    titleButton(large: false)
                }
                if !network.online { offlineIcon }
                if !session.isEmptyWorkout || session.hasLoggedWork { workoutMenu }
                // Nothing to finish yet: the way out of an empty workout
                // is a quiet Discard, which asks first.
                if session.isEmptyWorkout, !session.hasLoggedWork {
                    Button { confirmDiscard = true } label: {
                        Text("Discard")
                            .font(BruutFont.text(15, .semibold, typeSize))
                            .foregroundStyle(BruutColor.grey1)
                            .lineLimit(1).fixedSize()
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Discard workout")
                    .accessibilityIdentifier("discardWorkout")
                } else {
                    Button { finishTapped() } label: {
                        Text("FINISH")
                            .font(BruutFont.text(13, .heavy, typeSize)).tracking(1.8)
                            .foregroundStyle(BruutColor.ink)
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(Capsule().fill(BruutColor.red))
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .opacity(session.logLocked ? 0.4 : 1)
                    .disabled(session.logLocked)
                    .accessibilityLabel("Finish")
                    .accessibilityIdentifier("finishWorkout")
                }
            }
            if large { titleButton(large: true) }
            quietLine
                .frame(minHeight: 40)
            if let stationLine {
                Text(stationLine).font(BruutFont.text(13, .medium, typeSize)).foregroundStyle(BruutColor.grey2)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("loggerStation")
                    .padding(.bottom, 8)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(BruutColor.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, LgrLook.gutter)
        .padding(.top, 4)
        .overlay(alignment: .bottom) {
            BruutColor.hair.frame(height: 1).padding(.horizontal, LgrLook.gutter)
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { session.discard() }
            Button("Keep training", role: .cancel) {}
        } message: {
            Text(session.hasLoggedWork ? "The sets you’ve logged today won’t be saved." : "Nothing has been logged yet.")
        }
    }

    /// The workout's "···" (notes §1 menus): Add lift, Reorder lifts,
    /// Workout note, then End workout and Discard workout, which asks first.
    private var workoutMenu: some View {
        Menu {
            Section {
                Button { openLibrary(nil) } label: { Label("Add lift", systemImage: "plus") }
                if session.lifts.count > 1 {
                    Button { showsReorder = true } label: { Label("Reorder lifts", systemImage: "arrow.up.arrow.down") }
                }
                Button { noteTarget = .workout } label: {
                    Label(session.workoutNote == nil ? "Workout note" : "Edit workout note", systemImage: "doc.text")
                }
            }
            Section {
                // End keeps the logged sets and saves them (a stop, not a
                // finish); Discard throws the workout away and asks first.
                if session.hasLoggedWork {
                    Button { session.stopExercise(session.stopCandidate, wholeWorkout: true) } label: {
                        Label("End workout", systemImage: "stop")
                    }
                    .accessibilityIdentifier("endWorkout")
                }
                Button { confirmDiscard = true } label: { Label("Discard workout", systemImage: "trash") }
                    .accessibilityIdentifier("discardWorkout")
            }
        } label: {
            Image(systemName: "ellipsis")
                // The circle keeps its size, so the dots stop growing.
                .font(HomeType.font(14, .bold, typeSize, cap: .xLarge))
                .foregroundStyle(BruutColor.text)
                .frame(width: 36, height: 36)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Workout options")
        .accessibilityIdentifier("workoutMenu")
    }

    /// "9:05  2,760 lb  2 of 20 sets": Unbounded 17, units 13 grey, no caps.
    /// Only the time until there is a lift: "0 of 0 sets" says nothing.
    private var quietLine: some View {
        let volumeText = Units.total(session.volume)
        let completed = session.setsDone
        let total = session.setsTotal
        return HStack(alignment: .firstTextBaseline, spacing: 14) {
            WorkoutClock()
                .font(BruutFont.wide(17, typeSize)).tracking(-0.5)
                .accessibilityLabel("Time")
            if !session.isEmptyWorkout {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(volumeText).contentTransition(.numericText())
                        .font(BruutFont.wide(17, typeSize)).tracking(-0.5)
                    Text(Units.current.symbol).font(BruutFont.text(13, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Volume, \(volumeText) \(Units.current.spoken)")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(completed)").contentTransition(.numericText())
                        .font(BruutFont.wide(17, typeSize)).tracking(-0.5)
                    Text("of \(total) sets").font(BruutFont.text(13, .semibold, typeSize)).foregroundStyle(BruutColor.grey2)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sets, \(completed) of \(total)")
                .accessibilityIdentifier("loggedSetCount")
            }
            Spacer(minLength: 0)
        }
        .monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.72)
        .animation(BruutSpring.pick(BruutSpring.roll, reduceMotion: reduceMotion), value: completed)
    }

    /// The current lift's name is off the top of the list.
    private var namesLift: Bool { nameHidden && !session.isEmptyWorkout }

    /// The workout's name, which opens the whole workout; the current lift's
    /// once its own heading is out of sight. Large text: its own line,
    /// wrapping to two. The lift's name then stands on one line in the same
    /// place, so the bar keeps its height and the list doesn't move.
    private func titleButton(large: Bool) -> some View {
        Button { showsLive = true } label: {
            HStack(spacing: 8) {
                if session.isPaused {
                    Image(systemName: "pause.fill").font(BruutFont.text(15, .bold, typeSize))
                }
                titleWords(large && namesLift ? session.title : barTitle)
                    .lineLimit(large ? 2 : 1).minimumScaleFactor(large ? 0.8 : 0.6)
                    .fixedSize(horizontal: false, vertical: large)
                    .contentTransition(.opacity)
                    .opacity(large && namesLift ? 0 : 1)
                    .frame(maxWidth: large ? .infinity : nil, alignment: .leading)
                    .overlay(alignment: .leading) {
                        if large, namesLift {
                            titleWords(barTitle)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .transition(.opacity)
                        }
                    }
                    .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: namesLift)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Whole workout, \(session.title)")
        .accessibilityIdentifier("openLive")
    }

    /// What the bar is called now.
    private var barTitle: String { namesLift ? HomeLiftName.shown(session.lift.name) : session.title }

    private func titleWords(_ words: String) -> some View {
        Text.tight(words, -0.7).font(BruutFont.wide(21, typeSize))
    }

    /// Offline: logging works on the phone, so it's only a glyph.
    private var offlineIcon: some View {
        Image(systemName: "icloud.slash")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Sprint.muted)
            .frame(width: 22, height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You’re offline. Logging works on this phone.")
            .accessibilityIdentifier("offlineBanner")
    }

    private func isFinished(_ i: Int) -> Bool {
        guard let lift = session.lifts[safe: i], let rows = session.sets[lift.id] else { return false }
        return LoggerLayout.finished(rows, drops: session.drops[lift.id] ?? [], skipped: session.skipped.contains(lift.id))
    }

    /// Every lift on one page, in order (lg-view.js LIST): a finished lift
    /// stays where it is, its rows emerald, so it can still be corrected or
    /// given another set. Lifts skipped for today fold to rows at the foot.
    private var content: some View {
        let open = session.lifts.indices.filter { !session.skipped.contains(session.lifts[$0].id) }
        return ScrollView {
            VStack(spacing: 0) {
                if session.isEmptyWorkout {
                    emptyPrompt.padding(.horizontal, LgrLook.gutter)
                    startFrom.padding(.horizontal, LgrLook.gutter)
                }
                if let note = session.workoutNote {
                    NoteLine(text: note, lines: 2) { noteTarget = .workout }
                        .padding(.horizontal, LgrLook.gutter).frame(minHeight: 44)
                        .accessibilityIdentifier("workoutNoteLine")
                }
                ForEach(open, id: \.self) { i in
                    if let lift = session.lifts[safe: i] {
                        liftSection(i, lift)
                        BruutColor.hair.frame(height: 1)
                            .padding(.horizontal, LgrLook.gutter).padding(.top, 18).padding(.bottom, 0)
                    }
                }
                ForEach(session.lifts.indices.filter { session.skipped.contains(session.lifts[$0].id) }, id: \.self) { i in
                    if let lift = session.lifts[safe: i] {
                        FoldedLiftRow(index: i, lift: lift, open: { selectLift(i) },
                                      move: { to in moveLift(lift.id, to: to) })
                            .disabled(!session.canLog(lift.id)).padding(.horizontal, LgrLook.gutter)
                    }
                }
                // With no lift yet the page above has the one key for it.
                if !session.isEmptyWorkout {
                    Button { openLibrary(nil) } label: {
                        Label("Add a lift", systemImage: "plus")
                    }
                    .buttonStyle(BruutKeyStyle(height: 44))
                    .accessibilityIdentifier("addLift")
                    .padding(.horizontal, LgrLook.gutter)
                    .padding(.vertical, 16)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .top)
            .loggerFrame("list")
            .coordinateSpace(name: "loggerList")
            .contentShape(.rect)
            .onTapGesture {
                hidePad()
                if swiped != nil { swiped = nil }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition($listPosition)
        .onPreferenceChange(LoggerFrames.self) { frames in
            // A newly opened editor can be measured after the first settle.
            // Ordinary scrolling does not change the row in list coordinates.
            let needsSettle = focusTarget.map { places.strayed($0, in: frames) } ?? false
            places.frames = frames
            nameBottom = frames["name-\(session.lift.id)"]?.maxY
            recordRow = recordKey.flatMap { frames[$0] }
            if needsSettle { keepSettled() }
        }
        .onChange(of: session.lift.id) { _, id in nameBottom = places.frames["name-\(id)"]?.maxY }
        .onChange(of: recordKey) { _, key in recordRow = key.flatMap { places.frames[$0] } }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom)
        } action: { _, height in
            viewport = height
            keepSettled()
        }
        .onScrollGeometryChange(for: Bool.self) { [bottom = nameBottom] geometry in
            guard let bottom else { return false }
            return geometry.contentOffset.y + geometry.contentInsets.top > bottom - 4
        } action: { _, hidden in
            nameHidden = hidden
        }
        .onScrollGeometryChange(for: Bool.self) { [row = recordRow] geometry in
            RecordSeen.hidden(row: row, top: geometry.contentOffset.y + geometry.contentInsets.top,
                              height: geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom)
        } action: { _, hidden in
            recordHidden = hidden
        }
        // The list fades out over the dock, or over the foot of the screen,
        // instead of being cut through a word. Over a dock it is short: the
        // set in hand rests 16 pt clear and is never dimmed, and on the small
        // iPhone the set after it can still be read over the plates.
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [BruutColor.page.opacity(0), BruutColor.page], startPoint: .top, endPoint: .bottom)
                .frame(height: loadShown && screenHeight < 700 ? 8 : panelHeight > 0 ? 16 : 24)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { follow.dragged() }
        }
        .task(id: settleSequence) {
            // Coalesce the changes caused by a single tick (row, timer,
            // next lift). Keep the user's drag independent of the clock.
            try? await Task.sleep(for: .milliseconds(still ? 30 : 60))
            guard !Task.isCancelled, !follow.scrolled else { return }
            settleList()
        }
    }

    /// The lifter did something: the set it left up next comes into view.
    private func revealSet() {
        follow.moved(now: .now)
        settleSequence += 1
    }

    /// Only a height changed: the list keeps its place, unless it is still
    /// arriving or the pad needs its row in sight.
    private func keepSettled() {
        if follow.follows(padUp: padVisible, now: .now) { settleSequence += 1 }
    }

    private func settleList() {
        let measured = places.frames
        guard let list = measured["list"], viewport > 0 else { return }
        let id = session.lift.id
        let rowKey = focusTarget ?? LoggerID.row(id, session.openSet ?? session.activeSet)
        let doneKey = expandedLift.map { "doneLift-\($0)" } ?? "doneHead"
        let key = doneOpen && !padVisible ? doneKey : rowKey
        guard var row = measured[key] ?? measured["doneHead"] else { return }
        // The next set's row may still be growing: leave room for all of it.
        if !typeSize.isAccessibilitySize, session.openSet.map({ LoggerID.row(id, $0) }) == key {
            row.size.height = max(row.height, LgrLook.nextRow)
        }
        var lines: [CGRect] = []
        var bands: [CGFloat] = []
        for (name, frame) in measured where name != "list" {
            if name.hasPrefix("band-") { bands.append(frame.minY) }
            else if name.hasPrefix("row-") || name.hasPrefix("warmrow-") || name.hasPrefix("droprow-") {
                // Protect all of the digit line box, excluding the vertical
                // padding on regular rows. Stacked AX rows stay whole.
                lines.append(frame.insetBy(dx: 0, dy: frame.height <= 60 ? 12 : 0))
            } else { lines.append(frame) }
        }
        let names = ["doneHead", "eyebrow-\(id)", "name-\(id)", "heads-\(id)"]
        let starts = names.compactMap { measured[$0]?.minY }.filter { $0 <= row.minY }
        let y = LoggerScroll.offset(viewport: viewport, total: list.height, target: row, starts: starts,
                                    lines: lines, bands: bands, clearance: padVisible ? 12 : panelHeight > 0 ? 10 : 22)
        withAnimation(still ? nil : BruutSpring.sheet) { listPosition.scrollTo(y: y) }
        places.rested = (key: key, frame: row)
        follow.rested()
    }

    private func completedAt(_ i: Int) -> Date {
        let id = session.lifts[i].id
        let rows = session.sets[id] ?? []
        let lastDrop = session.drops[id]?.compactMap(\.loggedAt).max() ?? .distantPast
        return max(lastDrop, rows.compactMap { $0.timing?.loggedAt }.max() ?? .distantPast)
    }

    private func doneBox(_ indices: [Int]) -> some View {
        let lifts = indices.compactMap { session.lifts[safe: $0] }
        let sets = lifts.flatMap { session.sets[$0.id] ?? [] }
        let records = session.recoveryConflict ? 0 : lifts.filter { session.sets[$0.id]?.contains(where: \.isRecord) == true }.count
        let drops = lifts.reduce(0) { $0 + (session.drops[$1.id] ?? []).filter(\.done).count }
        let detail = WorkoutSession.countText(sets: sets.count, drops: drops) + (records == 0 ? "" : " · \(records) \(records == 1 ? "record" : "records")")
        return VStack(spacing: 0) {
            Button {
                expandedLift = nil
                doneOpen.toggle()
                revealSet()
            } label: {
                HStack(spacing: 14) {
                    if !doneOpen {
                        HStack(spacing: -8) {
                            ForEach(lifts.prefix(lifts.count >= 6 ? 4 : 5), id: \.id) { lift in
                                resultMark(lift)
                            }
                        }
                        if lifts.count >= 6 { Text("+\(lifts.count - 4)").font(.caption) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(indices.count) done")
                        if !doneOpen {
                            ViewThatFits(in: .horizontal) {
                                Text(lifts.map { HomeLiftName.shown($0.name) }.joined(separator: ", ")).fixedSize()
                                Text(detail)
                            }.font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                        } else {
                            Text(detail).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: doneOpen ? "chevron.up" : "chevron.down")
                }
                .padding(.horizontal, 16)
                .frame(minHeight: doneOpen ? 52 : 64).contentShape(.rect)
            }
            .accessibilityIdentifier("loggerDone")
            .loggerFrame("doneHead")
            if doneOpen {
                ForEach(indices, id: \.self) { i in
                    if let lift = session.lifts[safe: i] {
                        BoardRule().padding(.horizontal, 16)
                        finishedRow(lift)
                        if expandedLift == lift.id {
                            Button {
                                hidePad()
                                if LoggerLayout.appendToFinished(lift.id, in: session) {
                                    doneOpen = false
                                    expandedLift = nil
                                    revealSet()
                                }
                            } label: {
                                Label("Add set", systemImage: "plus")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Sprint.s2, in: .rect(cornerRadius: 14))
                            }
                            .disabled(!session.canLog(lift.id))
                            .padding(.horizontal, 16)
                            .accessibilityLabel("Add a set to \(HomeLiftName.shown(lift.name))")
                            .accessibilityIdentifier("doneAddSet-\(lift.id)")
                            liftSection(i, lift, inCard: true)
                        }
                    }
                }
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.white).buttonStyle(.plain)
        .clipShape(.rect(cornerRadius: 21))
        .padding(1)
        .background(LoggerStyle.card, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(LoggerStyle.line) }
        .padding(.horizontal, 16)
        .id("doneBox")
    }

    private func resultMark(_ lift: Lift) -> some View {
        let record = !session.recoveryConflict && session.sets[lift.id]?.contains(where: \.isRecord) == true
        return Group {
            if record { HomeGoldPlate(size: 34) }
            else {
                Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(Sprint.green)
                    .frame(width: 34, height: 34).overlay { Circle().strokeBorder(Sprint.green, lineWidth: 2) }
            }
        }
        .background(LoggerStyle.card, in: Circle()).overlay { Circle().stroke(LoggerStyle.card, lineWidth: 2) }
    }

    private func finishedRow(_ lift: Lift) -> some View {
        let rows = session.sets[lift.id] ?? []
        let open = expandedLift == lift.id
        return Button {
            expandedLift = open ? nil : lift.id
        } label: {
            HStack(spacing: 12) {
                resultMark(lift)
                VStack(alignment: .leading, spacing: 4) {
                    Text(HomeLiftName.shown(lift.name))
                    Text(lift.eachHand(LoggerLayout.scheme(rows, reps: lift.reps)) + (lift.isTimedHold ? " sec" : ""))
                        .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
                Spacer(minLength: 0)
                if lift.equipment.hasWeight, let top = WorkoutSession.topSet(rows, lift: lift) {
                    // The line under the name says "each hand".
                    Text(lift.isPair ? Units.text(top.weight) : lift.weightText(top.weight)).font(.custom(AheadFont.bold, size: 16, relativeTo: .callout))
                }
                Image(systemName: open ? "chevron.up" : "chevron.down")
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 16).frame(minHeight: 52).contentShape(.rect)
        }
        .accessibilityIdentifier("doneLift-\(lift.id)")
        .loggerFrame("doneLift-\(lift.id)")
    }

    private func liftSection(_ i: Int, _ lift: Lift, inCard: Bool = false) -> some View {
        LiftSection(
            index: i,
            lift: lift,
            inCard: inCard,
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
            openPlates: { openLoad(row: i) },
            reorder: { showsReorder = true },
            editNote: { n in
                if let row = session.sets[lift.id]?[safe: n] {
                    noteTarget = .onSet(lift: lift.id, row: row.id)
                }
            },
            editDropNote: { row in noteTarget = .onSet(lift: lift.id, row: row) },
            editWorkoutNote: { noteTarget = .workout },
            openRecord: { set in showRecord(set, of: lift) }
        )
        .id(LoggerID.section(lift.id))
    }

    /// A workout with no lifts yet: what to do, and the one key that does it.
    private var emptyPrompt: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add your first lift")
                .font(BruutFont.wide(24, typeSize))
                .foregroundStyle(BruutColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("The workout takes its name from what you train.")
                .font(BruutFont.text(15, .medium, typeSize))
                .foregroundStyle(BruutColor.grey1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button { openLibrary(nil) } label: {
                Label("Add a lift", systemImage: "plus")
            }
            .buttonStyle(LgrWhiteKeyStyle())
            .accessibilityIdentifier("addFirstLift")
            .padding(.top, 20)
        }
        .padding(.top, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyWorkout")
    }

    /// "Or start from": today's plan, your plans and the last workout, a row
    /// each. A tap puts it in this empty workout's place. A last workout
    /// that shares a listed one's name is that one, so it isn't said twice.
    @ViewBuilder
    private var startFrom: some View {
        let today = session.todayBetweenWorkouts
        let plans = Array(SavedRoutines.shown.prefix(2))
        let listed = Set(([TrainBoardState.shortName(today.name), today.name] + plans.map(\.name))
            .map { TrainLayout.normalized($0).lowercased() })
        let recent = PastWorkout.recent(limit: 1, sets: PlateWall.currentSets())
            .filter { !listed.contains(TrainLayout.normalized($0.name).lowercased()) }
        VStack(alignment: .leading, spacing: 0) {
            Text("Or start from")
                .font(BruutFont.text(17, .semibold, typeSize))
                .foregroundStyle(BruutColor.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            startRow(name: TrainBoardState.shortName(today.name),
                     detail: "Today’s plan · \(TrnWords.lifts(today.items.count))",
                     icon: today.items.first?.lift.name, id: "useToday", last: plans.isEmpty && recent.isEmpty) {
                session.replaceEmpty { session.start(today) }
            }
            ForEach(Array(plans.enumerated()), id: \.element.name) { i, plan in
                startRow(name: plan.name, detail: "Your routine · \(TrnWords.lifts(plan.lifts.count))",
                         icon: plan.liftList.first?.name, id: "usePlan-\(i)", last: i == plans.count - 1 && recent.isEmpty) {
                    session.replaceEmpty { session.start(lifts: plan.liftList, name: plan.name) }
                }
            }
            ForEach(recent) { w in
                startRow(name: w.name, detail: "\(Day.header(w.date)) · \(w.setCount) \(w.setCount == 1 ? "set" : "sets")",
                         icon: w.items.first?.name, id: "useRecent", last: true) {
                    session.replaceEmpty { session.start(repeating: w) }
                }
            }
        }
        .padding(.top, 32)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyStartFrom")
    }

    /// The whole row starts it. `icon` is its first lift.
    private func startRow(name: String, detail: String, icon: String?, id: String, last: Bool,
                          use: @escaping () -> Void) -> some View {
        Button(action: use) {
            TrnRow(title: name, sub: detail, last: last, inset: true) {
                TrnLiftGlyph(name: icon ?? name)
            }
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("Start from \(name)")
        .accessibilityValue(detail)
        .accessibilityIdentifier(id)
    }

    /// The library, on every lift or one kit, to add a lift.
    private func openLibrary(_ kit: Equipment?) {
        librarySwap = nil
        libraryKit = kit
        showsLibrary = true
    }

    /// The library, to swap the lift for another (its ••• menu). Every kit
    /// is listed: the lift's own is likely the one that's taken.
    private func openSwap(_ lift: Lift) {
        hidePad()
        librarySwap = lift.id
        libraryKit = nil
        showsLibrary = true
    }

    /// The same movement on kit the lifter has, not already in the workout.
    private var swapSuggestions: [Exercise] {
        guard let id = librarySwap, let lift = session.lifts.first(where: { $0.id == id }) else { return [] }
        return ExerciseLibrary.alternatives(to: lift.name, kit: KitFit.kit, without: session.lifts.map(\.name))
    }

    private var libraryTitle: String {
        if let id = librarySwap, let lift = session.lifts.first(where: { $0.id == id }) { return "Swap \(HomeLiftName.shown(lift.name))" }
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

    /// The dock (lg-view.js DOCK): the rest panel while a rest runs, else
    /// the one-line Next bar (UP NOW in emerald once a rest has run out),
    /// each with undo; the number pad takes its place while a box is being
    /// typed into. The coach's and the record's rows sit above it.
    private var dock: some View {
        VStack(spacing: 8) {
            if loadShown {
                loadPanel.transition(padTransition)
            } else if padVisible {
                padTile.transition(padTransition)
            } else if !session.isEmptyWorkout {
                if let decision = session.liveDecision {
                    LiveDecisionRow(decision: decision)
                        .lgrDock()
                } else if let moment = dockRecord {
                    RecordBanner(moment: moment) { openRecordBanner() }
                        .lgrDock()
                        .id(moment.id)
                        .transition(.opacity)
                } else if let note = session.upNote, session.recordBanner == nil, RestPolicy.hints,
                          !session.hasStoppedWork, !session.recoveryConflict, session.pendingLoadCheck == nil {
                    UpOnLastTime(text: note.text, detail: note.detail).id(note.id)
                        .lgrDock()
                }
                if let rating = session.ratingFor, session.canLog(rating.lift), session.liveDecision == nil {
                    EffortRow(liftID: rating.lift)
                        .lgrDock()
                }
            }
        }
        .padding(.horizontal, padVisible ? 0 : LgrLook.gutter)
        .padding(.top, padVisible || !hasDockRows ? 0 : 8)
        .padding(.bottom, padVisible || !hasDockRows ? 0 : 8)
        .frame(maxWidth: .infinity)
        .background(BruutColor.page.ignoresSafeArea(edges: [.horizontal, .bottom]))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The rest bar docks at the very foot, full width (notes §3.1).
            if !padVisible, !loadShown, !session.isEmptyWorkout {
                restDock
            }
        }
        .animation(BruutSpring.pick(BruutSpring.sheet, reduceMotion: reduceMotion), value: session.restEndsAt != nil)
        .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: session.restOver)
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: session.ratingFor != nil)
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: dockRecord?.id)
        // Spoken once, wherever the record is shown.
        .onChange(of: freshRecord?.id, initial: true) { _, _ in
            guard let moment = freshRecord, announcedRecord != moment.id, !session.stoppedHere else { return }
            announcedRecord = moment.id
            AccessibilityNotification.Announcement("New record. \(moment.liftName), \(moment.bannerLine)").post()
        }
    }

    /// The record just set, while it is news.
    private var freshRecord: RecordMoment? {
        guard let moment = session.recordBanner, session.canLog(moment.liftID), session.liveDecision == nil,
              !session.pausedForSafety, session.pendingLoadCheck == nil else { return nil }
        return moment
    }

    /// The row in the list that says it: only the lift's last record has
    /// its words under it.
    private var recordKey: String? {
        guard let moment = session.recordBanner, !session.recoveryConflict, !session.skipped.contains(moment.liftID),
              let rows = session.sets[moment.liftID],
              let last = rows.lastIndex(where: { $0.isRecord && $0.done }), rows[last].id == moment.setID else { return nil }
        return LoggerID.row(moment.liftID, last)
    }

    /// The record's row in the dock. The set's own row already says it, so
    /// this is only for when that row is off screen.
    private var dockRecord: RecordMoment? {
        guard let moment = freshRecord else { return nil }
        return recordKey == nil || recordHidden ? moment : nil
    }

    /// The rows above the rest bar: a coach's decision, a record's banner,
    /// up on last time, effort.
    private var hasDockRows: Bool {
        guard !padVisible, !session.isEmptyWorkout else { return false }
        return session.liveDecision != nil || dockRecord != nil || (session.upNote != nil && session.recordBanner == nil)
            || session.ratingFor != nil
    }

    /// What the foot of the page shows for the rest.
    private enum RestPhase { case none, resting, go, pending }

    private var restPhase: RestPhase {
        if session.restEndsAt != nil { return .resting }
        if session.restOver, session.upNext != nil { return .go }
        return session.restPending ? .pending : .none
    }

    /// Rest running, rest over (Go), or rest waiting for Start. The dock
    /// slides in and out once; between its own states it stays put and the
    /// faces cross-fade in place.
    private var restDock: some View {
        VStack(spacing: 0) {
            if restPhase != .none {
                ZStack(alignment: .bottom) {
                    if let end = session.restEndsAt {
                        LgrRestBar(end: end)
                            .overlay(alignment: .top) { BruutColor.hair.frame(height: 1).offset(y: -1) }
                            .transition(AnyTransition.opacity)
                    } else if session.restOver, let next = session.upNext {
                        LgrGoBar(next: next) { goToSet(next) }
                            .transition(still ? AnyTransition.opacity
                                              : AnyTransition.opacity.combined(with: AnyTransition.scale(scale: 0.96)))
                    } else if session.restPending {
                        LgrRestPending()
                            .transition(AnyTransition.opacity)
                    }
                }
                .background(BruutColor.surface.ignoresSafeArea(edges: .bottom))
                .transition(restTransition)
            }
        }
        // The slide is the inner of the two: it wins when both change.
        .animation(BruutSpring.pick(BruutSpring.sheet, reduceMotion: reduceMotion), value: restPhase != .none)
        .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: restPhase)
    }

    /// Go: to that set, with the pad open on its first box.
    private func goToSet(_ next: WorkoutSession.UpNext) {
        Feel.selection()
        if next.liftIndex != session.liftIndex { session.makeCurrent(next.liftIndex) }
        session.focus(next.set, session.firstField)
        showPad()
    }
    /// The rest panel grows up out of the Next bar and folds back into it.
    private var restTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.opacity.combined(with: AnyTransition.move(edge: .bottom))
    }

    /// The set pad (build 29, keypad C): the set's fields large on top,
    /// the plate (or rack, or effort) line, then the keys. While a rest runs
    /// it shares the pad with the rest controls.
    private var padTile: some View {
        let small = screenHeight < 700
        // The keys end where the table and Add set do: the logger's own
        // margin, on every iPhone.
        let gutter = LgrLook.gutter
        return VStack(spacing: 0) {
            if let end = session.restEndsAt {
                LgrRestLine(end: end, total: session.restTotal, gutter: gutter) { hidePad() }
            }
            HStack(spacing: 8) {
                Text("\(padLead.label.capitalized) \(padLead.value) · \(HomeLiftName.shown(session.lift.name))")
                    .font(BruutFont.text(14, .semibold, typeSize))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(BruutColor.grey1)
                Spacer(minLength: 0)
                if session.editingField == .weight, LoadDock.docks(session.lift.equipment) {
                    Button {
                        withAnimation(padAnimation) { loadOpen = true }
                    } label: {
                        HStack(spacing: 5) {
                            LoadGlyph(equipment: session.lift.equipment, size: 15)
                            Text(LoadDock.title(session.lift.equipment))
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44).contentShape(.rect)
                    }
                    .accessibilityHint("Opens the load panel")
                    .accessibilityIdentifier("platesKey")
                }
            }
            .padding(.horizontal, gutter)
            SetPad(lead: padLast, fields: padFields, pick: { id in
                       guard let field = WorkoutSession.Field(padID: id) else { return }
                       focus(field)
                   },
                   decimal: SetPadRules.decimal(weight: session.editingField == .weight, unit: Units.current),
                   steps: padSteps, stepsSpoken: padStepsSpoken, next: padNext, secondary: "Save", small: small,
                   tap: { key in padKey(key == "down" ? "−5" : key == "up" ? "+5" : key) }) {
                padLine
            }
            .padding(.horizontal, gutter)
            .padding(.bottom, small ? 8 : 12)
        }
        .foregroundStyle(BruutColor.text)
        .buttonStyle(.plain)
        .background(BruutColor.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { BruutColor.hair.frame(height: 1) }
        // A swipe down on the pad puts it away.
        .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
            if drag.translation.height > 40, abs(drag.translation.width) < drag.translation.height { hidePad() }
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setPad")
    }

    /// "SET 3", "W 1" on a warm-up, "DROP" on a drop set.
    private var padLead: (label: String, value: String) {
        if let warm = session.warmupFocus { return ("WARM", "\(warm.index + 1)") }
        if session.dropFocus != nil { return ("DROP", "↓") }
        return ("SET", "\(session.activeSet + 1)")
    }

    private var padLast: (label: String, value: String)? {
        guard session.warmupFocus == nil, session.dropFocus == nil,
              let row = session.currentSets[safe: session.activeSet] else { return nil }
        return LoggerStyle.last(row, session.lift)
    }

    /// The set's fields: the weight (when the kit has one) and the reps,
    /// left and right on a one-side lift.
    private var padFields: [PadField] {
        let lift = session.lift
        let field = session.editingField
        let warm = session.warmupFocus != nil
        let row = session.focusedDrop?.asSet ?? session.currentSets[safe: session.activeSet]
        func reps(_ f: WorkoutSession.Field) -> String {
            if field == f, !session.buffer.isEmpty { return session.buffer }
            if let w = session.focusedWarmup { return "\(w.reps)" }
            return row.map { "\(WorkoutSession.value($0, f))" } ?? "0"
        }
        var list: [PadField] = []
        if lift.equipment.hasWeight {
            let typing = field == .weight && !session.buffer.isEmpty && Units.current == .kg
            let value = typing ? session.buffer : Units.number(session.activeWeight)
            list.append(.init(id: "weight", label: lift.weightHeader, value: value, active: field == .weight,
                              spoken: lift.weightText(session.activeWeight), identifier: "padWeight"))
        }
        if lift.unilateral && !warm {
            list.append(.init(id: "reps", label: "LEFT", value: reps(.reps), active: field == .reps,
                              spoken: "\(reps(.reps)) reps left", identifier: "padReps"))
            list.append(.init(id: "repsRight", label: "RIGHT", value: reps(.repsRight), active: field == .repsRight,
                              spoken: "\(reps(.repsRight)) reps right", identifier: "padRepsRight"))
        } else {
            list.append(.init(id: "reps", label: lift.isTimedHold ? "SEC" : "REPS", value: reps(.reps), active: field == .reps,
                              spoken: lift.isTimedHold ? "\(reps(.reps)) seconds" : "\(reps(.reps)) reps", identifier: "padReps"))
        }
        return list
    }

    /// The step keys: the kit's step on a weight (the smallest plate pair,
    /// the next dumbbell, a pin), one rep on reps.
    private var padSteps: (down: String, up: String) {
        session.editingField == .weight ? (weightChange(up: false), weightChange(up: true)) : ("−1", "+1")
    }

    private var padStepsSpoken: (down: String, up: String) {
        if session.lift.isTimedHold { return ("One second less", "One second more") }
        guard session.editingField == .weight else { return ("One rep fewer", "One rep more") }
        let unit = Units.current.spoken
        return ("\(weightChange(up: false)) \(unit)", "\(weightChange(up: true)) \(unit)")
    }

    /// The wide key's name and what's under it: "Next / Reps" while the row
    /// has a field left, then "Log / Set 2" on its last one.
    private var padNext: (title: String, detail: String?) {
        if let warm = session.warmupFocus {
            return onLastField ? ("Log", "Warm-up \(warm.index + 1)") : ("Next", "Reps")
        }
        if session.dropFocus != nil {
            return onLastField ? ("Log", "Drop set") : ("Next", session.editingField == .weight ? "Reps" : "Right")
        }
        let lift = session.lift
        if let after = SetPadRules.next(after: session.field, oneSide: lift.unilateral, hasWeight: lift.equipment.hasWeight) {
            return ("Next", after == .repsRight ? "Right" : "Reps")
        }
        return ("Log", "Set \(session.activeSet + 1)")
    }

    /// Effort stays opt-in. Load controls are in the pad header.
    @ViewBuilder
    private var padLine: some View {
        let small = screenHeight < 700
        if session.editingField != .weight, session.effortOn, session.warmupFocus == nil, session.dropFocus == nil {
            PadEffortLine(rpe: session.currentSets[safe: session.activeSet]?.rpe) { rpe in
                session.setEffort(rpe, lift: session.lift.id, set: session.activeSet)
            }
            .frame(height: small ? 36 : 42)
        }
    }

    private func focus(_ field: WorkoutSession.Field) {
        guard session.editingField != field else { return }
        if let warm = session.warmupFocus {
            session.focusWarmup(warm.index, field, lift: warm.lift)
        } else if let drop = session.dropFocus {
            session.focusDrop(drop.id, field, lift: drop.lift)
        } else { session.focus(session.activeSet, field) }
    }

    /// Non-uniform racks and plates may make a step differ from the nominal
    /// increment. Preview the same operation as the session's key handler.
    private func weightChange(up: Bool) -> String {
        let weight = session.activeWeight
        let next = WorkoutSession.nudged(weight, up: up, session.lift)
        guard next != weight else { return "0" }
        return (next > weight ? "+" : "−") + Units.gap(next, weight)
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
            .transition(toastArrival)
        } else if let message = session.layoutUndoNotice {
            Text(message)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g2)
                .background(BruutColor.raised, in: .rect(cornerRadius: 12))
                .alignmentGuide(.top) { [gap = Space.g2] d in d[.bottom] + gap }
                .allowsHitTesting(false)
                .accessibilityIdentifier("layoutUndoNotice")
                .onAppear { AccessibilityNotification.Announcement(message).post() }
                .transition(toastArrival)
        }
    }

    private var toastArrival: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.opacity.combined(with: AnyTransition.offset(y: 6))
    }

    /// The plates panel takes the pad's place while a bar's or dumbbell's
    /// weight is being set.
    private var loadShown: Bool {
        loadOpen && padVisible && session.editingField == .weight && LoadDock.docks(session.lift.equipment)
    }

    private var loadPanel: some View {
        let kit = LoadDock.title(session.lift.equipment).uppercased()
        return VStack(spacing: 0) {
            if let end = session.restEndsAt {
                LgrRestLine(end: end, total: session.restTotal, gutter: LgrLook.gutter,
                            hint: loadFromRow ? "Closes the plate panel" : "Returns to the number pad") { closeLoad() }
            }
            LoadDock(lift: session.lift, weight: session.activeWeight,
                     title: kit + keypadTitle.dropFirst("WEIGHT".count), small: screenHeight < 700,
                     use: { useLoad($0) }, close: { closeLoad() })
                .id(focusTarget)
        }
    }

    /// The pad's way in: what's on the bar, or the kit's name beside the keys.
    private func loadKey(_ words: String, id: String) -> some View {
        Button {
            focus(.weight)
            withAnimation(padAnimation) { loadOpen = true }
        } label: {
            HStack(spacing: 6) {
                LoadGlyph(equipment: session.lift.equipment, size: 16)
                Text(words).font(BruutFont.text(13, .bold, typeSize)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
                BruutGlyphView(glyph: .chevron, size: 9, color: BruutColor.grey2).rotationEffect(.degrees(-90))
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule().fill(BruutColor.raised))
            .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1).allowsHitTesting(false) }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("\(LoadDock.title(session.lift.equipment)), \(LoggerStyle.load(session.lift, session.activeWeight))")
        .accessibilityHint("Shows what to load")
        .accessibilityIdentifier(id)
    }

    /// The lift's Plates row, or ••• › Plates: the panel on the set that's
    /// next. With every set in, or on other kit, the full page.
    private func openLoad(row i: Int) {
        adopt(i)
        guard LoadDock.docks(session.lift.equipment), let next = session.openSet else {
            showsLoadDetail = true
            return
        }
        let padUp = padVisible
        if !padUp || session.editingField != .weight { session.focus(next, .weight) }
        loadFromRow = !padUp
        withAnimation(padAnimation) {
            padShown = true
            loadOpen = true
        }
    }

    private func useLoad(_ weight: Int) {
        if weight != session.activeWeight { session.pickWeight(weight, carryForward: false) }
        Feel.entered()
        closeLoad()
    }

    private func closeLoad() {
        if loadFromRow {
            hidePad()
        } else {
            withAnimation(padAnimation) { loadOpen = false }
        }
    }

    /// The banner opens the complete record.
    private func openRecordBanner() {
        guard let moment = session.openRecordBanner() else { return }
        openRecord = moment
    }

    /// A tap on a record's own line: the same page, for as long as the
    /// workout runs.
    private func showRecord(_ set: UUID, of lift: Lift) {
        guard let moment = session.openRecord(of: set, in: lift) else { return }
        openRecord = moment
    }

    private func finishTapped() {
        guard !session.logLocked else { return }
        hidePad()
        if session.finishNeedsConfirm { confirmFinish = true } else { session.finish() }
    }

    /// A lift from the strip or the dock: it becomes current and its top
    /// comes up, even when it already was the current one.
    private func selectLift(_ i: Int) {
        hidePad()
        let same = i == session.liftIndex
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.select(i) }
        if same { revealSet() }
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

    /// Swipe to remove: the pad goes first, since the rows below move up.
    /// The Undo toast follows.
    private func removeSet(_ n: Int, of id: String) {
        hidePad()
        withAnimation(still ? nil : BruutSpring.settle) { _ = session.removeSet(n, from: id) }
    }

    /// Set n dragged onto the set above (or its menu): a drop set of it.
    private func makeDrop(_ n: Int, of id: String) {
        hidePad()
        withAnimation(still ? nil : BruutSpring.settle) { _ = session.makeDrop(n, of: id) }
    }

    private func removeDrop(_ drop: UUID, of id: String) {
        hidePad()
        withAnimation(still ? nil : BruutSpring.settle) { session.removeDrop(drop, lift: id) }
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
            loadOpen = false
            loadFromRow = false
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
            let detail = lift.map { l in set.map { "\(HomeLiftName.shown(l.name)) · \(WorkoutSession.setLine($0, lift: l))" } ?? HomeLiftName.shown(l.name) }
            NoteSheet(title: title, detail: detail, initial: set?.note, stopID: id, draftOnly: set?.done != true) { text in
                session.setNote(text, lift: id, row: row)
            }
        case .workout:
            NoteSheet(title: "Workout note", detail: session.title, initial: session.workoutNote, stopID: session.stopCandidate) { text in
                session.setWorkoutNote(text)
            }
        }
    }

    /// The wide key walks the row's fields, then logs the row (a working
    /// set, a warm-up or a drop set) and puts the pad away; the rest starts
    /// as it does from the tick. The green tick undoes it, but not in the
    /// first moment (`PadLog`).
    private func padKey(_ key: String) {
        switch key {
        case "hide":
            session.saveNow()
            if !session.draftSaveFailed { hidePad() }
        case "next":
            let row = focusTarget
            switch session.padAdvance() {
            case .logged:
                padLog = row.map { PadLog(row: $0) }
                hidePad()
            case .closed: hidePad()
            case .moved, .waiting: break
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

/// One open lift, or just its table when shown inside the done box.
private struct LiftSection: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let index: Int
    let lift: Lift
    let inCard: Bool
    /// The pad is up over the current set.
    let editing: Bool
    @Binding var warmupsOpen: Bool
    @Binding var swiped: UUID?
    /// Bring the current lift into focus before a row acts.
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
    /// The ••• page's Plates and Reorder lifts.
    let openPlates: () -> Void
    let reorder: () -> Void
    /// A set's note (its hold menu, or its note line), and the workout's.
    let editNote: (Int) -> Void
    let editDropNote: (UUID) -> Void
    let editWorkoutNote: () -> Void
    /// A record, from its row: the set's id.
    let openRecord: (UUID) -> Void
    /// The set row a dragged set is over, to show it will land there.
    @State private var dropOver: UUID?
    @State private var showShorter = false
    @State private var noTrialAvailable = false
    /// The ••• page, and what it picked.
    @State private var showsOptions = false
    @State private var picked: LgrLiftOptionsPage.Pick?
    /// Reps and rest from the ••• menu: the same sheet as its button.
    @State private var progressionRoute: RepStyleRoute?
    /// The lift's rest page, from its rest chip or "···" › Rest.
    @State private var showsRest = false

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var current: Bool { index == session.liftIndex }
    private var list: [SetEntry] { session.sets[lift.id] ?? [] }

    /// The zoom source for a lift's sheet: its name for History, its
    /// drawing for How to.
    static func zoomID(_ lift: Lift, _ pane: LiftDetailSheet.Pane) -> String {
        "\(lift.id).\(pane.rawValue)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !inCard, let p = session.partner(of: lift.id), p.isFirst {
                // "⇅ Superset · rest 1:30 after both", over A1.
                Label("Superset · rest \(TimeInterval(session.restAfter(p.other)).clock) after both",
                      systemImage: "arrow.up.arrow.down")
                    .font(BruutFont.text(13, .semibold, typeSize))
                    .foregroundStyle(BruutColor.grey1)
                    .padding(.horizontal, LgrLook.gutter)
                    .padding(.top, 14)
                    .accessibilityIdentifier(tagged("supersetLine", lift, current))
            }
            if !inCard { header }
            table.padding(.top, 10)
            if !inCard { footer }
            if let target = session.missingTarget(for: lift) {
                Button("Replace planned set \(target.number)") {
                    session.replacePlannedSet(target.id, for: lift)
                }
                .accessibilityHint("Adds the original target as an unlogged set. Extra sets stay separate.")
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            }
        }
        // A superset's two lifts hang off one 3 pt grey rail at the left.
        .overlay(alignment: .leading) {
            if !inCard, session.partner(of: lift.id) != nil {
                Rectangle().fill(BruutColor.grey3).frame(width: 3)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .disabled(!session.canLog(lift.id))
        .alert("No matching rest trial", isPresented: $noTrialAvailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("There isn’t enough comparable work for a trial with this setup. Your current timer stays the same.")
        }
        .fullScreenCover(isPresented: $showShorter) {
            ShorterTodaySheet().bruutSheet([.medium, .large])
        }
        .sheet(item: $progressionRoute) { edit in
            RepStyleRouteSheet(edit: edit, lift: lift) { progressionRoute = nil }
        }
        .fullScreenCover(isPresented: $showsRest) {
            LiftRestPage(lift: lift, seconds: session.restAfter(lift.id))
                .environment(session)
        }
        .fullScreenCover(isPresented: $showsOptions, onDismiss: runPicked) {
            LgrLiftOptionsPage(lift: lift, index: index, current: current) { picked = $0 }
                .environment(session)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Header

    /// A lift (notes §1): the glyph in an outlined tile, the name, "···";
    /// then one line of chips: rest, the bar, the plates (or the rack, or
    /// the stack). Nothing else sits between the chips and set 1: a record
    /// is said under its own row.
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                artTile
                Button { openDetail(.history) } label: {
                    Text.tight(HomeLiftName.shown(lift.name), -0.035 * nameSize)
                        .font(BruutFont.wide(nameSize, typeSize))
                        .foregroundStyle(BruutColor.text).multilineTextAlignment(.leading)
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .contentShape(.rect)
                }
                .pressFeel()
                .matchedTransitionSource(id: Self.zoomID(lift, .history), in: detailZoom)
                .accessibilityLabel("\(HomeLiftName.shown(lift.name)): history, records and how to")
                .accessibilityIdentifier(tagged("liftTitle", lift, current))
                if let tag = pairTag {
                    Text(tag)
                        .font(BruutFont.text(11, .bold, typeSize))
                        .foregroundStyle(BruutColor.grey1)
                        .padding(.horizontal, 6).frame(height: 20)
                        .background(BruutColor.raised, in: .rect(cornerRadius: 6))
                        .accessibilityLabel("Superset \(tag)")
                }
                liftMenu
            }
            .loggerFrame("name-\(lift.id)")
            chips
                .padding(.top, 10)
                .loggerFrame("meta-\(lift.id)")
            if current, RestPolicy.hints, session.canLog(lift.id), !session.skipped.contains(lift.id),
               !session.draftSaveFailed, !session.finishPending, let request = session.prescriptions[lift.id],
               let agreement = CoachFacts.totalAgreement(request) {
                Text(agreement)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityIdentifier(tagged("totalAgreement", lift, current))
            }
            // A warning the logger can't keep quiet: history changed under
            // the plan, so these numbers are the routine's, not progression's.
            if !session.started(lift.id), session.prescriptions[lift.id]?.temporary == true,
               let note = session.targetNotes[lift.id] {
                Text(note)
                    .font(BruutFont.text(13, .medium, typeSize)).foregroundStyle(BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .loggerFrame("reason-\(lift.id)")
                    .accessibilityIdentifier(tagged("targetReason", lift, current))
            }
            if current, TrainingMode.featuresOn {
                if session.prescriptions[lift.id]?.shortenedBy != nil {
                    Text("One fewer set today. Your original targets are saved.")
                        .font(.footnote).fixedSize(horizontal: false, vertical: true)
                    if session.canUndoShorter {
                        Button("Undo shorter day") { session.undoShorterToday() }
                            .frame(minHeight: 44)
                    }
                }
                if !session.started(lift.id), let help = session.plateauSuggestion(for: lift) {
                    PlateauActionView(session: session, lift: lift, help: help)
                } else if let trial = session.prescriptions[lift.id]?.plateau,
                          trial.choice == .accepted, trial.outcome == nil, session.trialIsCurrent(lift.id) {
                    ActiveTrialView(session: session, lift: lift, trial: trial)
                }
            }
        }
        .padding(.horizontal, LgrLook.gutter)
        .padding(.top, 14)
        .accessibilityAction(named: "Move up") { if index > 0 { move(-1) } }
        .accessibilityAction(named: "Move down") { if index < session.lifts.count - 1 { move(1) } }
    }

    /// "A1" or "A2" in a superset.
    private var pairTag: String? {
        session.partner(of: lift.id).map { $0.isFirst ? "A1" : "A2" }
    }

    /// One line of chips: rest (first, the one changed most; not on A1 of
    /// a superset, which rests after the round), then the kit.
    private var chips: some View {
        _ = session.kitRevision
        let row = list.first(where: { !$0.done }) ?? list.first
        let editingRow = current && editing && session.warmupFocus == nil && session.dropFocus == nil
            ? session.currentSets[safe: session.activeSet] : nil
        let weight = editingRow?.weight ?? row?.weight ?? lift.today
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                if pairTag != "A1" {
                    LgrChip(text: TimeInterval(session.restAfter(lift.id)).clock, symbol: "timer") {
                        showsRest = true
                    }
                    .accessibilityLabel("Rest \(TimeInterval(session.restAfter(lift.id)).clock)")
                    .accessibilityHint("Opens this lift’s rest")
                    .accessibilityIdentifier(tagged("liftRest", lift, current))
                }
                switch lift.equipment {
                case .barbell:
                    let bar = LiftBars.bar(for: lift)
                    LgrChip(text: "\(bar.name) \(Plates.text(bar.weight))", symbol: "arrow.left.and.right", action: openPlates)
                        .accessibilityIdentifier(tagged("liftBar", lift, current))
                    LgrChip(text: PadLoadLine.chip(PadLoadLine.load(lift: lift, weight: weight)), symbol: "circle.circle",
                            action: openPlates)
                        .accessibilityLabel("Plates, \(PadLoadLine.words(PadLoadLine.load(lift: lift, weight: weight)))")
                        .accessibilityIdentifier(tagged("liftLoad", lift, current))
                case .dumbbell:
                    LgrChip(text: "Dumbbells", symbol: "dumbbell", action: openPlates)
                        .accessibilityIdentifier(tagged("liftLoad", lift, current))
                case .bodyweight, .band:
                    LgrChip(text: "Body weight", symbol: "figure.stand", action: nil)
                case .machine, .cable:
                    let step = Units.current == .kg
                        ? Plates.text(lift.equipment == .cable ? Loading.cableStepKg : Loading.machineStepKg)
                        : "\(lift.equipment == .cable ? Loading.cableStep : Loading.machineStep)"
                    LgrChip(text: "Stack · \(step) \(Units.current.symbol) steps", symbol: "square.stack", action: nil)
                default:
                    LgrChip(text: lift.kitLabel, symbol: nil, action: nil)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
    }

    /// "Up 5 lb. Last time was 180 × 8.": the first sentence white.
    static func sentence(_ note: String) -> TileWords {
        guard let cut = note.range(of: ". ") else { return TileWords([.bold(note)]) }
        return TileWords([.bold(String(note[..<cut.upperBound]).trimmingCharacters(in: .whitespaces)),
                          .plain(" " + String(note[cut.upperBound...]))])
    }

    /// The lift drawn on a 40 pt tile: the current one plays its rep, the
    /// others hold the middle pose. Lifts without a drawing show their kit.
    private var artTile: some View {
        Button { openDetail(.how) } label: {
            // The lift's glyph in a 36 pt outlined tile (notes §1).
            BruutLiftIcon(key: BruutIcons.key(lift: lift.name), size: 22, color: BruutColor.text, centred: true)
                .frame(width: 36, height: 36)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(BruutColor.text.opacity(0.16), lineWidth: 1)
                }
                .contentShape(.rect)
        }
        .pressFeel()
        .matchedTransitionSource(id: Self.zoomID(lift, .how), in: detailZoom)
        .hitSlop44()
        .accessibilityLabel("How to do \(HomeLiftName.shown(lift.name))")
        .accessibilityIdentifier(tagged("liftArt", lift, current))
    }

    /// Long names step down so they keep one line where they can.
    private var nameSize: CGFloat {
        HomeLiftName.shown(lift.name).count > 18 ? 16 : 18
    }

    /// The lift's "···" (notes §1 menus): Swap lift, Note for this lift,
    /// Bar ›, Rest ›; then Reorder lifts, End this lift, Skip this lift; and
    /// More options, the full page with everything else (warm-ups,
    /// superset, targets, how to, history).
    private var liftMenu: some View {
        Menu {
            Section {
                Button { swap() } label: { Label("Swap lift", systemImage: "arrow.left.arrow.right") }
                    .disabled(!session.canSwap(lift.id))
                Button { editLiftNote() } label: { Label("Note for this lift", systemImage: "doc.text") }
                if lift.equipment == .barbell {
                    Button { openPlates() } label: {
                        Label("Bar · \(LiftBars.bar(for: lift).name) \(Plates.text(LiftBars.bar(for: lift).weight))",
                              systemImage: "arrow.left.and.right")
                    }
                }
                if pairTag != "A1" {
                    Button { showsRest = true } label: {
                        Label("Rest · \(TimeInterval(session.restAfter(lift.id)).clock)", systemImage: "timer")
                    }
                }
            }
            Section {
                if session.lifts.count > 1 {
                    Button { reorder() } label: { Label("Reorder lifts", systemImage: "arrow.up.arrow.down") }
                }
                Button { session.stopExercise(lift.id) } label: { Label("End this lift", systemImage: "forward.end") }
                    .disabled(!session.liveState.canCue(lift.id))
                Button { skip() } label: { Label("Skip this lift", systemImage: "arrow.uturn.down") }
                    .disabled(!session.canLog(lift.id))
            }
            Section {
                Button { showsOptions = true } label: { Label("More options", systemImage: "ellipsis") }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(BruutFont.text(15, .bold, typeSize))
                .foregroundStyle(BruutColor.grey1)
                .frame(width: 36, height: 36)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .menuOrder(.fixed)
        .accessibilityLabel("\(HomeLiftName.shown(lift.name)) options")
        .accessibilityIdentifier(tagged("liftMenu", lift, current))
    }

    /// The note goes on the lift's next set (or its last, once all are in).
    private func editLiftNote() {
        let n = list.firstIndex(where: { !$0.done }) ?? max(0, list.count - 1)
        editNote(n)
    }

    /// What the ••• page picked, once it has gone.
    private func runPicked() {
        guard let p = picked else { return }
        picked = nil
        switch p {
        case .progression: progressionRoute = RepStyleRoute(lift, in: session)
        case .swap: swap()
        case .note: editWorkoutNote()
        case .plates: openPlates()
        case .targets: openTargets()
        case .how: openDetail(.how)
        case .history: openDetail(.history)
        case .reorder: reorder()
        case .shorter: showShorter = true
        case .skip: skip()
        case .end: session.stopExercise(lift.id)
        }
    }

    // MARK: Sets

    /// SET · LAST · LB · REPS · ✓, the warm-up row when there are
    /// warm-ups and no working set is in yet, then one row per set (swipe
    /// left to remove; long-press and drag onto the set above to make it a
    /// drop set), each set's drop sets right under it.
    private var table: some View {
        let sets = list
        let warm = session.warmupRows(for: lift)
        // The pad on a warm-up or a drop set outlines that, not the set the dock logs.
        let editingSets = editing && session.warmupFocus == nil && session.dropFocus == nil
        let children = Dictionary(grouping: session.drops[lift.id] ?? [], by: \.parent)
        let joins = doneJoins(groups: children, warm: warmupsOpen || !warm.suggested ? warm.rows : [])
        return VStack(spacing: 0) {
            SetHeader(lift: lift, current: current).loggerFrame("heads-\(lift.id)")
            if !warm.rows.isEmpty {
                WarmupSection(lift: lift, current: current, rows: warm.rows, suggested: warm.suggested,
                              joins: joins, open: $warmupsOpen, swiped: $swiped, editing: editing, adopt: adopt, onEdit: showPad)
                    .transition(.opacity)
            }
            ForEach(Array(sets.enumerated()), id: \.element.id) { i, set in
                setBlock(i, set, sets: sets, joins: joins, children: children[set.id] ?? [], editing: editingSets && current)
            }
        }
        // Taps between the rows' controls keep the pad up.
        .contentShape(.rect)
        .onTapGesture {}
        .animation(still ? nil : BruutSpring.settle, value: session.activeSet)
        .animation(still ? nil : BruutSpring.settle, value: sets.count)
        .animation(still ? nil : BruutSpring.settle, value: session.drops[lift.id]?.count ?? 0)
        .animation(still ? nil : BruutSpring.settle, value: recordID)
    }

    /// The lift's last record of the day: its row says what it beat.
    private var recordID: UUID? {
        session.recoveryConflict ? nil : list.last(where: { $0.isRecord && $0.done })?.id
    }

    /// Which logged rows touch another, in the order they're on the page.
    private func doneJoins(groups: [UUID: [DropEntry]], warm: [WarmupEntry]) -> [UUID: DoneRun.Edge] {
        var rows: [(id: UUID, done: Bool)] = warm.map { (id: $0.id, done: $0.done) }
        for set in list {
            rows.append((id: set.id, done: set.done))
            rows += (groups[set.id] ?? []).map { (id: $0.id, done: $0.done) }
        }
        return DoneRun.edges(rows)
    }

    private var rowTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.move(edge: .leading).combined(with: AnyTransition.opacity)
    }

    /// One working set, then its drop sets.
    @ViewBuilder
    private func setBlock(_ i: Int, _ set: SetEntry, sets: [SetEntry], joins: [UUID: DoneRun.Edge],
                          children: [DropEntry], editing rowEditing: Bool) -> some View {
        SwipeToRemove(id: set.id, enabled: WorkoutSession.canRemove(from: sets), open: $swiped,
                      label: "Remove set \(i + 1)", onRemove: { remove(i) }) {
            SetRow(lift: lift, current: current, inCard: inCard, index: i, set: set,
                   edge: joins[set.id] ?? .init(), editing: rowEditing,
                   canDrop: DropSets.canMake(i, in: sets), landing: dropOver == set.id,
                   recordWords: set.id == recordID ? session.recordWords(i, lift: lift) : nil,
                   adopt: adopt, onEdit: showPad, makeDrop: { makeDrop(i) }, editNote: { editNote(i) },
                   openRecord: set.id == recordID ? { openRecord(set.id) } : nil)
        }
        .loggerFrame(LoggerID.row(lift.id, i))
        .loggerFrame(set.done ? "band-\(set.id)" : nil)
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
        ForEach(Array(children.enumerated()), id: \.element.id) { k, drop in
            SwipeToRemove(id: drop.id, enabled: true, open: $swiped, label: "Remove drop set \(DropSets.label(k))",
                          onRemove: { removeDrop(drop.id) }) {
                DropRow(lift: lift, current: current, parent: set, parentIndex: i, k: k, drop: drop,
                        edge: joins[drop.id] ?? .init(), inCard: inCard,
                        editing: editing, adopt: adopt, onEdit: showPad, editNote: { editDropNote(drop.id) })
            }
            .loggerFrame(LoggerID.drop(lift.id, drop.id))
            .id(LoggerID.drop(lift.id, drop.id))
            .transition(rowTransition)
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
        Button {
            withAnimation(still ? nil : BruutSpring.settle) { session.addSet(to: lift.id) }
        } label: {
            Label("Add set", systemImage: "plus")
                .font(BruutFont.text(15, .semibold, typeSize))
                .foregroundStyle(BruutColor.text)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(Capsule().fill(BruutColor.chip))
                .contentShape(.capsule)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel("Add a set to \(HomeLiftName.shown(lift.name))")
        .accessibilityIdentifier(tagged("addSet", lift, current))
        .loggerFrame("add-\(lift.id)")
        .padding(.horizontal, LgrLook.gutter).padding(.top, 10)
    }
}

enum LoggerStyle {
    static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    // The Bruut palette (BruutTokens), under the names the logger's pages
    // already use.
    static let secondary = BruutColor.grey2
    static let card = BruutColor.surface
    static let raised = BruutColor.raised
    static let raisedLine = BruutColor.rim2
    static let line = BruutColor.hair
    static let field = BruutColor.key
    static let tick = BruutColor.text.opacity(0.62)
    static let track = BruutColor.track
    static let number = Font.custom(AheadFont.bold, size: 20, relativeTo: .title3)
    static let caps = Font.caption2.weight(.bold)

    static func load(_ lift: Lift, _ weight: Int) -> String {
        switch lift.equipment {
        case .barbell:
            let bar = LiftBars.bar(for: lift).weight
            let empty = Units.pounds(bar)
            if weight == empty { return "Bar only" }
            let plates = Loading.perSide(weight, bar: bar)
            if weight > empty, plates.left == 0, !plates.list.isEmpty {
                return "\(Plates.line(plates.list)) \(Units.current.symbol) a side"
            }
            return lift.weightText(weight)
        case .machine, .cable: return "Pin at \(Units.text(weight))"
        default: return lift.weightText(weight)
        }
    }

    static func last(_ row: SetEntry, _ lift: Lift) -> (label: String, value: String)? {
        guard row.hasLast else { return nil }
        if lift.isTimedHold { return ("LAST", "\(row.prevReps) sec") }
        let number = lift.unilateral ? "\(row.prevReps)/\(row.prevRight ?? row.prevReps)" : "\(row.prevReps)"
        let value = lift.equipment.hasWeight ? "\(Units.number(row.prevWeight)) × \(number)" : "\(number) reps"
        return ("LAST", value)
    }

    static func result(_ set: SetEntry, _ lift: Lift) -> String {
        if lift.isTimedHold { return "\(set.reps) sec" }
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        let weight = RecordWording.markedWeight(set, lift: lift)
        return lift.equipment.hasWeight ? "\(weight) × \(reps)" : "\(reps) reps"
    }

    /// A logged row is solid emerald, a record's too (app-v1, set tick B:
    /// the medal tells a record, not the fill).
    static func fill(record: Bool, inCard: Bool, bright: Bool) -> Color {
        BruutColor.green
    }
}

/// Logged sets stay green. There is no moving edge beneath the type.
private struct LoggedBand: View {
    let done: Bool
    let edge: DoneRun.Edge

    var body: some View {
        Rectangle()
            .fill(done ? BruutColor.green : Color.clear)
            .padding(.vertical, 0.5)
            .transaction { $0.animation = nil }
            .allowsHitTesting(false)
    }
}

/// The line under the row that set a record, apart from its drawing.
nonisolated enum RecordLine {
    static let height: CGFloat = 30
    /// In gold.
    static let lead = "New record"
    /// " · est. max 276, was 270"; nothing when history can't say.
    static func rest(_ words: String) -> String { words.isEmpty ? "" : " · " + words }
    static func spoken(_ words: String) -> String { words.isEmpty ? lead : lead + ", " + words }
}

/// Whether a record's words can be read where they are: they are the foot of
/// its row, under the numbers and any note.
nonisolated enum RecordSeen {
    /// The words' line.
    static let line: CGFloat = RecordLine.height

    /// `row` in the list, and the part of the list that shows: `height`
    /// points from `top`. A row not measured yet counts as seen, so nothing
    /// flashes up while the list arrives.
    static func hidden(row: CGRect?, top: CGFloat, height: CGFloat) -> Bool {
        guard let row, height > 0 else { return false }
        return row.maxY - line < top || row.maxY > top + height
    }
}

/// Where the list's rows are, and the row it last came to rest on.
private final class LoggerPlaces {
    var frames: [String: CGRect] = [:]
    var rested: (key: String, frame: CGRect)?

    /// Whether the row in view has a new place in `new` that the list
    /// should follow.
    func strayed(_ key: String, in new: [String: CGRect]) -> Bool {
        guard let now = new[key], frames[key] != now else { return false }
        guard let rested, rested.key == key else { return true }
        return LoggerScroll.strays(from: rested.frame, to: now)
    }
}

/// The set table's columns (build 29, the owner's even grid): SET is
/// narrow and fixed, LAST is fixed at the width of its widest real
/// value ("1,000 × 12", "102.5 × 10"), the tick is fixed at the end so the
/// thumb learns one spot, and the rest of the row is shared evenly by the
/// weight and the reps. Every value is centred
/// under its header, and the header over its column, so the header row
/// and every row (open, emerald, record) put each column in one place.
enum SetGrid {
    /// SET: the set number, or a record's medal.
    static let badge: CGFloat = 30
    /// The record's medal beside the set number: the smallest with its star.
    static let medal: CGFloat = 14
    /// LAST: sized for "1,000 × 12" in 15 pt tabular figures.
    static let previous: CGFloat = 92
    /// The widest a weight box grows in its column, and a reps box.
    static let box: CGFloat = 80
    static let reps: CGFloat = 80
    /// A one-side lift's boxes: weight, L and R.
    static let sideWeight: CGFloat = 64
    static let side: CGFloat = 60
    /// Bodyweight's one reps box.
    static let soloReps: CGFloat = 96
    /// The tick keeps one place at the row's end on every lift, wide enough
    /// for the next set's 44 pt box.
    static let tick: CGFloat = 56
    static let height: CGFloat = LgrLook.box
    /// The row, and how tall its boxes, last time's numbers and the tick
    /// take a tap: they're drawn 36 pt, too short to hit on their own.
    static let rowHeight: CGFloat = LgrLook.row
    static let inset: CGFloat = LgrLook.gutter
    /// Words under a row (a record's, a note) start where the lift's name
    /// does: past the margin, its 36 pt drawing and the 10 pt after it.
    static let words: CGFloat = LgrLook.gutter + 36 + 10
    /// The space between a box and its column's edge.
    static let boxInset: CGFloat = 3

    static func gap(_ oneSide: Bool) -> CGFloat { oneSide ? 4 : 6 }

    /// The flexible columns after SET and LAST: weight (when the kit
    /// has one) and reps (L and R on a one-side lift).
    static func flexColumns(hasWeight: Bool, oneSide: Bool) -> Int {
        (hasWeight ? 1 : 0) + (oneSide ? 2 : 1)
    }

    /// Each column's centre, from the row's leading edge, for a row of
    /// `width` (insets included). The header and the rows are laid out the
    /// same way, so this is where both draw every column.
    static func centres(width: CGFloat, hasWeight: Bool, oneSide: Bool) -> [CGFloat] {
        let inner = width - 2 * inset
        let flex = max(0, inner - badge - previous - tick) / CGFloat(flexColumns(hasWeight: hasWeight, oneSide: oneSide))
        var x = inset
        var out = [x + badge / 2]
        x += badge
        out.append(x + previous / 2)
        x += previous
        for _ in 0..<flexColumns(hasWeight: hasWeight, oneSide: oneSide) {
            out.append(x + flex / 2)
            x += flex
        }
        out.append(x + tick / 2)
        return out
    }
}

extension View {
    /// One of the set table's even columns: its content centred.
    func setColumn() -> some View { frame(maxWidth: .infinity, alignment: .center) }
    /// The tick's fixed column at the row's end.
    func tickColumn() -> some View { frame(width: SetGrid.tick, alignment: .center) }
}

/// SET · LAST · LB · REPS · ✓ in small grey caps, with the unit said
/// once here instead of on every row: LB EA for a pair, LB ASSIST, +LB,
/// and no weight column for plain bodyweight. Each header is centred over
/// its column. At accessibility text sizes the rows label their own boxes,
/// so the header goes.
private struct SetHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift
    /// The current lift's header reads "setHead-reps"; the others carry
    /// their lift's id, like the rows under them.
    let current: Bool

    var body: some View {
        let one = lift.unilateral
        if !typeSize.isAccessibilitySize {
            HStack(spacing: 0) {
                Text("SET").frame(width: SetGrid.badge)
                    .accessibilityIdentifier(tagged("setHead-set", lift, current))
                Text("LAST").frame(width: SetGrid.previous)
                    .accessibilityIdentifier(tagged("setHead-previous", lift, current))
                if lift.equipment.hasWeight {
                    Text(lift.weightHeader).setColumn()
                        .accessibilityIdentifier(tagged("setHead-weight", lift, current))
                }
                if one {
                    Text("L").setColumn().accessibilityIdentifier(tagged("setHead-reps", lift, current))
                    Text("R").setColumn().accessibilityIdentifier(tagged("setHead-repsRight", lift, current))
                } else {
                    Text(lift.isTimedHold ? "SEC" : "REPS").setColumn().accessibilityIdentifier(tagged("setHead-reps", lift, current))
                }
                BruutGlyphView(glyph: .check, size: 12, color: BruutColor.grey2).tickColumn()
                    .accessibilityIdentifier(tagged("setHead-check", lift, current))
            }
            .multilineTextAlignment(.center)
            .font(BruutFont.text(11, .semibold, typeSize))
            .tracking(BruutFont.capsTracking)
            .foregroundStyle(BruutColor.grey2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, SetGrid.inset)
            .frame(minHeight: 30)
            // VoiceOver hears each box's own label; UI tests read the
            // header's frames to check the columns line up.
            .accessibilityElement(children: Motion.uiTesting ? .contain : .ignore)
            .accessibilityHidden(!Motion.uiTesting)
        }
    }
}

/// A later row becomes next on the first tap. A completed row undoes
/// its own log. The number and previous value keep their hold actions.
private struct SetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    let lift: Lift
    /// This lift is the one the dock and pad act on.
    let current: Bool
    let inCard: Bool
    let index: Int
    let set: SetEntry
    /// Logged rows touching this one.
    let edge: DoneRun.Edge
    /// The number pad is up, so the box it's filling in is outlined.
    let editing: Bool
    /// This set can become a drop set of the set above it.
    let canDrop: Bool
    /// The set below is being dragged over this one: it lands here.
    let landing: Bool
    /// What this record beat ("est. max 276, was 270"), on the lift's last
    /// record; empty when history can't say. Nil on every other row.
    let recordWords: String?
    /// Makes this row's lift current before the row acts.
    let adopt: () -> Void
    /// A box was tapped: bring the pad up.
    let onEdit: () -> Void
    /// Makes this set a drop set of the set above it.
    let makeDrop: () -> Void
    /// Opens the set's note.
    let editNote: () -> Void
    /// Opens the whole record: from the line under the lift's last record.
    let openRecord: (() -> Void)?
    /// Press and hold the weight to see it as a percent of your max.
    @State private var percentShown = false
    @Environment(\.lgrBreathe) private var breathe
    @Environment(\.padLog) private var padLog
    @State private var correction: LoggedSetCorrection?
    @State private var returnTo: (id: UUID, field: WorkoutSession.Field)?
    @FocusState private var keyFocus: WorkoutSession.Field?
    #if os(iOS)
    @AccessibilityFocusState(for: .voiceOver) private var spokenFocus: WorkoutSession.Field?
    #endif

    private func moveFocus(to field: WorkoutSession.Field) {
        keyFocus = field
        #if os(iOS)
        spokenFocus = field
        #endif
    }

    private func returnFromCorrection() {
        defer { returnTo = nil }
        guard let target = returnTo, set.done, target.id == set.id,
              session.sets[lift.id]?[safe: index]?.id == target.id else { return }
        moveFocus(to: target.field)
    }

    /// What a dragged set carries: its id, marked so nothing else dropped
    /// on a row (a lift from the strip) is taken for a set.
    static func payload(_ id: UUID) -> String { "bruut-set:\(id.uuidString)" }

    static func draggedSet(_ payload: String) -> UUID? {
        let mark = "bruut-set:"
        guard payload.hasPrefix(mark) else { return nil }
        return UUID(uuidString: String(payload.dropFirst(mark.count)))
    }

    private var active: Bool { current && session.openSet == index && !set.done }
    /// An open set above the one that's next: it was passed over.
    private var passed: Bool { current && !set.done && session.openSet.map { index < $0 } == true }
    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var oneSide: Bool { lift.unilateral }
    /// The next set stands taller than the rest (`LgrLook.nextRow`). At the
    /// accessibility sizes every row is already stacked and large.
    private var tall: Bool { active && !typeSize.isAccessibilitySize }
    private var rowHeight: CGFloat { tall ? LgrLook.nextRow : SetGrid.rowHeight }
    private var boxHeight: CGFloat { tall ? LgrLook.nextBox : SetGrid.height }
    private var numberSize: CGFloat {
        LgrLook.numberSize(next: tall, weight: lift.equipment.hasWeight ? Units.number(set.weight) : "", oneSide: oneSide)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Build 29 says each thing once: the row's numbers and LAST
            // already show plan against entry, so no caption repeats them.
            VStack(spacing: 0) {
                row
                // The set's note, under its numbers: tap to change it.
                if let note = set.note {
                    NoteLine(text: note, lines: 1, ink: set.done ? BruutColor.onGreen : nil) { editNote() }
                        .padding(.leading, SetGrid.words)
                        .padding(.trailing, SetGrid.inset)
                        .padding(.bottom, 4)
                        .accessibilityIdentifier(tagged("setNote-\(index)", lift, current))
                }
            }
            .background {
                LoggedBand(done: set.done, edge: edge)
                    .ignoresSafeArea(edges: inCard ? [] : .horizontal)
            }
            // Under the green, on the page's own surface: gold can't be read
            // on the logged row's fill.
            if let recordWords, let openRecord {
                recordLine(recordWords, open: openRecord)
                    .transition(.opacity)
            }
        }
        .onChange(of: padLog) { _, event in
            // Only the next live row should claim focus after a pad log.
            guard event != nil, active, !inCard, session.warmupFocus == nil, session.dropFocus == nil else { return }
            moveFocus(to: session.firstField)
        }
        .sheet(item: $correction, onDismiss: returnFromCorrection) { edit in
            LoggedSetEditor(edit: edit)
                .presentationDetents([.height(440), .large])
        }
    }

    /// "New record · est. max 276, was 270", under the row that set it, for
    /// the rest of the workout. A tap opens the whole record. The key is as
    /// wide as its words, so it never takes a tap from the tick above it.
    private func recordLine(_ words: String, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 6) {
                (Text(RecordLine.lead).fontWeight(.bold).foregroundStyle(BruutColor.gold)
                    + Text(RecordLine.rest(words)).foregroundStyle(BruutColor.grey1))
                    .font(BruutFont.text(13, .medium, typeSize)).monospacedDigit()
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                BruutEndChevron(size: 9, color: BruutColor.grey2)
            }
            .frame(minHeight: RecordLine.height)
            // 44 to tap: the 7 pt over it are the row's own slack under its
            // boxes, and the row under it keeps its own.
            .contentShape(Rectangle().inset(by: -(44 - RecordLine.height) / 2))
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel(RecordLine.spoken(words))
        .accessibilityHint("Opens the record")
        .accessibilityIdentifier(tagged("recordLine", lift, current))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, SetGrid.words)
        .padding(.trailing, SetGrid.inset)
    }

    private var row: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    HStack(spacing: SetGrid.gap(oneSide)) {
                        lead(prefix: "Last ")
                        check
                    }
                    HStack(spacing: SetGrid.gap(oneSide)) {
                        if lift.equipment.hasWeight { weightCell(wide: true) }
                        repsCells(wide: true)
                    }
                }
                .padding(.vertical, 6)
            } else {
                HStack(spacing: 0) {
                    lead(prefix: "")
                    if lift.equipment.hasWeight { weightCell(wide: false).setColumn() }
                    repsCells(wide: false)
                    check.tickColumn()
                }
            }
        }
        .padding(.horizontal, SetGrid.inset)
        .frame(minHeight: rowHeight)
        // The next set's row grows as the last one's gives way.
        .animation(still ? nil : BruutSpring.settle, value: active)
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
        let grid = !typeSize.isAccessibilitySize
        return HStack(spacing: grid ? 0 : SetGrid.gap(oneSide)) {
            badge
            previous(prefix: prefix)
                .frame(width: grid ? SetGrid.previous : nil)
                .frame(maxWidth: grid ? nil : .infinity)
        }
        .modifier(SetDrag(enabled: canDrop, payload: Self.payload(set.id),
                          title: "Make a drop set of set \(index)", action: makeDrop,
                          noteTitle: set.note == nil ? "Add note" : "Edit note", note: editNote))
    }

    /// The medal shares the margin, so every number keeps the same centre.
    private var badge: some View {
        Text("\(index + 1)")
            .font(BruutFont.text(15, .semibold, typeSize)).monospacedDigit()
            .foregroundStyle(set.done ? BruutColor.onGreen : active ? BruutColor.text : BruutColor.grey1)
            .frame(width: SetGrid.badge, height: SetGrid.height)
            .overlay(alignment: .leading) {
                if set.done, set.isRecord, !session.recoveryConflict {
                    // Build 32: the record's medal is gold again, as up to
                    // build 30. The row is solid emerald now, so the medal
                    // keeps a dark halo to read on it.
                    BruutMedal(size: SetGrid.medal, ring: BruutColor.onGreen)
                        .offset(x: -10).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if set.isRecord { openRecord?() } }
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier(tagged("setNumber-\(index)", lift, current))
            // The lift's last record is said by its line, not here as well.
            .accessibilityLabel(set.done && set.isRecord && recordWords == nil && !session.recoveryConflict ? "Set \(index + 1), new record"
                                : active ? "Set \(index + 1), next up" : "Set \(index + 1)")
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
                if index == 0, !set.hasLast, !session.started(lift.id) {
                    Text("first time").font(BruutFont.text(13, .semibold, typeSize))
                        .foregroundStyle(BruutColor.grey2)
                } else {
                    Text("–")
                        .font(BruutFont.text(15, .medium, typeSize))
                        .foregroundStyle(set.done ? BruutColor.onGreen : BruutColor.grey3)
                        .accessibilityLabel("No previous")
                }
            } else {
                Button {
                    guard !set.done else { return }
                    adopt()
                    session.fillFromLast(index)
                } label: {
                    Text(prefix + previousText)
                        .font(BruutFont.text(15, .medium, typeSize).monospacedDigit())
                        .multilineTextAlignment(align == .leading ? .leading : .center)
                        .foregroundStyle(set.done ? BruutColor.onGreen : BruutColor.grey2)
                        .animation(LgrLook.ink(done: set.done, reduceMotion: reduceMotion), value: set.done)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: SetGrid.rowHeight, alignment: align)
                        .contentShape(.rect)
                }
                // No tick on the press: copying the numbers already has one.
                .buttonStyle(PressFeel(ticks: false))
                .accessibilityLabel("Previous, \(previousSpoken)")
                .accessibilityIdentifier(tagged("previous-\(index)", lift, current))
                .accessibilityHint(set.done ? "" : "Copies it into set \(index + 1)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: SetGrid.height, alignment: align)
    }

    /// "70 × 10", "40 × 8/8", "12 reps". The unit lives in the header.
    private var previousText: String {
        if lift.isTimedHold { return "\(set.prevReps) seconds" }
        let hasWeight = lift.equipment.hasWeight
        let w = hasWeight ? "\(Units.number(set.prevWeight)) × " : ""
        if oneSide { return "\(w)\(set.prevReps)/\(set.prevRight ?? set.prevReps)" }
        return hasWeight ? "\(w)\(set.prevReps)" : "\(set.prevReps) reps"
    }

    private var previousSpoken: String {
        if lift.isTimedHold { return "\(set.prevReps) seconds" }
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
            cell("\(set.reps)", field: .reps, width: SetGrid.side, wide: wide, label: "L").setColumn()
            cell("\(set.repsRight ?? set.reps)", field: .repsRight, width: SetGrid.side, wide: wide, label: "R").setColumn()
        } else {
            cell("\(set.reps)", field: .reps, width: lift.equipment.hasWeight ? SetGrid.reps : SetGrid.soloReps,
                 wide: wide, label: lift.isTimedHold ? "SEC" : "REPS").setColumn()
        }
    }

    private var check: some View {
        Button {
            guard session.canLog(lift.id), let live = session.sets[lift.id]?[safe: index],
                  live.id == set.id, live.done == set.done else { return }
            if set.done, padLog?.ignoresUntick(of: LoggerID.row(lift.id, index)) == true { return }
            // An open set above the one that's next (another row was tapped
            // before it was logged) logs on its first tick; only a later set
            // waits for a second one.
            let shouldLog = active || set.done || passed
            adopt()
            guard session.lift.id == lift.id else { return }
            if shouldLog {
                _ = session.log(index)
                if set.done, session.currentSets[safe: index]?.done == false { session.focus(index, session.firstField) }
            } else {
                session.focus(index, session.firstField)
                Feel.selection()
            }
        } label: {
            LgrTick(done: set.done, next: active, side: tall ? LgrLook.nextTick : LgrLook.box, breathe: breathe)
                .frame(maxWidth: typeSize.isAccessibilitySize ? LgrLook.row : .infinity)
                .frame(height: rowHeight)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(set.done ? "Set \(index + 1) of \(HomeLiftName.shown(lift.name)) logged" : active || passed ? "Log set \(index + 1) of \(HomeLiftName.shown(lift.name))" : "Make set \(index + 1) of \(HomeLiftName.shown(lift.name)) next")
        .accessibilityHint(set.done ? "Tap to undo" : active || passed ? LoggerStyle.result(set, lift) : "Tap again to log")
        .accessibilityIdentifier(tagged("check-\(index)", lift, current))
    }

    /// An outlined box with the number centred. The box the pad is filling
    /// in gets a 2 pt white outline; a logged set's boxes lose theirs. At
    /// accessibility sizes the box fills half the row and says what it is.
    private func cell(_ text: String, field: WorkoutSession.Field, width: CGFloat, wide: Bool, label: String) -> some View {
        let focused = editing && active && session.field == field
        let rest: Color = contrast == .increased ? BruutColor.grey3 : Color.clear
        let outline: Color = focused ? BruutColor.text : set.done ? Color.clear : rest
        // Open boxes sit on the raised grey, the next set's on the key grey;
        // a logged set's numbers stand on its band with no box.
        let fill: Color = set.done ? .clear : active ? BruutColor.key : BruutColor.raised
        let name = field == .weight ? "weight" : field == .repsRight ? "repsRight" : "reps"
        return Button {
            if set.done {
                returnTo = (set.id, field)
                correction = LoggedSetCorrection(lift: lift, row: set, index: index, field: field)
                return
            }
            adopt()
            session.focus(index, field)
            onEdit()
        } label: {
            HStack(spacing: 6) {
                if wide, !label.isEmpty {
                    Text(label)
                        .font(BruutFont.text(11, .bold, typeSize))
                        .foregroundStyle(set.done ? BruutColor.onGreen : active ? BruutColor.grey1 : BruutColor.grey2)
                }
                Text(text)
                    .font(BruutFont.wide(numberSize, typeSize)).tracking(-0.6)
                    .monospacedDigit()
                    .foregroundStyle(set.done ? BruutColor.onGreen : active ? BruutColor.text : BruutColor.grey1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: wide ? .infinity : width)
            .frame(minHeight: wide ? 52 : boxHeight, maxHeight: wide ? nil : boxHeight)
            .background(fill, in: .rect(cornerRadius: LgrLook.corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LgrLook.corner, style: .continuous)
                    .strokeBorder(outline, lineWidth: focused ? 2 : 1)
            }
            .animation(LgrLook.ink(done: set.done, reduceMotion: reduceMotion), value: set.done)
            .padding(.horizontal, wide ? 0 : SetGrid.boxInset)
            .frame(minHeight: rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .focused($keyFocus, equals: field)
        #if os(iOS)
        .accessibilityFocused($spokenFocus, equals: field)
        #endif
        .accessibilityIdentifier(tagged("\(name)-\(index)", lift, current))
        .accessibilityLabel(field == .weight ? lift.weightText(set.weight) : field == .repsRight ? "\(text) reps right" : oneSide ? "\(text) reps left" : lift.isTimedHold ? "\(text) seconds" : "\(text) reps")
        .accessibilityHint(set.done ? "Edit this logged set without restarting rest." : "Opens the number pad")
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
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift
    /// The current lift: its controls keep their plain test names.
    let current: Bool
    let rows: [WarmupEntry]
    /// The suggestion, folded until opened; else rows added for this workout.
    let suggested: Bool
    let joins: [UUID: DoneRun.Edge]
    @Binding var open: Bool
    @Binding var swiped: UUID?
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void

    var body: some View {
        let done = rows.filter(\.done).count
        let gap = SetGrid.gap(lift.unilateral)
        VStack(spacing: 0) {
            if suggested {
                HStack(spacing: gap) {
                    Button {
                        withAnimation(reduceMotion || Motion.uiTesting ? nil : Motion.glide) { open.toggle() }
                    } label: {
                        HStack(spacing: gap) {
                            Text("W")
                                .font(BruutFont.wide(16, typeSize))
                                .foregroundStyle(BruutColor.text)
                                .frame(width: SetGrid.badge, height: SetGrid.height)
                                .background(BruutColor.key, in: .rect(cornerRadius: LgrLook.corner, style: .continuous))
                            Text(summary(done: done))
                                .font(BruutFont.text(15, .semibold, typeSize))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2)
                                .rotationEffect(.degrees(open ? -90 : 90))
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
                            .font(BruutFont.text(11, .bold, typeSize))
                            .foregroundStyle(BruutColor.grey2)
                            .frame(width: SetGrid.tick, height: SetGrid.height)
                            .contentShape(.rect)
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityLabel("Hide warm-ups")
                    .accessibilityIdentifier(tagged("hideWarmups", lift, current))
                }
                .padding(.horizontal, SetGrid.inset)
            }
            if open || !suggested {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, w in
                    SwipeToRemove(id: w.id, enabled: true, open: $swiped, label: "Remove warm-up \(i + 1)",
                                  onRemove: { withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { session.removeWarmup(i, from: lift.id) } }) {
                        WarmupSetRow(lift: lift, current: current, index: i, warmup: w,
                                     edge: joins[w.id] ?? .init(), editing: editing,
                                     adopt: adopt, onEdit: onEdit)
                    }
                    .loggerFrame(LoggerID.warmup(lift.id, i))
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
    @Environment(\.padLog) private var padLog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift
    let current: Bool
    let index: Int
    let warmup: WarmupEntry
    let edge: DoneRun.Edge
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var done: Bool { warmup.done }

    var body: some View {
        let oneSide = lift.unilateral
        // A change of bar or plates changes what the hint says.
        let _ = session.kitRevision
        let quiet = done ? BruutColor.onGreen : BruutColor.grey2
        let grid = !typeSize.isAccessibilitySize
        HStack(spacing: grid ? 0 : SetGrid.gap(oneSide)) {
            Text("W")
                .font(BruutFont.text(15, .semibold, typeSize))
                .foregroundStyle(quiet)
                .frame(width: SetGrid.badge, height: SetGrid.height)
                .accessibilityLabel("Warm-up \(index + 1)")
            Text(hint(lift))
                .font(BruutFont.text(13, .medium, typeSize))
                .foregroundStyle(quiet)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.75)
                // Centred under LAST, like the working sets.
                .multilineTextAlignment(grid ? .center : .leading)
                .frame(width: grid ? SetGrid.previous : nil)
                .frame(maxWidth: grid ? nil : .infinity, alignment: grid ? .center : .leading)
            if typeSize.isAccessibilitySize {
                HStack(spacing: 4) {
                    if lift.equipment.hasWeight {
                        box(Units.number(warmup.weight), field: .weight, width: SetGrid.box)
                        Text("×").foregroundStyle(quiet)
                    }
                    box("\(warmup.reps)", field: .reps, width: SetGrid.side)
                }
            } else {
                if lift.equipment.hasWeight {
                    box(Units.number(warmup.weight), field: .weight, width: oneSide ? SetGrid.sideWeight : SetGrid.box)
                        .setColumn()
                }
                box("\(warmup.reps)", field: .reps,
                    width: oneSide ? SetGrid.side : lift.equipment.hasWeight ? SetGrid.reps : SetGrid.soloReps)
                    .setColumn()
                // A warm-up has one reps box: R's column stays empty.
                if oneSide { Color.clear.frame(height: 1).setColumn().accessibilityHidden(true) }
            }
            Button {
                guard session.canLog(lift.id) else { return }
                if done, padLog?.ignoresUntick(of: LoggerID.warmup(lift.id, index)) == true { return }
                session.toggleWarmup(index, lift: lift.id)
            } label: {
                LgrTick(done: done, next: false)
                    .frame(width: grid ? SetGrid.tick : LgrLook.row)
                    .frame(height: SetGrid.rowHeight)
                    .contentShape(.rect)
            }
            .buttonStyle(LgrPress())
            .accessibilityLabel("Warm-up \(index + 1): \(spoken(lift))")
            .accessibilityAddTraits(done ? .isSelected : [])
            .accessibilityIdentifier(tagged("warmup-\(index)", lift, current))
        }
        .padding(.horizontal, SetGrid.inset)
        .frame(minHeight: SetGrid.rowHeight)
        .background { LoggedBand(done: done, edge: edge).ignoresSafeArea(edges: .horizontal) }
    }

    private func hint(_ lift: Lift) -> String {
        LoggerStyle.load(lift, warmup.weight)
    }

    private func spoken(_ lift: Lift) -> String {
        if lift.isTimedHold { return "\(warmup.reps) seconds" }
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
                .font(BruutFont.wide(LgrLook.number, typeSize)).tracking(-0.6)
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(done ? BruutColor.onGreen : BruutColor.grey1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: width).frame(height: SetGrid.height)
                .background(done ? Color.clear : BruutColor.raised, in: .rect(cornerRadius: LgrLook.corner, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LgrLook.corner, style: .continuous)
                        .strokeBorder(focused ? BruutColor.text : Color.clear, lineWidth: 2)
                }
                .animation(LgrLook.ink(done: done, reduceMotion: reduceMotion), value: done)
                .frame(height: SetGrid.rowHeight)
                .padding(.horizontal, SetGrid.boxInset)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(field == .weight ? "Warm-up \(index + 1) weight, \(lift.weightText(warmup.weight))" : lift.isTimedHold ? "Warm-up \(index + 1), \(text) seconds" : "Warm-up \(index + 1), \(text) reps")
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
        LgrPage(title: "Targets", back: "Done", backID: "targetsDone") {
            Text("Choose targets for \(HomeLiftName.shown(lift.name)). Logged sets stay as they are.")
                .lgrSub()
                .fixedSize(horizontal: false, vertical: true)
            if options.isEmpty {
                Text("Check the setup or edit open sets individually.").lgrSub()
            } else if let request = session.prescriptions[lift.id] {
                let original = request.targets.map(\.numbers)
                Text("Original targets · \(description(original))")
                    .lgrTitle()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("originalTargets")
                Text("A different target applies only today and won’t earn an increase.")
                    .lgrSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let mark = session.rotationOption(for: lift) {
                Button("Every other week? You earned \(Units.text(mark)) last time. Try it today?") {
                    guard session.rotationOption(for: lift) == mark else { return }
                    session.chooseTarget(.progress, for: lift.id)
                    dismiss()
                }
                .buttonStyle(LgrKey.plain())
                Text("For today only. Or keep the current targets.").lgrSub()
            }
            ForEach(options) { option in
                row(option, selected: option.choice == current)
            }
            if let note = session.targetNotes[lift.id] {
                Text(note)
                    .lgrSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
                    Text(option.choice.title).lgrTitle()
                    Text(numbers).lgrTitle().monospacedDigit()
                    Text(detail).lgrSub()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                BruutDoneDisc(size: 22)
                    .opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(BruutColor.surface, in: .rect(cornerRadius: BruutRadius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous)
                    .strokeBorder(selected ? BruutColor.text.opacity(0.62) : Color.clear, lineWidth: 1.5)
            }
            .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel("\(option.choice.title). \(numbers). \(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option.choice.identifier)
    }
}

/// Optional effort stays attached to the last set, with the full RPE scale
/// available from the menu. Skipping or logging again dismisses the offer.
private struct EffortRow: View {
    @Environment(WorkoutSession.self) private var session
    let liftID: String

    var body: some View {
        let name = session.lifts.first { $0.id == liftID }.map { HomeLiftName.shown($0.name) } ?? "Lift"
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(name) · last set effort")
                Spacer()
                Menu {
                    ForEach(SmartSets.rpeValues, id: \.self) { value in
                        Button("RPE \(SmartSets.rpeText(value)) · \(SmartSets.repsLeft(value))") { session.rate(value) }
                    }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .accessibilityLabel("All effort ratings")
                Button("Skip") { session.dismissRating() }.frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("skipEffort")
            }
            HStack(spacing: 8) {
                effort("Easy", rpe: 6)
                effort("About right", rpe: 8)
                effort("Hard", rpe: 9)
            }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(BruutColor.text)
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("effortRow")
    }

    private func effort(_ title: String, rpe: Double) -> some View {
        Button { session.rate(rpe) } label: {
            VStack(spacing: 2) {
                Text(title)
                Text("RPE \(SmartSets.rpeText(rpe))").font(.caption).foregroundStyle(BruutColor.grey1)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(BruutColor.key, in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(LgrPress())
    }
}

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
        return Chip(title: "\(tag) · \(HomeLiftName.shown(name))", selected: on, small: true) {
            if let i = session.lifts.firstIndex(where: { $0.id == id }) {
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.select(i) }
            }
        }
        .accessibilityLabel("\(tag), \(HomeLiftName.shown(name))")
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
                    .foregroundStyle(tone == .over ? BruutColor.green : BruutColor.grey1)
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
        // On the pad its edges are the keys' own.
        .padding(.horizontal, live == nil ? 16 : 0)
        .frame(maxWidth: .infinity, minHeight: 40)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(live == nil ? "upOnLastTime" : "lastTimeLine")
    }

    /// The sentence, its state word green when it's over.
    private var line: Text {
        guard let live else { return Text(text).foregroundStyle(BruutColor.text) }
        switch live.tone {
        case .over:
            let word = Text(live.word).foregroundStyle(BruutColor.green)
            return Text("\(live.lead) \(word) \(live.tail)").foregroundStyle(BruutColor.text)
        case .under:
            return Text(live.text).foregroundStyle(BruutColor.text)
        case .same, .first:
            return Text(live.text).foregroundStyle(BruutColor.grey1)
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

/// A drop set under its working set, with "D1" where the set
/// number goes, how much lighter it is where Previous goes, its own boxes
/// and check. Ticking it starts no rest and never makes a record. Swipe it
/// left to remove it.
private struct DropRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.padLog) private var padLog
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let lift: Lift
    let current: Bool
    /// The working set it hangs off, and that set's place.
    let parent: SetEntry
    let parentIndex: Int
    /// Its place among that set's drops.
    let k: Int
    let drop: DropEntry
    let edge: DoneRun.Edge
    let inCard: Bool
    /// The number pad is up.
    let editing: Bool
    let adopt: () -> Void
    let onEdit: () -> Void
    let editNote: () -> Void

    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var name: String { DropSets.label(k) }
    private var oneSide: Bool { lift.unilateral }
    private static let height: CGFloat = LgrLook.box

    var body: some View {
        VStack(spacing: 0) {
            row
            if let text = drop.note {
                NoteLine(text: text, lines: 2, ink: drop.done ? BruutColor.onGreen : nil) { editNote() }
                    .padding(.leading, SetGrid.words)
                    .padding(.trailing, SetGrid.inset)
                    .padding(.bottom, 4)
            }
        }
        .background {
            LoggedBand(done: drop.done, edge: edge)
                .ignoresSafeArea(edges: inCard ? [] : .horizontal)
        }
    }

    @ViewBuilder private var row: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 4) {
                HStack {
                    Text("Drop \(name)").bold()
                    Spacer()
                    check.tickColumn()
                }
                if lift.equipment.hasWeight {
                    accessibleField(lift.weightHeader, Units.number(drop.weight), .weight)
                }
                accessibleField(oneSide ? "Left" : lift.isTimedHold ? "Seconds" : "Reps", "\(drop.reps)", .reps)
                if oneSide { accessibleField("Right", "\(drop.repsRight ?? drop.reps)", .repsRight) }
            }
            .foregroundStyle(drop.done ? BruutColor.onGreen : BruutColor.text)
            .padding(.horizontal, SetGrid.inset)
            .padding(.vertical, 8)
        } else {
            compactRow
        }
    }

    private func accessibleField(_ label: String, _ number: String, _ field: WorkoutSession.Field) -> some View {
        HStack {
            Text(label).font(.headline).accessibilityHidden(true)
            Spacer()
            box(number, field: field, width: 132)
        }
    }

    private var compactRow: some View {
        HStack(spacing: 0) {
            Text(name)
                .font(BruutFont.text(12, .heavy, typeSize))
                .foregroundStyle(drop.done ? BruutColor.onGreen : BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: SetGrid.badge - 4, height: Self.height)
                .background(drop.done ? Color.clear : BruutColor.key, in: .rect(cornerRadius: LgrLook.corner, style: .continuous))
                .frame(width: SetGrid.badge)
                .accessibilityLabel("Drop set \(name) of set \(parentIndex + 1)")
            Text(note)
                .font(BruutFont.text(13, .medium, typeSize))
                .foregroundStyle(drop.done ? BruutColor.onGreen : BruutColor.grey2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: SetGrid.previous, alignment: .center)
            if lift.equipment.hasWeight {
                box(Units.number(drop.weight), field: .weight, width: oneSide ? SetGrid.sideWeight : SetGrid.box).setColumn()
            }
            if oneSide {
                box("\(drop.reps)", field: .reps, width: SetGrid.side).setColumn()
                box("\(drop.repsRight ?? drop.reps)", field: .repsRight, width: SetGrid.side).setColumn()
            } else {
                box("\(drop.reps)", field: .reps, width: lift.equipment.hasWeight ? SetGrid.reps : SetGrid.soloReps).setColumn()
            }
            check.tickColumn()
        }
        .padding(.leading, SetGrid.inset)
        .padding(.trailing, SetGrid.inset)
        .frame(minHeight: LgrLook.row)
    }

    /// "20 lb lighter", or Drop set when it isn't lighter.
    private var note: String {
        let less = parent.weight - drop.weight
        guard lift.equipment.hasWeight, lift.equipment != .assisted, drop.weight > 0, less > 0 else { return "Drop set" }
        return "\(Units.gap(parent.weight, drop.weight)) \(Units.current.symbol) lighter"
    }

    private var check: some View {
        Button {
            guard session.canLog(lift.id) else { return }
            if drop.done, padLog?.ignoresUntick(of: LoggerID.drop(lift.id, drop.id)) == true { return }
            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { session.toggleDrop(drop.id, lift: lift.id) }
        } label: {
            LgrTick(done: drop.done, next: false)
                .frame(maxWidth: .infinity).frame(height: SetGrid.rowHeight)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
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
                .font(BruutFont.wide(LgrLook.number, typeSize)).tracking(-0.6)
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(drop.done ? BruutColor.onGreen : BruutColor.grey1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: width).frame(height: Self.height)
                .background(drop.done ? Color.clear : BruutColor.raised, in: .rect(cornerRadius: LgrLook.corner, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LgrLook.corner, style: .continuous)
                        .strokeBorder(focused ? BruutColor.text : Color.clear, lineWidth: 2)
                }
                .animation(LgrLook.ink(done: drop.done, reduceMotion: reduceMotion), value: drop.done)
                .frame(height: SetGrid.rowHeight)
                .padding(.horizontal, SetGrid.boxInset)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(field == .weight ? "Drop set \(self.name) weight, \(lift.weightText(drop.weight))"
                            : field == .repsRight ? "Drop set \(self.name), \(text) reps right" : oneSide ? "Drop set \(self.name), \(text) reps left" : lift.isTimedHold ? "Drop set \(self.name), \(text) seconds" : "Drop set \(self.name), \(text) reps")
        .accessibilityHint(drop.done ? "Logged. Untick it to change it." : "Opens the number pad")
        .accessibilityIdentifier(tagged("\(name)-\(parentIndex)-\(k)", lift, current))
    }
}

// MARK: - Folded lifts

/// Which logged rows touch the one above or below, so a run of them is one
/// solid block. Rows are given in the order they're on the page.
nonisolated enum DoneRun {
    nonisolated struct Edge: Equatable, Sendable {
        var above = false
        var below = false
    }

    static func edges(_ rows: [(id: UUID, done: Bool)]) -> [UUID: Edge] {
        var out: [UUID: Edge] = [:]
        for (i, row) in rows.enumerated() where row.done {
            out[row.id] = Edge(above: i > 0 && rows[i - 1].done,
                               below: i + 1 < rows.count && rows[i + 1].done)
        }
        return out
    }
}

/// How the logger's page is laid out, kept pure so it can be tested: which
/// lifts are open and which fold into rows, and what a folded row says.
enum LoggerLayout {
    /// A drop stays available even after the last regular set.
    static func finished(_ rows: [SetEntry], drops: [DropEntry], skipped: Bool) -> Bool {
        !skipped && !rows.isEmpty && rows.allSatisfy(\.done) && drops.allSatisfy(\.done)
    }

    /// Extra work never unchecks a completed row. Select only after
    /// verifying the lift is still present and editable.
    @MainActor @discardableResult
    static func appendToFinished(_ id: String, in session: WorkoutSession) -> Bool {
        guard session.canLog(id), let index = session.lifts.firstIndex(where: { $0.id == id }),
              finished(session.sets[id] ?? [], drops: session.drops[id] ?? [], skipped: session.skipped.contains(id))
        else { return false }
        session.addSet(to: id)
        session.select(index)
        return true
    }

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
        return .upcoming(scheme(list, reps: lift.reps) + (lift.isTimedHold ? " sec" : ""))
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
        .accessibilityLabel("\(HomeLiftName.shown(lift.name)), \(Self.spoken(state))")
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

private struct LoggerFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private extension View {
    func loggerFrame(_ key: String?) -> some View {
        background {
            if let key {
                GeometryReader { geometry in
                    Color.clear.preference(key: LoggerFrames.self, value: [key: geometry.frame(in: .named("loggerList"))])
                }
            }
        }
    }
}
