import Charts
import SwiftUI

/// Health, A, the Verdict tab (design/bruut-ahead/DESIGN.md, "Health: A,
/// the Verdict tab"): flat black, the verdict as the hero ("Ready." in its
/// colour with the score small at the right), what it does to today's
/// workout in one sentence, the gauge, last night's three numbers, Home's
/// Steps and Water tiles, then one tile of rows: Body, Supplements, Labs
/// and Sleep, each opening its page. With no readiness the plan is the
/// hero, one grey line says why, and one pill connects Apple Health.
struct HealthView: View {
    @Binding var path: NavigationPath
    @State private var deload = ProcessInfo.processInfo.arguments.contains("-deloadSuggested") || UserDefaults.standard.bool(forKey: "deloadSuggested")
    @State private var recovery = Recovery.shared
    @State private var logging = false
    @State private var toast: String?
    @State private var toastToken = 0
    @Environment(WorkoutSession.self) private var session
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true

    var body: some View {
        let now = HomeDemo.now
        let train = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone,
                                         restRecommended: DayKind.isRest)
        let name = Self.workoutName(train, session: session, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader(title: "Health", date: now)
                if deload {
                    HealthDeloadCard {
                        Feel.entered()
                        UserDefaults.standard.set(3, forKey: "waveWeek")
                        UserDefaults.standard.set(false, forKey: "deloadSuggested")
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { deload = false }
                    } snooze: {
                        UserDefaults.standard.set(false, forKey: "deloadSuggested")
                        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { deload = false }
                    }
                    .transition(.blurReplace)
                    .padding(.top, Space.g2)
                }
                if let call = HealthCall.today {
                    verdict(call, day: train.today, name: name)
                        .padding(.top, 8)
                } else {
                    quiet(day: train.today, name: name)
                        .padding(.top, 10)
                }
                // Home's two tiles, the same pair in the same styles.
                HomeTilePair(stepsID: "stepsCard",
                             openSteps: { path.append(Route.steps) },
                             openWater: { path.append(Route.water) },
                             added: { note($0) })
                    .padding(.top, 28)
                HealthRowsTile(logWeight: { logging = true })
                    .padding(.top, 12)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh(on: .black) {
            await Recovery.shared.refresh()
            await BodyStore.shared.refresh()
            await StepsStore.shared.refresh()
            await MainActor.run { SupplementStore.shared.reload() }
        }
        .task {
            await BodyStore.shared.refresh()
            if !StepsStore.shared.loaded { await StepsStore.shared.connect() }
        }
        .bruutBackground()
        .statusFade()
        .overlay(alignment: .bottom) {
            if let toast {
                UndoToast(message: toast) {
                    _ = WaterMoments.shared.perform { WaterStore.shared.undo() }
                    withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { self.toast = nil }
                }
                .padding(.bottom, 96)
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $logging) { WeightEntrySheet(store: BodyStore.shared, mode: .new) }
        .task(id: toastToken) {
            guard toastToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }

    private func note(_ message: String) {
        withAnimation(Motion.uiTesting ? nil : .easeOut(duration: 0.2)) { toast = message }
        toastToken += 1
    }

    /// The workout the sentence names: today's as Start opens it, or once
    /// today is trained, the one you trained (from the log).
    static func workoutName(_ train: TrainBoardState, session: WorkoutSession, now: Date) -> String {
        if train.today == .done,
           let done = HomeTrained.today(logs: TrainingLog.logs, sets: LiftHistory.all, now: now, calendar: TrainingLog.calendar),
           !done.name.isEmpty {
            return HomeName.short(done.name)
        }
        return train.todayName(session: session)
    }

    // MARK: The verdict

    /// "Ready." in its colour with READINESS and the score at the right,
    /// the sentence, the gauge and last night's three numbers. The hero
    /// opens Readiness.
    private func verdict(_ call: HealthCall, day: TrainToday, name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Route.readiness) {
                VerdictHero(call: call, sentence: HealthVerdict.sentence(band: call.verdict, day: day, name: name),
                            opens: true)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens readiness")
            .accessibilityIdentifier("healthReadiness")
            let stats = Self.stats(call.readings)
            if !stats.isEmpty {
                StatsRow(stats: stats)
                    .padding(.top, 16)
            }
        }
    }

    /// "7:24 sleep · 64 HRV · 58 resting HR".
    static func stats(_ readings: [Reading]) -> [AheadStat] {
        let words = ["Sleep": "sleep", "HRV": "HRV", "Resting heart rate": "resting HR"]
        return ReadingOrder.sorted(readings).compactMap { r in
            words[r.name].map { AheadStat(value: r.display, word: $0) }
        }
    }

    /// No readiness: the plan as the hero, why in one grey line, and the
    /// pill that connects Apple Health. Never a number, never a big card.
    private func quiet(day: TrainToday, name: String) -> some View {
        let why = recovery.loaded
            ? HealthVerdict.quietWhy(asked: !recovery.needsAccess, nights: recovery.nights.count,
                                     lastNight: recovery.lastNight != nil, needed: Recovery.baselineNeeded + 1, day: day)
            : "Reading Apple Health…"
        return HealthQuietHero(caps: HealthVerdict.quietCaps(day: day, name: name),
                               title: HealthVerdict.quietTitle(day: day, name: name), why: why) {
            HealthConnectPill(recovery: recovery, openURL: openURL)
        }
        .accessibilityIdentifier("readinessEmpty")
    }
}

/// The verdict as the tab and Readiness draw it: "Ready." in Unbounded 56
/// in its colour, READINESS (› on the tab) over "▲ 6 78" at the right,
/// the sentence in Unbounded 22, then the gauge.
struct VerdictHero: View {
    let call: HealthCall
    let sentence: String
    var opens = false

    var body: some View {
        let days = ReadinessDays.scores(today: call.readiness)
        let change = ReadinessDays.change(days)
        let band = call.verdict
        VStack(alignment: .leading, spacing: 0) {
            HealthHero(headline: HealthHeadline(text: HealthVerdict.word(band), color: band.tint),
                       sentence: HealthSentence(sentence)) {
                HealthFigure(caps: "Readiness", chevron: opens, prefix: change.map(HealthVerdict.change),
                             value: "\(call.readiness)")
            }
            ReadinessMeter(score: call.readiness)
                .padding(.top, 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Readiness \(call.readiness), \(band.word). \(sentence)")
        .accessibilityValue(change.map(ReadinessDays.changeText) ?? "")
        .accessibilityIdentifier("readinessHero")
    }
}

// MARK: - Body, Supplements, Labs, Sleep

/// One tile, four rows 52 tall in the tab's style, each opening its page:
/// Body with the rate and the trend (and a + that logs a weigh-in),
/// Supplements with what's next and a dot each, Labs with the last panel
/// and what's out of range, Sleep with two weeks' average and last night.
struct HealthRowsTile: View {
    let logWeight: () -> Void
    @State private var body_ = BodyStore.shared
    @State private var stack = SupplementStore.shared
    @State private var labs = LabStore.shared
    @State private var recovery = Recovery.shared

    var body: some View {
        VStack(spacing: 0) {
            bodyRow.overlay(alignment: .bottom) { TileRule() }
            supplementsRow.overlay(alignment: .bottom) { TileRule() }
            labsRow.overlay(alignment: .bottom) { TileRule() }
            sleepRow
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .aheadTile()
    }

    private var bodyRow: some View {
        let units = body_.units
        let rate = body_.weeklyRate.map { units.mass($0) }
        let note: String = {
            guard let rate else { return body_.hasWeights ? "Trend weight" : "Log a weigh-in" }
            if abs(rate) < 0.05 { return "Steady" }
            return "\(rate < 0 ? "▼" : "▲") \(BodyFormat.one(abs(rate))) \(units.massSymbol) a week"
        }()
        return HStack(spacing: 0) {
            NavigationLink(value: Route.body) {
                HealthRow(icon: "scalemass.fill", title: "Body", sub: note, chevron: false) {
                    if let trend = body_.trend {
                        HealthValue(value: BodyFormat.one(units.mass(trend)), unit: units.massSymbol, step: .cell)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("healthBody")
            Button(action: logWeight) {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.08), in: .circle)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.leading, 4)
            .accessibilityLabel("Log weight")
            .accessibilityIdentifier("healthLogWeight")
        }
    }

    private var supplementsRow: some View {
        let items = stack.items
        let taken = stack.takenToday
        let next = items.first { !stack.isTaken($0) }
        let note = items.isEmpty ? "Add what you take" : next.map { "\($0.name) next" } ?? "All taken"
        return NavigationLink(value: Route.supplements) {
            HealthRow(icon: "pill.fill", title: "Supplements", sub: note) {
                if !items.isEmpty {
                    VStack(alignment: .trailing, spacing: 6) {
                        Text("\(taken) of \(items.count)").wide(.value)
                            .foregroundStyle(taken == items.count ? Sprint.green : Color.white)
                            .lineLimit(1).fixedSize()
                        SupplementDots(taken: items.prefix(8).map { stack.isTaken($0) }, size: 7)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("healthSupplements")
    }

    private var labsRow: some View {
        let summary = LabSummary.current(labs)
        return NavigationLink(value: Route.labs) {
            HealthRow(icon: "flask.fill", title: "Labs",
                      sub: summary.map { "\($0.dateText) · \($0.rows.count) markers" } ?? "Add a panel") {
                if let summary {
                    let words = LabWords.count(summary.rows.map { $0.band?.flag })
                    Text(words.text)
                        .font(HealthLook.rowWord)
                        .foregroundStyle(words.out ? Sprint.amber : Sprint.faint)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("healthLabs")
    }

    private var sleepRow: some View {
        let board = SleepBoard.current(recovery)
        return NavigationLink(value: Route.sleep) {
            if let board, let latest = board.latest {
                HealthRow(icon: "moon.fill", title: "Sleep",
                          sub: "\(board.nights.count) night\(board.nights.count == 1 ? "" : "s") · avg \(SleepWords.hm(board.average))") {
                    HealthValue(value: SleepWords.hm(latest.sleep), unit: board.last != nil ? "Last" : "Latest", step: .cell)
                }
                .accessibilityElement(children: .combine)
            } else {
                HealthRow(icon: "moon.fill", title: "Sleep", sub: "From Apple Health, with a watch") {
                    Text(recovery.needsAccess ? "Connect" : "None yet")
                        .font(HealthLook.rowQuiet)
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("healthSleep")
    }
}

/// A dot per supplement: green taken, a #55555B ring not yet.
struct SupplementDots: View {
    let taken: [Bool]
    var size: CGFloat = 7

    var body: some View {
        HStack(spacing: size * 0.57) {
            ForEach(Array(taken.enumerated()), id: \.offset) { _, on in
                if on {
                    Circle().fill(Sprint.green).frame(width: size, height: size)
                } else {
                    Circle().strokeBorder(HealthLook.dotRing, lineWidth: 1.5).frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// "2 high", "1 low", "2 high · 1 low", "All in range", from each
/// marker's flag ("High", "Low" or nil).
nonisolated enum LabWords {
    static func count(_ flags: [String?]) -> (text: String, out: Bool) {
        let high = flags.filter { $0 == "High" }.count
        let low = flags.filter { $0 == "Low" }.count
        switch (high > 0, low > 0) {
        case (true, true): return ("\(high) high · \(low) low", true)
        case (true, false): return ("\(high) high", true)
        case (false, true): return ("\(low) low", true)
        case (false, false): return ("All in range", false)
        }
    }
}

// MARK: - Labs, summed up

/// The latest lab panel as rows: the demo panel under UI tests, else the
/// newest panel you added. Out of range first.
struct LabSummary {
    struct Row: Identifiable {
        let id: String
        let name: String
        let value: String
        let unit: String
        let band: LabBand?
        let detail: String?
        /// The demo marker behind it, for its history.
        let marker: Mock.Marker?
    }

    let dateText: String
    let source: String
    let rows: [Row]
    let panelID: UUID?

    static func current(_ store: LabStore) -> LabSummary? {
        // The walk's phone with no panel yet (-labsNone) reads the empty store.
        if Motion.uiTesting, !ProcessInfo.processInfo.arguments.contains("-labsNone") {
            let rows = Mock.markers.map { m in
                Row(id: m.id, name: m.name, value: m.display, unit: m.unit,
                    band: LabBand(scale: m.scale, ok: m.ok, value: m.value), detail: nil, marker: m)
            }
            return LabSummary(dateText: "Nov 18", source: "Quest", rows: sorted(rows), panelID: nil)
        }
        guard let panel = store.panels.first else { return nil }
        let rows = panel.readings.enumerated().map { i, r in
            let band = LabBand.report(r.range, value: r.value)
            return Row(id: "\(i)-\(r.name)", name: r.name, value: r.value.formatted(), unit: r.unit, band: band,
                       detail: band == nil ? (r.range.map { "Report range \($0)" } ?? "No range on report") : nil,
                       marker: nil)
        }
        return LabSummary(dateText: panel.added.formatted(.dateTime.month(.abbreviated).day()), source: panel.source,
                          rows: sorted(rows), panelID: panel.id)
    }

    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.filter { $0.band?.flag != nil } + rows.filter { $0.band?.flag == nil }
    }

    /// "2 high: CK and creatinine." and the like, for the page's sentence.
    var outOfRange: [Row] { rows.filter { $0.band?.flag != nil } }
}

// MARK: - Lab rows

/// Where a lab value sits: the scale its bar is drawn on, the range the
/// report calls normal, and the value.
nonisolated struct LabBand: Sendable {
    let scale: ClosedRange<Double>
    let ok: ClosedRange<Double>
    let value: Double

    /// "High" or "Low" when the value is out of range, nil in range.
    var flag: String? {
        if value > ok.upperBound { return "High" }
        if value < ok.lowerBound { return "Low" }
        return nil
    }

    /// The band from a report's printed range ("70 to 99", "under 100",
    /// "over 40"), or nil when there's none Bruut can read.
    static func report(_ text: String?, value: Double) -> LabBand? {
        guard let text else { return nil }
        let numbers: [Double] = text.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        let lower = text.lowercased()
        let ok: ClosedRange<Double>
        if lower.hasPrefix("under"), let x = numbers.first, (x > 0) {
            ok = 0...x
        } else if lower.hasPrefix("over"), let x = numbers.first, (x > 0) {
            ok = x...max(x * 2, value * 1.2)
        } else if numbers.count >= 2, (numbers[0] < numbers[1]) {
            ok = numbers[0]...numbers[1]
        } else {
            return nil
        }
        let span = ok.upperBound - ok.lowerBound
        let low = max(0, min(ok.lowerBound - span * 0.5, value - span * 0.1))
        let high = max(ok.upperBound + span * 0.5, value + span * 0.1)
        guard (high > low) else { return nil }
        return LabBand(scale: low...high, ok: ok, value: value)
    }
}

/// One lab marker on a board: the name (with an amber HIGH or LOW tag when
/// it's out of range), its range bar under it (green zone, a white dot,
/// amber out of range), and the value in white with its unit.
struct LabMarkerRow: View {
    let name: String
    let value: String
    let unit: String
    var band: LabBand? = nil
    /// Shown in place of the bar when there's no range to draw.
    var detail: String? = nil
    var chevron = false
    var divider = true

    var body: some View {
        HStack(spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let flag = band?.flag {
                        StateTag(text: flag, tint: Sprint.amber, ink: Color.black)
                    }
                }
                if let band {
                    RangeBar(lower: band.scale.lowerBound, upper: band.scale.upperBound,
                             okLow: band.ok.lowerBound, okHigh: band.ok.upperBound, value: band.value)
                        .frame(maxWidth: 170)
                } else if let detail {
                    Text(detail).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Space.g2)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value)
                    .font(.numeralRow)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .fixedSize()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2.weight(.semibold))
                        .tracking(0.5)
                        .textCase(.uppercase)
                        .foregroundStyle(Sprint.muted)
                        .lineLimit(1)
                }
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(value) \(unit)")
        .accessibilityValue(spokenRange)
    }

    private var spokenRange: String {
        guard let band else { return detail ?? "" }
        if let flag = band.flag { return "\(flag), outside the range" }
        return "In range"
    }
}

/// One marker across your panels: the in-range zone as a green band, the
/// values as a white line, each point white in range and amber outside it.
struct MarkerChart: View {
    let marker: Mock.Marker

    var body: some View {
        // Chart builders can't read main-actor statics: read them here.
        let band: Color = Sprint.done.opacity(0.16)
        let amber: Color = Sprint.amber
        let faint: Color = Sprint.faint
        let ok = marker.ok
        let low = max(ok.lowerBound, marker.scale.lowerBound)
        let high = min(ok.upperBound, marker.scale.upperBound)
        let points = Array(marker.history.enumerated())
        Chart {
            ForEach(points, id: \.offset) { _, p in
                AreaMark(x: .value("Panel", p.1), yStart: .value("Range low", low), yEnd: .value("Range high", high))
                    .foregroundStyle(band)
            }
            ForEach(points, id: \.offset) { _, p in
                LineMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                    .foregroundStyle(Color.white)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                PointMark(x: .value("Panel", p.1), y: .value(marker.name, p.0))
                    .foregroundStyle(ok.contains(p.0) ? Color.white : amber)
                    .symbolSize(90)
            }
        }
        .chartYScale(domain: marker.scale)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(faint)
            }
        }
        .accessibilityLabel("\(marker.name) across \(marker.history.count) panels")
    }
}

/// One lab marker across your last panels: an info sheet.
struct MarkerSheet: View {
    let marker: Mock.Marker
    @Environment(\.dismiss) private var dismiss

    private var flag: String? {
        if marker.value > marker.ok.upperBound { return "High" }
        if marker.value < marker.ok.lowerBound { return "Low" }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.boardGap) {
                SheetHeader(title: marker.name) { dismiss() }
                Board("Last \(marker.history.count) panels") {
                    Text("Range \(marker.rangeText) \(marker.unit)").boardTag(14).foregroundStyle(Sprint.muted)
                } content: {
                    VStack(alignment: .leading, spacing: Space.g3) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                            Text(marker.display).font(.numeralBig).foregroundStyle(Color.white)
                            Text(marker.unit).tTitle().foregroundStyle(Sprint.muted)
                            Spacer(minLength: Space.g2)
                            if let flag {
                                StateTag(text: flag, tint: Sprint.amber, ink: Color.black)
                            } else {
                                StateTag(text: "In range")
                            }
                        }
                        .accessibilityElement(children: .combine)
                        MarkerChart(marker: marker)
                            .frame(height: 130)
                    }
                    .padding(14)
                }
                if let context = Mock.liftingContext(marker.id) {
                    Board("For a lifter") {
                        EmptyView()
                    } content: {
                        Text(context).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                    }
                } else {
                    Text(marker.inRange ? "Steady across your last three panels." : "Moving toward range across your last three panels. Bring it up at your next checkup.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Bruut explains. Your doctor interprets.").tCap()
            }
            .sprintScreen()
            .padding(.top, Space.g4)
            .padding(.bottom, Space.g6)
        }
        .scrollIndicators(.hidden)
        .bruutSheet([.medium, .large])
    }
}

