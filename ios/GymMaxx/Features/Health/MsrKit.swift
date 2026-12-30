import SwiftUI

// Measurements: the words, the newest change, and the figure that shows
// where the tape goes. The pages are MsrPages.swift; the store and its
// rules are BodyStore's.

// MARK: - Words

/// What a part is called on the measurement pages: "Biceps", "Left thigh".
nonisolated enum MsrWords {
    /// The order of the list you fill in, and of the tiles.
    static let order: [BodyPart] = [.waist, .bodyFat, .neck, .shoulders, .chest, .arm, .forearm, .abdomen, .hips, .thigh, .calf]
    static let sites: [BodySite] = order.flatMap { $0.sites }

    /// Under Add photo: photos are left out of the phone's backups.
    static let photosStay = "Stays on this phone. Not in your backup."

    /// "Last measured today", "Last measured Dec 2".
    @MainActor static func lastMeasured(_ date: Date, calendar: Calendar) -> String {
        let day = BodyDates.relative(date, calendar: calendar)
        return "Last measured " + (["Today", "Yesterday"].contains(day) ? day.lowercased() : day)
    }

    static func title(_ part: BodyPart) -> String {
        switch part {
        case .arm: "Biceps"
        case .forearm: "Forearms"
        case .thigh: "Thighs"
        case .calf: "Calves"
        default: part.title
        }
    }

    static func title(_ site: BodySite) -> String {
        guard let side = site.side else { return title(site.part) }
        let name = site.part == .arm ? "bicep" : site.part.title.lowercased()
        return (side == .left ? "Left " : "Right ") + name
    }

    /// Where the tape goes: the first sentence of the part's tip.
    static func tip(_ part: BodyPart) -> String {
        let first = part.tip.components(separatedBy: ". ").first ?? part.tip
        return first.hasSuffix(".") ? String(first.dropLast()) : first
    }

    /// A number and its unit in a line of words: "33.5 in", "17.8%".
    static func amount(_ number: String, _ symbol: String) -> String {
        symbol == "%" ? number + symbol : "\(number) \(symbol)"
    }

    /// A number drawn large carries its percent sign with it ("17.8%");
    /// any other unit stands apart from it, small and grey.
    static func figure(_ number: String, _ symbol: String) -> String {
        symbol == "%" ? number + symbol : number
    }

    /// The unit `figure` leaves to be drawn after the number.
    static func unitApart(_ symbol: String) -> String? { symbol == "%" ? nil : symbol }

    /// "inches", "centimeters" or "percent".
    static func spokenUnit(_ site: BodySite, _ units: BodyUnits) -> String {
        site.isPercent ? "percent" : units.lengthSpoken
    }
}

// MARK: - Numbers

/// One site as the cards show it: the latest value, and how far it moved
/// from the one before.
struct MsrFact {
    let site: BodySite
    let units: BodyUnits
    /// As you see it, in `units`.
    let value: Double
    let date: Date
    /// Against the reading before; nil with one reading.
    let change: Double?
    let since: Date?

    var title: String { MsrWords.title(site) }
    var symbol: String { units.symbol(for: site) }
    var number: String { BodyFormat.one(value) }
    /// "33.5 in", "17.8%".
    var text: String { MsrWords.amount(number, symbol) }
    /// The number drawn large, and the unit after it.
    var figure: String { MsrWords.figure(number, symbol) }
    var figureUnit: String? { MsrWords.unitApart(symbol) }

    /// "−0.4 since Nov 29", or the day with one reading.
    func changeText(_ calendar: Calendar = .current) -> String {
        guard let change, let since else { return BodyDates.relative(date, calendar: calendar) }
        let day = BodyDates.day(since, calendar: calendar)
        return BodyFormat.one(abs(change)) == "0.0" ? "Same as \(day)" : "\(BodyFormat.signed(change)) since \(day)"
    }

    /// "33.5 inches, down 0.4 inches since Nov 29".
    func spoken(_ calendar: Calendar = .current) -> String {
        let unit = MsrWords.spokenUnit(site, units)
        let now = "\(number) \(unit)"
        guard let change, let since else { return now + ", " + BodyDates.relative(date, calendar: calendar) }
        return now + ", " + BodyFormat.spoken(change, unit: unit) + " since " + BodyDates.day(since, calendar: calendar)
    }
}

enum MsrFacts {
    static func fact(_ site: BodySite, _ store: BodyStore) -> MsrFact? {
        let readings = store.readings(for: site)
        guard let last = readings.last else { return nil }
        let units = store.units
        let before: BodyReading? = readings.count >= 2 ? readings[readings.count - 2] : nil
        // The change between the two numbers on screen, so it always adds up.
        func shown(_ r: BodyReading) -> Double { (units.shown(r.value, site: site) * 10).rounded() / 10 }
        let now = shown(last)
        return MsrFact(site: site, units: units, value: now, date: last.date,
                       change: before.map { now - shown($0) }, since: before?.date)
    }

    /// The card's one part: of those you measured last, the one that moved
    /// the most for its size. A scale that sends body fat every morning
    /// doesn't push out what you measured yourself.
    static func newest(_ store: BodyStore) -> MsrFact? {
        let all = MsrWords.sites.filter { store.latest($0) != nil }
        let mine = all.filter { store.latest($0)?.isLogged == true }
        let facts = (mine.isEmpty ? all : mine).compactMap { fact($0, store) }
        guard let last = facts.map(\.date).max() else { return nil }
        let cal = store.calendar
        func moved(_ f: MsrFact) -> Double { f.value > 0 ? abs(f.change ?? 0) / f.value : 0 }
        var best: MsrFact?
        for f in facts where cal.isDate(f.date, inSameDayAs: last) {
            if let top = best, moved(f) <= moved(top) { continue }
            best = f
        }
        return best
    }

    /// A part's readings for its small line: the side with the most.
    static func line(_ part: BodyPart, _ store: BodyStore) -> [Double] {
        let sides = part.sites.map { store.readings(for: $0) }
        let most = sides.max { $0.count < $1.count } ?? []
        return most.suffix(12).map(\.value)
    }
}

// MARK: - The small line

/// A measurement's small line. Its scale covers at least 2% of the number
/// (a tenth for body fat, itself a small number), so a tenth of an inch
/// looks like a tenth of an inch and not a cliff.
struct MsrSpark: View {
    let part: BodyPart
    let points: [Double]

    var body: some View {
        let points = points
        let scale = PrgSparkRule.scale(points, least: part == .bodyFat ? 0.1 : 0.02)
        let line: Color = BruutColor.grey1
        let end: Color = BruutColor.text
        Canvas { c, size in
            guard points.count >= 2, let scale else { return }
            let sx = (size.width - 6) / CGFloat(points.count - 1)
            let pts = points.enumerated().map { i, v in
                CGPoint(x: 2 + CGFloat(i) * sx, y: 3 + (size.height - 6) * CGFloat(1 - (v - scale.lo) / scale.span))
            }
            c.stroke(BruutTrend.smooth(pts), with: .color(line), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            if let last = pts.last {
                c.fill(Path(ellipseIn: CGRect(x: last.x - 2.4, y: last.y - 2.4, width: 4.8, height: 4.8)), with: .color(end))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The figure

/// The app's muscle figure in plain greys with a white line where the tape
/// goes. Drawn as your reflection: your left is on the left. Decorative;
/// the words beside it say the same.
struct MsrFigure: View {
    var site: BodySite? = nil
    /// Both sides of a pair.
    var part: BodyPart? = nil

    private var marks: [BodyFigureMarks.Mark] {
        if let site { return BodyFigureMarks.marks(site) }
        if let part { return BodyFigureMarks.marks(part) }
        return []
    }

    var body: some View {
        // Canvas closures are nonisolated: read everything they need here.
        let aspect = CGFloat(MuscleArt.aspect)
        let marks = marks
        let bodyFill: Color = BruutColor.key
        let plateFill: Color = BruutColor.grey3.opacity(0.6)
        let ink: Color = BruutColor.text
        let outline: [Path] = NeutralFigurePaths.body
        let plates: [Path] = NeutralFigurePaths.plates
        Canvas { c, size in
            let scale: CGFloat = min(size.height, size.width / aspect)
            guard scale > 0 else { return }
            let dx: CGFloat = (size.width - aspect * scale) / 2
            let dy: CGFloat = (size.height - scale) / 2
            var art = c
            art.translateBy(x: dx, y: dy)
            art.scaleBy(x: scale, y: scale)
            for p in outline { art.fill(p, with: .color(bodyFill)) }
            let gap = StrokeStyle(lineWidth: max(0.0051, 0.6 / scale), lineJoin: .round)
            let silhouette: Path = outline.first ?? Path()
            art.drawLayer { layer in
                layer.clip(to: silhouette)
                for p in plates {
                    layer.fill(p, with: .color(plateFill))
                    layer.stroke(p, with: .color(bodyFill), style: gap)
                }
            }
            let width: CGFloat = max(2, scale * 0.018)
            for mark in marks {
                let y: CGFloat = dy + CGFloat(mark.y) * scale
                var line = Path()
                line.move(to: CGPoint(x: dx + CGFloat(mark.x0) * scale, y: y))
                line.addLine(to: CGPoint(x: dx + CGFloat(mark.x1) * scale, y: y))
                c.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
