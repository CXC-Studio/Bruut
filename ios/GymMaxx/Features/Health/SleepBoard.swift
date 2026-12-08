import Foundation

/// The nights the Sleep page and the tab's Sleep row read: the last two
/// weeks from Apple Health (the same nights readiness reads), last night
/// when one ended today, your normal from the 30-night window, and last
/// night's stages only when a watch recorded them. Nothing is made up:
/// under UI tests (and never otherwise) the mockup's demo nights stand in.
struct SleepBoard {
    /// Oldest first, up to 14.
    let nights: [Night]
    /// The night that ended today, if any.
    let last: Night?
    /// Your normal, as readiness reads it (the 30-night window, last night
    /// left out), and the same in words: "6:50 – 7:40".
    let normal: ClosedRange<Double>?
    let normalText: String?

    /// The night the hero shows: last night, or the newest one.
    var latest: Night? { last ?? nights.last }
    var average: Double { Recovery.mean(nights.map(\.sleep)) ?? 0 }
    var stages: SleepStages? { last?.stages }

    /// Nights shown on the strip and the row.
    static let shown = 14
    /// The goal line: the app's fixed 8 hours (there is no setting for it).
    static let goal: Double = 8

    static func current(_ recovery: Recovery) -> SleepBoard? {
        if Motion.uiTesting, !Recovery.walkOff { return demo }
        let nights = Array(recovery.nights.suffix(shown)).map(reconciled)
        guard !nights.isEmpty else { return nil }
        let last = recovery.lastNight.map(reconciled)
        let base = recovery.baseline.map(\.sleep)
        let value = last?.sleep ?? nights.last?.sleep
        let normal = HealthCall.reading("Sleep", value, base, unit: "h", floor: 0.4, format: { Recovery.hm($0) })
        return SleepBoard(nights: nights, last: last, normal: normal?.normal,
                          normalText: normal.map { SleepWords.range($0.normal) })
    }

    /// A night with stages reads as its stages' time asleep (deep, core
    /// and REM), so the hero, the strip and the totals under the stages add
    /// up. Apple Health's asleep total can differ from the stages where two
    /// sources overlap; readiness keeps reading its own total.
    static func reconciled(_ night: Night) -> Night {
        guard let stages = night.stages else { return night }
        let asleep = (stages.seconds(.deep) + stages.seconds(.core) + stages.seconds(.rem)) / 3600
        guard asleep > 0 else { return night }
        return Night(date: night.date, sleep: asleep, hrv: night.hrv, restingHR: night.restingHR,
                     bed: night.bed, up: night.up, stages: stages)
    }

    /// The mockup's two weeks (health-pages.html, Sleep): last night 7:24
    /// from 10:49 PM to 6:33 AM with its stages (1:02 deep, 4:20 core and
    /// 2:02 REM: 7:24 asleep, and 20 min awake), the normal the demo
    /// readiness reads (6:50 to 7:40). UI tests only.
    static var demo: SleepBoard {
        let cal = Calendar.current
        // The walk's moment (-homeNow), so the fourteen nights end on its day.
        let today = cal.startOfDay(for: HomeDemo.now)
        let hours = Mock.sleepNights
        var nights: [Night] = hours.enumerated().map { i, h in
            let day = cal.date(byAdding: .day, value: i - (hours.count - 1), to: today) ?? today
            return Night(date: day, sleep: h, hrv: nil)
        }
        if let lastHours = hours.last,
           let bed = cal.date(bySettingHour: 22, minute: 49, second: 0, of: cal.date(byAdding: .day, value: -1, to: today) ?? today) {
            // Minutes from bed: the mockup's hypnogram.
            let marks: [(SleepStages.Stage, Int, Int)] = [
                (.awake, 0, 6), (.core, 6, 40), (.deep, 40, 78), (.core, 78, 120), (.rem, 120, 142),
                (.core, 142, 190), (.deep, 190, 214), (.core, 214, 262), (.rem, 262, 296), (.awake, 296, 302),
                (.core, 302, 352), (.rem, 352, 392), (.core, 392, 430), (.awake, 430, 438), (.rem, 438, 464),
            ]
            let spans = marks.map { m in
                SleepStages.Span(stage: m.0, start: bed.addingTimeInterval(Double(m.1) * 60),
                                 end: bed.addingTimeInterval(Double(m.2) * 60))
            }
            nights[nights.count - 1] = Night(date: today, sleep: lastHours, hrv: nil, bed: bed,
                                             up: bed.addingTimeInterval(464 * 60), stages: SleepStages.from(spans))
        }
        let normal = 6.8333...7.6667
        return SleepBoard(nights: nights, last: nights.last, normal: normal, normalText: SleepWords.range(normal))
    }
}

/// The Sleep page's words. Pure and nonisolated, so the tests read the
/// rules the page draws.
nonisolated enum SleepWords {
    /// The hero's sentence's tone.
    nonisolated enum Tone: Equatable, Sendable { case green, amber, grey }

    /// Last night against your normal: "Inside your normal." green, "Over
    /// your normal." green, "Under your normal." amber; no night ended
    /// today, "Nothing from last night." grey. Without a normal yet,
    /// "Your normal takes 3 nights." grey.
    static func verdict(lastNight: Double?, normal: ClosedRange<Double>?) -> (text: String, tone: Tone) {
        guard let hours = lastNight else { return ("Nothing from last night.", .grey) }
        guard let normal else { return ("Your normal takes 3 nights.", .grey) }
        if hours < normal.lowerBound { return ("Under your normal.", .amber) }
        if hours > normal.upperBound { return ("Over your normal.", .green) }
        return ("Inside your normal.", .green)
    }

    /// "▲ 9" and "min" against the middle of your normal; nil when it
    /// rounds to it.
    static func change(_ hours: Double, normal: ClosedRange<Double>) -> (value: String, word: String)? {
        let delta = hours - (normal.lowerBound + normal.upperBound) / 2
        let minutes = Int((abs(delta) * 60).rounded())
        guard minutes > 0 else { return nil }
        let arrow = delta > 0 ? "▲" : "▼"
        if minutes >= 60 { return ("\(arrow) \(minutes / 60):\(String(format: "%02d", minutes % 60))", "h") }
        return ("\(arrow) \(minutes)", "min")
    }

    /// "6:50 – 7:40".
    static func range(_ r: ClosedRange<Double>) -> String {
        "\(hm(r.lowerBound)) – \(hm(r.upperBound))"
    }

    /// Hours as h:mm.
    static func hm(_ hours: Double) -> String {
        let m = Int((hours * 60).rounded())
        return "\(m / 60):\(String(format: "%02d", m % 60))"
    }

    /// Seconds as h:mm, or "23 min" under an hour.
    static func duration(_ seconds: TimeInterval) -> String {
        let m = Int((seconds / 60).rounded())
        return m < 60 ? "\(m) min" : "\(m / 60):\(String(format: "%02d", m % 60))"
    }

    /// One row of the tile under the stages.
    nonisolated struct Row: Equatable, Sendable {
        let title: String
        let sub: String
        let value: String
        let opens: Bool
    }

    /// Readiness (when there is one), your normal (when there is one) and
    /// the goal line.
    static func rows(readiness: (score: Int, word: String)?, normal: String?) -> [Row] {
        var out: [Row] = []
        if let r = readiness {
            out.append(Row(title: "Readiness", sub: "One of its three readings", value: "\(r.score) \(r.word)", opens: true))
        } else {
            out.append(Row(title: "Readiness", sub: "Sleep, HRV, heart rate", value: "Needs a watch", opens: true))
        }
        if let normal {
            out.append(Row(title: "Your normal", sub: "From your last 30 nights", value: normal, opens: false))
        }
        out.append(Row(title: "Sleep goal", sub: "The dashed line", value: "8 H", opens: false))
        return out
    }

    /// What the page draws, top to bottom: the stages tile only when
    /// Apple Health has them.
    static func blocks(hasStages: Bool) -> [String] {
        hasStages ? ["hero", "nights", "stats", "stages", "rows", "footnote"]
                  : ["hero", "nights", "stats", "rows", "footnote"]
    }
}
