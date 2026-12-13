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
        if let farther = candidates.first(where: clean) { return farther }
        return ideal
    }
}
