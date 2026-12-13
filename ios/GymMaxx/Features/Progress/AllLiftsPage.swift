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
    var latest: String? = nil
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
            guard let last = session.last else { continue }
            let name = last.lift
            let style = SetStyle.of(name)
            let summary = LiftSummary(LiftSets(name: name, sets: session), style: style)
            let even = session.allSatisfy { $0.reps == last.reps && $0.repsRight == last.repsRight &&
                RepPoint.load($0.weight, $0.enteredLoad) == RepPoint.load(last.weight, last.enteredLoad) }
            let scheme = even ? "\(session.count) × \(savedReps(last))" : countLabel(session.count, "set")
            let top = summary.top ?? last
            let topText = top.weight > 0 ? "\(Units.number(top.weight)) × \(savedReps(top))" : "\(savedReps(top)) reps"
            out.append(TrackedLift(name: name, last: newest, top: topText, scheme: scheme,
                                   record: session.contains(where: \.record), muscles: muscles(name),
                                   latest: savedLine(last, style: style)))
        }
        return out.sorted { a, b in a.last != b.last ? a.last > b.last : a.name < b.name }
    }

    static func savedReps(_ row: LoggedSet) -> String {
        if let right = row.repsRight { return "\(row.reps)/\(right)" }
        return row.unilateral == true ? "\(row.reps)/–" : String(row.reps)
    }

    /// Describe the actual entry, without comparing assistance or stations.
    static func savedLine(_ row: LoggedSet, style: SetStyle) -> String {
        let reps = savedReps(row)
        let load = row.enteredLoad.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(row.weight)
        switch style {
        case .bodyweight: return "\(reps) reps"
        case .assisted: return "\(load) assist × \(reps)"
        case .pair: return "\(load) each × \(reps)"
        case .weighted: return row.weight == 0 && row.enteredLoad == nil ? "\(reps) reps" : "+\(load) × \(reps)"
        case .load: return "\(load) × \(reps)"
        }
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

/// Every tracked lift is searchable by name and muscle.
struct AllLiftsPage: View {
    @State private var query = ""

    var body: some View {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let sets = PlateWall.currentSets(now: now)
        let all = AllLifts.tracked(sets, now: now) { name in
            LiftKit.lift(named: name).map { "\($0.primary) \($0.secondary)" } ?? ""
        }
        let shown = all.filter { AllLifts.matches($0, query) }
        ProgressDetailPage(title: "All lifts", eyebrow: "Progress", facts: countLabel(all.count, "lift") + " logged") {
            if all.isEmpty {
                Text("Log a workout to see your lifts and latest sets here.").progressCaption().progressCard()
            } else {
                search(count: all.count)
                if shown.isEmpty {
                    Text("No lifts match your search.").progressCaption()
                } else {
                    everyTile(shown, now: now, cal: cal)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("allLiftsPage")
    }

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
        .frame(height: 48)
        .background(ProgressInk.card, in: .capsule)
        .overlay { Capsule().strokeBorder(ProgressInk.edge, lineWidth: 1) }
    }

    /// The last saved entry is neutral across machines and assistance.
    private func everyTile(_ lifts: [TrackedLift], now: Date, cal: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressTileHead(caps: "Last trained first", trailing: "Last set")
                .padding(.bottom, 6)
            ForEach(Array(lifts.enumerated()), id: \.element.id) { i, l in
                NavigationLink(value: Route.lift(l.name)) {
                    HStack(spacing: 12) {
                        ProgressFigure(lift: l.name, record: l.record)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(ProgressInk.name(l.name)).font(ProgressLook.rowName).foregroundStyle(Color.white).lineLimit(1)
                            Text("\(AllLifts.dayWord(l.last, now: now, calendar: cal)) · \(l.scheme)")
                                .font(ProgressLook.rowSub).foregroundStyle(ProgressLook.quiet).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 6) {
                            Text(l.latest ?? l.top)
                                .font(ProgressLook.rowTop)
                                .tracking(-0.03 * 14.5)
                                .foregroundStyle(l.record ? ProgressInk.gold : Color.white)
                        }
                        .frame(maxWidth: 136, alignment: .trailing)
                        TileChevron()
                    }
                    .frame(minHeight: 62)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { if i > 0 { TrainRule() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .aheadTile(radius: 22)
    }
}
