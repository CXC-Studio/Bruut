import SwiftUI

// What stands under the day's card on Home (build 32; the Train tab's until
// then): a notice, Coming up, Your routines and Library. Home hands in what
// a row opens and keeps the pages, the sheet and the alert on its own stack.
// The controls have the identifiers they had on Train.

// MARK: - The fold

/// Where a section starts after the day's card, at rest (Home's other parts
/// have theirs in `HomeRests`): with its head and first row in the clear
/// above the nav, or all of it under the nav's fade. Never a head with a row
/// under it that can't be read. Heights in points at the standard type size.
nonisolated enum TrnFold {
    /// A section's head.
    static let head: CGFloat = 22
    /// The space between the head and its rows.
    static let rowsTop: CGFloat = 4
    /// A row.
    static let row: CGFloat = 52
    /// The first row ends this far above the nav, where its fade begins to
    /// take the words.
    static let clear: CGFloat = 8

    /// The extra space over a head that would start at `top`, with the type
    /// `factor` times its standard size and the nav's top edge at `navTop`,
    /// both in the page's own points.
    static func extra(top: CGFloat, factor: CGFloat, navTop: CGFloat, solid: CGFloat) -> CGFloat {
        guard navTop > clear else { return 0 }
        let rest = rest(lead: 0, factor: factor)
        return NavFold.extra(top: top, height: rest.height, navTop: navTop - rest.clear, solid: solid + rest.clear)
    }

    /// The same, for the page's column (`NavFoldStack`), with `lead` over
    /// the head.
    static func rest(lead: CGFloat, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: lead, height: rowsTop + (head + row) * factor, clear: clear)
    }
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

/// The notices that wait. Home asks for a new reading each time it shows,
/// since it is alive from launch and a workout can end a wave under it; a
/// notice answered on its own page is gone from Home when you are back.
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
        .accessibilityIdentifier(notice.id)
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

/// One session in "Coming up".
struct TrnComing: Identifiable, Equatable {
    /// Days from this week's Monday (7 and on is next week).
    let index: Int
    let weekday: String
    let day: Int
    let name: String
    /// "Front Squat 185".
    let top: String
    let minutes: Int?
    var id: Int { index }
}

extension HomeContext {
    /// The next sessions the program has planned after the day Start opens,
    /// as "Coming up" lists them: when, the workout, its top lift and its
    /// length. At most `limit`, after the first `skipping` (Home's rest day,
    /// whose card already shows the next one).
    func comingUp(skipping: Int = 0, limit: Int = 3) -> [TrnComing] {
        var out: [TrnComing] = []
        for d in trainDays.filter(\.isPlanned).dropFirst(skipping) {
            guard out.count < limit else { break }
            guard let k = d.ahead, let w = workout(ahead: k) else { continue }
            let date = self.date(d.index)
            var top = ""
            if let item = w.items.first {
                let wt = TrainBoardState.weight(item.lift, top: item.top)
                top = HomeLiftName.shown(item.lift.name) + (wt.value == "–" || wt.value == "BW" ? "" : " " + wt.value)
            }
            out.append(TrnComing(index: d.index, weekday: date.formatted(.dateTime.weekday(.abbreviated)),
                                 day: cal.component(.day, from: date), name: HomeBuild.word(w), top: top,
                                 minutes: TrainPace.estimate(w)))
        }
        return out
    }
}

/// The next sessions the program has planned: when, the workout, its top
/// lift and how long; a tap shows that day (this week) or the program (next
/// week).
struct TrnComingUp: View {
    let next: [TrnComing]
    /// The program's own page opens from the head.
    let linked: Bool
    let openProgram: () -> Void
    /// A day of this week, by its place in the strip.
    let openDay: (Int) -> Void
    @Environment(\.trnMetrics) private var k
    @Environment(\.dynamicTypeSize) private var type

    /// "Mon" over "14", at the left of a row.
    private static let dateWidth: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Coming up", link: linked ? "Program" : nil, linkID: "trainComingProgram",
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
        .accessibilityIdentifier("trainComing\(c.index)")
    }
}

// MARK: - Your routines

struct TrnRoutines: View {
    let plans: [SavedPlan]
    /// A workout is saved, so there is a recent one to repeat.
    let hasLogs: Bool
    let openAll: () -> Void
    let open: (SavedPlan) -> Void
    let create: () -> Void
    /// Whether a routine moved up or down could be saved.
    let moved: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrnSection(title: "Your routines", note: plans.isEmpty ? "" : "\(plans.count) saved",
                       link: plans.isEmpty ? (hasLogs ? "Recent" : nil) : "All", linkID: "trainPlans",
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
                    .accessibilityIdentifier("routine-\(i)")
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
                .accessibilityIdentifier("newRoutine")
            }
            .padding(.top, 4)
            .accessibilityIdentifier("yourPlans")
        }
    }
}

// MARK: - Library

/// The Library's rows, in order.
nonisolated enum TrnLibraryRow: String, CaseIterable, Identifiable, Sendable {
    case programs, exercises, empty, quickLog

    var id: Self { self }

    /// The name the UI tests know the row by.
    var identifier: String {
        switch self {
        case .programs: "trainPrograms"
        case .exercises: "exerciseLibrary"
        case .empty: "trainEmpty"
        case .quickLog: "quickLog"
        }
    }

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
    let open: (TrnLibraryRow) -> Void
    @Environment(WorkoutSession.self) private var session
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
            button(r) {
                TrnRow(title: "Programs", value: "\(TrainingProgram.all.count)", last: last) { TrnGlyph(kind: .program) }
            }
        case .exercises:
            button(r) {
                TrnRow(title: "Exercises", value: "\(ExerciseLibrary.everything.count)", last: last) {
                    BruutLiftIcon(key: "bench", size: 22, color: BruutColor.grey1)
                }
            }
        case .empty:
            button(r) {
                TrnRow(title: "Empty workout", last: last) { TrnGlyph(kind: .watch) }
            }
        case .quickLog:
            button(r) {
                TrnRow(title: "Quick log", sub: TrnWords.quickLog, last: last) { TrnGlyph(kind: .log) }
            }
        }
    }

    private func button(_ r: TrnLibraryRow, @ViewBuilder face: () -> some View) -> some View {
        Button {
            Feel.selection()
            // Under way: back to it. Otherwise pick lifts, then START.
            if r == .empty, session.isActive { session.showsLogger = true } else { open(r) }
        } label: { face() }
            .buttonStyle(BruutPressStyle())
            .accessibilityIdentifier(r.identifier)
    }
}
