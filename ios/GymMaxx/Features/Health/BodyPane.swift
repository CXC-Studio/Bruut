import Charts
import SwiftUI

/// Health › Body: your weight and measurements, logged here or by any app
/// that saves to Apple Health.
///
/// - The hero is your trend weight (BodyTrend: a 10% a day moving average,
///   explained behind the ?), the latest weigh-in, the goal and the trend's
///   change over 7, 30 and 90 days. A change toward your goal is green;
///   anything else is plain white. Nothing is ever red.
/// - One coral action: Log weight. Measurements log from their own card.
/// - The chart plots each day's weigh-in as a dot and the trend as a line,
///   over 1M, 3M, 6M, 1Y or All, with your goal dashed. Scrub it.
/// - The five newest weigh-ins below; tap one to edit, touch and hold to
///   delete, Show all for the full list with swipe actions.
struct BodyPane: View {
    @State private var store = BodyStore.shared
    @State private var recovery = Recovery.shared
    @State private var sheet: BodySheet?
    @Environment(\.openURL) private var openURL

    /// Everything the pane opens.
    enum BodySheet: Identifiable {
        case log
        case edit(UUID)
        case goal
        case trendInfo
        case allWeights
        case health(BodyReading)
        case measure
        case part(BodyPart)

        var id: String {
            switch self {
            case .log: "log"
            case .edit(let id): "edit-\(id)"
            case .goal: "goal"
            case .trendInfo: "trend"
            case .allWeights: "all"
            case .health(let r): "health-\(r.id)"
            case .measure: "measure"
            case .part(let p): "part-\(p.rawValue)"
            }
        }
    }

    private var units: BodyUnits { store.units }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            if store.hasWeights {
                hero
                BodyWeightChart(store: store)
                recent
            } else if store.loaded {
                emptyHero
            } else {
                HStack(spacing: Space.g3) {
                    ProgressView().tint(Sprint.muted)
                    Text("Reading Apple Health").tSub()
                }
                .card()
            }
            BodyMeasurementsCard(store: store,
                                 log: { sheet = .measure },
                                 open: { sheet = .part($0) })
            healthCard
            Label("Weigh-ins from Apple Health and Bruut · stays on this phone", systemImage: "lock.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Sprint.faint)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
        .task { await store.refreshIfNeeded() }
        .sheet(item: $sheet) { s in
            switch s {
            case .log: WeightEntrySheet(store: store, mode: .new)
            case .edit(let id): WeightEntrySheet(store: store, mode: .edit(id))
            case .goal: WeightEntrySheet(store: store, mode: .goal)
            case .trendInfo: TrendInfoSheet()
            case .allWeights: AllWeighInsSheet(store: store)
            case .health(let r): HealthReadingSheet(reading: r, units: units, isWeight: true)
            case .measure: MeasurementsEntrySheet(store: store)
            case .part(let p): BodyPartSheet(store: store, part: p)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bodyPane")
    }

    // MARK: Hero

    private var hero: some View {
        let trend = store.trend ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            BodyCardHeader(title: "Weight") {
                Button { sheet = .trendInfo } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.09), in: .circle)
                        .hitArea44()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("What trend weight means")
                .accessibilityIdentifier("trendInfo")
            }
            HStack(alignment: .bottom, spacing: Space.g3) {
                VStack(alignment: .leading, spacing: Space.g1) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(BodyFormat.one(units.mass(trend)))
                            .bigNumber(68, .heavy)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(units.massSymbol).tTitle().foregroundStyle(Sprint.muted)
                    }
                    Text(rateLine).tSub()
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Trend weight \(BodyFormat.one(units.mass(trend))) \(units.massSpoken)")
                .accessibilityValue(rateLine)
                Spacer(minLength: Space.g2)
                VStack(alignment: .leading, spacing: 9) {
                    if let latest = store.latest {
                        IconStat(symbol: "scalemass", value: BodyFormat.one(units.mass(latest.value)),
                                 label: BodyDates.relative(latest.date, calendar: store.calendar))
                    }
                    Button { sheet = .goal } label: {
                        if let goal = store.goal {
                            IconStat(symbol: "flag.checkered", value: BodyFormat.one(units.mass(goal)), label: "goal", tint: Sprint.green)
                        } else {
                            IconStat(symbol: "flag.checkered", value: "Set", label: "goal")
                        }
                    }
                    .pressFeel()
                    .accessibilityHint("Sets your goal weight")
                    .accessibilityIdentifier("bodyGoal")
                    IconStat(symbol: "calendar", value: "\(weighInsIn30)", label: "in 30 days")
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g3)

            changeStrip
            if let goal = store.goal, let start = store.goalStart {
                goalBar(goal: goal, start: start, trend: trend)
            }
            Button("Log weight") { sheet = .log }
                .buttonStyle(.sprint(.primary, .large))
                .padding(Space.g4)
                .accessibilityIdentifier("logWeight")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { BodyHeroSurface() }
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .sprintStroke(radius: Radius.card)
    }

    /// "Down 0.4 lb a week, from 41 weigh-ins" or how long until there's a rate.
    private var rateLine: String {
        guard let rate = store.weeklyRate else {
            return "Trend weight. A weekly rate shows after two weeks of weigh-ins."
        }
        let shown = units.mass(rate)
        if abs(shown) < 0.05 { return "Trend weight · steady over 4 weeks" }
        return "Trend weight · \(shown < 0 ? "down" : "up") \(BodyFormat.one(abs(shown))) \(units.massSymbol) a week"
    }

    private var weighInsIn30: Int {
        let from = store.calendar.date(byAdding: .day, value: -30, to: .now) ?? .now
        return store.readings.filter { $0.date >= from }.count
    }

    /// The trend's change over 7, 30 and 90 days.
    private var changeStrip: some View {
        HStack(spacing: 0) {
            ForEach([7, 30, 90], id: \.self) { days in
                let change = store.change(over: days)
                let tone: BodyChangeTone = change.map { store.tone($0) } ?? .neutral
                VStack(alignment: .leading, spacing: 3) {
                    Caps(text: "\(days) days")
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(change.map { BodyFormat.signed(units.mass($0)) } ?? "–")
                            .font(.numeral(26))
                            .foregroundStyle(tone == .toward ? Sprint.green : change == nil ? Sprint.faint : Color.white)
                        if change != nil { UnitText(units.massSymbol) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Space.g3)
                .padding(.leading, Space.g4)
                .overlay(alignment: .leading) {
                    if days != 7 { Rectangle().fill(Sprint.line).frame(width: 1).padding(.vertical, Space.g3) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Trend over \(days) days")
                .accessibilityValue(change.map { BodyFormat.spoken(units.mass($0), unit: units.massSpoken) + (tone == .toward ? ", toward your goal" : "") }
                                    ?? "not enough history yet")
            }
        }
        .background(Color.white.opacity(0.03))
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
        .accessibilityIdentifier("bodyChanges")
    }

    private func goalBar(goal: Double, start: Double, trend: Double) -> some View {
        let progress = BodyGoalMath.progress(start: start, current: trend, goal: goal)
        let reached = BodyGoalMath.reached(current: trend, goal: goal, start: start)
        let left = BodyGoalMath.remaining(current: trend, goal: goal, start: start)
        return Button { sheet = .goal } label: {
            VStack(alignment: .leading, spacing: Space.g2) {
                HStack(alignment: .firstTextBaseline) {
                    if reached {
                        Label("Goal reached", systemImage: "checkmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Sprint.green)
                    } else {
                        Text("\(BodyFormat.one(units.mass(left))) \(units.massSymbol) to go")
                            .font(.footnote.weight(.semibold))
                    }
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))% from \(BodyFormat.one(units.mass(start)))")
                        .font(.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Sprint.muted)
                }
                ProgressBar(value: progress, tint: Sprint.green, height: 5)
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g3)
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reached ? "Goal reached" : "\(BodyFormat.one(units.mass(left))) \(units.massSpoken) to your goal")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent of the way")
        .accessibilityHint("Changes your goal weight")
    }

    // MARK: Empty

    private var emptyHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            BodyCardHeader(title: "Weight") { EmptyView() }
            VStack(alignment: .leading, spacing: Space.g3) {
                EmptyTrendArt()
                    .frame(height: 64)
                    .padding(.bottom, Space.g1)
                Text("No weigh-ins yet").font(.display(TypeScale.m, .heavy)).textCase(.uppercase)
                Text("Log your weight here, or weigh in on a scale that saves to Apple Health. Your trend starts with the first one.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Button("Log weight") { sheet = .log }
                    .buttonStyle(.sprint(.primary, .large))
                    .padding(.top, Space.g1)
                    .accessibilityIdentifier("logWeight")
                if recovery.needsAccess {
                    Button("Connect Apple Health") {
                        Task {
                            await recovery.connect()
                            await store.refresh()
                        }
                    }
                    .buttonStyle(.sprint(.secondary, .medium))
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(Space.g4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { BodyHeroSurface() }
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .sprintStroke(radius: Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weightEmpty")
    }

    // MARK: Recent

    private var recent: some View {
        let rows = Array(store.readings.suffix(5).reversed())
        return VStack(alignment: .leading, spacing: 0) {
            BodyCardHeader(title: "Weigh-ins") {
                Text("\(store.readings.count)")
                    .font(.display(16, .heavy))
                    .foregroundStyle(Sprint.muted)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                WeighInRow(reading: r, previous: store.previous(before: r), units: units,
                           calendar: store.calendar, divider: i < rows.count - 1) { open(r) }
                    .contextMenu {
                        if let id = r.entryID {
                            Button("Edit", systemImage: "pencil") { sheet = .edit(id) }
                            Button("Delete", systemImage: "trash", role: .destructive) { store.deleteWeight(id) }
                        } else {
                            Button("Open the Health app", systemImage: "heart") { openHealth() }
                        }
                    }
            }
            if store.readings.count > rows.count {
                Button { sheet = .allWeights } label: {
                    HStack {
                        Text("Show all \(store.readings.count)").font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                    }
                    .padding(.horizontal, Space.g4)
                    .frame(minHeight: 48)
                    .contentShape(.rect)
                }
                .pressFeel()
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.10)).frame(height: 0.5) }
                .accessibilityIdentifier("showAllWeighIns")
            }
        }
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .sprintStroke(radius: Radius.card)
    }

    private func open(_ r: BodyReading) {
        if let id = r.entryID { sheet = .edit(id) } else { sheet = .health(r) }
    }

    private func openHealth() {
        if let url = URL(string: "x-apple-health://") { openURL(url) }
    }

    // MARK: Apple Health

    @ViewBuilder private var healthCard: some View {
        if store.healthStatus != .unavailable {
            BodyHealthToggle(store: store)
                .padding(.horizontal, Space.g4)
                .background(Sprint.s1, in: .rect(cornerRadius: Radius.card, style: .continuous))
                .sprintStroke(radius: Radius.card)
        }
    }
}

// MARK: - Pieces

/// A card's tag header: condensed caps on the left, anything on the
/// right, a hairline under it.
struct BodyCardHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text(title)
                .font(.display(17, .heavy))
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
            trailing
        }
        .padding(.horizontal, Space.g4)
        .frame(minHeight: 46)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.10)).frame(height: 0.5) }
    }
}

/// The hero's surface: the flat card with the floor grain. No glow.
struct BodyHeroSurface: View {
    var body: some View {
        ZStack {
            Sprint.s1
            GrainLayer()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small icon, a number and a word: "185.2 today, 7:40 am".
struct IconStat: View {
    let symbol: String
    let value: String
    let label: String
    var tint: Color = Sprint.muted

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(value).font(.numeral(21)).foregroundStyle(tint == Sprint.muted ? Color.white : tint)
            Text(label)
                .font(.caption2.weight(.bold))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One weigh-in: when, where from, the weight and the change since the one before.
struct WeighInRow: View {
    let reading: BodyReading
    let previous: BodyReading?
    let units: BodyUnits
    let calendar: Calendar
    var divider = true
    let action: () -> Void

    var body: some View {
        let change = previous.map { reading.value - $0.value }
        Button(action: action) {
            HStack(spacing: Space.g3) {
                Image(systemName: reading.isLogged ? "hand.point.up.left.fill" : "heart.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.07), in: .rect(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BodyDates.short(reading.date, calendar: calendar))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(reading.isLogged ? "Logged in Bruut" : reading.sourceName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(BodyFormat.one(units.mass(reading.value))).font(.numeral(22))
                        UnitText(units.massSymbol)
                    }
                    if let change {
                        Text(BodyFormat.signed(units.mass(change)))
                            .font(.caption2.weight(.bold)).monospacedDigit()
                            .foregroundStyle(Sprint.muted)
                    }
                }
            }
            .padding(.horizontal, Space.g4)
            .frame(minHeight: 50)
            .overlay(alignment: .bottom) {
                if divider { Rectangle().fill(Color.white.opacity(0.10)).frame(height: 0.5).padding(.leading, 56) }
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BodyFormat.one(units.mass(reading.value))) \(units.massSpoken), \(BodyDates.spoken(reading.date))")
        .accessibilityValue([reading.isLogged ? "logged in Bruut" : "from \(reading.sourceName)",
                             change.map { BodyFormat.spoken(units.mass($0), unit: units.massSpoken) + " on the one before" }]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(reading.isLogged ? "Edits this weigh-in. Touch and hold for more." : "Shows where it came from")
        .accessibilityAddTraits(.isButton)
    }
}

/// The empty hero's picture: a dashed line where the trend will be.
private struct EmptyTrendArt: View {
    var body: some View {
        let ink: Color = Sprint.s3
        Canvas { ctx, size in
            var p = Path()
            let w = size.width, h = size.height
            p.move(to: CGPoint(x: 0, y: h * 0.35))
            p.addCurve(to: CGPoint(x: w, y: h * 0.7),
                       control1: CGPoint(x: w * 0.35, y: h * 0.2),
                       control2: CGPoint(x: w * 0.6, y: h * 0.85))
            ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7]))
        }
        .accessibilityHidden(true)
    }
}

/// Dates the Body pane writes, short and spoken.
enum BodyDates {
    /// "Today, 7:40 AM", "Yesterday, 7:40 AM", "Tue, Nov 24", "Nov 24, 2025".
    static func short(_ d: Date, calendar: Calendar = .current) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(d) { return "Today, " + time }
        if calendar.isDateInYesterday(d) { return "Yesterday, " + time }
        if calendar.isDate(d, equalTo: .now, toGranularity: .year) {
            return d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return d.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "Today", "Yesterday", "Mon" within the week, else "Nov 24".
    static func relative(_ d: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(d) { return "Today" }
        if calendar.isDateInYesterday(d) { return "Yesterday" }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: calendar.startOfDay(for: .now)).day,
           (days > 0) && (days < 7) {
            return d.formatted(.dateTime.weekday(.abbreviated))
        }
        return day(d, calendar: calendar)
    }

    /// "Nov 24" or "Nov 24, 2025".
    static func day(_ d: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(d, equalTo: .now, toGranularity: .year)
            ? d.formatted(.dateTime.month(.abbreviated).day())
            : d.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func spoken(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.wide).month(.wide).day().hour().minute())
    }
}

// MARK: - Chart

/// Weigh-ins as dots, the trend as a line, the goal dashed, over a range
/// you pick. Drag to read any day; one soft tick per day reached, never
/// per frame. Letting go keeps the day; Latest goes back.
struct BodyWeightChart: View {
    let store: BodyStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var range: BodyRange = .quarter
    @State private var picked: Date?
    @State private var selected: Int?
    @State private var drawn = Motion.uiTesting

    private static let height: CGFloat = 168

    private var units: BodyUnits { store.units }

    private var points: [TrendDay] {
        range.points(store.trendDays, now: .now, calendar: store.calendar)
    }

    var body: some View {
        let pts = points
        let held = selected.flatMap { pts.indices.contains($0) ? pts[$0] : nil }
        VStack(alignment: .leading, spacing: Space.g3) {
            readout(pts, held: held)
            if pts.isEmpty {
                Text("No weigh-ins in this range.")
                    .tSub()
                    .frame(maxWidth: .infinity, minHeight: Self.height)
            } else {
                chart(pts, held: held)
                    .frame(height: Self.height)
            }
            HStack(spacing: Space.tile) {
                ForEach(BodyRange.allCases) { r in
                    Chip(title: r.short, selected: range == r) {
                        range = r
                        selected = nil
                        Feel.selection()
                    }
                    .accessibilityLabel(r.spoken)
                    .accessibilityIdentifier("bodyRange-\(r.rawValue)")
                }
                Spacer(minLength: 0)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bodyweightChart")
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-chartScrub"), pts.count > 4 { selected = pts.count - 4 }
        }
        .task {
            guard !drawn else { return }
            if reduceMotion { drawn = true } else { withAnimation(.easeOut(duration: 0.8)) { drawn = true } }
        }
    }

    /// The held day, or the range's summary. Rewrites in place; no callout.
    private func readout(_ pts: [TrendDay], held: TrendDay?) -> some View {
        let first = pts.first, last = pts.last
        return VStack(alignment: .leading, spacing: 2) {
            if let held {
                Caps(text: held.count > 1 ? "\(BodyDates.day(held.day)) · \(held.count) weigh-ins" : BodyDates.day(held.day))
                HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                    pair(BodyFormat.one(units.mass(held.mean)), "weighed")
                    pair(BodyFormat.one(units.mass(held.trend)), "trend")
                    Spacer(minLength: 0)
                    Button("Latest") {
                        selected = nil
                        Feel.selection()
                    }
                    .buttonStyle(.sprint(.secondary, .small))
                    .accessibilityHint("Back to your newest weigh-in")
                    .accessibilityIdentifier("bodyLatest")
                }
            } else {
                Caps(text: range.spoken)
                HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                    if let first, let last, pts.count > 1 {
                        pair(BodyFormat.signed(units.mass(last.trend - first.trend)), "\(units.massSymbol) trend")
                    } else if let last {
                        pair(BodyFormat.one(units.mass(last.trend)), "trend")
                    }
                    pair("\(pts.reduce(0) { $0 + $1.count })", "weigh-ins")
                    Spacer(minLength: 0)
                    if let goal = store.goal, !goalFits(goal, pts) {
                        Text("Goal \(BodyFormat.one(units.mass(goal))) off chart")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Sprint.muted)
                    }
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: selected)
        .accessibilityElement(children: .contain)
    }

    private func pair(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.numeral(26)).contentTransition(.numericText())
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
        }
    }

    // MARK: Plot

    /// The goal joins the scale only when it's near the data; a goal far
    /// off would squash the line flat.
    private func goalFits(_ goal: Double, _ pts: [TrendDay]) -> Bool {
        let vs = pts.flatMap { [$0.mean, $0.trend] }
        guard let lo = vs.min(), let hi = vs.max() else { return false }
        let reach = max(hi - lo, 1.5)
        return goal >= lo - reach && goal <= hi + reach
    }

    private func yDomain(_ pts: [TrendDay]) -> ClosedRange<Double> {
        var vs = pts.flatMap { [units.mass($0.mean), units.mass($0.trend)] }
        if let goal = store.goal, goalFits(goal, pts) { vs.append(units.mass(goal)) }
        guard let lo = vs.min(), let hi = vs.max() else { return 0...1 }
        let pad = max(hi - lo, 2) * 0.14
        return (lo - pad)...(hi + pad)
    }

    private func xDomain(_ pts: [TrendDay]) -> ClosedRange<Date> {
        let end = (pts.last?.day ?? .now).addingTimeInterval(86_400)
        let start = range.start(endingAt: pts.last?.day ?? .now, calendar: store.calendar) ?? (pts.first?.day ?? end.addingTimeInterval(-30 * 86_400))
        return min(start, end.addingTimeInterval(-7 * 86_400))...end
    }

    private func chart(_ pts: [TrendDay], held: TrendDay?) -> some View {
        // Read here: chart closures may run off the main actor.
        let dot: Color = Color.white.opacity(0.36)
        let line: Color = Color.white
        let goalInk: Color = Sprint.green
        let grid: Color = Color.white.opacity(0.14)
        let axisInk: Color = Sprint.faint
        let ring: Color = Sprint.s1
        let u = units
        let goal = store.goal.flatMap { goalFits($0, pts) ? u.mass($0) : nil }
        let domain = yDomain(pts)
        let dayFormat = xFormat(pts)
        return Chart {
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(goalInk.opacity(0.75))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Goal \(BodyFormat.one(goal))").font(.caption2.weight(.bold)).foregroundStyle(goalInk)
                    }
            }
            if let held {
                RuleMark(x: .value("Day", held.day))
                    .foregroundStyle(Color.white.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(pts) { p in
                PointMark(x: .value("Day", p.day), y: .value("Weighed", u.mass(p.mean)))
                    .foregroundStyle(dot)
                    .symbolSize(pts.count > 120 ? 10 : 20)
            }
            ForEach(pts) { p in
                LineMark(x: .value("Day", p.day), y: .value("Trend", u.mass(p.trend)), series: .value("Series", "Trend"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(line)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let held {
                PointMark(x: .value("Day", held.day), y: .value("Weighed", u.mass(held.mean)))
                    .symbolSize(150)
                    .foregroundStyle(ring)
                PointMark(x: .value("Day", held.day), y: .value("Weighed", u.mass(held.mean)))
                    .symbolSize(64)
                    .foregroundStyle(line)
            }
        }
        .chartXScale(domain: xDomain(pts))
        .chartYScale(domain: domain)
        .chartXSelection(value: $picked)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    .foregroundStyle(grid)
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text("\(Int(d.rounded()))") }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(axisInk)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: dayFormat, centered: false)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(axisInk)
            }
        }
        .chartPlotStyle { plot in
            plot.mask(alignment: .leading) {
                Rectangle()
                    .padding(.horizontal, -8)
                    .scaleEffect(x: drawn || reduceMotion ? 1 : 0, anchor: .leading)
            }
        }
        .onChange(of: picked) { _, date in scrub(to: date, pts) }
        // One adjustable element: swipe up or down to move a day.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight chart, \(range.spoken.lowercased())")
        .accessibilityValue(spoken(held ?? pts.last))
        .accessibilityHint("Swipe up or down to move between days.")
        .accessibilityAdjustableAction { direction in
            let i = selected ?? (pts.count - 1)
            let j = min(max(0, i + (direction == .increment ? 1 : -1)), pts.count - 1)
            if j != i { selected = j }
        }
        .accessibilityIdentifier("bodyScrub")
    }

    private func xFormat(_ pts: [TrendDay]) -> Date.FormatStyle {
        guard let a = pts.first?.day, let b = pts.last?.day, b.timeIntervalSince(a) > 300 * 86_400 else {
            return Date.FormatStyle().month(.abbreviated).day()
        }
        return Date.FormatStyle().month(.abbreviated).year(.twoDigits)
    }

    /// Snaps to the nearest day; a tick only when that changes. Nil means
    /// the finger lifted: the day stays held.
    private func scrub(to date: Date?, _ pts: [TrendDay]) {
        guard let date, !pts.isEmpty else { return }
        let i = pts.indices.min { abs(pts[$0].day.timeIntervalSince(date)) < abs(pts[$1].day.timeIntervalSince(date)) }
        if let i, i != selected {
            selected = i
            Feel.selection()
        }
    }

    private func spoken(_ p: TrendDay?) -> String {
        guard let p else { return "" }
        return "\(p.day.formatted(.dateTime.weekday(.wide).month(.wide).day())), weighed \(BodyFormat.one(units.mass(p.mean))) \(units.massSpoken), trend \(BodyFormat.one(units.mass(p.trend)))"
    }
}

// MARK: - Apple Health toggle

/// "Save to Apple Health" for Body, the water toggle's twin.
struct BodyHealthToggle: View {
    let store: BodyStore
    @State private var enabling = false

    private var binding: Binding<Bool> {
        Binding {
            store.healthStatus == .on || store.healthStatus == .denied
        } set: { on in
            if on {
                enabling = true
                Task {
                    await store.enableHealthSync()
                    enabling = false
                }
            } else {
                store.disableHealthSync()
            }
        }
    }

    private var sub: String {
        switch store.healthStatus {
        case .off: "Weigh-ins, body fat and waist you log here are also saved to Apple Health."
        case .on: "What you log, change or delete here is kept in step in Apple Health. Other sites stay in Bruut."
        case .denied: "Allow in Settings > Health > Bruut"
        case .unavailable: "Apple Health isn't available on this device. Body stays in Bruut."
        }
    }

    var body: some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: Space.g1) {
                Text("Save to Apple Health").tTitle()
                HStack(alignment: .firstTextBaseline, spacing: Space.g1) {
                    if store.healthStatus == .denied {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Sprint.warning)
                            .accessibilityHidden(true)
                    }
                    Text(sub).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Sprint.green)
        .disabled(store.healthStatus == .unavailable || enabling)
        .padding(.vertical, Space.g3)
        .onAppear { store.refreshHealthStatus() }
        .accessibilityIdentifier("bodyHealth")
    }
}

// MARK: - Trend explainer

/// What trend weight is, in plain words.
struct TrendInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .top) {
                    Text("Trend weight").tL()
                    Spacer()
                    CloseButton { dismiss() }
                }
                Text("The scale moves a pound or two a day with water, salt, food and the bathroom. Fat and muscle don't move that fast. Your trend weight is what's left when you average the noise out.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Space.g3) {
                    infoRow("1", "Each day, the trend moves a tenth of the way toward that day's weigh-in. Weigh twice in a day and Bruut uses the average.")
                    infoRow("2", "Miss days and the next weigh-in counts for the days you missed, so a gap doesn't freeze the trend.")
                    infoRow("3", "One heavy morning moves the trend a tenth as much. A real change shows within about two weeks.")
                    infoRow("4", "The changes (7, 30, 90 days) and the weekly rate are the trend's, not the scale's.")
                }
                .card()
                Text("It's the same idea as The Hacker's Diet, Happy Scale and MacroFactor: an exponentially weighted moving average. The dots on the chart are your weigh-ins; the line is the trend.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                Text("Weigh in the same way each time: morning, after the bathroom, before food. Daily is best; three times a week is enough.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.g4)
            .padding(.top, Space.g2)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .bruutBackground()
    }

    private func infoRow(_ n: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
            Text(n).font(.numeral(20)).foregroundStyle(Sprint.muted).frame(width: 18)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A weigh-in or measurement from another app: where it came from, and
/// where to change it.
struct HealthReadingSheet: View {
    let reading: BodyReading
    let units: BodyUnits
    var isWeight = true
    var site: BodySite? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "From \(reading.sourceName)")
                    Text(BodyDates.short(reading.date)).tM()
                }
                Spacer()
                CloseButton { dismiss() }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(valueText).bigNumber(64)
                Text(unitText).tTitle().foregroundStyle(Sprint.muted)
            }
            Text("\(reading.sourceName) saved this to Apple Health, so it's \(reading.sourceName)'s to change. Edit or delete it in the Health app, and Bruut follows the next time it reads Health.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
            Button("Open the Health app") {
                if let url = URL(string: "x-apple-health://") { openURL(url) }
            }
            .buttonStyle(.sprint(.secondary, .medium))
            Spacer(minLength: 0)
        }
        .padding(Space.g4)
        .padding(.top, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .bruutBackground()
    }

    private var valueText: String {
        if isWeight { return BodyFormat.one(units.mass(reading.value)) }
        guard let site else { return BodyFormat.one(reading.value) }
        return BodyFormat.one(units.shown(reading.value, site: site))
    }

    private var unitText: String {
        if isWeight { return units.massSymbol }
        return site.map { units.symbol(for: $0) } ?? ""
    }
}
