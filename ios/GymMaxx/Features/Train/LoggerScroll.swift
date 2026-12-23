import Foundation

/// Chooses a resting offset only when the app moves the list. A person's
/// drag is never snapped. Coordinates are in the list's unscrolled space.
nonisolated enum LoggerScroll {
    static func offset(viewport: CGFloat, total: CGFloat, target: CGRect,
                       starts: [CGFloat], lines: [CGRect], bands: [CGFloat],
                       clearance: CGFloat) -> CGFloat {
        guard viewport > 0 else { return 0 }
        let limit = max(0, total - viewport)
        let minimum = min(limit, max(0, target.maxY + clearance - viewport))
        let maximum = min(limit, max(0, target.minY - 4))
        guard minimum <= maximum else { return maximum }
        // Prefer the done heading, then the lift, columns and target row.
        // Whichever fits first is where the page rests: a cut line moves it
        // by 24 pt at most, so the lift's name is never pushed off the top
        // to tidy a row at the foot.
        let ideals = (starts + [target.minY]).map { min(limit, max(0, $0 - 12)) }
            .filter { $0 >= minimum && $0 <= maximum }
        let ideal = ideals.first ?? minimum
        let local = lines.filter { $0.maxY >= ideal - 4 && $0.minY <= maximum + viewport + 4 }
        func clean(_ y: CGFloat) -> Bool {
            guard !bands.contains(where: { $0 > y && $0 - y < 8 }) else { return false }
            let end = y + viewport
            return !local.contains { line in
                (line.maxY > y && line.minY < y + 4) || (line.minY < end && line.maxY > end - 4)
            }
        }
        if clean(ideal) { return ideal }
        // A clean interval can only begin when a line or band clears an
        // edge, so it is sufficient to test those offsets, even at AX sizes.
        var offsets = Set(ideals + bands)
        for line in local {
            offsets.insert(line.maxY)
            offsets.insert(line.maxY + 4 - viewport)
        }
        let candidates = offsets
            .filter { $0 >= ideal && $0 <= maximum }
            .sorted()
        if let near = candidates.first(where: { $0 <= ideal + 24 && clean($0) }) { return near }
        // Nothing to keep in view (a row taller than the space under the
        // headings): only then does the page go as far as it must.
        if ideals.isEmpty, let farther = candidates.first(where: clean) { return farther }
        // The foot can't be tidied: it fades there. The top has no fade, so
        // a line that would show as a sliver under the header goes.
        func whole(_ y: CGFloat) -> Bool { !local.contains { $0.maxY > y && $0.minY < y } }
        return candidates.first { $0 <= ideal + 24 && whole($0) } ?? ideal
    }

    /// Whether the row the list rested on has since moved enough to settle
    /// again. The next set's row grows, and the last one shrinks, by 12 pt:
    /// the list has allowed for that (`was` is the grown row), so it isn't
    /// chased frame by frame. Anything that pushes the row down is.
    static func strays(from was: CGRect, to now: CGRect) -> Bool {
        let slack: CGFloat = 12.5
        return now.maxY > was.maxY + 1 || was.maxY - now.maxY > slack || abs(now.minY - was.minY) > slack
    }
}

/// When the logger may move its own list. Something the lifter did (a set
/// ticked, a box opened, a lift picked) settles the list once. What only
/// changes its height (a banner coming or going, the rest bar's end) settles
/// it again just after that, or while the pad needs its row in sight, and
/// never once the lifter has scrolled away.
nonisolated struct LoggerFollow: Equatable {
    /// How long the rows, the dock and the rest bar take to arrive after a
    /// tick, with room to spare.
    static let window: TimeInterval = 1.2

    private(set) var scrolled = false
    private(set) var settled = false
    private(set) var until = Date.distantPast

    /// The lifter did something: the list goes to that set.
    mutating func moved(now: Date) {
        scrolled = false
        settled = false
        until = now.addingTimeInterval(Self.window)
    }

    /// A finger is dragging the list: it stays where it's put.
    mutating func dragged() { scrolled = true }

    /// The list reached its place.
    mutating func rested() { settled = true }

    /// Whether a change of height alone may settle the list again.
    func follows(padUp: Bool, now: Date) -> Bool {
        guard !scrolled else { return false }
        return padUp || !settled || now < until
    }
}
