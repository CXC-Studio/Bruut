import SwiftUI

// What Home shows under its card (build 32): the day's numbers, Coming up,
// This week, Your routines and Library (TrainSections.swift). Which parts a day has, in what order, and where
// each rests against the nav are worked out here, apart from the drawing,
// so the rules can be tested.

/// Home's parts.
nonisolated enum HomePart: String, Identifiable, Sendable {
    case header, strip, card, numbers, comingUp, notice, thisWeek, routines, library

    var id: Self { self }
}

enum HomeSections {
    /// The page, top to bottom. A workout under way keeps Resume above the
    /// calendar. `free` is today with no program: its card has your routines
    /// itself, so the section with them isn't drawn under it. A notice stands
    /// after Coming up.
    nonisolated static func parts(active: Bool, coming: Bool, notice: Bool, free: Bool) -> [HomePart] {
        var out: [HomePart] = active ? [.header, .card, .strip] : [.header, .strip, .card]
        out.append(.numbers)
        if coming { out.append(.comingUp) }
        if notice { out.append(.notice) }
        out.append(.thisWeek)
        if !free { out.append(.routines) }
        out.append(.library)
        return out
    }

    /// The day's numbers are one line under a day's lifts, which take the
    /// room the three columns had. A rest day lists the next workout's, but
    /// has the room. `card` is today's: the numbers are today's too, so they
    /// keep one shape whichever day the strip shows.
    static func oneLine(_ card: HomeCardModel, state: HomeDay) -> Bool {
        state != .rest && !card.lifts.isEmpty
    }

    /// How many of the program's next workouts Coming up leaves out: on a
    /// rest day the card already shows the first.
    nonisolated static func comingSkips(_ state: HomeDay) -> Int { state == .rest ? 1 : 0 }

    /// What the red key opens on a card with no program: the page where you
    /// pick lifts first. Any other card's starts the workout it lists.
    static func picksLiftsFirst(_ card: HomeCardModel) -> Bool {
        if case .empty = card.key { return true }
        return false
    }

    /// The program's own page, or every program with none. The header's
    /// line, Coming up's link and View program all open it.
    static func program(_ name: String?) -> Route { name.map { .program($0) } ?? .programs }
}

/// Where Home's parts rest against the nav (`NavFoldStack`): readable above
/// it, or wholly under it. Coming up, Your routines and Library go by
/// `TrnFold`, their head and first row. Added up from the
/// sizes the views use, with the type `factor` times its standard size;
/// `large` is the accessibility sizes, where the numbers stand one under
/// another.
enum HomeRests {
    /// All of the day's numbers: the one line, or the columns down to their
    /// bars.
    static func numbers(_ grid: HomeGrid, oneLine: Bool, factor: CGFloat, large: Bool) -> NavFoldRest {
        let each = oneLine ? HomeQuietLine.line * factor
            : (HomeQuietLine.label + HomeQuietLine.number) * factor + grid.label + grid.bar + HomeQuietLine.bar
        let gap = oneLine ? HomeQuietLine.lines : HomeQuietLine.stacked
        return NavFoldRest(lead: grid.section, height: large ? 3 * each + 2 * gap : each, clear: TrnFold.clear)
    }

    /// A notice's line.
    static func notice(factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: TrainNoticeRow.top, height: TrainNoticeRow.height * factor, clear: TrnFold.clear)
    }

    /// This week: its head and its one row.
    static func thisWeek(_ grid: HomeGrid, lead: CGFloat, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: lead, height: (HomeWeekRow.head + HomeWeekRow.number) * factor + grid.week, clear: TrnFold.clear)
    }

    /// The Library with no head, on a day with no program: its hairline and
    /// its one row.
    static func bareLibrary(_ grid: HomeGrid, row: CGFloat, factor: CGFloat) -> NavFoldRest {
        NavFoldRest(lead: grid.rule, height: 1 + row * factor, clear: TrnFold.clear)
    }
}
