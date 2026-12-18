import SwiftUI

// The logger's full pages (mockups/app-v1, src/lg-sheets.js): a back key,
// a title in Unbounded, then cards of short rows on the surface grey. The
// prototype's sheets are full pages here (the owner's rule), with the
// same rows: an icon, a short label, the value or a control on the right,
// destructive rows last in red words.

/// The page's back key: a 40 pt raised circle in a 44 pt target.
struct LgrBackKey: View {
    var label = "Back"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BruutGlyphView(glyph: .back, size: 16, color: BruutColor.text)
                .frame(width: 40, height: 40)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(label)
    }
}

/// A full page: back key and title, then the body, scrolling unless the
/// body scrolls itself (a list).
struct LgrPage<Content: View>: View {
    let title: String
    var back = "Back"
    /// The back key's identifier, when tests look for it.
    var backID: String? = nil
    var scrolls = true
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                LgrBackKey(label: back) { dismiss() }
                    .accessibilityIdentifier(backID ?? "pageBack")
                Text(title)
                    .font(BruutFont.wide(20, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LgrLook.gutter - 2)
            .padding(.vertical, 8)
            if scrolls {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) { content() }
                        .padding(.horizontal, LgrLook.gutter)
                        .padding(.top, 6)
                        .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                content()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .bruutBackground(BruutColor.page)
    }
}

/// A card of rows on the surface grey, 20 pt corners.
struct LgrCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            // The last row's hairline sits on the card's edge: cover it.
            .overlay(alignment: .bottom) {
                Rectangle().fill(BruutColor.surface).frame(height: 1).allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
            .clipShape(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous))
    }
}

/// A row's look: icon, label, value, chevron, and a hairline under it.
struct LgrRowFace: View {
    var icon: String? = nil
    let label: String
    var detail: String? = nil
    var chevron = true
    var ink: Color = BruutColor.text
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            Text(label)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if let detail {
                Text(detail)
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            if chevron { BruutGlyphView(glyph: .chevron, size: 10, color: BruutColor.grey2) }
        }
        .frame(minHeight: 48)
        .opacity(enabled ? 1 : 0.4)
        .contentShape(.rect)
        .overlay(alignment: .bottom) {
            Rectangle().fill(BruutColor.hair).frame(height: 1)
                .padding(.leading, icon == nil ? 0 : 36)
                .allowsHitTesting(false)
        }
    }
}

/// A tappable row.
struct LgrRow: View {
    var icon: String? = nil
    let label: String
    var detail: String? = nil
    var chevron = true
    var ink: Color = BruutColor.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LgrRowFace(icon: icon, label: label, detail: detail, chevron: chevron, ink: ink)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(detail.map { "\(label), \($0)" } ?? label)
    }
}

/// A row with − value + on the right (Sets, Rest). VoiceOver adjusts it.
struct LgrStepperRow: View {
    var icon: String? = nil
    let label: String
    let value: String
    var canLess = true
    var canMore = true
    let less: () -> Void
    let more: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.grey1)
                    .frame(width: 24)
            }
            Text(label)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            round("minus", enabled: canLess, action: less)
            Text(value)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.text)
                .monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 44)
            round("plus", enabled: canMore, action: more)
        }
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            Rectangle().fill(BruutColor.hair).frame(height: 1)
                .padding(.leading, icon == nil ? 0 : 36)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canMore { more() }
            case .decrement: if canLess { less() }
            @unknown default: break
            }
        }
    }

    private func round(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(BruutFont.text(12, .bold, type))
                .foregroundStyle(BruutColor.text)
                .frame(width: 32, height: 32)
                .background(Circle().fill(BruutColor.key))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

/// A row with a switch on the right.
struct LgrSwitchRow: View {
    var icon: String? = nil
    let label: String
    @Binding var isOn: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                if let icon {
                    Image(systemName: icon)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .font(BruutFont.text(15, .semibold, type))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(2)
            }
        }
        .tint(BruutToggleStyle.on)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            Rectangle().fill(BruutColor.hair).frame(height: 1)
                .padding(.leading, icon == nil ? 0 : 36)
                .allowsHitTesting(false)
        }
    }
}

/// Words under a card, grey.
struct LgrFootnote: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text(text)
            .font(BruutFont.text(13, .medium, type))
            .foregroundStyle(BruutColor.grey2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

// MARK: - The lift's options (•••)

/// The lift's ••• page (lg-sheets.js lg-menu): one compact list, grouped.
/// Sets and Rest step in place; Warm-ups is a switch; the rest open their
/// page once this one has gone. Skip and End last, in red words. Everything
/// the old menu offered is here.
struct LgrLiftOptionsPage: View {
    enum Pick { case progression, swap, note, plates, targets, how, history, reorder, shorter, skip, end }

    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    let lift: Lift
    let index: Int
    /// The current lift's controls carry plain identifiers.
    let current: Bool
    /// An option that opens a page or moves the list, run once this page has gone.
    let pick: (Pick) -> Void
    @State private var noTrialAvailable = false

    private var list: [SetEntry] { session.sets[lift.id] ?? [] }
    private var canLog: Bool { session.canLog(lift.id) }

    private func tag(_ base: String) -> String { current ? base : "\(base)-\(lift.id)" }

    private func choose(_ p: Pick) {
        pick(p)
        dismiss()
    }

    var body: some View {
        LgrPage(title: HomeLiftName.shown(lift.name), back: "Back to the logger") {
            setup
            more
            if TrainingMode.featuresOn { coach }
            ending
        }
        .alert("No matching rest trial", isPresented: $noTrialAvailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("There isn’t enough comparable work for a trial with this setup. Your current timer stays the same.")
        }
        .accessibilityIdentifier("liftOptions")
    }

    // MARK: Sets, rest, warm-ups, progression

    private var setup: some View {
        let rest = session.restAfter(lift.id)
        let restable = session.partner(of: lift.id) == nil && session.prescriptions[lift.id] != nil
        return LgrCard {
            LgrStepperRow(icon: "list.bullet", label: "Sets", value: "\(list.count)",
                          canLess: canLog && list.count > 1 && lastOpen != nil, canMore: canLog,
                          less: removeOpenSet,
                          more: { withAnimation(still ? nil : BruutSpring.settle) { session.addSet(to: lift.id) } })
                .accessibilityIdentifier(tag("optionSets"))
            if restable {
                LgrStepperRow(icon: "timer", label: "Rest", value: TimeInterval(rest).clock,
                              canLess: canLog && rest > 15, canMore: canLog && rest < 600,
                              less: { session.chooseRestToday(max(15, rest - 15), for: lift.id) },
                              more: { session.chooseRestToday(min(600, rest + 15), for: lift.id) })
                    .accessibilityIdentifier(tag("optionRest"))
                if session.liveState.todayRest?[lift.id] != nil {
                    LgrRow(icon: "arrow.uturn.backward", label: "Usual rest", chevron: false) {
                        session.chooseRestToday(nil, for: lift.id)
                    }
                    .disabled(!canLog)
                }
            }
            LgrSwitchRow(icon: "flame", label: "Warm-ups", isOn: warmupsOn)
                .disabled(!canLog)
                .accessibilityIdentifier(tag("warmupsSwitch"))
            if session.warmupSets[lift.id] != nil {
                LgrRow(icon: "plus", label: "Add one warm-up", chevron: false) { session.addWarmup(to: lift.id) }
                    .disabled(!canLog)
                    .accessibilityIdentifier(tag("addWarmup"))
            }
            if TrainingMode.canTrain, !session.isProgramSession {
                LgrRow(icon: "slider.horizontal.3", label: "Reps and rest",
                       detail: LoggerLayout.scheme(list, reps: lift.reps)) { choose(.progression) }
                    .disabled(!canLog)
                    .accessibilityHint("Set the rep range, reps to add and weight to add for next time.")
                    .accessibilityIdentifier(tag("liftProgression"))
            }
        }
    }

    // MARK: Swap, superset, note, plates, targets, how to, history, reorder

    private var more: some View {
        let partner = session.partner(of: lift.id)
        let next = index + 1 < session.lifts.count ? session.lifts[index + 1] : nil
        return LgrCard {
            LgrRow(icon: "arrow.triangle.2.circlepath", label: "Swap") { choose(.swap) }
                .disabled(!session.canSwap(lift.id))
                .accessibilityHint("Another lift in its place, while nothing on it is logged.")
                .accessibilityIdentifier(tag("liftSwap"))
            if let partner {
                LgrRow(icon: "link", label: "Split superset",
                       detail: session.lifts.first(where: { $0.id == partner.other }).map { HomeLiftName.shown($0.name) },
                       chevron: false) {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) { session.breakSuperset(lift.id) }
                }
                .disabled(!canLog)
                .accessibilityIdentifier(tag("optionSuperset"))
            } else if let next, !session.started(lift.id), !session.started(next.id) {
                LgrRow(icon: "link", label: "Superset", detail: HomeLiftName.shown(next.name), chevron: false) {
                    Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                        session.makeSuperset(lift.id, with: next.id, rest: session.restAfter(lift.id))
                    }
                }
                .disabled(!canLog || !session.canLog(next.id))
                .accessibilityHint("Alternate sets with \(next.name).")
                .accessibilityIdentifier(tag("optionSuperset"))
            }
            LgrRow(icon: "square.and.pencil", label: session.workoutNote == nil ? "Workout note" : "Edit workout note") {
                choose(.note)
            }
            .accessibilityIdentifier(tag("workoutNote"))
            if lift.equipment != .bodyweight && lift.equipment != .band {
                LgrRow(icon: "scalemass", label: "Plates", detail: platesDetail) { choose(.plates) }
                    .disabled(!canLog)
                    .accessibilityIdentifier(tag("optionPlates"))
            }
            LgrRow(icon: "scope", label: "Targets") { choose(.targets) }
                .disabled(!session.canSetTargets(lift))
                .accessibilityIdentifier(tag("liftTargets"))
            LgrRow(icon: "figure.strengthtraining.traditional", label: "How to") { choose(.how) }
                .accessibilityIdentifier(tag("optionHow"))
            LgrRow(icon: "clock.arrow.circlepath", label: "History and records") { choose(.history) }
                .accessibilityIdentifier(tag("optionHistory"))
            if session.lifts.count > 1 {
                LgrRow(icon: "arrow.up.arrow.down", label: "Reorder lifts") { choose(.reorder) }
                    .accessibilityIdentifier(tag("optionReorder"))
            }
        }
    }

    private var platesDetail: String {
        switch lift.equipment {
        case .barbell: "per side"
        case .dumbbell: lift.hands == 1 ? "one bell" : "pair"
        case .machine, .cable: "pin"
        default: ""
        }
    }

    // MARK: Coach's options (training features on)

    @ViewBuilder
    private var coach: some View {
        let request = session.prescriptions[lift.id]
        let technique = canLog && list.contains(where: { $0.done }) && request.map { !$0.temporary } == true
        let trial = RestPolicy.hints && canLog && !session.started(lift.id) && session.partner(of: lift.id) == nil
            && session.liveState.todayRest?[lift.id] == nil
            && request.map { !$0.program && !$0.temporary && $0.plateau == nil && $0.repStyle?.maintaining != true } == true
        LgrCard {
            if session.canUndoShorter {
                LgrRow(icon: "arrow.uturn.backward", label: "Undo shorter day", chevron: false) { session.undoShorterToday() }
            } else if !session.shorterToday, !session.isProgramSession, !session.hasLoggedWork, !session.hasStoppedWork {
                LgrRow(icon: "hourglass", label: "Shorter today") { choose(.shorter) }
            }
            if technique {
                Menu {
                    Button("Better control") { session.reportTechnique(.betterControl, for: lift.id) }
                    Button("Consistent range of motion") { session.reportTechnique(.consistentRange, for: lift.id) }
                    Button("Changed technique · skip comparison") { session.reportTechnique(.changedTechnique, for: lift.id) }
                    if let t = request?.technique {
                        Button("Clear · \(t.observation)") { session.reportTechnique(nil, for: lift.id) }
                    }
                } label: {
                    LgrRowFace(icon: "hand.raised", label: "Technique this visit",
                               detail: request?.technique == nil ? nil : "Noted")
                }
                .accessibilityIdentifier(tag("optionTechnique"))
            }
            if trial {
                LgrRow(icon: "timer", label: "Review rest trial") {
                    noTrialAvailable = !session.reopenPlateau(for: lift.id)
                }
                .accessibilityIdentifier("reviewRestTrial")
            }
            LgrSwitchRow(icon: "chart.line.downtrend.xyaxis", label: "Live hints for repeated rep drops", isOn: Binding(
                get: { session.declineAdviceEnabled },
                set: { session.declineAdviceEnabled = $0 }
            ))
            .accessibilityHint("Optional across workouts. Your targets stay the same.")
        }
    }

    // MARK: Skip and End

    private var ending: some View {
        HStack(spacing: 0) {
            if session.hasOpenSets(lift.id) {
                redKey("Skip lift", id: "liftSkip") { choose(.skip) }
                Rectangle().fill(BruutColor.hair).frame(width: 1, height: 24)
            }
            redKey("End lift", id: "liftEnd") { choose(.end) }
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
        .disabled(!canLog)
    }

    private func redKey(_ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(BruutFont.text(15, .semibold, type))
                .foregroundStyle(BruutColor.redText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityIdentifier(tag(id))
    }

    // MARK: Helpers

    private var still: Bool { reduceMotion || Motion.uiTesting }

    /// The last set not yet ticked: the one − takes off.
    private var lastOpen: Int? { list.lastIndex(where: { !$0.done }) }

    private func removeOpenSet() {
        guard let n = lastOpen, WorkoutSession.canRemove(from: list) else { return }
        withAnimation(still ? nil : BruutSpring.settle) { _ = session.removeSet(n, from: lift.id) }
    }

    /// On when this workout has warm-ups for the lift (added, or suggested
    /// and shown); off takes them off or hides the suggestion.
    private var warmupsOn: Binding<Bool> {
        Binding(
            get: {
                let warm = session.warmupRows(for: lift)
                return session.warmupSets[lift.id] != nil || (warm.suggested && !warm.rows.isEmpty)
            },
            set: { on in
                Motion.perform(Motion.glide, reduceMotion: reduceMotion) {
                    if on { session.addWarmups(to: lift.id) } else { session.removeWarmups(from: lift.id) }
                }
            }
        )
    }
}

// MARK: - Reorder

/// Reorder lifts (lg-sheets.js lg-reorder): the workout's lifts, dragged
/// into a new order. Each move is the session's own, with its Undo.
struct LgrReorderPage: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dynamicTypeSize) private var type
    let move: (String, Int) -> Void

    var body: some View {
        LgrPage(title: "Reorder lifts", back: "Back to the logger", scrolls: false) {
            List {
                Section {
                    ForEach(session.lifts) { lift in
                        HStack(spacing: 12) {
                            LiftThumb(name: lift.name, glyph: lift.glyph, size: 32)
                                .accessibilityHidden(true)
                            Text(HomeLiftName.shown(lift.name))
                                .font(BruutFont.text(15, .semibold, type))
                                .foregroundStyle(BruutColor.text)
                                .lineLimit(2)
                            Spacer(minLength: 8)
                            if !session.hasOpenSets(lift.id) && session.started(lift.id) {
                                BruutDoneDisc(size: 18)
                            }
                        }
                        .frame(minHeight: 48)
                        .listRowBackground(BruutColor.surface)
                        .listRowSeparatorTint(BruutColor.hair)
                    }
                    .onMove { from, to in
                        guard let start = from.first, session.lifts.indices.contains(start) else { return }
                        move(session.lifts[start].id, to > start ? to - 1 : to)
                    }
                } footer: {
                    Text("Drag to change the order. Today only.")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            .accessibilityIdentifier("reorderLifts")
        }
    }
}

/// A round key with a symbol: 40 pt on the raised grey, 44 pt to tap.
struct LgrRoundKey: View {
    let symbol: String
    let label: String
    var size: CGFloat = 40
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(BruutFont.text(15, .bold, type))
                .foregroundStyle(BruutColor.text)
                .frame(width: size, height: size)
                .background(Circle().fill(BruutColor.raised))
                .overlay { Circle().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(LgrPress())
        .accessibilityLabel(label)
    }
}
