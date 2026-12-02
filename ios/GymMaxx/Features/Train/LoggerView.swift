import SwiftUI

/// The workout logger: one lift at a time. One bar at the top holds
/// minimise, the workout's lifts, the clock (tap for the whole workout) and
/// Finish; then the lift with its drawing and sets, and a short dock at the
/// bottom: a record banner when one lands, rest, and one button that logs
/// the set you're on. Tap a weight or reps to bring up our own number pad;
/// it goes away once the set is in. Never a popup over your sets.
struct LoggerView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsDetail = false
    /// The section the lift sheet opens on: the name opens History, the drawing How to.
    @State private var detailPane: LiftDetailSheet.Pane = .history
    @State private var confirmFinish = false
    @State private var showsLive = false
    @State private var network = Connectivity.shared
    /// The number pad is up: a weight or reps cell was tapped.
    @State private var padShown = false
    /// The lift on screen before the last change, so the new one slides in
    /// from the side it's on.
    @State private var shownLift = 0
    /// Targets, from the lift's ••• menu.
    @State private var showsTargets = false
    /// Lifts whose warm-up row is open. Closed by default.
    @State private var warmupsOpen: Set<String> = []
    /// The record opened from the dock's banner.
    @State private var openRecord: RecordMoment?
    /// The load sheet, from the dock's load strip.
    @State private var showsLoadDetail = false

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The set the dock's button logs: the one you're on, or else the
    /// first one not ticked. Never a set that's already done.
    private var openSet: Int? {
        let list = session.currentSets
        if let set = list[safe: session.activeSet], !set.done { return session.activeSet }
        return list.firstIndex { !$0.done }
    }

    /// The pad shows only over a set that can still change.
    private var padVisible: Bool {
        padShown && session.currentSets[safe: session.activeSet]?.done == false
    }

    /// The last field of a set: Next on it logs the set.
    private var onLastField: Bool {
        session.field == .repsRight || (session.field == .reps && !session.lift.unilateral)
    }

    /// What comes after this lift: the next lift with sets left.
    private var upNext: (index: Int, lift: Lift)? {
        let lifts = session.lifts
        let i = session.liftIndex
        let open: (Lift) -> Bool = { lift in (session.sets[lift.id] ?? []).contains { !$0.done } }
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
        if Motion.uiTesting { return nil }
        if reduceMotion { return Animation.easeOut(duration: 0.2) }
        return Animation.spring(duration: 0.38, bounce: 0.12)
    }

    private var padTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: AnyTransition.opacity)
    }

    /// Changing lift slides the header and sets the way you went: forward
    /// comes in from the right. Reduce Motion fades.
    private var liftAnimation: Animation? {
        if Motion.uiTesting { return nil }
        if reduceMotion { return Animation.easeOut(duration: 0.2) }
        return Motion.calm
    }

    private var liftTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        let forward = session.liftIndex >= shownLift
        let insertion = AnyTransition.move(edge: forward ? .trailing : .leading).combined(with: AnyTransition.opacity)
        let removal = AnyTransition.move(edge: forward ? .leading : .trailing).combined(with: AnyTransition.opacity)
        return AnyTransition.asymmetric(insertion: insertion, removal: removal)
    }

    /// The row the pad is filling in, so it can be scrolled clear of the pad.
    private var focusTarget: String? {
        padVisible ? "row-\(session.activeSet)" : nil
    }

    /// The +/− keys move by whatever the kit moves by: 5 lb on a bar, the
    /// next pair you own on a dumbbell rack, the next bell, one pin on a
    /// stack. The go key reads Next until the set's last field, where it
    /// reads Log ✓ and logs the set.
    private var keys: [NumberPad.Key] {
        let step = session.weightStep
        let onWeight = session.field == .weight
        let kit = session.lift.equipment
        let walks = kit == .kettlebell || kit == .dumbbell
        let thing = kit == .dumbbell ? "pair" : "bell"
        let down = !onWeight ? "−1" : walks ? "Lighter" : "−\(step)"
        let up = !onWeight ? "+1" : walks ? "Heavier" : "+\(step)"
        let downSpoken = !onWeight ? "One rep fewer" : walks ? "Next \(thing) down" : "\(step) pounds less"
        let upSpoken = !onWeight ? "One rep more" : walks ? "Next \(thing) up" : "\(step) pounds more"
        let logs = onLastField
        let nextLabel: String = logs ? "Log" : "Next"
        let nextSymbol: String? = logs ? "checkmark" : nil
        let nextSpoken: String = logs ? "Log set \(session.activeSet + 1)" : "Next"
        return [
            .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "−5", label: down, role: .fn, spoken: downSpoken),
            .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "+5", label: up, role: .fn, spoken: upSpoken),
            .init(id: "7"), .init(id: "8"), .init(id: "9"),
            .init(id: "last", label: "Previous", role: .fn, spoken: "Copy previous into set \(session.activeSet + 1)"),
            .init(id: "hide", role: .fn, symbol: "keyboard.chevron.compact.down", spoken: "Hide number pad"),
            .init(id: "0"),
            .init(id: "⌫", role: .fn),
            .init(id: "next", label: nextLabel, role: .go, symbol: nextSymbol, spoken: nextSpoken, symbolAfter: true),
        ]
    }

    var body: some View {
        VStack(spacing: Space.g2) {
            topBar
            content
            // Above the sets, so a record's award can fall across them.
            dock.zIndex(1)
        }
        .padding(.horizontal, Space.g3)
        .padding(.bottom, Space.g1)
        .background { Sprint.bg.ignoresSafeArea() }
        .animation(still ? nil : Motion.calm, value: network.online)
        .sheet(isPresented: $showsLive) { LiveWorkoutView() }
        .sheet(isPresented: $showsDetail) {
            LiftDetailSheet(lift: session.lift, restEndsAt: session.restEndsAt, startPane: detailPane)
        }
        .sheet(isPresented: $showsTargets) {
            TargetsSheet()
                .presentationDetents([.medium, .large])
                .presentationBackground(Sprint.bg)
        }
        .sheet(item: $openRecord, onDismiss: { session.recordSheetClosed() }) { moment in
            RecordMomentView(moment: moment)
                .presentationDetents([.large])
                .presentationBackground(Sprint.bg)
        }
        // Opens at the medium detent; the sheet sets its own detents.
        .sheet(isPresented: $showsLoadDetail) {
            LoadDetailSheet(lift: session.lift, weight: session.activeWeight) { picked in
                session.pickWeight(picked)
            }
        }
        .onAppear {
            shownLift = session.liftIndex
            Feel.prepareLogger()
        }
        .onChange(of: session.liftIndex) { _, now in
            shownLift = now
            hidePad()
        }
        .onChange(of: padVisible) { _, visible in
            // The set it was on got ticked from its row: nothing left to type.
            if !visible { padShown = false }
        }
        // Any log, from the pad, a row's check or the dock, puts the pad
        // away so the dock's log button and rest come back.
        .onChange(of: session.setsDone) { _, _ in hidePad() }
        // Finish sits next to the clock, so a stray tap shouldn't end a
        // workout with sets still to do. Nothing ticked means nothing to
        // save: the only way out is Discard. Discard keeps nothing.
        .confirmationDialog(session.finishTitle, isPresented: $confirmFinish, titleVisibility: .visible) {
            if session.setsDone > 0 {
                Button("Finish and save") { session.finish() }
            }
            Button("Discard workout", role: .destructive) { session.discard() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text(session.finishMessage)
        }
    }

    // MARK: Top

    /// One 44 pt bar: minimise, the workout's lifts (scroll along, the one
    /// you're on outlined), the clock (tap for the whole workout), offline
    /// when it is, and Finish. The workout's name lives in the whole-workout
    /// sheet and on the Lock Screen.
    private var topBar: some View {
        HStack(spacing: Space.g2) {
            IconButton(systemName: "chevron.down", label: "Minimise workout") { session.showsLogger = false }
                .frame(width: 44, height: 44)
                .accessibilityIdentifier("minimiseWorkout")
            liftStrip
            clockButton
            if !network.online {
                offlineIcon.transition(.opacity)
            }
            Button("Finish") { finishTapped() }
                .buttonStyle(.sprint(.secondary, .small))
                .fixedSize()
                .accessibilityIdentifier("finishWorkout")
        }
        .frame(height: 44)
        .padding(.top, Space.g1)
    }

    /// The workout clock; paused shows a pause mark. Tap for the whole workout.
    private var clockButton: some View {
        Button { showsLive = true } label: {
            HStack(spacing: 4) {
                if session.isPaused {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                }
                WorkoutClock()
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(session.isPaused ? Sprint.muted : Color.white)
            .frame(minWidth: 44, maxWidth: 64, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Whole workout: \(session.title)\(session.isPaused ? ", paused" : "")")
        .accessibilityIdentifier("openLive")
    }

    /// Offline: every set still saves on the phone, so it's only a glyph.
    private var offlineIcon: some View {
        Image(systemName: "icloud.slash")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Sprint.muted)
            .frame(width: 22, height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You're offline. Every set still saves on this phone.")
            .accessibilityIdentifier("offlineBanner")
    }

    /// Every lift in the workout as a thumbnail, underlined by how much of it
    /// is done. The one you're on is outlined; tap another to go to it.
    private var liftStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                        liftThumb(i, lift)
                            .id(i)
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .onAppear { proxy.scrollTo(session.liftIndex, anchor: .center) }
            .onChange(of: session.liftIndex) { _, now in
                withAnimation(still ? nil : Motion.calm) { proxy.scrollTo(now, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liftStrip")
    }

    private func liftThumb(_ i: Int, _ lift: Lift) -> some View {
        let list = session.sets[lift.id] ?? []
        let done = list.filter(\.done).count
        let fraction: CGFloat = list.isEmpty ? 0 : CGFloat(done) / CGFloat(list.count)
        let current = i == session.liftIndex
        let side: CGFloat = 34
        return Button { selectLift(i) } label: {
            VStack(spacing: 3) {
                LiftThumb(name: lift.name, glyph: lift.glyph, size: side)
                    .overlay {
                        RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 2)
                            .opacity(current ? 1 : 0)
                    }
                Capsule()
                    .fill(Sprint.s2)
                    .frame(width: side, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Sprint.done)
                            .frame(width: side * fraction, height: 3)
                    }
                    .animation(still ? nil : Motion.brisk, value: fraction)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(lift.name), lift \(i + 1) of \(session.lifts.count), \(done) of \(list.count) sets done")
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("liftThumb-\(lift.id)")
    }

    // MARK: The lift

    /// The lift and its sets. It scrolls only when it runs taller than the
    /// space above the dock. A tap anywhere but the rows puts the pad away.
    private var content: some View {
        ScrollViewReader { proxy in
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: Space.g3) {
                        ZStack(alignment: .top) {
                            VStack(spacing: Space.g2) {
                                liftHeader
                                setTable
                            }
                            .id(session.liftIndex)
                            .transition(liftTransition)
                        }
                        .animation(liftAnimation, value: session.liftIndex)
                        // Up next only once this lift's sets are all in.
                        if !session.currentSets.isEmpty, !session.currentSets.contains(where: { !$0.done }), let next = upNext {
                            UpNextRow(lift: next.lift, sets: (session.sets[next.lift.id] ?? []).count) { selectLift(next.index) }
                                .transition(.opacity)
                        }
                    }
                    .padding(.bottom, Space.g2)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                    .contentShape(.rect)
                    .onTapGesture { hidePad() }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .onChange(of: focusTarget) { _, target in
                guard let target else { return }
                // After the pad has taken its room, so the row lands above it.
                Task {
                    try? await Task.sleep(for: .milliseconds(still ? 50 : 140))
                    withAnimation(still ? nil : Motion.calm) { proxy.scrollTo(target) }
                }
            }
        }
    }

    /// About 56 pt: the drawing (tap for how to), the name on one line (tap
    /// for history) with the lift's ••• menu trailing, and one line under it:
    /// the kit, then today's readiness before the first set, else the best.
    /// Before the first set, one quiet line says where the sets start and why.
    private var liftHeader: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .center, spacing: Space.g3) {
                artTile
                VStack(alignment: .leading, spacing: 1) {
                    Button {
                        detailPane = .history
                        showsDetail = true
                    } label: {
                        Text(session.lift.name)
                            .font(.display(22, .black)).textCase(.uppercase)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .hitSlop44()
                    .accessibilityLabel("\(session.lift.name): history, records and how to")
                    .accessibilityIdentifier("liftTitle")
                    subline
                    // Worded against last time, so never for a new lift or a program's sets.
                    if !session.liftStarted, let note = session.targetNotes[session.lift.id] {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(Sprint.faint)
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .accessibilityIdentifier("targetReason")
                    }
                }
                liftMenu
            }
            .frame(minHeight: 56)
            if let p = session.partner(of: session.lift.id) {
                SupersetSwitch(partner: p.other, isFirst: p.isFirst)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The lift's options. Targets sets where its open sets start.
    private var liftMenu: some View {
        let lift = session.lift
        return Menu {
            Button {
                showsTargets = true
            } label: {
                Label("Targets", systemImage: "scope")
            }
            .disabled(!session.canSetTargets(lift))
            .accessibilityIdentifier("liftTargets")
            if session.warmupsHidden.contains(lift.id) {
                Button {
                    withAnimation(Motion.calm) { _ = session.warmupsHidden.remove(lift.id) }
                } label: {
                    Label("Show warm-ups", systemImage: "flame")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("\(lift.name) options")
        .accessibilityIdentifier("liftMenu")
    }

    /// The lift drawn, playing its rep. Lifts without a drawing show their kit.
    private var artTile: some View {
        let lift = session.lift
        return Button {
            detailPane = .how
            showsDetail = true
        } label: {
            Group {
                if let slug = ExerciseArt.slug(for: lift.name) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 48 * 0.28, style: .continuous).fill(Sprint.s2)
                        ExerciseArtLoop(slug: slug, tint: Color.white.opacity(0.92), posesSideBySide: false)
                            .padding(4)
                    }
                    .frame(width: 48, height: 48)
                } else {
                    LiftThumb(name: lift.name, glyph: lift.glyph, size: 48)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("How to do \(lift.name)")
        .accessibilityIdentifier("liftArt")
    }

    /// Kit, then before the first set today's readiness, else the best, on
    /// one 13 pt line.
    private var subline: some View {
        let lift = session.lift
        let kit = lift.unilateral ? "\(lift.kitLabel) · left and right" : lift.isPair ? "Dumbbells · per hand" : lift.kitLabel
        // No readiness today (no recent Apple Health data): nothing shown.
        let readiness: TodayReadiness? = session.liftStarted ? nil : session.readiness
        let hasBest = lift.best != 0 || lift.bestReps != 0
        return HStack(spacing: 5) {
            EquipmentIcon(kind: lift.glyph, filled: true, size: 13)
                .foregroundStyle(Sprint.muted)
            Text(kit)
            if let readiness {
                Text("·")
                Text("Readiness \(readiness.score) · \(readiness.band.word)")
                    .monospacedDigit()
                    .foregroundStyle(readiness.band.tint)
            } else if hasBest {
                Text("·")
                Text(lift.bestText).monospacedDigit()
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Sprint.muted)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("liftKit")
    }

    /// SET · PREVIOUS · LB · REPS · ✓, the warm-up row when there are
    /// warm-ups and no working set is in yet, then one row per set.
    private var setTable: some View {
        let lift = session.lift
        let warmups: [SmartSets.Warmup] = session.warmupsHidden.contains(lift.id) || session.liftStarted ? [] : session.warmups(for: lift)
        return VStack(spacing: Space.g1) {
            SetHeader()
            if !warmups.isEmpty {
                WarmupSection(warmups: warmups, open: warmupsBinding(lift.id))
                    .transition(.opacity)
            }
            ForEach(Array(session.currentSets.enumerated()), id: \.element.id) { i, set in
                SetRow(index: i, set: set, editing: padVisible) { showPad() }
                    .id("row-\(i)")
            }
        }
        // Taps between the rows' controls keep the pad up.
        .contentShape(.rect)
        .onTapGesture {}
        .animation(Motion.brisk, value: session.activeSet)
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

    /// A record banner for a few seconds after a record set, rest, then
    /// either the button that logs the set you're on or, while a cell is
    /// being filled in, the number pad. The banner has its own row, so it
    /// never covers Log set or the rest controls.
    private var dock: some View {
        VStack(spacing: 6) {
            if let moment = session.recordBanner {
                RecordBanner(moment: moment) { openRecordBanner() }
                    .id(moment.id)
                    .transition(AnyTransition.opacity)
            }
            // Only with Log effort on in Settings. It never stands between
            // you and the next set, and goes by itself.
            if let rating = session.ratingFor {
                EffortRow(set: rating.set).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            RestStrip(onLoad: { showsLoadDetail = true })
            if padVisible {
                NumberPad(keys: keys, height: 46) { key in padKey(key) }
                    .transition(padTransition)
            } else {
                primaryAction
                    .transition(AnyTransition.opacity)
            }
        }
        .padding(6)
        .background(Sprint.s1.opacity(0.6) as Color, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .animation(Motion.calm, value: session.ratingFor != nil)
        .animation(still ? nil : Motion.calm, value: session.recordBanner?.id)
    }

    /// The banner gives way to the whole record, as a sheet.
    private func openRecordBanner() {
        guard let moment = session.openRecordBanner() else { return }
        openRecord = moment
    }

    /// Log set 2 · 230 × 6. Once the lift is done it moves to the next one,
    /// and once the workout is done it finishes it.
    @ViewBuilder
    private var primaryAction: some View {
        if let n = openSet, let set = session.currentSets[safe: n] {
            Button { logFromDock(n) } label: {
                Text("Log set \(n + 1) · \(setText(set))")
                    .minimumScaleFactor(0.6)
            }
            .buttonStyle(.sprint())
            .accessibilityLabel("Log set \(n + 1): \(spokenSet(set))")
            .accessibilityIdentifier("logSet")
        } else if let next = upNext {
            Button { selectLift(next.index) } label: {
                Text("Next: \(next.lift.name)")
                    .minimumScaleFactor(0.6)
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("nextLift")
        } else {
            Button { finishTapped() } label: {
                Text("Finish workout")
            }
            .buttonStyle(.sprint())
            .accessibilityIdentifier("dockFinish")
        }
    }

    /// A set the way its row reads: 230 × 6, 40 × 8/8, 12 reps, +25 × 6.
    private func setText(_ set: SetEntry) -> String {
        let lift = session.lift
        let reps = lift.unilateral ? "\(set.reps)/\(set.repsRight ?? set.reps)" : "\(set.reps)"
        switch lift.equipment {
        case .bodyweight: return "\(reps) reps"
        case .weighted: return "+\(set.weight) × \(reps)"
        case .assisted: return "\(set.weight) assist × \(reps)"
        default: return "\(set.weight) × \(reps)"
        }
    }

    private func spokenSet(_ set: SetEntry) -> String {
        let lift = session.lift
        let reps = lift.unilateral ? "\(set.reps) left, \(set.repsRight ?? set.reps) right" : "\(set.reps) reps"
        return lift.equipment.hasWeight ? "\(lift.weightText(set.weight)) for \(reps)" : reps
    }

    // MARK: Actions

    /// Every set ticked: finish straight away. Otherwise ask, with Discard.
    private func finishTapped() {
        if session.finishNeedsConfirm { confirmFinish = true } else { session.finish() }
    }

    private func selectLift(_ i: Int) {
        withAnimation(Motion.calm) { session.select(i) }
    }

    /// The same tick as the row's check, but only ever on a set not yet done.
    /// Right after a log the button already reads the next set, so a second
    /// tap of a double tap is dropped until the first has landed.
    private func logFromDock(_ n: Int) {
        guard !session.logLocked, session.currentSets[safe: n]?.done == false else { return }
        withAnimation(Motion.brisk) { _ = session.log(n) }
    }

    private func showPad() {
        guard !padShown else { return }
        withAnimation(padAnimation) { padShown = true }
    }

    private func hidePad() {
        guard padShown else { return }
        session.buffer = ""
        withAnimation(padAnimation) { padShown = false }
    }

    private func padKey(_ key: String) {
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
}

/// The set table's columns. Rows sit 16 pt in from each screen edge (the
/// page's 12 plus each row's 4), so a row is 361 pt wide on a 393 pt phone
/// and 343 on a 375 pt one:
///
///                  SET  PREVIOUS      LB   REPS   ✓    gaps
///   Two-hand rows  44   105 / 87      68   68     44   8
///   One side       44    87 / 69      60   48+48  44   6   (LB · L · R)
///   Bodyweight     44   181 / 163     –    68     44   8
///
/// Badge, boxes and check are all 44 tall; a row is 48, so rows sit 52 apart.
private enum SetGrid {
    static let badge: CGFloat = 44
    static let check: CGFloat = 44
    static let box: CGFloat = 68
    static let sideWeight: CGFloat = 60
    static let side: CGFloat = 48
    static let height: CGFloat = 44
    static let rowHeight: CGFloat = 48
    static let inset: CGFloat = 4

    static func gap(_ oneSide: Bool) -> CGFloat { oneSide ? 6 : 8 }
}

/// SET · PREVIOUS · LB · REPS · ✓ in small grey caps, with the unit said
/// once here instead of on every row: LB EACH for a pair, LB ASSIST, +LB,
/// and no weight column for plain bodyweight. At accessibility text sizes
/// the rows label their own boxes, so the header goes.
private struct SetHeader: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let lift = session.lift
        let one = lift.unilateral
        if !typeSize.isAccessibilitySize {
            HStack(spacing: SetGrid.gap(one)) {
                Text("SET").frame(width: SetGrid.badge)
                Text("PREVIOUS").frame(maxWidth: .infinity, alignment: .leading)
                if lift.equipment.hasWeight {
                    Text(lift.weightHeader).frame(width: one ? SetGrid.sideWeight : SetGrid.box)
                }
                if one {
                    Text("L").frame(width: SetGrid.side)
                    Text("R").frame(width: SetGrid.side)
                } else {
                    Text("REPS").frame(width: SetGrid.box)
                }
                Image(systemName: "checkmark").frame(width: SetGrid.check)
            }
            .font(.caption2.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(Sprint.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, SetGrid.inset)
            .frame(minHeight: 20)
            .accessibilityHidden(true)
        }
    }
}

/// One working set: the set number, last time's numbers (tap to copy them
/// in), weight and reps in outlined boxes, and the check. The set you're on
/// has a lighter row; a logged set sweeps green from the left, gold on a
/// record. At accessibility text sizes it takes two lines.
private struct SetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    let index: Int
    let set: SetEntry
    /// The number pad is up, so the box it's filling in is outlined.
    let editing: Bool
    /// A box was tapped: bring the pad up.
    let onEdit: () -> Void
    /// Press and hold the weight to see it as a percent of your max.
    @State private var percentShown = false

    private var active: Bool { session.activeSet == index && !set.done }
    private var still: Bool { reduceMotion || Motion.uiTesting }
    private var lift: Lift { session.lift }
    private var oneSide: Bool { session.lift.unilateral }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    HStack(spacing: SetGrid.gap(oneSide)) {
                        badge
                        previous(prefix: "Previous ")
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
                    badge
                    previous(prefix: "")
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
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(active ? Sprint.s1 : Color.clear)
                // The sweep from the leading edge: a snappy 300 ms spring.
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(set.isRecord ? Sprint.goldSoft : Sprint.done.opacity(0.16))
                    .mask(alignment: .leading) {
                        Rectangle().scaleEffect(x: set.done ? 1 : 0, anchor: .leading)
                    }
                    .animation(still ? nil : .snappy(duration: 0.3), value: set.done)
            }
        }
    }

    /// The set number in a rounded square. Tapping it will pick the set's
    /// type (warm-up, drop set) in a later step; for now it only labels.
    private var badge: some View {
        Text("\(index + 1)")
            .font(.display(18, .heavy)).monospacedDigit()
            .foregroundStyle(set.done ? Sprint.muted : Color.white)
            .frame(width: SetGrid.badge, height: SetGrid.height)
            .background(Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .accessibilityLabel("Set \(index + 1)")
    }

    /// Last time's numbers in plain grey. The whole cell copies them into
    /// the set; a lift never logged shows a dash, then Baseline once its
    /// first set is in. Stays on a record set.
    private func previous(prefix: String) -> some View {
        Group {
            if !set.hasLast {
                if set.done && index == session.currentSets.firstIndex(where: \.done) {
                    Tag(text: "Baseline", tint: Sprint.muted)
                } else {
                    Text("–")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Sprint.faint)
                        .accessibilityLabel("No previous")
                }
            } else {
                Button { session.fillFromLast(index) } label: {
                    Text(prefix + previousText)
                        .font(.subheadline.weight(.medium)).monospacedDigit()
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: SetGrid.height, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous, \(previousSpoken)")
                .accessibilityHint(set.done ? "" : "Copies it into set \(index + 1)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: SetGrid.height, alignment: .leading)
    }

    /// "70 × 10", "40 × 8/8", "12 reps". The unit lives in the header.
    private var previousText: String {
        let hasWeight = lift.equipment.hasWeight
        let w = hasWeight ? "\(set.prevWeight) × " : ""
        if oneSide { return "\(w)\(set.prevReps)/\(set.prevRight ?? set.prevReps)" }
        return hasWeight ? "\(w)\(set.prevReps)" : "\(set.prevReps) reps"
    }

    private var previousSpoken: String {
        let reps = oneSide ? "\(set.prevReps) left, \(set.prevRight ?? set.prevReps) right" : "\(set.prevReps) reps"
        return lift.equipment.hasWeight ? "\(lift.weightText(set.prevWeight)) for \(reps)" : reps
    }

    /// The weight box. Press and hold for the weight as a percent of your max.
    private func weightCell(wide: Bool) -> some View {
        cell("\(set.weight)", field: .weight, width: oneSide ? SetGrid.sideWeight : SetGrid.box, wide: wide, label: lift.weightHeader)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                guard session.lift.e1rm > 0, set.weight > 0 else { return }
                Feel.selection()
                percentShown = true
            })
            .popover(isPresented: $percentShown, arrowEdge: .top) {
                PercentOfMax(weight: set.weight, max: session.lift.e1rm)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Sprint.s2)
            }
            .accessibilityAction(named: "Percent of max") {
                if session.lift.e1rm > 0 { percentShown = true }
            }
    }

    /// Reps, or left and right reps for a one-side lift.
    @ViewBuilder
    private func repsCells(wide: Bool) -> some View {
        if oneSide {
            cell("\(set.reps)", field: .reps, width: SetGrid.side, wide: wide, label: "L")
            cell("\(set.repsRight ?? set.reps)", field: .repsRight, width: SetGrid.side, wide: wide, label: "R")
        } else {
            cell("\(set.reps)", field: .reps, width: SetGrid.box, wide: wide, label: "REPS")
        }
    }

    /// Tap to log the set, tap again to undo it. Logged, the box fills green
    /// and the check draws itself; a record trades the check for the mark.
    private var check: some View {
        Button {
            withAnimation(Motion.brisk) { _ = session.log(index) }
        } label: {
            ZStack {
                if set.done && set.isRecord {
                    RecordMark(size: 30)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    CheckGlyph()
                        .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                        .opacity(set.done ? 0 : 1)
                    CheckGlyph()
                        .trim(from: 0, to: set.done ? 1 : 0)
                        .stroke(Sprint.bg, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .animation(still ? nil : .easeOut(duration: 0.22).delay(0.04), value: set.done)
                }
            }
            .frame(width: 22, height: 22)
            .frame(width: SetGrid.check, height: SetGrid.height)
            .background(set.done ? (set.isRecord ? Sprint.goldSoft : Sprint.done) : Sprint.s2,
                        in: .rect(cornerRadius: Radius.small, style: .continuous))
            .scaleEffect(set.done ? 1 : 0.94)
            .animation(still ? nil : .spring(duration: 0.34, bounce: 0.5), value: set.done)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.done ? "Set \(index + 1) logged" : "Log set \(index + 1)")
        .accessibilityHint(set.done ? "Tap to undo" : "")
        .accessibilityIdentifier("check-\(index)")
    }

    /// An outlined box with the number centred. The box the pad is filling
    /// in gets a 2 pt white outline; a logged set's boxes lose theirs. At
    /// accessibility sizes the box fills half the row and says what it is.
    private func cell(_ text: String, field: WorkoutSession.Field, width: CGFloat, wide: Bool, label: String) -> some View {
        let focused = editing && active && session.field == field
        let rest: Color = contrast == .increased ? Sprint.dim : Sprint.strokeHigh
        let outline: Color = focused ? Color.white : set.done ? Color.clear : rest
        // A logged set keeps its numbers: untick it to change them.
        return Button {
            guard !set.done else { return }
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
                    .font(.display(22, .heavy)).monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(set.done ? Sprint.muted : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(minWidth: wide ? 0 : width, maxWidth: wide ? .infinity : width,
                   minHeight: wide ? 52 : SetGrid.height, maxHeight: wide ? nil : SetGrid.height)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(outline, lineWidth: focused ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(field == .weight ? "weight" : field == .repsRight ? "repsRight" : "reps")-\(index)")
        .accessibilityLabel(field == .weight ? lift.weightText(Int(text) ?? 0) : field == .repsRight ? "\(text) reps right" : oneSide ? "\(text) reps left" : "\(text) reps")
        .accessibilityHint(set.done ? "Logged. Untick the set to change it." : "Opens the number pad")
    }
}

/// Warm-ups as one row above set 1: a W badge, "Warm-up · 3 sets" and a
/// chevron. Open, each warm-up is a row in the same grid, with the plates
/// a side or the pair to grab where Previous goes. Tick them as you go;
/// they never count toward volume or records and start no rest. The ✕
/// hides them for this lift (the ••• menu brings them back).
private struct WarmupSection: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let warmups: [SmartSets.Warmup]
    @Binding var open: Bool

    var body: some View {
        let lift = session.lift
        let done = session.warmupsDone[lift.id] ?? []
        let gap = SetGrid.gap(lift.unilateral)
        VStack(spacing: Space.g1) {
            HStack(spacing: gap) {
                Button {
                    withAnimation(reduceMotion || Motion.uiTesting ? nil : Motion.calm) { open.toggle() }
                } label: {
                    HStack(spacing: gap) {
                        Text("W")
                            .font(.display(18, .heavy))
                            .foregroundStyle(Sprint.amber)
                            .frame(width: SetGrid.badge, height: SetGrid.height)
                            .background(Sprint.amber.opacity(0.16) as Color, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        Text(summary(done: done.count))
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
                .buttonStyle(.plain)
                .accessibilityLabel("Warm-up, \(warmups.count) \(warmups.count == 1 ? "set" : "sets"), \(done.count) done")
                .accessibilityValue(open ? "Open" : "Closed")
                .accessibilityHint(open ? "Hides the warm-up sets" : "Shows the warm-up sets")
                .accessibilityIdentifier("warmupToggle")
                Button {
                    withAnimation(Motion.calm) { _ = session.warmupsHidden.insert(lift.id) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: SetGrid.check, height: SetGrid.height)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide warm-ups")
                .accessibilityIdentifier("hideWarmups")
            }
            .padding(.horizontal, SetGrid.inset)
            if open {
                ForEach(Array(warmups.enumerated()), id: \.element.id) { i, w in
                    WarmupSetRow(index: i, warmup: w, done: done.contains(i))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warmupRow")
    }

    private func summary(done: Int) -> String {
        let base = "Warm-up · \(warmups.count) \(warmups.count == 1 ? "set" : "sets")"
        return done > 0 ? "\(base) · \(done) done" : base
    }
}

/// One warm-up in the set grid: smaller than a working set, its load in
/// quiet boxes you don't type into, and a check of its own.
private struct WarmupSetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let index: Int
    let warmup: SmartSets.Warmup
    let done: Bool

    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let lift = session.lift
        let oneSide = lift.unilateral
        HStack(spacing: SetGrid.gap(oneSide)) {
            Text("W\(index + 1)")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Sprint.amber)
                .frame(width: SetGrid.badge)
            Text(hint(lift))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            if typeSize.isAccessibilitySize {
                Text(lift.equipment.hasWeight ? "\(warmup.weight) × \(warmup.reps)" : "\(warmup.reps) reps")
                    .font(.display(18, .heavy)).monospacedDigit()
                    .foregroundStyle(Sprint.muted)
            } else {
                if lift.equipment.hasWeight {
                    box("\(warmup.weight)", width: oneSide ? SetGrid.sideWeight : SetGrid.box)
                }
                if oneSide {
                    box("\(warmup.reps)", width: SetGrid.side)
                    box("\(warmup.reps)", width: SetGrid.side)
                } else {
                    box("\(warmup.reps)", width: SetGrid.box)
                }
            }
            Button { session.toggleWarmup(index) } label: {
                ZStack {
                    CheckGlyph()
                        .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .opacity(done ? 0 : 1)
                    CheckGlyph()
                        .trim(from: 0, to: done ? 1 : 0)
                        .stroke(Sprint.bg, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                        .animation(still ? nil : .easeOut(duration: 0.22), value: done)
                }
                .frame(width: 18, height: 18)
                .frame(width: SetGrid.check, height: 36)
                .background(done ? Sprint.done : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .frame(height: SetGrid.height)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Warm-up \(index + 1): \(spoken(lift))")
            .accessibilityAddTraits(done ? .isSelected : [])
            .accessibilityIdentifier("warmup-\(index)")
        }
        .padding(.horizontal, SetGrid.inset)
        .frame(minHeight: SetGrid.height)
    }

    /// Where Previous goes: the plates a side, or what to pick up.
    private func hint(_ lift: Lift) -> String {
        switch lift.equipment {
        case .barbell:
            return warmup.plates.isEmpty || warmup.plates == "Bar" ? "Bar only" : "\(warmup.plates) a side"
        case .dumbbell:
            return lift.hands == 2 ? "Pair of \(warmup.weight)s" : "One \(warmup.weight)"
        case .kettlebell:
            return lift.hands == 2 ? "Two \(warmup.weight)s" : "The \(warmup.weight) bell"
        case .cable, .machine:
            return "Pin at \(warmup.weight)"
        default:
            return ""
        }
    }

    private func spoken(_ lift: Lift) -> String {
        let load = lift.equipment.hasWeight ? "\(lift.weightText(warmup.weight)) for \(warmup.reps)" : "\(warmup.reps) reps"
        let place = hint(lift)
        return place.isEmpty ? load : "\(load), \(place)"
    }

    private func box(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .font(.display(18, .heavy)).monospacedDigit()
            .foregroundStyle(done ? Sprint.muted : Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: width, height: 36)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Sprint.stroke, lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// Targets for the lift on screen, from its ••• menu: where its open sets
/// start today. The start the app picked is ticked; pick another and the
/// open sets follow, each from its own last value. Logged sets keep theirs.
private struct TargetsSheet: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lift = session.lift
        let options = session.targetOptions(for: lift)
        let current = session.picks[lift.id]
        let hasWeight = lift.equipment.hasWeight
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Targets").tM()
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .hitArea44()
                        .accessibilityIdentifier("targetsDone")
                }
                Text("Where \(lift.name) starts today. Sets you've logged keep their numbers.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                if options.isEmpty {
                    Text("Nothing to set yet. Targets start from last time.").tSub()
                }
                ForEach(options) { option in
                    row(option, selected: option.choice == current, hasWeight: hasWeight)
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

    private func row(_ option: Progression.Option, selected: Bool, hasWeight: Bool) -> some View {
        let numbers = Progression.summary(option.plan.sets, hasWeight: hasWeight)
        return Button {
            session.chooseTarget(option.choice)
            dismiss()
        } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.choice.title).tTitle()
                    Text(option.choice.detail).tSub()
                }
                Spacer(minLength: Space.g2)
                Text(numbers)
                    .font(.display(20, .heavy)).monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .opacity(selected ? 1 : 0)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, Space.g4)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(selected ? Color.white : Sprint.stroke, lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.choice.title): \(numbers)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option.choice.identifier)
    }
}

/// The optional effort note after a set (Settings > Log effort, off by
/// default): 6 to 10 in half steps, each with the reps it leaves. It's
/// saved with the set and nothing else: no weight changes because of it.
/// It never blocks logging and goes by itself after a few seconds.
private struct EffortRow: View {
    @Environment(WorkoutSession.self) private var session
    /// The set it's asking about.
    let set: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("How hard was set \(set + 1)?").font(.footnote.weight(.semibold))
                Spacer()
                Button("Skip") { withAnimation(Motion.calm) { session.dismissRating() } }
                    .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                    .frame(minHeight: 32)
                    .accessibilityIdentifier("skipEffort")
            }
            HStack(spacing: 3) {
                ForEach(SmartSets.rpeValues, id: \.self) { v in
                    Button { withAnimation(Motion.brisk) { session.rate(v) } } label: {
                        Text(SmartSets.rpeText(v))
                            .font(.footnote.weight(.bold)).monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Sprint.s2, in: .rect(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("RPE \(SmartSets.rpeText(v)), \(SmartSets.repsLeft(v))")
                    .accessibilityIdentifier("rpe-\(SmartSets.rpeText(v))")
                }
            }
        }
        .padding(.horizontal, Space.g3)
        .padding(.vertical, Space.g2)
        .background(Sprint.s2.opacity(0.5) as Color, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("effortRow")
    }
}

/// A1/A2 switch shown while the current lift is in a superset.
private struct SupersetSwitch: View {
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

    private func chip(_ tag: String, id: String) -> some View {
        let on = session.lift.id == id
        let name = session.lifts.first { $0.id == id }?.name ?? id
        return Button {
            if let i = session.lifts.firstIndex(where: { $0.id == id }) {
                withAnimation(Motion.calm) { session.select(i) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(tag).font(.caption.weight(.heavy))
                Text(name).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? Sprint.coralInk : Color.white)
            .padding(.horizontal, Space.g3)
            .frame(height: 28)
            .background(on ? Sprint.coral : Sprint.s2, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tag), \(name)")
    }
}

/// What comes after this lift, once its sets are all in: one 44 pt row,
/// tap to go to it.
private struct UpNextRow: View {
    let lift: Lift
    let sets: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.g3) {
                Text("Up next").tCap()
                Text("\(lift.name) · \(sets) \(sets == 1 ? "set" : "sets")")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Space.g2)
                LiftThumb(name: lift.name, glyph: lift.glyph, size: 32)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sprint.muted)
            }
            .padding(.horizontal, Space.g3)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Up next: \(lift.name), \(sets) \(sets == 1 ? "set" : "sets")")
        .accessibilityIdentifier("upNext")
    }
}

/// Rest lives here: counts down in the dock, −15, +15 and Skip, then
/// turns solid coral with the next set for a moment.
///
/// When a set is ticked the countdown grows out of the check column as a
/// Liquid Glass capsule and settles above the pad. The digits roll, a thin
/// track along the bottom drains, both turn coral for the last 10 seconds,
/// and at zero the capsule gives way to the Go strip with one spring pop.
/// ±15 springs the digits and the track to their new place.
struct RestStrip: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tapping the load strip: the load sheet.
    var onLoad: (() -> Void)? = nil

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The capsule's growth out of the check, and the pop at zero.
    private static let grow = Animation.spring(duration: 0.42, bounce: 0.22)
    private static let pop = Animation.spring(duration: 0.3, bounce: 0.3)

    var body: some View {
        ZStack(alignment: .leading) {
            if let go = session.goLabel {
                HStack {
                    Text(go).font(.display(22, .black)).textCase(.uppercase)
                    Spacer()
                }
                .foregroundStyle(Sprint.coralInk)
                .padding(.horizontal, Space.g4)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Sprint.coral, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .transition(goTransition)
            } else if let end = session.restEndsAt, end > .now {
                resting(end)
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
        .animation(stripAnimation(Self.pop), value: session.goLabel)
        .animation(stripAnimation(Self.grow), value: session.restEndsAt)
        .animation(Motion.brisk, value: session.undoable?.set)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restStrip")
    }

    private var showsLoad: Bool { session.field == .weight && session.lift.equipment.hasWeight }

    /// None in UI tests, a short fade under Reduce Motion, else the spring.
    private func stripAnimation(_ spring: Animation) -> Animation? {
        if Motion.uiTesting { return nil }
        if reduceMotion { return Animation.easeOut(duration: 0.2) }
        return spring
    }

    /// The Go strip pops in once when rest runs out or is skipped.
    private var goTransition: AnyTransition {
        still ? AnyTransition.opacity : AnyTransition.scale(scale: 0.9).combined(with: AnyTransition.opacity)
    }

    /// The capsule grows from the top trailing corner, where the check
    /// column sits above the pad, and drops into place. It swells a touch
    /// as it fades at the end. Reduce Motion fades it in and out.
    private var restTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        let insertion = AnyTransition.scale(scale: 0.25, anchor: .topTrailing)
            .combined(with: AnyTransition.offset(y: -44))
            .combined(with: AnyTransition.opacity)
        let removal = AnyTransition.scale(scale: 1.06).combined(with: AnyTransition.opacity)
        return AnyTransition.asymmetric(insertion: insertion, removal: removal)
    }

    /// What to load for the weight, tap for the load sheet.
    private var load: some View {
        LoadStrip()
            .contentShape(.rect)
            .onTapGesture { onLoad?() }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the weight picker")
            .accessibilityAction { onLoad?() }
    }

    /// Ticks once a second from the start of rest. UI tests get a still
    /// frame so the app goes idle between queries.
    @ViewBuilder
    private func resting(_ end: Date) -> some View {
        let start = end.addingTimeInterval(-TimeInterval(session.restTotal))
        if Motion.uiTesting {
            let now = Date.now
            restCapsule(start: start, end: end, now: now, left: max(0, Int(end.timeIntervalSince(now).rounded(.up))))
        } else {
            TimelineView(.periodic(from: start, by: 1)) { context in
                restCapsule(start: start, end: end, now: context.date,
                            left: max(0, Int(end.timeIntervalSince(context.date).rounded(.up))))
            }
        }
    }

    private func restCapsule(start: Date, end: Date, now: Date, left: Int) -> some View {
        let closing = left <= 10
        // The track aims one second ahead and gets there on a 1 s linear
        // animation, so it drains smoothly on one update a second. Reduce
        // Motion steps it once a second instead.
        let total = max(1, end.timeIntervalSince(start))
        let aim = still ? now : now.addingTimeInterval(1)
        let fraction = max(0, min(1, end.timeIntervalSince(aim) / total))
        return HStack(spacing: Space.g2) {
            if session.undoable != nil {
                undoButton
            } else {
                Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Text(TimeInterval(left).clock)
                .font(.display(24, .heavy)).monospacedDigit()
                .foregroundStyle(closing ? Sprint.coral : Color.white)
                .contentTransition(.numericText(value: Double(left)))
                // ±15 springs the digits; the inner one wins when both change.
                .animation(still ? nil : EquipmentMotion.select, value: end)
                .animation(still ? nil : .snappy(duration: 0.28), value: left)
                .frame(width: 64, alignment: .leading)
            Spacer(minLength: 0)
            Button("−15") { session.adjustRest(-15) }.buttonStyle(.sprint(.secondary, .small)).accessibilityLabel("15 seconds less")
            Button("+15") { session.adjustRest(15) }.buttonStyle(.sprint(.secondary, .small)).accessibilityLabel("15 seconds more")
            Button("Skip") { session.skipRest() }.buttonStyle(.sprint(.tint, .small)).accessibilityIdentifier("skipRest")
        }
        .padding(.leading, Space.g4)
        .padding(.trailing, Space.g2 + 2)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            // Inset past the capsule's round ends, just above its bottom edge.
            RestTrack(fraction: fraction, closing: closing, tick: now, end: end, still: still)
                .padding(.horizontal, Space.g5)
                .padding(.bottom, 4)
        }
        .glassEffect(.regular, in: .capsule)
    }

    /// Undo the set just ticked. It stands in for the Rest label for a few
    /// seconds after a tick, where the thumb already is.
    private var undoButton: some View {
        Button { withAnimation(Motion.brisk) { session.undoLast() } } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
                .font(.caption.weight(.bold))
                .foregroundStyle(Sprint.coral)
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityLabel("Undo last set")
        .accessibilityIdentifier("undoSet")
        .transition(.opacity)
    }

    private var idle: some View {
        HStack(spacing: Space.g2) {
            if session.undoable != nil {
                undoButton
            } else {
                Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Text(TimeInterval(session.restAfter(session.lift.id)).clock).font(.display(24, .heavy)).monospacedDigit()
            Spacer()
            if session.restPending {
                Button("Start rest") { session.startPendingRest() }
                    .buttonStyle(.sprint(.tint, .small))
                    .accessibilityIdentifier("startRest")
            } else {
                Text(session.inSuperset ? "After both lifts" : session.autoRest ? "Starts when you log a set" : "Tap Start after a set").tCap()
            }
        }
        .padding(.horizontal, Space.g4)
        .frame(minHeight: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Rest's progress: a flat 3 pt track that drains along the bottom of the
/// rest capsule. Quiet white, coral for the last 10 seconds. Each second
/// it runs a 1 s linear step to the next second's length, so it moves
/// smoothly without redrawing every frame; ±15 springs it instead.
private struct RestTrack: View {
    let fraction: Double
    let closing: Bool
    /// The timeline's second: a change is the steady drain.
    let tick: Date
    /// When rest ends: a change is an adjustment.
    let end: Date
    let still: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule()
                    .fill(closing ? Sprint.coral : Color.white.opacity(0.55))
                    .frame(width: geo.size.width * CGFloat(fraction))
                    // An adjustment springs; the inner one wins when both change.
                    .animation(still ? nil : EquipmentMotion.select, value: end)
                    .animation(still ? nil : Animation.linear(duration: 1), value: tick)
            }
        }
        .frame(height: 3)
        .animation(still ? nil : Animation.easeOut(duration: 0.25), value: closing)
        .accessibilityHidden(true)
    }
}

/// What to load or grab for the weight being entered. Barbells get the
/// plate loader; dumbbells say which pair to grab; bells say which bell;
/// cables and machines say where the pin goes; bodyweight says what's added.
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
            strip(icon: "dumbbell.fill", count: lift.isPair ? 2 : 1,
                  title: lift.isPair ? "Grab the \(pair)s" : "Grab one \(pair)",
                  note: rack.owns(w) ? change(w, last, unit: lift.isPair ? "a hand" : "") : "No \(w)s on your rack. Closest is \(pair)",
                  badge: lift.isPair ? "\(pair * 2) lb total" : "Rack to \(rack.heaviest)")
        case .kettlebell:
            let bell = Loading.kettlebell(for: w)
            strip(icon: "figure.strengthtraining.functional", count: lift.isPair ? 2 : 1,
                  title: lift.isPair ? "Grab two \(bell)s" : "Grab the \(bell) lb bell",
                  note: bell != w ? "Bells jump in sizes. Closest is \(bell)" : "About \(Int((Double(bell) / 2.2046).rounded())) kg",
                  badge: lift.isPair ? "\(bell * 2) lb total" : nil)
        case .cable, .machine:
            let pin = Loading.pin(for: w, lift.equipment)
            strip(icon: lift.equipment.icon, count: 1,
                  title: "Pin at \(pin)",
                  note: pin != w ? "Stack moves in \(Loading.step(lift.equipment))s. Closest is \(pin)" : change(w, last, unit: ""),
                  badge: "Steps of \(Loading.step(lift.equipment))")
        case .weighted:
            strip(icon: "figure.core.training", count: 1,
                  title: w == 0 ? "Body weight only" : "Add \(w) on the belt",
                  note: "Moving \(Loading.bodyweight + w) lb with your body weight",
                  badge: nil)
        case .assisted:
            strip(icon: "figure.core.training", count: 1,
                  title: "Set the assist to \(w)",
                  note: last.map { w < $0 } == true ? "Less help than last time" : "Less assist is harder",
                  badge: "You lift \(max(0, Loading.bodyweight - w))")
        case .bodyweight:
            EmptyView()
        }
    }

    private func change(_ w: Int, _ last: Int?, unit: String) -> String {
        guard let last else { return "First time on this lift" }
        let per = unit.isEmpty ? "" : " \(unit)"
        if w == last { return "Same as last time" }
        return w > last ? "Up \(w - last)\(per) from last time" : "Down \(last - w)\(per) from last time"
    }

    private func strip(icon: String, count: Int, title: String, note: String, badge: String?) -> some View {
        HStack(spacing: Space.g2) {
            HStack(spacing: 2) {
                ForEach(0..<count, id: \.self) { _ in
                    Image(systemName: icon).font(.system(size: 18, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 56, height: 40)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.display(20, .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                Text(note).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.coral).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let badge {
                Text(badge).font(.caption2.weight(.semibold)).lineLimit(1)
                    .padding(.horizontal, Space.g2).frame(height: 32)
                    .background(Sprint.s3, in: .rect(cornerRadius: 9, style: .continuous))
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("loadStrip")
    }
}

/// While entering a barbell weight: one side of the bar, and what changes from last time.
private struct PlateStrip: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        let now = Plates.perSide(Double(session.activeWeight), bar: Loading.bar, plates: Loading.plates)
        let before = Plates.perSide(Double(session.last(session.lift).weight), bar: Loading.bar, plates: Loading.plates)
        // A lift never logged has no last time to load from.
        let hasLast = session.hasLast(session.lift)
        let made = Double(session.activeWeight) - now.left * 2
        HStack(spacing: Space.g2) {
            BarSide(plates: now.list)
                .frame(width: 84, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(Plates.line(now.list)).font(.display(20, .heavy)).monospacedDigit().lineLimit(1)
                Group {
                    if now.left > 0.01 {
                        Text("Can't make \(session.activeWeight). Closest is \(Plates.text(made))")
                    } else if hasLast {
                        Text(Plates.change(from: before.list, to: now.list))
                    } else {
                        Text("Plates a side · first time on this lift")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Sprint.coral)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("Bar \(Plates.text(Loading.bar))").font(.caption2.weight(.semibold))
                .padding(.horizontal, Space.g2).frame(height: 32)
                .background(Sprint.s3, in: .rect(cornerRadius: 9, style: .continuous))
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Sprint.muted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Plates a side: \(Plates.line(now.list))")
        .accessibilityIdentifier("plateStrip")
    }
}

/// One side of a loaded bar: sleeve, collar, then plates by size.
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
