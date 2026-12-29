import SwiftUI

// What stands under the day's card (build 32): a notice, Coming up, Your
// routines and Library. Train drew these itself; Home draws the same views
// under its own card, so the two pages agree. A page hands in what a row
// opens and keeps the pages, the sheet and the alert on its own stack.

/// The page a section is on. Both tabs stay alive behind each other, so
/// Home's controls have identifiers of their own; Train keeps the ones the
/// UI tests know.
nonisolated enum TrnSectionHost: Sendable {
    case train, home

    /// "quickLog" on Train, "home-quickLog" on Home.
    func id(_ name: String) -> String { self == .train ? name : "home-" + name }
}

// MARK: - Notices

/// The program's notices: a line under the card that opens a page.
enum TrainNotice: Identifiable, Hashable {
    case welcomeBack(Int)
    case waveDone

    var id: String {
        switch self {
        case .welcomeBack: "welcomeBack"
        case .waveDone: "waveDone"
        }
    }

    var title: String {
        switch self {
        case .welcomeBack: "Welcome back"
        case .waveDone: "Wave \(max(1, ProgramState.wave - 1)) done"
        }
    }

    /// The words after the title on the line.
    var detail: String {
        switch self {
        case .welcomeBack(let days): "\(days) days off: ease in"
        case .waveDone: WaveDoneCard.summary
        }
    }

    /// The tile's line while the notice waits.
    var line: TileWords {
        switch self {
        case .welcomeBack(let days): TileWords([.bold("Welcome back."), .plain(" \(days) days off: ease in ›")])
        case .waveDone: TileWords([.bold("\(title)."), .plain(" \(WaveDoneCard.summary) ›")])
        }
    }
}

/// The notices that wait, for both pages: answered on one, a notice is gone
/// from the other. A page asks for a new reading each time it shows, since
/// Home is alive from launch and a workout can end a wave under it.
@Observable
final class TrainNoticeBoard {
    static let shared = TrainNoticeBoard()

    /// The key a finished wave leaves behind until its page is answered.
    static let waveKey = "waveDonePending"

    /// Days since the last workout, when that is long enough to welcome you
    /// back.
    private(set) var welcomeDays: Int?
    /// A wave is finished and the next not started.
    private(set) var waveDone = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let daysOff: () -> Int?
    @ObservationIgnored private let lastVisit: () -> Date?
    /// The last workout before the break that was answered: the same break
    /// isn't asked about again until the next launch.
    @ObservationIgnored private var answered: Date?
    /// The screenshot walk's finished wave (-waveDone), UI tests only.
    @ObservationIgnored private var staged: Bool

    init(defaults: UserDefaults = .standard, daysOff: @escaping () -> Int? = { TrainingLog.daysSinceLast() },
         lastVisit: @escaping () -> Date? = { TrainingLog.lastVisit() },
         staged: Bool = Motion.uiTesting && ProcessInfo.processInfo.arguments.contains("-waveDone")) {
        self.defaults = defaults
        self.daysOff = daysOff
        self.lastVisit = lastVisit
        self.staged = staged
        read()
    }

    /// Reads both again, from the log and what the wave left behind.
    func read() {
        let visit = lastVisit()
        let welcome = Self.welcome(days: daysOff(), answered: answered != nil && answered == visit)
        let wave = staged || defaults.bool(forKey: Self.waveKey)
        // Set only when they change, so a reading alone redraws nothing.
        if welcomeDays != welcome { welcomeDays = welcome }
        if waveDone != wave { waveDone = wave }
    }

    func answerWelcome() {
        answered = lastVisit()
        read()
    }

    func answerWave() {
        staged = false
        defaults.set(false, forKey: Self.waveKey)
        read()
    }

    static func welcome(days: Int?, answered: Bool) -> Int? {
        guard let days, days >= TrainingLog.returnDays, !answered else { return nil }
        return days
    }

    /// The one notice, most urgent first. Welcome back is the waves' own,
    /// and waits while a workout is under way.
    func current(active: Bool, waves: Bool) -> TrainNotice? {
        if let welcomeDays, !active, waves { return .welcomeBack(welcomeDays) }
        return waveDone ? .waveDone : nil
    }
}

struct TrainNoticeRow: View {
    let notice: TrainNotice
    var host = TrnSectionHost.train
    let open: () -> Void
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    /// Over the row, and its height at the standard type size.
    static let top: CGFloat = 8
    static let height: CGFloat = 48

    var body: some View {
        Button {
            Feel.selection()
            open()
        } label: {
            HStack(spacing: 8) {
                Text("\(Text(notice.title + ".").font(BruutFont.text(15, .semibold, type)).foregroundStyle(BruutColor.text)) \(Text(notice.detail).font(BruutFont.text(15, .medium, type)).foregroundStyle(BruutColor.grey1))")
                Spacer(minLength: 4)
                BruutEndChevron(size: 11, color: BruutColor.grey3)
            }
            .lineLimit(type.isAccessibilitySize ? 4 : 2)
            .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading)
            .padding(.horizontal, k.gutter)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityIdentifier(host.id(notice.id))
        .padding(.top, Self.top)
    }
}

/// The page a notice opens, on the stack its line is on.
struct TrainNoticePage: View {
    let notice: TrainNotice
    @Binding var path: NavigationPath

    var body: some View {
        TrnPage(title: notice.title) {
            TrnTitle(label: notice == .waveDone ? "Program" : "Welcome back", title: notice.title)
            if case .welcomeBack(let days) = notice {
                TrnNote(text: "\(days) days off. Day \(ProgramState.day + 1) is waiting.", size: 15, color: BruutColor.grey1)
                    .padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 16) {
                switch notice {
                case .welcomeBack(let days):
                    WelcomeBackCard(daysOff: days) { percent in
                        UserDefaults.standard.set(percent, forKey: TodayWorkout.comebackKey)
                        TrainNoticeBoard.shared.answerWelcome()
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) {
                            if !path.isEmpty { path.removeLast() }
                            path.append(Route.programDay)
                        }
                    }
                case .waveDone:
                    WaveDoneCard {
                        TrainNoticeBoard.shared.answerWave()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .trnGutter()
            .padding(.top, 16)
        }
    }
}

// MARK: - Coming up

/// The next sessions the program has planned: when, the workout, its top
/// lift and how long; a tap shows that day (this week) or the program (next
/// week).
struct TrnComingUp: View {
    let next: [TrnComing]
    /// The program's own page opens from the head.
    let linked: Bool
    var host = TrnSectionHost.train
    let openProgram: () -> Void
    /// A day of this week, by its place in the strip.
    let openDay: (Int) -> Void
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    /// "Mon" over "14", at the left of a row.
    private static let dateWidth: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Coming up", link: linked ? "Program" : nil, linkID: host.id("trainComingProgram"),
                       onLink: openProgram)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(next.enumerated()), id: \.element.id) { i, c in
                    if i > 0 {
                        Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, k.textX - k.gutter).accessibilityHidden(true)
                    }
                    row(c)
                }
            }
            .padding(.horizontal, k.gutter)
            .padding(.top, TrnFold.rowsTop)
        }
    }

    private func row(_ c: TrnComing) -> some View {
        // The date takes the other rows' glyph column, so the words line up.
        Button {
            if c.index < 7 { openDay(c.index) } else { openProgram() }
        } label: {
            HStack(spacing: k.textX - k.gutter - Self.dateWidth) {
                VStack(spacing: 0) {
                    Text(c.weekday)
                        .font(BruutFont.text(11, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                    Text("\(c.day)")
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .monospacedDigit()
                }
                .frame(width: Self.dateWidth)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.name)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                    if !c.top.isEmpty {
                        Text(c.top)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let minutes = c.minutes {
                    Text("\(minutes) min")
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                BruutEndChevron(size: 11, color: BruutColor.grey3)
            }
            .frame(minHeight: TrnFold.row)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(host.id("trainComing\(c.index)"))
    }
}

// MARK: - Your routines

struct TrnRoutines: View {
    let plans: [SavedPlan]
    /// A workout is saved, so there is a recent one to repeat.
    let hasLogs: Bool
    var host = TrnSectionHost.train
    let openAll: () -> Void
    let open: (SavedPlan) -> Void
    let create: () -> Void
    /// Whether a routine moved up or down could be saved.
    let moved: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Your routines", note: plans.isEmpty ? "" : "\(plans.count) saved",
                       link: plans.isEmpty ? (hasLogs ? "Recent" : nil) : "All", linkID: host.id("trainPlans"),
                       onLink: { Feel.selection(); openAll() })
            VStack(alignment: .leading, spacing: 0) {
                if plans.isEmpty {
                    TrnNote(text: "None yet")
                        .padding(.vertical, 6)
                }
                ForEach(Array(plans.enumerated()), id: \.offset) { i, plan in
                    let lifts = plan.liftList
                    Button {
                        Feel.selection()
                        open(plan)
                    } label: {
                        TrnRow(title: plan.name, sub: TrnWords.liftsAndMinutes(lifts)) {
                            BruutLiftIcon(key: BruutIcons.key(lift: lifts.first?.name ?? plan.name), size: 22,
                                          color: BruutColor.grey1)
                        }
                    }
                    .buttonStyle(BruutPressStyle())
                    .accessibilityIdentifier(host.id("routine-\(i)"))
                    .contextMenu {
                        if i > 0 { Button("Move up") { moved(SavedRoutines.move(plan, by: -1)) } }
                        if i + 1 < plans.count { Button("Move down") { moved(SavedRoutines.move(plan, by: 1)) } }
                    }
                }
                Button {
                    Feel.selection()
                    create()
                } label: {
                    TrnRow(title: "New routine", last: true) { TrnGlyph(kind: .plus) }
                }
                .buttonStyle(BruutPressStyle())
                .accessibilityIdentifier(host.id("newRoutine"))
            }
            .padding(.top, 4)
            .accessibilityIdentifier(host.id("yourPlans"))
        }
    }
}

// MARK: - Library

/// The Library's rows, in order.
nonisolated enum TrnLibraryRow: String, CaseIterable, Identifiable, Sendable {
    case programs, exercises, empty, quickLog

    var id: Self { self }

    /// The rows of a day: an empty workout and Quick log step aside while a
    /// workout is under way or stopped (`ready` is false), and all but
    /// Exercises where the card above offers them (`offered`, Home's day
    /// with no program).
    static func shown(ready: Bool, offered: Bool = false) -> [TrnLibraryRow] {
        if offered { return [.exercises] }
        return ready ? allCases : [.programs, .exercises]
    }
}

struct TrnLibrary: View {
    let rows: [TrnLibraryRow]
    /// Off, the rows stand under a hairline with no head: one row alone
    /// says what it is.
    var headed = true
    var host = TrnSectionHost.train
    let open: (TrnLibraryRow) -> Void
    @Environment(WorkoutSession.self) private var session
    @Environment(\.workoutZoom) private var workoutZoom
    @Environment(\.trnMetrics) private var k

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if headed {
                TrnSection(title: "Library")
            } else {
                BruutColor.hair.frame(height: 1).padding(.horizontal, k.gutter).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { r in row(r, last: r == rows.last) }
            }
            .padding(.top, headed ? 4 : 0)
        }
    }

    @ViewBuilder
    private func row(_ r: TrnLibraryRow, last: Bool) -> some View {
        switch r {
        case .programs:
            button(r, "trainPrograms") {
                TrnRow(title: "Programs", value: "\(TrainingProgram.all.count)", last: last) { TrnGlyph(kind: .program) }
            }
        case .exercises:
            button(r, "exerciseLibrary") {
                TrnRow(title: "Exercises", value: "\(ExerciseLibrary.everything.count)", last: last) {
                    BruutLiftIcon(key: "bench", size: 22, color: BruutColor.grey1)
                }
            }
        case .empty:
            button(r, "trainEmpty") {
                TrnRow(title: "Empty workout", last: last) { TrnGlyph(kind: .watch) }
            }
            // Home's one source for the logger's zoom is its card's key.
            .workoutZoomSource(host == .train ? workoutZoom : nil)
        case .quickLog:
            button(r, "quickLog") {
                TrnRow(title: "Quick log", sub: TrnWords.quickLog, last: last) { TrnGlyph(kind: .log) }
            }
        }
    }

    private func button(_ r: TrnLibraryRow, _ id: String, @ViewBuilder face: () -> some View) -> some View {
        Button {
            Feel.selection()
            // Under way: back to it. Otherwise pick lifts, then START.
            if r == .empty, session.isActive { session.showsLogger = true } else { open(r) }
        } label: { face() }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier(host.id(id))
    }
}
