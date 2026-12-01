import SwiftUI

/// The workout logger: one lift at a time, our own number pad, rest in a
/// strip above the pad. Never a popup over your sets.
struct LoggerView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsDetail = false
    @State private var confirmClose = false
    @State private var confirmFinish = false

    /// Sets not yet ticked across the whole workout.
    private var setsLeft: Int { session.lifts.reduce(0) { total, lift in total + (session.sets[lift.id] ?? []).filter { !$0.done }.count } }
    @State private var showsLive = false
    @State private var network = Connectivity.shared
    /// The coral glow behind everything rises for a moment when a set lands.
    @State private var glowUp = false

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// How far through the workout you are. Every lift counts the same, and
    /// each one fills by its ticked sets, so the bar moves on every tick.
    private var progress: Double {
        let parts = session.lifts.map { lift -> Double in
            let list = session.sets[lift.id] ?? []
            return list.isEmpty ? 0 : Double(list.filter(\.done).count) / Double(list.count)
        }
        return parts.isEmpty ? 0 : parts.reduce(0, +) / Double(parts.count)
    }

    /// Lifts with every set ticked.
    private var liftsDone: Int {
        session.lifts.filter { lift in
            let list = session.sets[lift.id] ?? []
            return !list.isEmpty && !list.contains { !$0.done }
        }.count
    }

    /// The +/− keys move by whatever the kit moves by: 5 lb on a bar, the
    /// next pair on a dumbbell rack, the next bell, one pin on a stack.
    private var keys: [NumberPad.Key] {
        let step = session.weightStep
        let down = session.field != .weight ? "−1" : session.lift.equipment == .kettlebell ? "Lighter" : "−\(step)"
        let up = session.field != .weight ? "+1" : session.lift.equipment == .kettlebell ? "Heavier" : "+\(step)"
        return [
        .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "−5", label: down, role: .fn),
        .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "+5", label: up, role: .fn),
        .init(id: "7"), .init(id: "8"), .init(id: "9"), .init(id: "last", label: "Last", role: .fn),
        .init(id: "⌫", role: .fn), .init(id: "0"), .init(id: "next", label: "Next", role: .go),
        ]
    }

    private var offlineBanner: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "icloud.slash")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Sprint.muted)
            VStack(alignment: .leading, spacing: 1) {
                Text("You're offline").tTitle()
                Text("Every set still saves on this phone.").tSub()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g3)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offlineBanner")
    }

    var body: some View {
        @Bindable var session = session
        VStack(spacing: Space.g3) {
            topBar
            progressBar
            if !network.online { offlineBanner.transition(.move(edge: .top).combined(with: .opacity)) }
            // The lift scrolls only when it runs taller than the screen;
            // the pad below never moves.
            ScrollView {
                VStack(spacing: Space.g3) {
                    liftHeader
                    setTable
                    SetPills()
                    UpNextCard()
                }
                .padding(.bottom, Space.g1)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 6) {
                if session.ratingFor != nil || session.ratingNote != nil {
                    EffortRow().transition(.move(edge: .bottom).combined(with: .opacity))
                }
                RestStrip()
                NumberPad(keys: keys, height: 46) { key in
                    switch key {
                    case "last": session.fillFromLast(session.activeSet)
                    case "next":
                        switch session.field {
                        case .weight:
                            Feel.entered()
                            session.focus(session.activeSet, .reps)
                        case .reps where session.lift.unilateral: session.focus(session.activeSet, .repsRight)
                        default: session.log()
                        }
                    default: session.key(key)
                    }
                }
            }
            .padding(6)
            .background(Sprint.s1.opacity(0.6) as Color, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .animation(Motion.calm, value: session.ratingFor != nil)
            .animation(Motion.calm, value: session.ratingNote)
        }
        .padding(.horizontal, Space.g3)
        .padding(.bottom, Space.g1)
        .background { backGlow }
        .onChange(of: session.setsDone) { old, new in
            guard new > old, !still else { return }
            withAnimation(.easeOut(duration: 0.27)) { glowUp = true }
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.easeInOut(duration: 0.6)) { glowUp = false }
            }
        }
        .sheet(isPresented: $showsLive) { LiveWorkoutView() }
        .sheet(isPresented: $showsDetail) {
            LiftDetailSheet(lift: session.lift, restEndsAt: session.restEndsAt)
        }
        .overlay {
            if let moment = session.recordMoment {
                RecordMomentView(moment: moment)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .animation(Motion.calm, value: session.recordMoment)
        .onAppear { Feel.prepareLogger() }
        .confirmationDialog("End this workout?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Finish and save") { session.finish() }
            Button("Keep it running") { session.showsLogger = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It keeps running in the bar at the bottom if you leave it open.")
        }
        // Finish sits next to the clock, so a stray tap shouldn't end a
        // workout with sets still to do.
        .confirmationDialog("Finish with \(setsLeft) \(setsLeft == 1 ? "set" : "sets") left?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish and save") { session.finish() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Sets you didn't tick aren't saved or counted.")
        }
    }

    /// Workout progress under the top bar: the percent in coral and the
    /// glowing bar, which flares each time a set lands.
    private var progressBar: some View {
        let count = session.lifts.count
        return GlowProgressBar(label: "Workout progress", value: progress,
                               detail: "\(liftsDone) of \(count) \(count == 1 ? "exercise" : "exercises")",
                               flare: session.setsDone)
            .padding(.horizontal, Space.g1)
            .accessibilityIdentifier("workoutProgress")
    }

    /// Solid black with a soft coral glow rising from the bottom edge. It
    /// sits behind everything, so it never covers a number or a key.
    private var backGlow: some View {
        ZStack(alignment: .bottom) {
            Sprint.bg
            RadialGradient(gradient: Gradient(stops: [.init(color: Sprint.coral.opacity(0.34), location: 0),
                                                      .init(color: Sprint.coral.opacity(0.11), location: 0.55),
                                                      .init(color: Sprint.coral.opacity(0), location: 1)]),
                           center: .bottom, startRadius: 0, endRadius: 230)
                .frame(height: 240)
                .frame(maxWidth: .infinity)
                .scaleEffect(x: 1.4, y: glowUp ? 1.25 : 1, anchor: .bottom)
                .opacity(glowUp ? 1 : 0.85)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var topBar: some View {
        HStack(spacing: Space.g3) {
            IconButton(systemName: "chevron.down", label: "Minimise workout") { session.showsLogger = false }
                .accessibilityIdentifier("minimiseWorkout")
            Button { showsLive = true } label: {
                HStack(spacing: 6) {
                    Circle().fill(session.isPaused ? Sprint.muted : Sprint.coral).frame(width: 6, height: 6)
                    Text(Mock.workoutName)
                    Text("·")
                    WorkoutClock().monospacedDigit()
                    if session.volume > 0 {
                        // Running volume: rolls up each time a set is ticked.
                        Text("·")
                        Text("\(session.volume.grouped) lb")
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(session.volume)))
                            .animation(reduceMotion || Motion.uiTesting ? nil : .snappy(duration: 0.3), value: session.volume)
                            .accessibilityIdentifier("workoutVolume")
                    }
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Sprint.muted)
                }
                .lineLimit(1)
                .font(.caption.weight(.semibold))
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Whole workout")
            .accessibilityIdentifier("openLive")
            Button("Finish") {
                if setsLeft > 0 { confirmFinish = true } else { session.finish() }
            }
                .buttonStyle(.sprint(.secondary, .small))
                .accessibilityIdentifier("finishWorkout")
        }
        .padding(.top, Space.g2)
    }

    private var liftHeader: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .lastTextBaseline) {
                Button { showsDetail = true } label: {
                    HStack(spacing: 6) {
                        Text(session.lift.name).font(.display(30, .black)).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.7)
                        Image(systemName: "info.circle").font(.system(size: 16, weight: .semibold)).foregroundStyle(Sprint.muted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(session.lift.name): history, records and how to")
                .accessibilityIdentifier("liftTitle")
                Spacer()
                Text(session.lift.bestText).tCap()
            }
            Label {
                Text(session.lift.unilateral ? "\(session.lift.kitLabel) · left and right" : session.lift.isPair ? "Dumbbells · weight is per hand" : session.lift.kitLabel)
            } icon: {
                EquipmentIcon(kind: session.lift.glyph, filled: true, size: 14)
                    .foregroundStyle(Sprint.coral)
            }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .accessibilityIdentifier("liftKit")
            if !session.liftStarted {
                HStack(spacing: Space.g2) {
                    Text("\(session.readiness)")
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(session.readiness >= 60 ? Sprint.green : Sprint.amber)
                        .padding(.horizontal, 5).frame(height: 20)
                        .background((session.readiness >= 60 ? Sprint.green : Sprint.amber).opacity(0.16) as Color, in: .rect(cornerRadius: 6))
                    Text(session.adaptWhy).tSub().lineLimit(1).minimumScaleFactor(0.85)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Readiness \(session.readiness). \(session.adaptWhy)")
            }
            if let p = session.partner(of: session.lift.id) {
                SupersetSwitch(partner: p.other, isFirst: p.isFirst)
            }
            HStack(spacing: Space.g2) {
                ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                    let done = (session.sets[lift.id] ?? []).allSatisfy(\.done)
                    Button { withAnimation(Motion.calm) { session.select(i) } } label: {
                        Capsule()
                            .fill(i == session.liftIndex ? Sprint.coral : done ? Sprint.coral.opacity(0.45) : Sprint.s2)
                            .frame(height: 5)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(lift.name), lift \(i + 1) of \(session.lifts.count)")
                }
            }
        }
    }

    private var setTable: some View {
        VStack(spacing: Space.g1) {
            HStack(spacing: Space.g2) {
                Text("Set").frame(width: 28, alignment: .leading)
                Text("Last").frame(maxWidth: .infinity, alignment: .leading)
                Text(session.lift.weightHeader).frame(width: 64)
                if session.lift.unilateral {
                    Text("L").frame(width: 44)
                    Text("R").frame(width: 44)
                } else {
                    Text("Reps").frame(width: 56)
                }
                Color.clear.frame(width: 40, height: 1)
            }
            .tCap()
            if !session.warmupsHidden.contains(session.lift.id), !session.currentSets.contains(where: \.done) {
                let w = session.warmups(for: session.lift)
                if !w.isEmpty { WarmupRow(warmups: w).transition(.opacity) }
            }
            ForEach(Array(session.currentSets.enumerated()), id: \.element.id) { i, set in
                SetRow(index: i, set: set)
            }
        }
        .animation(Motion.calm, value: session.liftIndex)
        .animation(Motion.brisk, value: session.activeSet)
    }
}

private struct SetRow: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    let set: SetEntry
    /// The coral outline lands on the next set 300 ms after a tick, once the
    /// sweep on the row above has finished.
    @State private var outlined = false
    /// Press and hold the weight to see it as a percent of your max.
    @State private var percentShown = false

    private var active: Bool { session.activeSet == index && !set.done }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        HStack(spacing: Space.g2) {
            Text("\(index + 1)").font(.display(20, .heavy)).monospacedDigit()
                .foregroundStyle(set.done ? Sprint.muted : Color.white)
                .frame(width: 28, alignment: .leading)
            Group {
                if set.isRecord {
                    Tag(text: "Record")
                } else {
                    Button(lastText) { session.fillFromLast(index) }
                        .font(.subheadline.weight(.medium)).monospacedDigit()
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy last time, \(session.lift.weightText(set.prevWeight)) for \(set.prevReps)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if session.lift.equipment.hasWeight {
                cell("\(set.weight)", field: .weight, width: 64)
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
            } else {
                Text("BW").font(.display(18, .heavy)).foregroundStyle(Sprint.muted)
                    .frame(width: 64, height: 38)
                    .accessibilityLabel("Body weight")
            }
            if session.lift.unilateral {
                cell("\(set.reps)", field: .reps, width: 44)
                cell("\(set.repsRight ?? set.reps)", field: .repsRight, width: 44)
            } else {
                cell("\(set.reps)", field: .reps, width: 56)
            }
            Button {
                withAnimation(Motion.brisk) { _ = session.log(index) }
            } label: {
                ZStack {
                    if set.done && set.isRecord {
                        // The set that beat a record trades its check for the mark.
                        RecordMark(size: 30)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    } else {
                        // Set complete A: the box springs and the check draws itself.
                        CheckGlyph()
                            .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                            .opacity(set.done ? 0 : 1)
                        CheckGlyph()
                            .trim(from: 0, to: set.done ? 1 : 0)
                            .stroke(Sprint.coralInk, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                            .animation(still ? nil : .easeOut(duration: 0.22).delay(0.04), value: set.done)
                    }
                }
                .frame(width: 22, height: 22)
                .frame(width: 40, height: 40)
                .background(set.done ? (set.isRecord ? Sprint.goldSoft : Sprint.coral) : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .scaleEffect(set.done ? 1 : 0.94)
                .animation(still ? nil : .spring(duration: 0.34, bounce: 0.5), value: set.done)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.done ? "Set \(index + 1) logged" : "Log set \(index + 1)")
            .accessibilityHint(set.done ? "Tap to undo" : "")
            .accessibilityIdentifier("check-\(index)")
        }
        .frame(minHeight: 48)
        .padding(.horizontal, Space.g2)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(active ? Sprint.s1 : Color.clear)
                // The coral sweep from the leading edge: a snappy 300 ms spring.
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(set.isRecord ? Sprint.goldSoft : Sprint.coralSoft)
                    .mask(alignment: .leading) {
                        Rectangle().scaleEffect(x: set.done ? 1 : 0, anchor: .leading)
                    }
                    .animation(still ? nil : .snappy(duration: 0.3), value: set.done)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Sprint.coral.opacity(0.85), lineWidth: 1.5)
                .opacity(active && outlined ? 1 : 0)
        }
        .task(id: active) {
            guard active else { outlined = false; return }
            if still || outlined { outlined = true; return }
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.18)) { outlined = true }
        }
    }

    private var lastText: String {
        let w = session.lift.equipment.hasWeight ? "\(set.prevWeight) × " : ""
        if session.lift.unilateral { return "\(w)\(set.prevReps)/\(set.prevRight ?? set.prevReps)" }
        return session.lift.equipment.hasWeight ? "\(w)\(set.prevReps)" : "\(set.prevReps) reps"
    }

    private func cell(_ text: String, field: WorkoutSession.Field, width: CGFloat) -> some View {
        let focused = active && session.field == field
        return Button { session.focus(index, field) } label: {
            Text(text)
                .font(.display(22, .heavy)).monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(set.done ? Sprint.muted : Color.white)
                .frame(width: width, height: 38)
                .background(set.done ? Color.clear : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    if focused {
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(Sprint.coral, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(field == .weight ? "weight" : field == .repsRight ? "repsRight" : "reps")-\(index)")
        .accessibilityLabel(field == .weight ? session.lift.weightText(Int(text) ?? 0) : field == .repsRight ? "\(text) reps right" : session.lift.unilateral ? "\(text) reps left" : "\(text) reps")
    }
}

/// Warm-ups built for your plates, as one row of chips so the working sets
/// stay in view. Tap to tick; they never count toward volume or records.
private struct WarmupRow: View {
    @Environment(WorkoutSession.self) private var session
    let warmups: [SmartSets.Warmup]

    var body: some View {
        let done = session.warmupsDone[session.lift.id] ?? []
        HStack(spacing: 6) {
            Text("W").font(.caption.weight(.heavy)).foregroundStyle(Sprint.amber)
                .frame(width: 22, height: 22)
                .background(Sprint.amber.opacity(0.16) as Color, in: .rect(cornerRadius: 6))
                .accessibilityLabel("Warm-ups")
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(warmups.enumerated()), id: \.element.id) { i, w in
                        let on = done.contains(i)
                        Button { session.toggleWarmup(i) } label: {
                            VStack(spacing: 0) {
                                Text("\(w.weight) × \(w.reps)").font(.footnote.weight(.bold)).monospacedDigit()
                                if !w.plates.isEmpty {
                                    Text(w.plates).font(.caption2.weight(.semibold)).foregroundStyle(on ? Sprint.coralInk.opacity(0.7) : Sprint.muted)
                                }
                            }
                            .foregroundStyle(on ? Sprint.coralInk : Color.white)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 40)
                            .background(on ? Sprint.coral : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Warm-up \(i + 1): \(w.weight) for \(w.reps)\(w.plates.isEmpty ? "" : ", \(w.plates) a side")")
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("warmup-\(i)")
                    }
                }
            }
            .scrollIndicators(.hidden)
            Button { withAnimation(Motion.calm) { _ = session.warmupsHidden.insert(session.lift.id) } } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Sprint.muted)
                    .frame(width: 32, height: 40).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide warm-ups")
        }
        .padding(.horizontal, Space.g2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warmupRow")
    }
}

/// "How hard was that?" after a set: 6 to 10 in half steps, each with the
/// reps it leaves. Optional, never blocks logging, and the next set moves
/// with it.
private struct EffortRow: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let note = session.ratingNote, session.ratingFor == nil {
                HStack(spacing: Space.g2) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.caption.weight(.bold)).foregroundStyle(Sprint.coral)
                    Text(note).font(.footnote.weight(.semibold)).lineLimit(2)
                    Spacer(minLength: 0)
                    Button { withAnimation(Motion.calm) { session.ratingNote = nil } } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Sprint.muted)
                            .frame(width: 32, height: 32).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }
                .accessibilityElement(children: .combine)
            } else {
                HStack {
                    Text("How hard was that?").font(.footnote.weight(.semibold))
                    Spacer()
                    Button("Skip") { withAnimation(Motion.calm) { session.ratingFor = nil } }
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

/// The current lift's sets as pills under the table: ticked sets show a
/// coral check and what you did, the one you're on is outlined coral, and
/// the rest wait dimmed.
private struct SetPills: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The set you're on: the focused one, or else the first not ticked.
    private var current: Int? {
        let list = session.currentSets
        if list.indices.contains(session.activeSet), !list[session.activeSet].done { return session.activeSet }
        return list.firstIndex { !$0.done }
    }

    var body: some View {
        let list = session.currentSets
        let now = current
        HStack(spacing: 6) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, set in
                pill(i, set, now: now == i)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setPills")
    }

    private func done(_ set: SetEntry) -> String {
        let lift = session.lift
        if !lift.equipment.hasWeight { return "\(set.reps) reps" }
        if lift.unilateral { return "\(set.weight) × \(set.reps)/\(set.repsRight ?? set.reps)" }
        return "\(set.weight) × \(set.reps)"
    }

    private func pill(_ i: Int, _ set: SetEntry, now: Bool) -> some View {
        let ink = set.isRecord ? Color(red: 0.14, green: 0.10, blue: 0) : Sprint.coralInk
        return HStack(spacing: 5) {
            ZStack {
                Circle().fill(set.done ? (set.isRecord ? Sprint.gold : Sprint.coral) : now ? Sprint.coralSoft : Sprint.s3)
                Text("\(i + 1)")
                    .font(.caption2.weight(.bold)).monospacedDigit()
                    .foregroundStyle(now ? Sprint.coral : Color.white)
                    .opacity(set.done ? 0 : 1)
                CheckGlyph()
                    .trim(from: 0, to: set.done ? 1 : 0)
                    .stroke(ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 11, height: 11)
                    .animation(still ? nil : .easeOut(duration: 0.22).delay(0.05), value: set.done)
            }
            .frame(width: 16, height: 16)
            .scaleEffect(set.done ? 1 : 0.92)
            Text(set.done ? done(set) : "Set \(i + 1)")
                .font(.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(set.done ? Color.white : now ? Sprint.coral : Sprint.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 32)
        .background(now ? Sprint.coral.opacity(0.08) as Color : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .strokeBorder(Sprint.coral, lineWidth: 1.5)
                .opacity(now ? 1 : 0)
        }
        .opacity(set.done || now ? 1 : 0.55)
        .animation(still ? nil : .spring(duration: 0.34, bounce: 0.3), value: set.done)
        .animation(still ? nil : .easeOut(duration: 0.18), value: now)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(set.done ? "Set \(i + 1), \(done(set)), done" : now ? "Set \(i + 1), current" : "Set \(i + 1), to do")
        .accessibilityIdentifier("setPill-\(i)")
    }
}

/// What comes after this lift: the next lift with sets left and how many.
private struct UpNextCard: View {
    @Environment(WorkoutSession.self) private var session

    private var next: Lift? {
        let lifts = session.lifts
        let i = session.liftIndex
        let open: (Lift) -> Bool = { lift in (session.sets[lift.id] ?? []).contains { !$0.done } }
        if i + 1 < lifts.count, let later = lifts[(i + 1)...].first(where: open) { return later }
        if i > 0, let earlier = lifts[..<i].first(where: open) { return earlier }
        return nil
    }

    private func setCount(_ lift: Lift) -> Int {
        let n = (session.sets[lift.id] ?? []).count
        return n > 0 ? n : lift.sets
    }

    var body: some View {
        let lift = next
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Up next").tCap()
                Group {
                    if let lift {
                        let n = setCount(lift)
                        Text("\(lift.name) · \(n) \(n == 1 ? "set" : "sets")")
                    } else {
                        Text("Then you're done")
                    }
                }
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            Spacer(minLength: Space.g2)
            if let lift {
                EquipmentIcon(kind: lift.glyph, size: 22)
                    .foregroundStyle(Sprint.faint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1.opacity(0.82) as Color, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("upNext")
    }
}

/// Rest lives here: counts down above the pad, −15, +15 and Skip, then
/// turns solid coral with the next set for a moment.
///
/// When a set is ticked the countdown grows out of the check column as a
/// Liquid Glass capsule and settles above the pad. The digits roll down,
/// the fill drains, both turn coral for the last 10 seconds, and at zero
/// the capsule gives way to the Go strip with one spring pop.
struct RestStrip: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                LoadStrip()
            } else if session.restPending {
                idle
            } else if !session.liftStarted {
                SuggestStrip()
            } else if showsLoad {
                LoadStrip()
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

    /// Ticks once a second from the start of rest. UI tests get a still
    /// frame so the app goes idle between queries.
    @ViewBuilder
    private func resting(_ end: Date) -> some View {
        let start = end.addingTimeInterval(-TimeInterval(session.restTotal))
        if Motion.uiTesting {
            restCapsule(start: start, end: end, left: max(0, Int(end.timeIntervalSinceNow.rounded(.up))))
        } else {
            TimelineView(.periodic(from: start, by: 1)) { context in
                restCapsule(start: start, end: end, left: max(0, Int(end.timeIntervalSince(context.date).rounded(.up))))
            }
        }
    }

    private func restCapsule(start: Date, end: Date, left: Int) -> some View {
        let closing = left <= 10
        return HStack(spacing: Space.g2) {
            if session.undoable != nil {
                undoButton
            } else {
                Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Text(TimeInterval(left).clock)
                .font(.display(24, .heavy)).monospacedDigit()
                .foregroundStyle(closing ? Sprint.coral : Color.white)
                .contentTransition(.numericText(countsDown: true))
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
        .background {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Color.clear
                    if Motion.uiTesting || reduceMotion {
                        // Stepped once a second, no sliding.
                        let total = max(1, end.timeIntervalSince(start))
                        let fraction = max(0, min(1, Double(left) / total))
                        Rectangle()
                            .fill(drain(closing))
                            .frame(width: geo.size.width * CGFloat(fraction))
                    } else {
                        ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.linear)
                            .tint(drain(closing))
                            .scaleEffect(x: 1, y: geo.size.height / 4, anchor: .center)
                    }
                }
            }
            .clipShape(.capsule)
            .animation(still ? nil : .easeOut(duration: 0.25), value: closing)
        }
        .glassEffect(.regular, in: .capsule)
    }

    /// The draining fill: quiet, then coral for the last 10 seconds.
    private func drain(_ closing: Bool) -> Color {
        closing ? Sprint.coral.opacity(0.4) : Color.white.opacity(0.12)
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

/// Before the first set: Match last time, Beat it, or Adapt to readiness.
private struct SuggestStrip: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Suggestion.allCases) { s in
                let v = session.suggestion(s, for: session.lift)
                let on = session.picks[session.lift.id] == s
                Button { withAnimation(Motion.brisk) { session.pick(s) } } label: {
                    VStack(spacing: 2) {
                        Text(s.rawValue).font(.caption2.weight(.semibold))
                            .foregroundStyle(on ? Sprint.coral : Sprint.muted)
                        Text(session.lift.equipment.hasWeight ? "\(v.weight) × \(v.reps)" : "\(v.reps) reps").font(.display(18, .heavy)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(on ? Sprint.coralSoft : Color.clear, in: .rect(cornerRadius: 9, style: .continuous))
                    .overlay {
                        if on { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Sprint.coral, lineWidth: 1.5) }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(s.rawValue): \(session.lift.weightText(v.weight)) for \(v.reps)")
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("suggest-\(s.rawValue)")
            }
        }
        .padding(3)
        .frame(minHeight: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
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
        let last = session.last(lift).weight
        switch lift.equipment {
        case .barbell:
            PlateStrip()
        case .dumbbell:
            let pair = Loading.dumbbellPair(for: w)
            strip(icon: "dumbbell.fill", count: lift.isPair ? 2 : 1,
                  title: lift.isPair ? "Grab the \(pair)s" : "Grab one \(pair)",
                  note: pair != w ? "No \(w)s on the rack. Closest is \(pair)" : change(w, last, unit: lift.isPair ? "a hand" : ""),
                  badge: lift.isPair ? "\(pair * 2) lb total" : "Rack to \(Loading.dumbbellMax)")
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
                  note: w < last ? "Less help than last time" : "Less assist is harder",
                  badge: "You lift \(max(0, Loading.bodyweight - w))")
        case .bodyweight:
            EmptyView()
        }
    }

    private func change(_ w: Int, _ last: Int, unit: String) -> String {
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
        let made = Double(session.activeWeight) - now.left * 2
        HStack(spacing: Space.g2) {
            BarSide(plates: now.list)
                .frame(width: 84, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(Plates.line(now.list)).font(.display(20, .heavy)).monospacedDigit().lineLimit(1)
                Group {
                    if now.left > 0.01 {
                        Text("Can't make \(session.activeWeight). Closest is \(Plates.text(made))")
                    } else {
                        Text(Plates.change(from: before.list, to: now.list))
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
