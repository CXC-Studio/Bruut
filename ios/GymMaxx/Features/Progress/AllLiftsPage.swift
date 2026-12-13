import SwiftUI

/// One lift you've logged, as All lifts lists it.
struct TrackedLift: Identifiable, Equatable {
    let name: String
    /// The newest workout with it.
    let last: Date
    /// That workout's top set, "205 × 5", and its sets, "3 × 8" or "4 sets".
    let top: String
    let scheme: String
    /// That workout set a record on it.
    let record: Bool
    /// Its muscles, for search.
    let muscles: String
    var id: String { name.lowercased() }
}

/// All lifts' rules: every lift in the log, last trained first. Pure: the
/// sets and the lift lookup are handed in.
enum AllLifts {
    /// A logged main lift with no eligible maximum still belongs in the list.
    static func remaining(_ all: [TrackedLift], maxes: [ProgressMax]) -> [TrackedLift] {
        let shown = Set(maxes.filter { $0.value != nil }.map { $0.lift.exercise.lowercased() })
        return all.filter { !shown.contains($0.id) }
    }

    static func tracked(_ sets: [LoggedSet], now: Date, muscles: (String) -> String) -> [TrackedLift] {
        let mine = sets.filter { $0.date <= now && $0.dropOf == nil }
        var out: [TrackedLift] = []
        for group in Dictionary(grouping: mine, by: { $0.lift.lowercased() }).values {
            guard let newest = group.map(\.date).max() else { continue }
            let session = group.filter { $0.date == newest }.sorted { $0.position < $1.position }
            guard let top = session.max(by: { a, b in a.weight == b.weight ? a.reps < b.reps : a.weight < b.weight }),
                  let name = session.first?.lift else { continue }
            let even = session.allSatisfy { $0.weight == top.weight && $0.reps == top.reps }
            let scheme = even ? "\(session.count) × \(top.reps)" : "\(session.count) \(session.count == 1 ? "set" : "sets")"
            let topText = top.weight > 0 ? "\(Units.number(top.weight)) × \(top.reps)" : "\(top.reps) reps"
            out.append(TrackedLift(name: name, last: newest, top: topText, scheme: scheme,
                                   record: session.contains(where: \.record), muscles: muscles(name)))
        }
        return out.sorted { a, b in a.last != b.last ? a.last > b.last : a.name < b.name }
    }

    /// "Today", "Yesterday", "Mon 30": the day a lift was last trained.
    static func dayWord(_ date: Date, now: Date, calendar cal: Calendar) -> String {
        if cal.isDate(date, inSameDayAs: now) { return "Today" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "Yesterday" }
        return "\(date.formatted(.dateTime.weekday(.abbreviated))) \(cal.component(.day, from: date))"
    }

    /// The lifts whose estimated max rose over 90 days (or since their
    /// first workout, in a younger log).
    static func climbing(_ sets: [LoggedSet], now: Date) -> Int {
        let mine = sets.filter { $0.date <= now && $0.dropOf == nil }
        return PlateWall.loadGroups(mine).filter { list in
            guard let new = StrengthTrend.best(list, through: now), let old = ProgressMax.baseline(list, now: now) else { return false }
            return new.e1rm > old
        }.count
    }

    /// A search matches the lift's name or its muscles.
    static func matches(_ lift: TrackedLift, _ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return lift.name.localizedCaseInsensitiveContains(q) || lift.muscles.localizedCaseInsensitiveContains(q)
    }
}

/// All lifts (design/bruut-ahead/DESIGN.md, "All lifts"): on the wash,
/// how many lifts you've logged as the hero, search, the stats (lifts with
/// a record, lifts climbing, stronger), the four main lifts with their
/// maxes, then every other lift, last trained first. A row opens the lift.
struct AllLiftsPage: View {
    @State private var query = ""

    var body: some View {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let sets = Motion.uiTesting ? PlateWall.currentSets(now: now) : LiftHistory.all
        let all = AllLifts.tracked(sets, now: now) { name in
            LiftKit.lift(named: name).map { "\($0.primary) \($0.secondary)" } ?? ""
        }
        let maxes = ProgressMax.current(now: now).filter { $0.value != nil }
        let others = AllLifts.remaining(all, maxes: maxes)
        let plates = PlateWall.current(now: now).filter { $0.date <= now }
        let withPlates = Set(plates.map { $0.lift.lowercased() }).count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProgressPageHeader(title: "All lifts")
                if all.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        TrainCaps(text: "No lifts yet")
                        Text("Log a workout and every lift you train lands here, with its max and its best set.")
                            .font(ProgressLook.line)
                            .foregroundStyle(ProgressLook.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .aheadTile()
                    .padding(.top, Space.g4)
                } else {
                    HStack(alignment: .top, spacing: Space.g2) {
                        ProgressHero(number: "\(all.count)", noun: all.count == 1 ? "lift" : "lifts", state: "tracked")
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 4)
                        ProgressSideLines(first: ProgressWords([.bold("\(maxes.count)"), .plain(maxes.count == 1 ? " main lift" : " main lifts")]),
                                          second: ProgressWords([.plain(others.isEmpty ? "last trained first" : "\(others.count) more, last trained first")]))
                            .padding(.top, 8)
                            .layoutPriority(-1)
                    }
                    .padding(.top, 6)
                    search(count: all.count)
                        .padding(.top, 22)
                    ProgressStats(stats: stats(withPlates: withPlates, climbing: AllLifts.climbing(sets, now: now)))
                        .padding(.top, 18)
                    if !maxes.isEmpty {
                        mainTile(maxes, all: all, now: now, cal: cal)
                            .padding(.top, 18)
                    }
                    let shown = others.filter { AllLifts.matches($0, query) }
                    if !shown.isEmpty {
                        everyTile(shown, now: now, cal: cal)
                            .padding(.top, ProgressLook.gap)
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .progressPage()
        .accessibilityIdentifier("allLiftsPage")
    }

    private func stats(withPlates: Int, climbing: Int) -> [ProgressStat] {
        var out: [ProgressStat] = []
        if withPlates > 0 { out.append(ProgressStat(value: "\(withPlates)", word: "with plates", gold: true)) }
        if climbing > 0 { out.append(ProgressStat(value: "\(climbing)", word: "climbing")) }
        if let s = ProgressMax.stronger(now: HomeDemo.now), s > 0 { out.append(ProgressStat(value: "▲\(s)%", word: "est. bests")) }
        return out
    }

    /// The search field on the wash: 40 tall, black 26%, a white 8% ring.
    private func search(count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(ProgressLook.actionChevron)
                .foregroundStyle(Color.white)
                .accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Search \(count) lifts or a muscle").foregroundStyle(Color.white.opacity(0.62)))
                .font(ProgressLook.search)
                .foregroundStyle(Color.white)
                .tint(Color.white)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityIdentifier("allLiftsSearch")
        }
        .padding(.horizontal, 15)
        .frame(height: 40)
        .background(Color.black.opacity(0.26), in: .capsule)
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
    }

    /// MAIN LIFTS · EST. MAX: the name over its last workout, the line,
    /// the max and its rise.
    private func mainTile(_ maxes: [ProgressMax], all: [TrackedLift], now: Date, cal: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Main lifts · Best estimates")
                .padding(.bottom, 6)
            ForEach(Array(maxes.enumerated()), id: \.element.id) { i, m in
                let last = all.first { $0.id == m.lift.exercise.lowercased() }
                NavigationLink(value: Route.lift(m.lift.exercise)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(m.name).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                            if let last {
                                Text("\(AllLifts.dayWord(last.last, now: now, calendar: cal)) · \(last.top)")
                                    .font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 6)
                        if m.words.line {
                            MaxSpark(values: m.line).frame(width: 46, height: 22)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(m.words.value ?? "")
                                .font(ProgressLook.rowMax)
                                .tracking(-0.04 * 18)
                                .foregroundStyle(Color.white)
                            if case .up(let g) = m.words.change {
                                Text("▲ \(g)").font(ProgressLook.rise).foregroundStyle(Sprint.green)
                            }
                        }
                        .frame(minWidth: 92, alignment: .trailing)
                        .fixedSize()
                    }
                    .frame(minHeight: 50)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { TrainRule() } }
                .accessibilityIdentifier("allLiftsMain-\(m.lift.rawValue.lowercased())")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .aheadTile()
    }

    /// EVERY LIFT · LAST TRAINED FIRST: the name over its last workout,
    /// its top set then (gold with the plate when it was a record).
    private func everyTile(_ lifts: [TrackedLift], now: Date, cal: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Every lift · Last trained first")
                .padding(.bottom, 6)
            ForEach(Array(lifts.enumerated()), id: \.element.id) { i, l in
                NavigationLink(value: Route.lift(l.name)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(l.name).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                            Text("\(AllLifts.dayWord(l.last, now: now, calendar: cal)) · \(l.scheme)")
                                .font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 6) {
                            if l.record { PlateMark(size: 14) }
                            Text(l.top)
                                .font(ProgressLook.rowTop)
                                .tracking(-0.03 * 14.5)
                                .foregroundStyle(l.record ? Sprint.gold : Color.white)
                        }
                        .fixedSize()
                        TileChevron()
                    }
                    .frame(minHeight: 46)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { TrainRule() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .aheadTile()
    }
}
