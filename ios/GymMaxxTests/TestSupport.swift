// Debug only: @testable import needs a build with testability, and a
// Release build of the scheme's tests (the speed runs) compiles this away.
#if DEBUG
import Foundation
@testable import GymMaxx

/// Fixed times, so every run sees the same dates.
enum TestDay {
    static let one = Date(timeIntervalSince1970: 1_790_000_000)
    static let two = Date(timeIntervalSince1970: 1_790_200_000)
    static let three = Date(timeIntervalSince1970: 1_790_400_000)
}

/// A UserDefaults suite of its own for one test.
func scratchDefaults() -> (name: String, defaults: UserDefaults) {
    let name = "GymMaxxTests-" + UUID().uuidString
    return (name, UserDefaults(suiteName: name)!)
}

/// Runs `body` with LiftHistory reading and writing a suite of its own,
/// removed afterwards. The app's own data is never touched.
@MainActor
func withLiftHistory<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = LiftHistory.defaults
    LiftHistory.defaults = scratch.defaults
    defer {
        LiftHistory.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Runs `body` with TrainingLog reading and writing a suite of its own,
/// removed afterwards.
@MainActor
func withTrainingLog<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = TrainingLog.defaults
    TrainingLog.defaults = scratch.defaults
    defer {
        TrainingLog.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Unreadable payloads a store kept aside under "<key>-unreadable-<time>".
func keptUnreadable(in defaults: UserDefaults, key: String) -> [Data] {
    defaults.dictionaryRepresentation()
        .filter { $0.key.hasPrefix(key + "-unreadable-") }
        .sorted { $0.key < $1.key }
        .compactMap { $0.value as? Data }
}

func logged(_ lift: String, _ date: Date, _ position: Int, _ weight: Int, _ reps: Int) -> LoggedSet {
    LoggedSet(lift: lift, date: date, position: position, weight: weight, reps: reps,
              repsRight: nil, rpe: nil, record: false)
}

/// A ticked set.
func entry(_ weight: Int, _ reps: Int) -> SetEntry {
    var s = SetEntry(weight: weight, reps: reps, prevWeight: 0, prevReps: 0)
    s.done = true
    return s
}

/// A barbell lift as a plan with nothing logged and nothing carried over
/// from the demo: no last time, best or est. max.
@MainActor
func newBench() -> Lift {
    var lift = Mock.lifts[0]
    lift.best = 0
    lift.bestReps = 0
    lift.bestWhen = ""
    lift.e1rm = 0
    lift.history = []
    return lift
}
#endif

#if DEBUG
/// Runs `body` with the program run kept in a suite of its own, removed
/// afterwards, so a test never moves the phone's own program.
@MainActor
func withProgramRun<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = ProgramRun.defaults
    ProgramRun.defaults = scratch.defaults
    defer {
        ProgramRun.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}

/// Runs `body` with no program chosen, and puts the phone's own choice back
/// afterwards. Home's cards for the days to come ask the chosen program for
/// their workout (`TodayWorkout.ahead`), so a test whose days all come from
/// its own context says so: a UI test may have left a program chosen in the
/// simulator these tests run in.
@MainActor
func withNoProgram<T>(_ body: () throws -> T) rethrows -> T {
    let d = UserDefaults.standard
    let before = d.object(forKey: TodayWorkout.programKey)
    d.removeObject(forKey: TodayWorkout.programKey)
    defer {
        if let before { d.set(before, forKey: TodayWorkout.programKey) }
    }
    return try body()
}

/// A Home context whose days to come are its own. Home asks for each day
/// ahead once per pass and keeps the answer (`HomePassMemo`), so asking here
/// with no program chosen settles it for every later read, in or out of
/// `withNoProgram`: the week row and `HomeBuild.next` ask too.
@MainActor
func ownDays(_ c: HomeContext) -> HomeContext {
    withNoProgram {
        for k in 1...14 { _ = c.workout(ahead: k) }
    }
    return c
}

/// Runs `body` with the waves' place (`ProgramState`) kept in a suite of
/// its own, removed afterwards.
@MainActor
func withProgramState<T>(_ body: (UserDefaults) throws -> T) rethrows -> T {
    let scratch = scratchDefaults()
    let before = ProgramState.defaults
    ProgramState.defaults = scratch.defaults
    defer {
        ProgramState.defaults = before
        scratch.defaults.removePersistentDomain(forName: scratch.name)
    }
    return try body(scratch.defaults)
}
#endif

#if DEBUG
/// Where Home's Start ends and where the parts under its card rest, added up
/// from the metrics and the grid its views use, at the standard type size.
@MainActor
enum HomeStart {
    /// Each iPhone's height and its page's height, at rest under the status
    /// bar and over the home indicator.
    static let phones: [(screen: CGFloat, page: CGFloat)] = [(667, 647), (812, 728), (844, 763), (852, 759), (874, 778)]

    /// The nav's top edge, down the page.
    static func navTop(page: CGFloat) -> CGFloat { page - BottomNav.floating(workout: false) }

    /// `coach` is the coach's line's own lines (none on the small iPhone);
    /// `under` puts the quiet line under the title, where a longer name
    /// ("Full body") leaves it no room beside, and there is no coach's line.
    static func end(screen: CGFloat, lifts: Int, coach: Int = 1, under: Bool = false) -> CGFloat {
        let g = HomeGrid.pick(height: screen)
        let m = BruutMetrics.pick(height: screen)
        let line: CGFloat = 18
        let header = 4 + m.header + 8
        let week = g.strip + 16 + g.day + m.weekTile + g.day + 16
        let title = HomeInk.title * (m.small ? 34 : 40) + (under ? 8 + line : 0)
        var card = HomeCardModel(eyebrow: "", title: "Push", key: .start(label: "Start Push", id: "startWorkout"), titleID: "todayHero")
        card.lifts = (0..<lifts).map { HomeLiftLine(id: $0, name: "Lift", icon: "bench", detail: "3 × 5", value: "165", unit: "lb") }
        if coach > 0 { card.coachLead = "Bench Press" }
        let coached = HomeCardRules.showsCoach(card, small: m.small, under: under)
        let words = g.lead + (coached ? CGFloat(coach) * line + g.list : 0)
        let fold = HomeLiftFold.fold(count: lifts, open: false)
        let rows = CGFloat(fold.shown + (fold.hidden > 0 ? 1 : 0)) * g.row
        return header + week + g.section + g.pad + title + words + rows + HomeCardRules.overKey(card, g) + BruutButton.primaryHeight
    }

    // MARK: Under the card

    /// Where the card ends with a day's lifts and the red key.
    static func cardEnd(screen: CGFloat, lifts: Int, coach: Int = 1, under: Bool = false) -> CGFloat {
        end(screen: screen, lifts: lifts, coach: coach, under: under) + HomeGrid.pick(height: screen).pad
    }

    /// A rest day's card: the next workout's first lifts over Train anyway.
    static func restCardEnd(screen: CGFloat) -> CGFloat {
        cardEnd(screen: screen, lifts: HomeLiftFold.restRows, coach: 0) - BruutButton.primaryHeight + BruutButton.secondaryHeight
    }

    /// The card with no program: its three rows, half the block's space on
    /// each side of them, in place of the lifts and theirs.
    static func freeCardEnd(screen: CGFloat) -> CGFloat {
        let g = HomeGrid.pick(height: screen)
        let rows = CGFloat(HomeFreeRow.allCases.count)
        return cardEnd(screen: screen, lifts: 1, coach: 0) - g.lead - g.row - g.foot
            + g.block / 2 + rows * HomeFreeRows.row + (rows - 1) + HomeCardRules.overKey(HomeBuild.freeCard(), g)
    }

    /// One of Home's parts at rest: where what has to be read of it starts
    /// down the page, and how tall that is.
    struct Resting {
        let part: HomePart
        let top: CGFloat
        let height: CGFloat
        var foot: CGFloat { top + height }
    }

    /// Where the parts under a card that ends at `card` rest, laid out as the
    /// page lays them out (`NavFold.places`), at the standard type size.
    /// `turn`: the card is on its way between two heights.
    static func resting(phone: (screen: CGFloat, page: CGFloat), card: CGFloat, oneLine: Bool = true, coming: Int = 3,
                        notice: Bool = false, routines: Int = 2, free: Bool = false, turn: NavFoldTurn? = nil) -> [Resting] {
        let g = HomeGrid.pick(height: phone.screen)
        let k = TrnMetrics(m: BruutMetrics.pick(height: phone.screen))
        let section = TrnFold.rest(lead: k.sectionTop, factor: 1)
        let head = k.sectionTop + TrnFold.head + TrnFold.rowsTop
        let parts = HomeSections.parts(active: false, coming: coming > 0, notice: notice, free: free)
            .filter { ![.header, .strip, .card].contains($0) }
        let sizes: [(rest: NavFoldRest, height: CGFloat)] = parts.map { part in
            switch part {
            case .numbers:
                let rest = HomeRests.numbers(g, oneLine: oneLine, factor: 1, large: false)
                return (rest, rest.lead + rest.height + (oneLine ? 0 : g.rule + 1))
            case .comingUp:
                return (section, head + CGFloat(coming) * TrnFold.row + CGFloat(coming - 1))
            case .notice:
                let rest = HomeRests.notice(factor: 1)
                return (rest, rest.lead + rest.height)
            case .thisWeek:
                let rest = HomeRests.thisWeek(g, lead: k.sectionTop, factor: 1)
                return (rest, rest.lead + rest.height)
            case .routines:
                return (section, head + CGFloat(routines) * k.row2 + k.row1)
            case .library:
                let rest = free ? HomeRests.bareLibrary(g, row: k.row1, factor: 1) : section
                return (rest, free ? rest.lead + rest.height : head + 3 * k.row1 + k.row2)
            case .header, .strip, .card:
                return (section, 0)
            }
        }
        let heights = [card] + sizes.map(\.height)
        let rests: [NavFoldRest?] = [nil] + sizes.map { $0.rest }
        let nav = navTop(page: phone.page)
        let places = turn.map { NavFold.places(heights: heights, rests: rests, navTop: nav, solid: NavEdgeFade.solid, part: 0, turn: $0) }
            ?? NavFold.places(heights: heights, rests: rests, navTop: nav, solid: NavEdgeFade.solid)
        let tops = places.tops.dropFirst()
        return zip(parts, zip(tops, sizes)).map { part, place in
            Resting(part: part, top: place.0 + place.1.rest.lead, height: place.1.rest.height)
        }
    }

    /// Readable above the nav, clear of its fade's first words, or wholly
    /// where the fade is solid.
    static func rests(_ r: Resting, page: CGFloat) -> Bool {
        let nav = navTop(page: page)
        return r.foot <= nav - TrnFold.clear || r.top >= nav + NavEdgeFade.solid
    }
}
#endif
