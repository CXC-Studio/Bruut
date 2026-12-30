import SwiftUI

/// One lift you've logged, as All lifts lists it.
struct TrackedLift: Identifiable, Equatable {
    let name: String
    /// The newest workout with it.
    let last: Date
    /// That workout's top set, "205 × 5" as Home's "last" and the lift's own
    /// page have it, and its sets, "3 × 8" or "4 sets".
    let top: String
    let scheme: String
    /// That top set was saved as a record.
    let record: Bool
    /// Its muscles, for search.
    let muscles: String
    /// A weight in each hand: the row's second line says so.
    var pair = false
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
            let timed = style == .bodyweight && FullBodyRules.timedLifts.contains(name)
            let scheme = even ? "\(session.count) × \(savedReps(last))" + (timed ? " sec" : "") : countLabel(session.count, "set")
            let top = summary.top ?? last
            out.append(TrackedLift(name: name, last: newest, top: setWords(top, style: style), scheme: scheme,
                                   record: top.record, muscles: muscles(name), pair: style == .pair))
        }
        return out.sorted { a, b in a.last != b.last ? a.last > b.last : a.name < b.name }
    }

    /// A set with no unit, in the unit you lift in: "205 × 5", "+25 × 8",
    /// "40 assist × 6", "Band 3 × 10", "12 reps", "45 sec".
    static func setWords(_ row: LoggedSet, style: SetStyle) -> String {
        let reps = savedReps(row)
        if style == .bodyweight { return FullBodyRules.timedLifts.contains(row.lift) ? "\(row.reps) sec" : "\(reps) reps" }
        if ExerciseLibrary.named(row.lift)?.equipment == .band { return "Band \(BandLevel.clamp(row.weight)) × \(reps)" }
        guard row.weight > 0 else { return "\(reps) reps" }
        let load = Units.number(row.weight)
        switch style {
        case .weighted: return "+\(load) × \(reps)"
        case .assisted: return "\(load) assist × \(reps)"
        default: return "\(load) × \(reps)"
        }
    }

    static func savedReps(_ row: LoggedSet) -> String {
        if let right = row.repsRight { return "\(row.reps)/\(right)" }
        return row.unilateral == true ? "\(row.reps)/–" : String(row.reps)
    }

    /// A row's second line, "Dec 4 · 3 × 8 · each hand".
    static func line(_ lift: TrackedLift, day: String) -> String {
        "\(day) · \(lift.scheme)" + (lift.pair ? " · each hand" : "")
    }

    /// Describe the actual entry, without comparing assistance or stations.
    /// `hands` false leaves "each hand" to the line that has room for it.
    static func savedLine(_ row: LoggedSet, style: SetStyle, hands: Bool = true) -> String {
        let reps = savedReps(row)
        let load = row.enteredLoad.map { "\($0.token) \($0.unit.symbol)" } ?? Units.text(row.weight)
        switch style {
        case .bodyweight: return FullBodyRules.timedLifts.contains(row.lift) ? "\(reps) sec" : "\(reps) reps"
        case .assisted: return "\(load) assist × \(reps)"
        case .pair: return hands ? "\(load) each hand × \(reps)" : "\(load) × \(reps)"
        case .weighted: return row.weight == 0 && row.enteredLoad == nil ? "\(reps) reps" : "+\(load) × \(reps)"
        case .load: return "\(load) × \(reps)"
        }
    }

    /// "Today", "Yesterday", then "Mar 30" as the other pages have it, and
    /// "Mar 30, 2025" in another year: the day a lift was last trained.
    static func dayWord(_ date: Date, now: Date, calendar cal: Calendar) -> String {
        if cal.isDate(date, inSameDayAs: now) { return "Today" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "Yesterday" }
        return cal.isDate(date, equalTo: now, toGranularity: .year)
            ? date.formatted(.dateTime.month(.abbreviated).day())
            : date.formatted(.dateTime.month(.abbreviated).day().year())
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
/// Every lift you've logged, last trained first: the lift's icon, when and
/// how, that workout's best set at the right (gold when it was a record). Search by lift or muscle. Opens the lift page.
struct AllLiftsPage: View {
    @State private var query = ""
    @State private var m = BruutMetrics.phone
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let now = HomeDemo.now
        let cal = TrainingLog.calendar
        let sets = PlateWall.currentSets(now: now)
        let all = AllLifts.tracked(sets, now: now) { name in
            LiftKit.lift(named: name).map { "\($0.primary) \($0.secondary)" } ?? ""
        }
        let shown = all.filter { AllLifts.matches($0, query) }
        PrgPage(title: "All lifts", identifier: "allLiftsPage") {
            PrgPageTitle(title: "All lifts", facts: countLabel(all.count, "lift") + " logged", m: m)
            if all.isEmpty {
                PrgCard(m: m) {
                    PrgCaption("Log a workout to see your lifts and latest sets here.")
                }
                .padding(.horizontal, m.gutter)
                .padding(.top, m.small ? 10 : 14)
            } else {
                search(count: all.count)
                    .padding(.horizontal, m.gutter)
                    .padding(.top, m.small ? 10 : 14)
                if shown.isEmpty {
                    PrgNote(text: "No lifts match your search.")
                        .padding(.horizontal, m.gutter)
                        .padding(.top, 14)
                } else {
                    everyTile(shown, now: now, cal: cal)
                        .padding(.horizontal, m.gutter)
                        .padding(.top, m.small ? 14 : 18)
                }
            }
        }
        .prgMetrics($m)
        .scrollDismissesKeyboard(.interactively)
    }

    private func search(count: Int) -> some View {
        BruutSearchField(prompt: "Search \(count) lifts or a muscle", text: $query, identifier: "allLiftsSearch")
    }

    /// The best set of each lift's last workout, the one Home calls "last". The
    /// rows are on the page itself, as the library's and the records' are.
    private func everyTile(_ lifts: [TrackedLift], now: Date, cal: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BruutSectionHeader(title: "Last trained first", note: "Best set")
            VStack(spacing: 0) {
                ForEach(Array(lifts.enumerated()), id: \.element.id) { i, l in
                    NavigationLink(value: Route.lift(l.name)) {
                        // The set is always whole: beside it the name, always
                        // written out, takes a second line. At the accessibility
                        // sizes the set goes under the name.
                        let set = l.top
                        let large = type.isAccessibilitySize
                        HStack(spacing: m.prgTextGap) {
                            BruutLiftIcon(key: BruutIcons.key(lift: l.name), size: 20, color: BruutColor.grey1, centred: true)
                                .frame(width: m.prgIcon)
                                .overlay(alignment: .topTrailing) {
                                    if l.record {
                                        BruutMedal(size: 11, ring: BruutColor.page)
                                            .offset(x: 4, y: -4)
                                            .accessibilityHidden(true)
                                    }
                                }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(HomeLiftName.shown(l.name))
                                    .font(BruutFont.text(15, .semibold, type))
                                    .foregroundStyle(BruutColor.text)
                                    .lineLimit(large ? 3 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                                if large { bestSet(set, record: l.record) }
                                Text(AllLifts.line(l, day: AllLifts.dayWord(l.last, now: now, calendar: cal)))
                                    .font(BruutFont.text(13, .medium, type))
                                    .foregroundStyle(BruutColor.grey2)
                                    .monospacedDigit()
                                    .lineLimit(large ? 2 : 1)
                            }
                            .padding(.vertical, m.small ? 7 : 9)
                            .layoutPriority(1)
                            Spacer(minLength: 6)
                            if !large {
                                bestSet(set, record: l.record)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .layoutPriority(2)
                            }
                            BruutEndChevron()
                        }
                        .frame(minHeight: m.prgRow2)
                        .overlay(alignment: .bottom) {
                            if i < lifts.count - 1 {
                                BruutColor.hair.frame(height: 1)
                                    .padding(.leading, m.prgIcon + m.prgTextGap)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(PrgRowButtonStyle())
                }
            }
            .padding(.top, 4)
        }
    }

    private func bestSet(_ words: String, record: Bool) -> some View {
        Text(words)
            .font(BruutFont.text(15, .medium, type))
            .foregroundStyle(record ? BruutColor.gold : BruutColor.grey1)
            .monospacedDigit()
    }
}
