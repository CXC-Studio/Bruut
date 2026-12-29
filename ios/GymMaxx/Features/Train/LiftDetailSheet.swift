import SwiftUI

/// History, records and how to for one lift. Opens over the logger too,
/// with the rest countdown in its header so you never lose your place.
///
/// The lift's name, kit and muscles head the sheet and scroll away; the
/// three sections stay pinned under the thumb as board-style tabs, and the
/// one you last picked is where it opens next time (unless the way in asks
/// for one: the logger's drawing opens How to).
///
/// Every number here comes from the sets logged on this phone, through one
/// `LiftSeries` built when the sheet opens and one `LiftRecordBoard` made
/// from it. A lift with none shows an empty state, never the demo's figures.
/// UI tests (`-uiTesting`) get a fixed demo history made from the demo lift
/// instead, so the screenshots match, and always open on History.
struct LiftDetailSheet: View {
    enum Pane: String, CaseIterable, Identifiable { case history = "History", records = "Records", how = "How to"; var id: Self { self } }

    /// The time machine's place in the scroll, for a session tapped below it.
    static let chartAnchor = "liftDetailChart"
    /// The section last picked by hand.
    static let paneKey = "liftDetailPane"

    let lift: Lift
    var footer = "Back to sets"
    var restEndsAt: Date?
    var workout: WorkoutSession?
    @State private var pane: Pane
    /// Built once per sheet; the time machine scrubs over it.
    @State private var series: LiftSeries
    @State private var board: LiftRecordBoard
    @State private var showLoad = false
    /// A swap from How to, opened as its own sheet.
    @State private var swapLift: Lift?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `startPane` picks the section it opens on (the logger's drawing
    /// opens How to); without one it opens where you last left it.
    init(lift: Lift, footer: String = "Back to sets", restEndsAt: Date? = nil, startPane: Pane? = nil, workout: WorkoutSession? = nil) {
        self.lift = lift
        self.footer = footer
        self.restEndsAt = restEndsAt
        self.workout = workout
        _pane = State(initialValue: startPane ?? Self.remembered)
        let series = LiftSeries.forSheet(lift)
        _series = State(initialValue: series)
        _board = State(initialValue: LiftRecordBoard.build(series))
    }

    /// A library lift on its own, with whatever this phone has logged for
    /// it: for browsing the exercise library.
    init(exercise: Exercise, footer: String = "Close") {
        self.init(lift: LiftHistory.apply(Lift.fresh(exercise)), footer: footer)
    }

    /// The section picked by hand last time; History at first and in UI tests.
    static var remembered: Pane {
        guard !Motion.uiTesting else { return .history }
        return Pane(rawValue: UserDefaults.standard.string(forKey: paneKey) ?? "") ?? .history
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    header
                        .padding(.horizontal, Space.gutter)
                        .padding(.top, Space.g4)
                        .padding(.bottom, Space.g2)
                    Section {
                        Group {
                            #if canImport(AVKit)
                            if pane != .records, ShoulderPressDemo.available(for: lift) {
                                PressStudy(last: series.sessions.last)
                                    .padding(.bottom, Space.g3)
                            }
                            #endif
                            switch pane {
                            case .history: history(proxy)
                            case .records: LiftRecordsView(series: series, board: board)
                            case .how:
                                LiftHowToView(lift: lift) { e in swapLift = LiftHistory.apply(Lift.fresh(e)) }
                            }
                        }
                        .padding(.horizontal, Space.gutter)
                        .padding(.top, Space.g3)
                        .padding(.bottom, Space.g6)
                        .transition(.opacity)
                    } header: {
                        tabs
                    }
                }
            }
            .scrollIndicators(.hidden)
            .animation(reduceMotion ? nil : Motion.glide, value: pane)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let workout, let end = workout.restEndsAt {
                LgrRestLine(end: end, total: workout.restTotal, hint: "Back to sets") { dismiss() }
                    .environment(workout)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(footer) { dismiss() }
                .buttonStyle(.sprint())
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.g2)
                .padding(.bottom, Space.g2)
                .background(ProgressInk.page)
        }
        .background(ProgressInk.page)
        .onChange(of: lift.id) {
            let s = LiftSeries.forSheet(lift)
            series = s
            board = LiftRecordBoard.build(s)
        }
        .sheet(isPresented: $showLoad) {
            LoadDetailSheet(lift: lift, weight: lift.today)
        }
        .sheet(item: $swapLift) { other in
            LiftDetailSheet(lift: other, footer: "Close")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .top, spacing: Space.g3) {
                ProgressFigure(lift: lift.name)
                VStack(alignment: .leading, spacing: 6) {
                    Text(ProgressInk.name(lift.name))
                        .font(TileType.number(24))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: Space.tile) {
                        ForEach(tags, id: \.self) { tagPill($0) }
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: Space.g2)
                if Self.showsLoad(lift) {
                    // Look only: the rack or the loaded bar for today's weight.
                    IconButton(systemName: lift.equipment == .dumbbell ? "dumbbell.fill" : "scalemass.fill",
                               label: loadLabel) { showLoad = true }
                        .accessibilityIdentifier("liftLoad")
                }
                CloseButton { dismiss() }
            }
            if workout == nil, let restEndsAt, restEndsAt > .now {
                Label { Countdown(start: .now, end: restEndsAt).monospacedDigit() } icon: { Image(systemName: "timer") }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, Space.g3)
                    .frame(minHeight: 28)
                    .foregroundStyle(Color.white)
                    .background(BoardPalette.steel, in: .capsule)
                    .accessibilityLabel("Rest running")
            }
        }
    }

    /// "Barbell", "Chest", "One side": what the lift is, at a glance.
    private var tags: [String] {
        var out = [lift.kitLabel]
        if !lift.primary.isEmpty { out.append(lift.primary) }
        if lift.unilateral { out.append("One side") }
        return out
    }

    private func tagPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(BruutColor.grey1)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(Sprint.s2, in: .capsule)
    }

    /// Barbell and dumbbell lifts with a weight get the load sheet, look only.
    static func showsLoad(_ lift: Lift) -> Bool {
        (lift.equipment == .barbell || lift.equipment == .dumbbell) && (lift.today > 0)
    }

    private var loadLabel: String {
        lift.equipment == .barbell ? "Plates for \(Units.spoken(lift.today))" : "Dumbbells for \(Units.spoken(lift.today))"
    }

    // MARK: Tabs

    /// History, Records, How to: heavy caps over a hairline, the picked one
    /// white with a bar under it. Pinned while the section scrolls.
    private var tabs: some View {
        PageTabs(options: Pane.allCases, selected: pane, title: { $0.rawValue },
                 identifier: { "pane-\($0.rawValue)" }) { choose($0) }
            .accessibilityIdentifier("liftPane")
    }

    private func choose(_ p: Pane) {
        guard p != pane else { return }
        Feel.selection()
        pane = p
        if !Motion.uiTesting { UserDefaults.standard.set(p.rawValue, forKey: Self.paneKey) }
    }

    // MARK: History

    @ViewBuilder
    private func history(_ proxy: ScrollViewProxy) -> some View {
        if series.isEmpty {
            EmptyState(art: .dumbbell, title: "Your first set lands here",
                       message: "Log this lift and every session shows up here, on a chart you can scrub back through.",
                       actionTitle: "How to do it") { choose(.how) }
                .accessibilityIdentifier("liftNoHistory")
        } else {
            // A new lift starts the time machine afresh.
            StrengthHistoryView(series: series, recordCount: board.plates.count) {
                withAnimation(reduceMotion ? nil : Motion.glide) {
                    // Just under the pinned tabs.
                    proxy.scrollTo(Self.chartAnchor, anchor: UnitPoint(x: 0.5, y: 0.06))
                }
            }
            .id(lift.id)
        }
    }
}
