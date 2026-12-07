import SwiftUI

/// Sleep (DESIGN.md, "Sleep"), opened from the tab's Sleep row: last
/// night as the hero with the two weeks' average at the right, how it sits
/// against your normal, the fourteen nights against the 8 hour line, when
/// you went to bed and got up, last night's stages (only when Apple Health
/// has them), and rows for readiness, your normal and the goal. With no
/// nights it leads with the goal and says what arrives when they do.
struct SleepPage: View {
    @State private var recovery = Recovery.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Sleep", date: Day.header(HomeDemo.now))
                    .padding(.bottom, 8)
                if let board = SleepBoard.current(recovery) {
                    content(board)
                } else {
                    quiet
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("sleepPage")
    }

    // MARK: With nights

    private func content(_ board: SleepBoard) -> some View {
        let latest = board.latest
        let verdict = SleepWords.verdict(lastNight: board.last?.sleep, normal: board.normal)
        let tone: Color = switch verdict.tone {
        case .green: Sprint.green
        case .amber: Sprint.amber
        case .grey: Sprint.faint
        }
        return VStack(alignment: .leading, spacing: 0) {
            HealthHero(headline: HealthHeadline(text: latest.map { SleepWords.hm($0.sleep) } ?? "–"),
                       sentence: HealthSentence(verdict.text, color: tone)) {
                HealthFigure(caps: "\(board.nights.count) night\(board.nights.count == 1 ? "" : "s")",
                             prefix: "avg", value: SleepWords.hm(board.average))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sleepHero")
            NightsStrip(nights: board.nights, lastIsToday: board.last != nil)
                .padding(.top, 14)
            stats(board)
                .padding(.top, 18)
            if let stages = board.stages {
                stagesTile(stages)
                    .padding(.top, 22)
            }
            rows(board)
                .padding(.top, board.stages == nil ? 22 : 10)
            HealthFootnote(text: "From Apple Health · stays on this phone.")
                .padding(.top, 16)
        }
    }

    private func stats(_ board: SleepBoard) -> some View {
        var items: [AheadStat] = []
        if let night = board.last {
            let clock: (Date) -> String = { $0.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
            if let bed = night.bed { items.append(AheadStat(value: clock(bed), word: "bed")) }
            if let up = night.up { items.append(AheadStat(value: clock(up), word: "up")) }
            if let normal = board.normal, let change = SleepWords.change(night.sleep, normal: normal) {
                items.append(AheadStat(value: change.value, word: change.word))
            }
        }
        return Group {
            if !items.isEmpty { StatsRow(stats: items) }
        }
    }

    private func stagesTile(_ stages: SleepStages) -> some View {
        let awake = stages.seconds(.awake)
        return VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Last night",
                           trailing: awake >= 60 ? Text("\(SleepWords.duration(awake)) awake") : nil)
            Hypnogram(stages: stages)
                .frame(height: 80)
                .padding(.top, 12)
            HStack(alignment: .firstTextBaseline) {
                stageTotal(stages.seconds(.deep), "deep")
                Spacer(minLength: Space.g2)
                stageTotal(stages.seconds(.core), "core")
                Spacer(minLength: Space.g2)
                stageTotal(stages.seconds(.rem), "REM")
            }
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 16)
        .aheadTile()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sleepStages")
    }

    private func stageTotal(_ seconds: TimeInterval, _ word: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(SleepWords.duration(seconds)).wide(.cell).foregroundStyle(Color.white)
            Text(word).font(HealthLook.why).foregroundStyle(Sprint.faint)
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func rows(_ board: SleepBoard) -> some View {
        let call = HealthCall.today
        let rows = SleepWords.rows(readiness: call.map { (score: $0.readiness, word: $0.verdict.word) },
                                   normal: board.normalText)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                Group {
                    if row.title == "Readiness" {
                        NavigationLink(value: Route.readiness) {
                            HealthRow(icon: "heart.fill", title: row.title, sub: row.sub) {
                                if let call {
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text("\(call.readiness)").wide(.cell).foregroundStyle(Color.white)
                                        Text(call.verdict.word).font(HealthLook.rowQuiet).foregroundStyle(call.verdict.tint)
                                    }
                                    .fixedSize()
                                } else {
                                    HealthQuietValue(text: row.value)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        HealthRow(icon: row.title == "Sleep goal" ? "flag.fill" : "moon.fill", title: row.title,
                                  sub: row.sub, chevron: false) {
                            if row.title == "Sleep goal" {
                                HealthValue(value: "8", unit: "h", step: .value)
                            } else {
                                HealthValue(value: row.value, step: .value)
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) { if i < rows.count - 1 { TileRule() } }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .aheadTile()
        .accessibilityIdentifier("sleepRows")
    }

    // MARK: No nights

    private var quiet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: "Sleep · tonight", title: "Aim for\n8 hours.",
                            why: "Your nights show here once a watch, or Sleep in the Health app, shares them with Apple Health.") {
                HealthConnectPill(recovery: recovery, openURL: openURL)
            }
            .padding(.top, 10)
            VStack(spacing: 0) {
                HealthTileHead(title: "When nights arrive")
                    .padding(.bottom, 4)
                HealthRow(icon: "moon.fill", title: "Two weeks of nights", sub: "Each against the 8 hour line", chevron: false) {
                    HealthQuietValue(text: "First night")
                }
                .overlay(alignment: .bottom) { TileRule() }
                HealthRow(icon: "heart.fill", title: "Readiness", sub: "Sleep, HRV, heart rate", chevron: false) {
                    HealthQuietValue(text: "Needs a watch")
                }
                .overlay(alignment: .bottom) { TileRule() }
                HealthRow(icon: "bed.double.fill", title: "Your normal", sub: "Built from your nights", chevron: false) {
                    HealthQuietValue(text: "3 nights")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 22)
            HealthRow(icon: "flag.fill", title: "Sleep goal", sub: "The dashed line", chevron: false) {
                HealthValue(value: "8", unit: "h", step: .value)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .aheadTile()
            .padding(.top, 10)
            HealthFootnote(text: "Nights stay on this phone.")
                .padding(.top, 16)
        }
        .accessibilityIdentifier("sleepEmpty")
    }
}

// MARK: - Connect

/// The no-data pill: "Connect Apple Health" (Apple Health's heart in its
/// pink) when Bruut hasn't asked yet, which asks; "Open Apple Health" once
/// it has (Apple never says whether reading was allowed), which opens it.
struct HealthConnectPill: View {
    let recovery: Recovery
    let openURL: OpenURLAction

    var body: some View {
        Button {
            if recovery.needsAccess {
                Task {
                    await recovery.connect()
                    await BodyStore.shared.refresh()
                    await StepsStore.shared.connect()
                }
            } else if let url = URL(string: "x-apple-health://") {
                openURL(url)
            }
        } label: {
            HealthPill(title: recovery.needsAccess ? "Connect Apple Health" : "Open Apple Health",
                       icon: "heart.fill", iconColor: HealthLook.healthPink)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("connectHealth")
    }
}

// MARK: - The nights

/// Fourteen nights as bars, 5 apart and 40 tall from 5 to 8.6 hours:
/// `#3A3A40`, amber under 6 hours, last night white; the 8 hour goal a
/// dashed white 32% line labelled "8 H"; under it the first night's date
/// and LAST NIGHT.
struct NightsStrip: View {
    let nights: [Night]
    let lastIsToday: Bool

    private static let low = 5.0
    private static let high = 8.6
    private static let barHeight: CGFloat = 40

    var body: some View {
        let h = Self.barHeight
        let goalY = h - CGFloat((SleepBoard.goal - Self.low) / (Self.high - Self.low)) * h
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Text("8 h")
                    .font(HealthLook.gaugeLabel)
                    .tracking(0.76)
                    .textCase(.uppercase)
                    .foregroundStyle(HealthLook.footInk)
                    .offset(y: goalY - 16)
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(nights.enumerated()), id: \.element.id) { i, n in
                        let isLast = i == nights.count - 1
                        let share = min(max((n.sleep - Self.low) / (Self.high - Self.low), 0.06), 1)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(isLast ? Sprint.primary : (n.sleep < 6 ? Sprint.amber : HealthLook.nightBar))
                            .frame(maxWidth: .infinity)
                            .frame(height: CGFloat(share) * h)
                    }
                    if nights.count < SleepBoard.shown {
                        ForEach(0..<(SleepBoard.shown - nights.count), id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
                .frame(height: h, alignment: .bottom)
                .overlay(alignment: .top) {
                    DashedRule()
                        .stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(height: 1)
                        .offset(y: goalY)
                }
            }
            HStack {
                Text(nights.first.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? "")
                    .foregroundStyle(HealthLook.footInk)
                Spacer()
                Text(lastIsToday ? "Last night" : "Latest").foregroundStyle(Color.white)
            }
            .font(HealthLook.gaugeLabel)
            .tracking(0.76)
            .textCase(.uppercase)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nights.count) nights of sleep")
        .accessibilityValue(nights.map { SleepWords.hm($0.sleep) }.joined(separator: ", "))
        .accessibilityIdentifier("sleepChart")
    }
}

/// A horizontal line across its frame, for dashing.
nonisolated struct DashedRule: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// Last night's stages in four lanes (Awake, REM, Core, Deep), 15 tall,
/// the names on the left, each stage a bar at white 22%, 45%, 70% and
/// 100%, the start, a middle hour and the end under it.
struct Hypnogram: View {
    let stages: SleepStages

    private static let lane: CGFloat = 15
    private static let names = ["Awake", "REM", "Core", "Deep"]

    var body: some View {
        let start = stages.start ?? .now
        let end = stages.end ?? start.addingTimeInterval(1)
        let total = max(end.timeIntervalSince(start), 1)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let left: CGFloat = 46
                let w = max(geo.size.width - left, 1)
                ZStack(alignment: .topLeading) {
                    ForEach(0..<4, id: \.self) { i in
                        Text(Self.names[i])
                            .font(HealthLook.change)
                            .foregroundStyle(HealthLook.footInk)
                            .offset(y: CGFloat(i) * Self.lane + 1)
                        Rectangle().fill(Color.white.opacity(0.05))
                            .frame(width: w, height: 1)
                            .offset(x: left, y: CGFloat(i) * Self.lane + Self.lane / 2)
                    }
                    ForEach(Array(stages.spans.enumerated()), id: \.offset) { _, span in
                        let x = CGFloat(span.start.timeIntervalSince(start) / total) * w
                        let width = max(2, CGFloat(span.seconds / total) * w - 1.5)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.white.opacity(Self.alpha(span.stage)))
                            .frame(width: width, height: Self.lane - 4)
                            .offset(x: left + x, y: CGFloat(Self.row(span.stage)) * Self.lane + 2)
                    }
                }
            }
            .frame(height: 4 * Self.lane)
            HStack {
                Text(start.formatted(date: .omitted, time: .shortened))
                Spacer()
                Text(Self.middle(start, end).formatted(.dateTime.hour()))
                Spacer()
                Text(end.formatted(date: .omitted, time: .shortened))
            }
            .font(HealthLook.change)
            .foregroundStyle(HealthLook.footInk)
            .padding(.leading, 46)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last night's stages")
    }

    private static func row(_ s: SleepStages.Stage) -> Int {
        switch s {
        case .awake: 0
        case .rem: 1
        case .core: 2
        case .deep: 3
        }
    }

    private static func alpha(_ s: SleepStages.Stage) -> Double {
        switch s {
        case .awake: 0.22
        case .rem: 0.45
        case .core: 0.7
        case .deep: 1
        }
    }

    /// The whole hour nearest the middle of the night.
    private static func middle(_ start: Date, _ end: Date) -> Date {
        let mid = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        let cal = Calendar.current
        let hour = cal.dateInterval(of: .hour, for: mid)?.start ?? mid
        return mid.timeIntervalSince(hour) > 1800 ? hour.addingTimeInterval(3600) : hour
    }
}
