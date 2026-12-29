import SwiftUI

// Train's two moments (mockups/app-v1 motion-spec.txt) and the empty
// workout's page (t-empty):
// S7, the week complete: the first time Home shows after the workout that
// completes the program's week, today's tile fills from its foot and Full
// plays once. After that it is still. (On Train until build 32.)
// S9, the coach's pen, on a routine's page: where the weight Start opens a
// lift on differs from last time's, a line strikes the old number, the old
// number leaves upward as the new one comes up, and the change fades in.
// Once per change. Reduce Motion: a 200 ms cross-fade, nothing travels.

// MARK: - S7 the week complete

enum TrnWeekFill {
    /// The week the moment last played (its Monday, seconds since 1970).
    static let key = "weekFullPlayed"

    /// What Home looks at before it plays, and again each time one of these
    /// changes: it is alive from launch, so a week can be completed under
    /// the logger or behind another tab.
    nonisolated struct Stage: Equatable, Sendable {
        /// Home is the tab showing.
        var tabShown: Bool
        /// The logger, Done, a page of its own or the launch splash is over it.
        var covered: Bool
        /// The log was edited (`WorkoutSession.historyRevision`).
        var revision = 0

        /// You can see the strip, so the moment isn't played to nobody.
        var seen: Bool { tabShown && !covered }
    }

    /// The moment is due: today's workout is done and it completes the
    /// program's week, and the moment has not played this week.
    static func due(planned: Int, done: Int, todayDone: Bool, weekStart: Date, played: Double) -> Bool {
        planned > 0 && todayDone && done >= planned && played != weekStart.timeIntervalSince1970
    }

    static func markPlayed(_ weekStart: Date) {
        UserDefaults.standard.set(weekStart.timeIntervalSince1970, forKey: key)
    }

    static var played: Double { UserDefaults.standard.double(forKey: key) }
}

// MARK: - S9 the coach's pen

/// A weight the plan changed since last time.
struct TrnPenChange: Equatable {
    let old: Int
    let new: Int
    /// Its place among the page's pens: 140 ms apart, up to three.
    let order: Int

    var up: Bool { new > old }

    /// The change, when the weight Start opens differs from last time's
    /// top set. Only loaded lifts: body weight, added load and assistance
    /// read differently.
    static func change(new: Int, last: Int?, equipment: Equipment) -> Int? {
        guard let last, last > 0, new > 0, new != last else { return nil }
        switch equipment {
        case .bodyweight, .weighted, .assisted: return nil
        default: return new - last
        }
    }

    /// "+5 lb", "−10 kg".
    static func words(_ delta: Int) -> String {
        (delta > 0 ? "+" : "\u{2212}") + Units.number(abs(delta)) + " " + Units.current.symbol
    }

    /// Last time's top set of the lift, compared the way its history
    /// compares (same kit, station and hands; drops left out).
    @MainActor
    static func lastTop(_ lift: Lift) -> Int? {
        let rows = LiftHistory.recordRows(LiftHistory.compatibleSets(for: lift)).filter { $0.dropOf == nil }
        guard let date = rows.map(\.date).max() else { return nil }
        return LiftHistory.topComparable(rows.filter { $0.date == date }, for: lift)?.weight
    }

    /// A routine's changes, by the lift's place: at most three animate.
    @MainActor
    static func changes(_ items: [TodayWorkout.Item]) -> [Int: TrnPenChange] {
        var out: [Int: TrnPenChange] = [:]
        for (i, item) in items.enumerated() {
            guard let last = lastTop(item.lift),
                  change(new: item.top, last: last, equipment: item.lift.equipment) != nil else { continue }
            out[i] = TrnPenChange(old: last, new: item.top, order: out.count)
        }
        return out
    }

    /// The routine's changes in a line, so a page plays its pen once per
    /// change: kept per routine.
    static func signature(_ changes: [Int: TrnPenChange]) -> String {
        changes.keys.sorted().map { "\($0):\(changes[$0]!.old)>\(changes[$0]!.new)" }.joined(separator: ",")
    }

    static let key = "routinePenShown"

    /// True once per new set of changes for a routine; it remembers it.
    static func takeTurn(routine: String, signature: String) -> Bool {
        guard !signature.isEmpty, !Motion.uiTesting else { return false }
        var shown = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        guard shown[routine] != signature else { return false }
        shown[routine] = signature
        UserDefaults.standard.set(shown, forKey: key)
        return true
    }
}

/// The weight on a routine's lift row with the coach's pen: the new number
/// is in place throughout (it is what VoiceOver reads); the old one is a
/// ghost over it while the pen moves.
struct TrnPenNumber: View {
    let lift: Lift
    let pen: TrnPenChange
    let play: Bool
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    /// 0 still old, 1 struck, 2 swapped, 3 the change in. 3 when still.
    @State private var step = 3

    var body: some View {
        let old = lift.boardWeight(pen.old).value
        let new = lift.boardWeight(pen.new).value
        let travel = reduceMotion ? 0 : size * 0.7 * 1.3
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(TrnPenChange.words(pen.new - pen.old))
                .font(BruutFont.text(12, .bold, type))
                .foregroundStyle(pen.up ? BruutColor.green : BruutColor.grey1)
                .monospacedDigit()
                .opacity(step >= 3 ? 1 : 0)
                .offset(y: step >= 3 || reduceMotion ? 0 : 6)
            ZStack(alignment: .trailing) {
                BruutNumber(value: new, unit: Units.current.symbol, size: size)
                    .opacity(step >= 2 ? 1 : 0)
                    .offset(y: step >= 2 ? 0 : travel)
                BruutNumber(value: old, unit: Units.current.symbol, size: size, color: BruutColor.grey1)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(BruutColor.grey1)
                            .frame(height: 1.5)
                            .scaleEffect(x: step >= 1 || reduceMotion ? 1 : 0, anchor: .leading)
                    }
                    .opacity(step >= 2 ? 0 : 1)
                    .offset(y: step >= 2 ? -travel : 0)
                    .accessibilityHidden(true)
            }
            .clipped()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(new) \(Units.current.symbol), \(TrnPenChange.words(pen.new - pen.old)) since last time")
        .task(id: play) {
            guard play, pen.order < 3 else { return }
            step = 0
            try? await Task.sleep(for: .milliseconds(140 * pen.order + 300))
            guard !Task.isCancelled else { step = 3; return }
            if reduceMotion {
                withAnimation(BruutSpring.fade) { step = 3 }
                return
            }
            withAnimation(.linear(duration: 0.14)) { step = 1 }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(BruutSpring.settle) { step = 2 }
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(BruutSpring.settle) { step = 3 }
            try? await Task.sleep(for: .milliseconds(90))
            if pen.order == 0, pen.up { Feel.play(.raise) }
        }
    }
}

// MARK: - The empty workout (t-empty)

/// Empty workout: pick lifts, then START. START opens the logger on an
/// empty workout and adds the picked lifts, as adding them there would;
/// none picked, the key opens the picker. It counts for the week like any
/// workout.
struct TrnEmptyWorkout: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: [Exercise] = []
    @State private var adding = false

    var body: some View {
        TrnPage(title: "Empty workout") {
            TrnTitle(label: "Counts for your week", title: "Empty workout")
            TrnSection(title: "Lifts", note: picked.isEmpty ? "" : "\(picked.count)", bottom: picked.isEmpty ? 0 : 10)
            if !picked.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(picked.enumerated()), id: \.element.id) { i, e in
                        HStack(spacing: 8) {
                            TrnRow(title: HomeLiftName.shown(e.name), sub: "\(TrnEmptyWorkout.kitWords(e)) · \(e.muscle)", chevron: false,
                                   last: i == picked.count - 1, inset: true) {
                                TrnLiftGlyph(name: e.name, record: false)
                            }
                            TrnRemoveKey(label: "Remove \(HomeLiftName.shown(e.name))") {
                                Feel.selection()
                                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                                    picked.removeAll { $0.id == e.id }
                                }
                            }
                        }
                        .accessibilityIdentifier("emptyLift-\(e.id)")
                    }
                }
                .trnCard()
            }
            Button {
                Feel.selection()
                adding = true
            } label: {
                TrnRow(title: "Add lifts", last: true) { TrnGlyph(kind: .plus) }
            }
            .buttonStyle(BruutPressStyle())
            .padding(.top, 6)
            .accessibilityIdentifier("emptyAdd")
        } foot: {
            if picked.isEmpty {
                Button {
                    Feel.selection()
                    adding = true
                } label: { Text("Add a lift to start") }
                    .buttonStyle(BruutKeyStyle(height: BruutButton.primaryHeight, ink: BruutColor.grey1))
                    .accessibilityIdentifier("emptyStart")
            } else {
                Button { start() } label: { BruutPlayLabel("Start") }
                    .buttonStyle(BruutRedKeyStyle(height: BruutButton.primaryHeight))
                    .workoutZoomSource(workoutZoom)
                    .accessibilityLabel("Start with \(picked.count) \(picked.count == 1 ? "lift" : "lifts")")
                    .accessibilityIdentifier("emptyStart")
            }
        }
        .navigationDestination(isPresented: $adding) {
            ExerciseLibraryView(title: "Add lifts", pushed: true,
                                isAdded: { e in picked.contains { $0.id == e.id } },
                                onToggle: { e in
                                    if let i = picked.firstIndex(where: { $0.id == e.id }) {
                                        picked.remove(at: i)
                                        return false
                                    }
                                    picked.append(e)
                                    return true
                                })
        }
    }

    static func kitWords(_ e: Exercise) -> String {
        e.equipment.rawValue == "Bodyweight" ? "Body weight" : e.equipment.rawValue
    }

    private func start() {
        guard !picked.isEmpty else { return }
        Feel.play(.start)
        if session.isActive {
            session.showsLogger = true
            return
        }
        session.startEmpty(adding: picked)
        picked = []
    }
}
