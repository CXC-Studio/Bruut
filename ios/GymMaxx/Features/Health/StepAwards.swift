import SwiftUI

// Step awards: twelve medals worked out from your steps in Apple Health, in
// the app's one badge kit (Medals.swift), with the lift badges' detail sheet
// and earn moment. Nothing is earned until it happens. Four ladders and one
// record: big days (rosettes), the step goal (flame coins), distance
// (banners) and lifetime steps (octagons); your best day is a gold rosette
// because it's a record.

// MARK: - Model

nonisolated struct StepAward: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// The numeral on the medal.
    var mark: String
    let family: MedalFamily
    let section: BadgeSection
    /// Awards in one ladder share it.
    let ladder: String
    let caption: String?
    let rung: Int
    let rungs: Int
    /// A record (your best day): always gold.
    var record = false
    /// What it is, in one or two sentences.
    let rule: String
    /// Where the numbers come from.
    let source: String
    /// How it was earned, like "23,012 steps on Sat, Nov 14, 2026".
    var earned: String?
    /// The short date under the medal, like "Nov 14".
    var earnedShort: String?
    var earnedOn: Date?
    /// 0 to 1 toward it while locked, with what's left in words.
    var progress: Double = 0
    var toGo: String = ""
    /// The rung above, in words.
    var next: String?

    var locked: Bool { earned == nil }
    var metal: MedalMetal { record ? .gold : .ladder(rung, of: rungs) }

    var spec: MedalSpec {
        let state: MedalState = earned != nil ? .earned : (progress > 0 ? .progress(progress) : .locked)
        return MedalSpec(family: family, metal: metal, state: state, numeral: mark, caption: caption, rung: rung, rungs: rungs)
    }

    var info: BadgeInfo {
        BadgeInfo(id: id, name: name, section: section, spec: spec, rule: rule, source: source, earned: earned,
                  earnedShort: earnedShort, earnedOn: earnedOn, progress: max(0, min(1, progress)), toGo: toGo, next: next)
    }

    init(id: String, name: String, mark: String, family: MedalFamily, section: BadgeSection, ladder: String,
         caption: String?, rung: Int = 1, rungs: Int = 1, record: Bool = false, rule: String, source: String) {
        self.id = id
        self.name = name
        self.mark = mark
        self.family = family
        self.section = section
        self.ladder = ladder
        self.caption = caption
        self.rung = rung
        self.rungs = rungs
        self.record = record
        self.rule = rule
        self.source = source
    }
}

/// A windowed award once earned, kept so it outlives the data it came from
/// (the Steps store only looks back ten weeks).
nonisolated struct BadgeMemory: Hashable, Sendable {
    let date: Date
    let text: String
    let short: String
}

// MARK: - Working them out

enum StepAwards {
    /// A rough walking stride, only for days Health has no distance for.
    static let stepsPerMile = 2_100.0
    /// Days past these are a stuck sensor or a bad import, not a walk.
    static let maxDaySteps = 100_000
    static let maxDayMiles = 60.0

    struct Day {
        let date: Date
        let steps: Int
        let miles: Double
        // Keep the calendar slot for rolling distance windows. A missing
        // slot must not be presented as a zero or judged against a goal.
        var hasReading = true
    }

    /// Awards that come from the Steps store's ten weeks, so they're kept
    /// once earned (`BadgeInbox.remembered`).
    static let windowed: Set<String> = ["steps-week", "steps-month"]

    /// Every award from what Health and the Steps store hold.
    static func all(store: StepsStore, history: StepHistory, remembered: [String: BadgeMemory] = [:], now: Date = .now) -> [StepAward] {
        let days = timeline(store: store, history: history, now: now)
        var goal = goalDays(store.history)
        let cal = Calendar.current
        let targets = recordedDays(store.targets, through: now, calendar: cal)
        let today = cal.startOfDay(for: now)
        // Older days can be judged only if their original targets survived.
        for d in history.days where !targets.isEmpty {
            let day = cal.startOfDay(for: d.date)
            if goal[day] == nil, day < today, let target = targets[day] {
                goal[day] = StepDay(date: day, steps: d.steps, goal: target.goal, kind: target.effectiveKind)
            }
        }
        let exempt = Set(targets.filter { $0.value.excused }.keys)
        return linked([
            best(days),
            bigDay(days, goal: 15_000, rung: 1), bigDay(days, goal: 20_000, rung: 2), bigDay(days, goal: 30_000, rung: 3),
            kept(perfectWeek(goal, now: now, exempt: exempt), remembered), kept(perfectMonth(goal, now: now, exempt: exempt), remembered),
            window(days, id: "steps-marathon", name: "Marathon week", miles: 26.2, rung: 1),
            centuryMonth(days, now: now),
            window(days, id: "steps-ultra", name: "Ultra week", miles: 50, rung: 3),
            lifetime(days, goal: 1_000_000, rung: 1), lifetime(days, goal: 5_000_000, rung: 2),
            lifetime(days, goal: 10_000_000, rung: 3),
        ])
    }

    /// Fills each award's `next` from the rung above it.
    static func linked(_ list: [StepAward]) -> [StepAward] {
        var out = list
        for i in out.indices {
            if let up = list.first(where: { $0.ladder == out[i].ladder && $0.rung == out[i].rung + 1 }) {
                out[i].next = "\(up.name): \(up.rule)"
            }
        }
        return out
    }

    /// A windowed award earned before, shown as earned though its days have
    /// left the store's window.
    static func kept(_ a: StepAward, _ remembered: [String: BadgeMemory]) -> StepAward {
        guard a.locked, let m = remembered[a.id] else { return a }
        var out = a
        out.earned = m.text
        out.earnedShort = m.short
        out.earnedOn = m.date
        out.progress = 0
        out.toGo = ""
        return out
    }

    /// Every day from the first one with steps to today, oldest first,
    /// with no gaps. Today comes from the live count. Missing and invalid
    /// calendar slots are explicitly marked unavailable.
    static func timeline(store: StepsStore, history: StepHistory, now: Date = .now) -> [Day] {
        var steps: [Date: Int] = [:]
        var miles: [Date: Double] = [:]
        let cal = Calendar.current
        for d in history.days {
            let key = cal.startOfDay(for: d.date)
            steps[key] = d.steps
            if let m = d.miles { miles[key] = m }
        }
        for d in store.history {
            let key = cal.startOfDay(for: d.date)
            steps[key] = d.steps
        }
        let today = cal.startOfDay(for: now)
        if store.hasTodayReading, cal.isDateInToday(now) {
            steps[today] = store.count
            miles[today] = store.today.miles.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        } else {
            steps[today] = nil
            miles[today] = nil
        }
        return timeline(steps: steps, miles: miles, through: today, calendar: cal)
    }

    /// The pure part of `timeline`, for tests.
    static func timeline(steps: [Date: Int], miles: [Date: Double], through today: Date, calendar cal: Calendar) -> [Day] {
        guard let first = steps.keys.min() else { return [] }
        var out: [Day] = []
        var day = cal.startOfDay(for: first)
        while day <= today {
            if let s = steps[day], (0...maxDaySteps).contains(s) {
                let estimate = Double(s) / stepsPerMile
                let m = miles[day].flatMap { $0.isFinite && (0...maxDayMiles).contains($0) ? $0 : nil }
                out.append(Day(date: day, steps: s, miles: m ?? estimate))
            } else {
                out.append(Day(date: day, steps: 0, miles: 0, hasReading: false))
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = cal.startOfDay(for: next)
        }
        return out
    }

    private static let healthSource = "Apple Health combines available step readings. Totals may change as devices sync. Days over 100,000 steps are excluded from these awards."
    private static func distanceSource(_ unit: WeightUnit) -> String {
        "Walking and running distance from Apple Health. Days without it are worked out from steps, about "
            + (unit == .kg ? "1,300 a kilometer." : "2,100 a mile.")
    }

    // MARK: Big days

    static func best(_ days: [Day]) -> StepAward {
        var a = StepAward(id: "steps-best", name: "Best day", mark: "0", family: .rosette, section: .stepDays,
                          ladder: "best", caption: "BEST DAY", record: true,
                          rule: "Your most steps in one day. It moves every time you beat it, so it’s always your record.",
                          source: healthSource)
        if let top = days.max(by: { $0.steps < $1.steps }), top.steps > 0 {
            a.mark = compact(top.steps)
            a.earned = "\(top.steps.formatted()) steps on \(long(top.date))"
            a.earnedShort = short(top.date)
            a.earnedOn = top.date
        } else {
            a.toGo = "Your first day of steps in Apple Health sets it."
        }
        return a
    }

    static func bigDay(_ days: [Day], goal: Int, rung: Int) -> StepAward {
        let k = "\(goal / 1000)K"
        var a = StepAward(id: "steps-\(goal / 1000)k", name: "\(k) day", mark: k, family: .rosette, section: .stepDays,
                          ladder: "bigday", caption: "STEPS", rung: rung, rungs: 3,
                          rule: "Walk \(goal.formatted()) steps in a single day.",
                          source: healthSource)
        if let hit = days.first(where: { $0.steps >= goal }) {
            a.earned = "\(hit.steps.formatted()) steps on \(long(hit.date))"
            a.earnedShort = short(hit.date)
            a.earnedOn = hit.date
        } else {
            let top = days.map(\.steps).max() ?? 0
            a.progress = Double(top) / Double(goal)
            a.toGo = top > 0
                ? "Your best day so far is \(top.formatted()). \((goal - top).formatted()) to go."
                : "No positive step total available."
        }
        return a
    }

    // MARK: Step goal

    /// The Steps store's days, by day, each judged against the goal it had.
    static func goalDays(_ history: [StepDay]) -> [Date: StepDay] {
        var byDay: [Date: StepDay] = [:]
        for d in history { byDay[Calendar.current.startOfDay(for: d.date)] = d }
        return byDay
    }

    static func recordedDays(_ targets: [String: StepTarget], through today: Date,
                           calendar: Calendar) -> [Date: StepTarget] {
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = calendar.timeZone
        var out: [Date: StepTarget] = [:]
        for (key, target) in targets {
            let date = key.split(separator: "-").compactMap { Int($0) }
            guard date.count == 3, (1...9999).contains(date[0]), (1...12).contains(date[1]), (1...31).contains(date[2]),
                  let noon = civil.date(from: DateComponents(year: date[0], month: date[1], day: date[2], hour: 12)),
                  StepLedger.dayKey(noon, calendar: civil) == key else { continue }
            let start = civil.startOfDay(for: noon)
            if start <= today { out[start] = target }
        }
        return out
    }

    private static func allHit(_ span: DateInterval, _ byDay: [Date: StepDay], _ cal: Calendar, exempt: Set<Date>) -> Bool {
        var day = span.start
        while day < span.end {
            guard byDay[day]?.hit == true || exempt.contains(day) else { return false }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { return false }
            day = cal.startOfDay(for: next)
        }
        return true
    }

    private static let goalSource = "Each day is judged against the goal it had, so changing your floor never rewrites the past. A recorded lower goal after leg training counts in full. Pauses and saves count as excused days. Bruut keeps it once earned."

    /// Every day of a Monday-to-Sunday week on goal.
    static func perfectWeek(_ byDay: [Date: StepDay], now: Date = .now, exempt: Set<Date> = []) -> StepAward {
        var a = StepAward(id: "steps-week", name: "Perfect week", mark: "7", family: .flame, section: .stepGoal,
                          ladder: "goal", caption: "DAYS", rung: 1, rungs: 2,
                          rule: "Hit your step goal every day from Monday to Sunday.", source: goalSource)
        let cal = TrainingLog.calendar
        guard let first = Set(byDay.keys).union(exempt).min(), let thisWeek = cal.dateInterval(of: .weekOfYear, for: now) else {
            a.toGo = "Needs your steps from Apple Health."
            return a
        }
        var week = thisWeek
        while let prevStart = cal.date(byAdding: .day, value: -7, to: week.start),
              let prev = cal.dateInterval(of: .weekOfYear, for: prevStart),
              (prev.start >= cal.startOfDay(for: first)) {
            if allHit(prev, byDay, cal, exempt: exempt) {
                a.earned = "Every day, week of \(prev.start.formatted(.dateTime.month(.abbreviated).day()))"
                a.earnedShort = short(prev.start)
                a.earnedOn = prev.start
                return a
            }
            week = prev
        }
        let sofar = byDay.values.filter { $0.date >= thisWeek.start && $0.date <= now }
        let free = exempt.filter { $0 >= thisWeek.start && $0 <= now }
        let hits = Set(sofar.filter(\.hit).map { cal.startOfDay(for: $0.date) }).union(free).count
        let slipped = sofar.contains { $0.goal > 0 && !$0.hit && !free.contains(cal.startOfDay(for: $0.date)) && !Calendar.current.isDate($0.date, inSameDayAs: now) }
        if slipped {
            a.toGo = "A goal was missed this week. The next week starts Monday."
        } else {
            a.progress = Double(hits) / 7
            a.toGo = "\(hits) of 7 days this week so far."
        }
        return a
    }

    /// Every day of a calendar month on goal.
    static func perfectMonth(_ byDay: [Date: StepDay], now: Date = .now, exempt: Set<Date> = []) -> StepAward {
        var a = StepAward(id: "steps-month", name: "Perfect month", mark: "30", family: .flame, section: .stepGoal,
                          ladder: "goal", caption: "DAYS", rung: 2, rungs: 2,
                          rule: "Hit your step goal every day of a calendar month.", source: goalSource)
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        if let first = Set(byDay.keys).union(exempt).min(), var month = cal.dateInterval(of: .month, for: today) {
            while let prevStart = cal.date(byAdding: .month, value: -1, to: month.start),
                  let prev = cal.dateInterval(of: .month, for: prevStart),
                  (prev.start >= first) {
                if allHit(prev, byDay, cal, exempt: exempt) {
                    a.earned = "Every day of \(prev.start.formatted(.dateTime.month(.wide).year()))"
                    a.earnedShort = prev.start.formatted(.dateTime.month(.abbreviated).year())
                    a.earnedOn = prev.end.addingTimeInterval(-1)
                    return a
                }
                month = prev
            }
        }
        guard let month = cal.dateInterval(of: .month, for: today) else { return a }
        let length = cal.range(of: .day, in: .month, for: today)?.count ?? 30
        let sofar = byDay.values.filter { $0.date >= month.start && $0.date <= now }
        let free = exempt.filter { $0 >= month.start && $0 <= now }
        let hits = Set(sofar.filter(\.hit).map { cal.startOfDay(for: $0.date) }).union(free).count
        let slipped = sofar.contains { $0.goal > 0 && !$0.hit && !free.contains(cal.startOfDay(for: $0.date)) && !cal.isDate($0.date, inSameDayAs: now) }
        let name = month.start.formatted(.dateTime.month(.wide))
        if byDay.isEmpty && exempt.isEmpty {
            a.toGo = "Needs your steps from Apple Health."
        } else if slipped {
            let next = month.end.formatted(.dateTime.month(.abbreviated).day())
            a.toGo = "A goal was missed in \(name). The next month starts \(next)."
        } else {
            a.progress = Double(hits) / Double(max(length, 1))
            a.toGo = "\(hits) of \(length) days in \(name) so far."
        }
        return a
    }

    // MARK: Distance

    /// `miles` on foot in any seven days in a row.
    /// The medal keeps its miles (the mark is the award's name); the words
    /// use your unit.
    static func window(_ days: [Day], id: String, name: String, miles target: Double, rung: Int,
                       unit: WeightUnit = Units.current) -> StepAward {
        var a = StepAward(id: id, name: name, mark: target == 26.2 ? "26.2" : "\(Int(target))", family: .marker,
                          section: .distance, ladder: "distance", caption: "MILES", rung: rung, rungs: 3,
                          rule: "Cover \(asked(target, unit)) on foot in any seven days in a row.",
                          source: distanceSource(unit))
        var sum = 0.0
        for (i, d) in days.enumerated() {
            sum += d.miles
            if i >= 7 { sum -= days[i - 7].miles }
            if sum >= target {
                a.earned = "\(DistanceWords.spoken(sum, unit)) in the 7 days to \(long(d.date))"
                a.earnedShort = short(d.date)
                a.earnedOn = d.date
                return a
            }
        }
        guard days.suffix(7).contains(where: \.hasReading) else {
            a.toGo = "No readings available for the last seven days."
            return a
        }
        let last = days.suffix(7).map(\.miles).reduce(0, +)
        a.progress = last / target
        a.toGo = "\(DistanceWords.number(last, unit)) of \(DistanceWords.spoken(target, unit)) recorded or estimated in the last 7 days."
        return a
    }

    static func centuryMonth(_ days: [Day], now: Date = .now, unit: WeightUnit = Units.current) -> StepAward {
        let target = 100.0
        var a = StepAward(id: "steps-century", name: "Century month", mark: "100", family: .marker, section: .distance,
                          ladder: "distance", caption: "MILES", rung: 2, rungs: 3,
                          rule: "Cover \(asked(target, unit)) on foot in one calendar month. That’s about 7,000 steps every day of it.",
                          source: distanceSource(unit))
        let cal = Calendar.current
        var months: [(start: Date, miles: Double, last: Date)] = []
        for d in days where d.hasReading {
            guard let start = cal.dateInterval(of: .month, for: d.date)?.start else { continue }
            if let last = months.last, last.start == start {
                months[months.count - 1].miles += d.miles
                months[months.count - 1].last = d.date
            } else {
                months.append((start: start, miles: d.miles, last: d.date))
            }
            if let m = months.last, m.miles >= target, a.earned == nil {
                a.earned = "\(DistanceWords.spoken(m.miles, unit)) by \(long(d.date))"
                a.earnedShort = m.start.formatted(.dateTime.month(.abbreviated).year())
                a.earnedOn = d.date
            }
        }
        if a.earned != nil { return a }
        let thisMonth = cal.dateInterval(of: .month, for: now)?.start
        guard let sofar = months.last.flatMap({ $0.start == thisMonth ? $0.miles : nil }) else {
            a.toGo = "No readings available for this month."
            return a
        }
        a.progress = sofar / target
        a.toGo = "\(DistanceWords.number(sofar, unit)) of \(DistanceWords.spoken(target, unit)) in \(now.formatted(.dateTime.month(.wide)))."
        return a
    }

    // MARK: Lifetime

    static func lifetime(_ days: [Day], goal: Int, rung: Int) -> StepAward {
        let mark = "\(goal / 1_000_000)M"
        let id = goal == 1_000_000 ? "steps-million" : "steps-\(goal / 1_000_000)m"
        var a = StepAward(id: id, name: goal == 1_000_000 ? "Million steps" : "\(goal / 1_000_000) million steps",
                          mark: mark, family: .octagon, section: .lifetime, ladder: "lifetime", caption: "STEPS",
                          rung: rung, rungs: 3,
                          rule: "\(goal.formatted()) steps from available Apple Health readings over the last ten years.",
                          source: "From Apple Health combined totals, up to ten years back. Totals may change as devices sync.")
        guard days.contains(where: \.hasReading) else {
            a.toGo = "No step readings available."
            return a
        }
        var total = 0
        var crossed: Date?
        for d in days {
            total += d.steps
            if crossed == nil, total >= goal { crossed = d.date }
        }
        if let crossed {
            a.earned = "Passed \(goal.formatted()) on \(long(crossed)). \(total.formatted()) steps in all."
            a.earnedShort = short(crossed)
            a.earnedOn = crossed
        } else {
            a.progress = Double(total) / Double(goal)
            a.toGo = "\(total.formatted()) of \(goal.formatted()) steps so far."
        }
        return a
    }

    // MARK: Formatting

    /// "23K", "8.4K" or "640": four characters at most, so it fits a medal.
    static func compact(_ n: Int) -> String {
        if n >= 10_000 { return "\(Int((Double(n) / 1000).rounded()))K" }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1000) }
        return "\(n)"
    }

    static func long(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }

    /// "Nov 14" this year, "Nov 2025" before it.
    static func short(_ d: Date) -> String {
        Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
            ? d.formatted(.dateTime.month(.abbreviated).day())
            : d.formatted(.dateTime.month(.abbreviated).year())
    }

    /// What an award asks for: "26.2 miles", or "42.2 kilometers (26.2
    /// miles)", so the medal's number is always explained.
    static func asked(_ miles: Double, _ unit: WeightUnit) -> String {
        let inMiles = "\(Units.trim(miles)) miles"
        return unit == .kg ? "\(DistanceWords.spoken(miles, unit)) (\(inMiles))" : inMiles
    }
}

// MARK: - The section

/// The awards on Steps as one board: a tag header with the count earned
/// (it opens All badges), then the medals in one row that scrolls sideways.
/// Cells keep one width and height and names reserve two lines. Tap one
/// for the shared detail sheet; a newly earned one gets its moment.
struct StepAwardsSection: View {
    @State private var store = StepsStore.shared
    @State private var history = StepHistory.shared
    @State private var inbox = BadgeInbox.shared
    @State private var open: BadgeInfo?
    @ScaledMetric(relativeTo: .footnote) private var cellWidth: CGFloat = 82

    var body: some View {
        let awards = StepAwards.all(store: store, history: history, remembered: inbox.remembered).map(\.info)
        let earned = awards.filter { !$0.locked }.count
        VStack(spacing: 0) {
            BoardHeader {
                Text("Awards").boardTag()
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                NavigationLink {
                    BadgesView()
                } label: {
                    HStack(spacing: 6) {
                        Text("\(earned) of \(awards.count)").boardTag(14).foregroundStyle(BruutColor.grey1)
                            .monospacedDigit()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.faint)
                    }
                    .hitArea44()
                }
                .buttonStyle(PrgRowButtonStyle())
                .accessibilityLabel("All badges. \(earned) of \(awards.count) step awards earned.")
                .accessibilityIdentifier("allStepAwards")
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Space.g1) {
                    ForEach(awards) { a in
                        BadgeCell(info: a) { open = $0 }
                            .frame(width: min(cellWidth, 150))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, Space.g3)
            }
            .scrollIndicators(.hidden)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stepAwards")
        .sheet(item: $open) { BadgeDetailSheet(info: $0) }
        // Only once Health has answered, so the first look isn't an empty one.
        .badgeMoments(awards, ready: store.loaded && history.loaded)
        // Waits for Steps to ask for Health access first, so the first
        // read isn't an empty one.
        .task(id: store.loaded) {
            if store.loaded { await history.load() }
        }
    }
}
