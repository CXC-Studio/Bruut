import SwiftUI

// Health, refined (section 31): one call for today tied to the workout,
// readings against your own normal, a sleep score you can read, and labs
// explained in lifting terms. Everything stays on the phone.

// MARK: - The call

/// Health's words for the day are the app's one readiness vocabulary.
typealias Verdict = ReadinessBand

/// A reading against your own 30-day normal.
struct Reading: Identifiable {
    let name: String
    let value: Double
    let display: String
    let unit: String
    /// Your normal band, and the scale it's drawn on.
    let normal: ClosedRange<Double>
    let normalText: String
    let scale: ClosedRange<Double>
    /// Off your normal for a reason Bruut already knows, so it doesn't count.
    var expected: String?
    var id: String { name }

    var off: Bool { !normal.contains(value) }
    /// Off your normal with no known reason. Only these move the plan.
    var counts: Bool { off && expected == nil }
}

/// Today's call: a word, why, and what it does to the workout.
struct HealthCall {
    let verdict: Verdict
    let readiness: Int
    let reason: String
    let plan: String
    let readings: [Reading]

    /// Today's call from Apple Health through `Recovery`, or nil when
    /// there's no readiness today. Only UI tests (-uiTesting, with
    /// -verdict to pick one) see the demo calls below.
    static var today: HealthCall? {
        guard Motion.uiTesting else { return real(Recovery.shared) }
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-verdict"), args.indices.contains(i + 1), let v = Verdict(rawValue: args[i + 1]) {
            return demo(v)
        }
        return demo(.ready)
    }

    /// The call from real data: the same score and band as Home, Train and
    /// the logger, why in plain words, and the readings behind it.
    static func real(_ recovery: Recovery) -> HealthCall? {
        guard let today = recovery.today else { return nil }
        return HealthCall(verdict: today.band, readiness: today.score, reason: today.why,
                          plan: today.band.plan, readings: readings(recovery))
    }

    /// Last night's HRV, resting heart rate and sleep against your normal:
    /// the average of the other nights in the window, give or take one
    /// standard deviation (never narrower than a small floor).
    static func readings(_ recovery: Recovery) -> [Reading] {
        guard let last = recovery.lastNight else { return [] }
        let base = recovery.baseline
        let whole: (Double) -> String = { "\(Int($0.rounded()))" }
        var out: [Reading] = []
        if let r = reading("HRV", last.hrv, base.compactMap(\.hrv), unit: "ms", floor: 4, format: whole) { out.append(r) }
        if let r = reading("Resting heart rate", last.restingHR, base.compactMap(\.restingHR), unit: "bpm", floor: 2, format: whole) { out.append(r) }
        if let r = reading("Sleep", last.sleep, base.map(\.sleep), unit: "h", floor: 0.4, format: { Recovery.hm($0) }) { out.append(r) }
        return out
    }

    private static func reading(_ name: String, _ value: Double?, _ history: [Double], unit: String,
                                floor: Double, format: (Double) -> String) -> Reading? {
        guard let value, history.count >= 2, let mean = Recovery.mean(history) else { return nil }
        let variance = history.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(history.count)
        let spread = max(variance.squareRoot(), floor)
        let low = mean - spread
        let high = mean + spread
        let pad = (max(high, value) - min(low, value)) * 0.25 + floor
        return Reading(name: name, value: value, display: format(value), unit: unit,
                       normal: low...high, normalText: "\(format(low)) to \(format(high))",
                       scale: (min(low, value) - pad)...(max(high, value) + pad))
    }

    static func demo(_ v: Verdict) -> HealthCall {
        let workout = Mock.workoutName
        switch v {
        case .ready:
            return HealthCall(
                verdict: .ready, readiness: Mock.readiness,
                reason: "HRV and sleep are inside your normal. Breathing rate is a touch high, but one reading alone never changes the plan.",
                plan: "Run \(workout) as written.",
                readings: [
                    Reading(name: "HRV", value: 64, display: "64", unit: "ms", normal: 52...70, normalText: "52 to 70", scale: 35...85),
                    Reading(name: "Resting heart rate", value: 58, display: "58", unit: "bpm", normal: 56...62, normalText: "56 to 62", scale: 48...70),
                    Reading(name: "Sleep", value: 7.4, display: "7:24", unit: "h", normal: 6.83...7.67, normalText: "6:50 to 7:40", scale: 5...9),
                    Reading(name: "Breathing rate", value: 15.9, display: "15.9", unit: "/min", normal: 14...15.5, normalText: "14 to 15.5", scale: 12.5...17),
                ])
        case .hold:
            return HealthCall(
                verdict: .hold, readiness: 52,
                reason: "HRV is low and breathing rate is up. Two readings agree, so today eases off a little. Your heart rate is high too, but that's normal the day after heavy legs.",
                plan: "Keep the weights, drop one set from each lift.",
                readings: [
                    Reading(name: "HRV", value: 47, display: "47", unit: "ms", normal: 52...70, normalText: "52 to 70", scale: 35...85),
                    Reading(name: "Resting heart rate", value: 63, display: "63", unit: "bpm", normal: 56...62, normalText: "56 to 62", scale: 48...70,
                            expected: "Expected the day after heavy legs"),
                    Reading(name: "Sleep", value: 7.0, display: "7:02", unit: "h", normal: 6.83...7.67, normalText: "6:50 to 7:40", scale: 5...9),
                    Reading(name: "Breathing rate", value: 16.1, display: "16.1", unit: "/min", normal: 14...15.5, normalText: "14 to 15.5", scale: 12.5...17),
                ])
        case .backOff:
            return HealthCall(
                verdict: .backOff, readiness: 28,
                reason: "Four readings are off your normal and you slept 5 hours. That's either a cold coming on or a hard week catching up. Either way, heavy work today costs more than it builds.",
                plan: "Swap to a technique day: easy triples at 60%, then a walk.",
                readings: [
                    Reading(name: "HRV", value: 41, display: "41", unit: "ms", normal: 52...70, normalText: "52 to 70", scale: 35...85),
                    Reading(name: "Resting heart rate", value: 66, display: "66", unit: "bpm", normal: 56...62, normalText: "56 to 62", scale: 48...70),
                    Reading(name: "Sleep", value: 5.1, display: "5:06", unit: "h", normal: 6.83...7.67, normalText: "6:50 to 7:40", scale: 5...9),
                    Reading(name: "Breathing rate", value: 16.6, display: "16.6", unit: "/min", normal: 14...15.5, normalText: "14 to 15.5", scale: 12.5...17),
                ])
        }
    }
}

// MARK: - Today's call board

/// Today's call as a board, the way the Ink states say it: READINESS over
/// the word in its colour (green Ready, amber Hold and Back off), what it
/// does to the workout under it, and the score as a white number beside
/// the gauge disc. A score is not progress, so it is never a ring. The
/// long why folds away at the foot.
struct VerdictCard: View {
    let call: HealthCall
    @State private var showsWhy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The app's readiness band as the kit's gauge mark.
    static func gauge(_ band: ReadinessBand) -> ReadinessGauge {
        switch band {
        case .ready: .ready
        case .hold: .hold
        case .backOff: .backOff
        }
    }

    var body: some View {
        let gauge = Self.gauge(call.verdict)
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Readiness").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("Today").boardTag(14).foregroundStyle(Sprint.muted)
            }
            VStack(spacing: 0) {
                StateHeadline(kind: gauge.kind, title: call.verdict.word, line: call.plan, size: .hero) {
                    HStack(spacing: Space.g3) {
                        RollNumber(call.readiness, from: 0, font: .numeralBig)
                        GaugeDisc(gauge: gauge, size: .row)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Readiness \(call.readiness), \(call.verdict.word). \(call.plan)")
            .accessibilityIdentifier("verdict")
            why
        }
        .boardCard()
    }

    /// "Why this call", muted, and the reason under it when it's open.
    private var why: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Button {
                Motion.perform(Motion.settle, reduceMotion: reduceMotion) { showsWhy.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(showsWhy ? "Hide why" : "Why this call")
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.heavy))
                        .rotationEffect(.degrees(showsWhy ? 180 : 0))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("verdictWhy")
            if showsWhy {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(call.reason)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(StateTone.line)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Guidance from your sleep, HRV and resting heart rate trends. Not a diagnosis.")
                        .tCap()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, Space.g3)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { BoardRule() }
    }
}

/// What today's call does to the workout, lift by lift, and which muscles
/// are ready. Its own board, so the call reads first.
struct TodayPlanCard: View {
    let call: HealthCall

    private var lifts: [Lift] { Array(Mock.lifts.prefix(3)) }
    private var change: String {
        call.verdict == .backOff ? "Swapped" : call.verdict == .hold ? "One set lighter" : "As written"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(Mock.workoutName).boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                if call.verdict == .ready {
                    StateTag(text: change)
                } else {
                    StateTag(text: change, tint: Sprint.amber, ink: Color.black)
                }
            }
            ForEach(Array(lifts.enumerated()), id: \.element.id) { i, l in
                LiftRow(name: l.name, glyph: l.glyph, scheme: scheme(l), weight: weight(l), divider: i < lifts.count - 1)
            }
            HStack(alignment: .top, spacing: Space.g2) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Sprint.done)
                    .padding(.top, 1)
                    .accessibilityHidden(true)
                Text("Chest and triceps are fresh. Quads are still recovering from Thursday.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Space.g3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { BoardRule() }
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("todayPlan")
    }

    private func scheme(_ l: Lift) -> String {
        switch call.verdict {
        case .ready: "\(l.sets) × \(l.reps)"
        case .hold: "\(max(1, l.sets - 1)) × \(l.reps)"
        case .backOff: "3 × 3"
        }
    }

    private func weight(_ l: Lift) -> String {
        call.verdict == .backOff ? "\(ProgramMath.round(Double(l.today) * 0.6))" : "\(l.today)"
    }
}

/// One question, one row of chips. Sore legs explain what changes.
struct LegsCheckCard: View {
    @AppStorage("legsFeel") private var legs = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Board("Legs") {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("How do your legs feel?").tTitle()
                HStack(spacing: Space.g2) {
                    ForEach(["Fresh", "OK", "Sore"], id: \.self) { f in
                        Chip(title: f, selected: legs == f) {
                            Feel.selection()
                            Motion.perform(Motion.settle, reduceMotion: reduceMotion) { legs = legs == f ? "" : f }
                        }
                    }
                }
                if legs == "Sore" {
                    Text("Today is upper body, so the plan stands. Your step goal is already eased for recovery.").tSub()
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.blurReplace)
                }
            }
            .padding(14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("legsCheck")
    }
}

// MARK: - Last night against your normal

/// Last night's readings as rows on one board: each one's change against
/// your normal (green when it's the better way, muted otherwise) and the
/// number in white.
struct ReadingsPanel: View {
    let readings: [Reading]
    var note = "Bruut changes your plan only when two readings agree. One odd night is just a night."

    /// Sleep first, then the heart, the way the night reads.
    private var ordered: [Reading] {
        let order = ["Sleep", "HRV", "Resting heart rate", "Breathing rate"]
        return readings.sorted { (order.firstIndex(of: $0.name) ?? order.count) < (order.firstIndex(of: $1.name) ?? order.count) }
    }

    var body: some View {
        let rows = ordered
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Last night").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("Vs your normal").boardTag(14).foregroundStyle(Sprint.muted)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                ReadingRow(reading: r, divider: i < rows.count - 1)
            }
            Text(note).tCap()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { BoardRule() }
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readings")
    }
}

/// One reading on the board: its glyph tile, the name, the change against
/// your normal (▲ or ▼, green when it's the better way) and the value.
struct ReadingRow: View {
    let reading: Reading
    var divider = true

    private var short: String {
        switch reading.name {
        case "Resting heart rate": "Resting HR"
        default: reading.name
        }
    }

    private var icon: String {
        switch reading.name {
        case "Sleep": "moon.fill"
        case "HRV": "waveform.path.ecg"
        case "Breathing rate": "lungs.fill"
        default: "heart.fill"
        }
    }

    /// More is better for HRV and sleep; less for heart and breathing rate.
    private var higherIsBetter: Bool { reading.name == "HRV" || reading.name == "Sleep" }

    /// Last night against the middle of your normal.
    private var delta: Double {
        reading.value - (reading.normal.lowerBound + reading.normal.upperBound) / 2
    }

    /// "▲ 32 min", "▼ 3", or nil when it rounds to your normal.
    private var change: (text: String, better: Bool)? {
        let size = abs(delta)
        let amount: String
        if reading.unit == "h" {
            let minutes = Int((size * 60).rounded())
            guard minutes > 0 else { return nil }
            amount = minutes >= 60 ? "\(minutes / 60) h \(minutes % 60)" : "\(minutes) min"
        } else if reading.unit == "/min" {
            guard size >= 0.05 else { return nil }
            amount = String(format: "%.1f", size)
        } else {
            let whole = Int(size.rounded())
            guard whole > 0 else { return nil }
            amount = "\(whole)"
        }
        let up = delta > 0
        return ((up ? "▲ " : "▼ ") + amount, up == higherIsBetter)
    }

    var body: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 30, height: 30)
                .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(short).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                    .lineLimit(1)
                if let expected = reading.expected {
                    Text(expected).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.g2)
            if let change {
                Text(change.text)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(change.better ? Sprint.done : Sprint.muted)
                    .lineLimit(1)
            } else {
                Text("= normal")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            value
        }
        .padding(.horizontal, 14)
        .frame(minHeight: reading.expected == nil ? 48 : 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.name) \(reading.display) \(reading.unit). Your normal \(reading.normalText). \(reading.expected ?? (reading.off ? "Outside your normal" : "Inside your normal"))")
    }

    /// The number in white: sleep as "7 h 24", the rest with their unit.
    @ViewBuilder private var value: some View {
        if reading.unit == "h" {
            let minutes = Int((reading.value * 60).rounded())
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(minutes / 60)").font(.numeralStat)
                UnitText("h")
                Text(String(format: "%02d", minutes % 60)).font(.numeralStat)
            }
            .foregroundStyle(Color.white)
            .fixedSize()
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(reading.display).font(.numeralStat).foregroundStyle(Color.white)
                UnitText(reading.unit)
            }
            .fixedSize()
        }
    }
}

// MARK: - Sleep score

/// Apple-style points (50, 30, 20) you can read, plus a sleep need that
/// rises after hard training.
struct SleepScoreCard: View {
    private let parts: [(String, Int, Int)] = [("Duration", 44, 50), ("Bedtime", 26, 30), ("Interruptions", 16, 20)]
    private var score: Int { parts.reduce(0) { $0 + $1.1 } }
    private var band: String {
        switch score {
        case 96...: "Very high"
        case 81...95: "High"
        case 61...80: "OK"
        case 41...60: "Low"
        default: "Very low"
        }
    }

    var body: some View {
        let week = Mock.sleepNights.suffix(7)
        let avg = week.reduce(0, +) / Double(max(1, week.count))
        let legs = StepsStore.shared.legsRecovering || ProcessInfo.processInfo.arguments.contains("-legsYesterday")
        Board("Sleep score") {
            Text(band).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    RollNumber(score, font: .numeralBig)
                    Text("of 100").tCap()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sleep score \(score) of 100, \(band)")
                ForEach(parts.indices, id: \.self) { i in
                    let p = parts[i]
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(p.0).font(.subheadline)
                            Spacer()
                            Text("\(p.1) of \(p.2)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        Bar(value: Double(p.1) / Double(p.2), tint: Color.white, height: 4)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(legs ? "Tonight you need 8:20, up 25 minutes after yesterday's squats." : "Tonight you need 7:55. Lights out by 10:50 for a 6:45 alarm.")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("This week averaged \(Recovery.hm(avg)). Judge the week, not one night.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleepScore")
    }
}

// MARK: - Deload, only when three things agree

/// A deload suggestion: DELOAD WEEK in steel ink with the bars disc, the
/// three things that agree, Snooze and the one primary Plan deload week.
struct HealthDeloadCard: View {
    var plan: () -> Void
    var snooze: () -> Void

    private let checks = [
        ("Training load", "1.4× your 4-week normal"),
        ("HRV trend", "Down 9 days running"),
        ("Squat est. max", "Flat for 3 weeks"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("Deload").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text("All three agree").boardTag(14).foregroundStyle(Sprint.muted)
            }
            StateHeadline(kind: .deload, title: "Deload week", line: "Load, recovery and strength all point the same way.", size: .compact)
            BoardRule()
            ForEach(Array(checks.enumerated()), id: \.offset) { _, c in
                BoardRow(icon: "checkmark", title: c.0, value: c.1)
            }
            Text("Bruut only suggests a deload when load, recovery and strength all point the same way. One bad week isn't enough.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
            HStack(spacing: Space.g2) {
                Button("Snooze", action: snooze).buttonStyle(.sprint(.secondary, .medium))
                Button("Plan deload week", action: plan).buttonStyle(.sprint(.primary, .medium))
                    .accessibilityIdentifier("planDeload")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("healthDeload")
    }
}

// MARK: - Stack evidence

/// Bruut's own read of the research. Bruut never sells supplements.
/// This is static reference content: it says what studies show for an
/// outcome, never that you take something or should.
enum Evidence {
    nonisolated enum Grade: String, Sendable { case strong = "Strong", some = "Some", weak = "Weak" }

    /// One supplement as the research reads it.
    nonisolated struct Reference: Identifiable, Hashable, Sendable {
        let name: String
        /// Other names people type, lowercased.
        var aliases: [String] = []
        let grade: Grade
        let outcome: String
        /// The doses studies used, not a prescription.
        let studied: String
        let note: String
        var id: String { name }
    }

    /// Common supplements for lifters, strongest evidence first.
    static let library: [Reference] = [
        Reference(name: "Creatine", aliases: ["creatine monohydrate"], grade: .strong, outcome: "strength and muscle",
                  studied: "3 to 5 g a day, any time",
                  note: "The most studied supplement for lifting. Loading isn't needed: a daily dose fills your muscles in about four weeks. It raises creatinine on a blood test, so tell your doctor you take it."),
        Reference(name: "Caffeine", grade: .strong, outcome: "performance",
                  studied: "3 to 6 mg per kg, 30 to 60 minutes before",
                  note: "Helps strength and endurance. A late dose costs sleep, and sleep is worth more than the caffeine."),
        Reference(name: "Protein powder", aliases: ["whey", "whey protein", "casein", "protein"], grade: .strong, outcome: "reaching your protein target",
                  studied: "20 to 40 g a serving",
                  note: "Food in a tub. It helps because it gets you to your daily protein, not by itself."),
        Reference(name: "Vitamin D3", aliases: ["vitamin d", "d3"], grade: .some, outcome: "if your level is low",
                  studied: "1,000 to 2,000 IU a day",
                  note: "Worth a blood test first. It helps when your level is low and shows little benefit when it isn't."),
        Reference(name: "Omega-3", aliases: ["fish oil", "omega 3"], grade: .some, outcome: "heart health",
                  studied: "1 to 2 g of EPA and DHA a day",
                  note: "Good for heart health markers. Its effect on strength and muscle is small."),
        Reference(name: "Beta-alanine", aliases: ["beta alanine"], grade: .some, outcome: "sets of 1 to 4 minutes",
                  studied: "3.2 to 6.4 g a day, split",
                  note: "Builds up over a few weeks and helps hard efforts that last 1 to 4 minutes. The tingle is harmless."),
        Reference(name: "Ashwagandha", grade: .some, outcome: "stress and sleep",
                  studied: "300 to 600 mg a day",
                  note: "Some trials show lower stress and better sleep. Ask your doctor first if you take thyroid medicine."),
        Reference(name: "Melatonin", grade: .some, outcome: "falling asleep sooner",
                  studied: "0.5 to 3 mg before bed",
                  note: "Helps with jet lag and shifting when you sleep. More isn't better."),
        Reference(name: "Electrolytes", aliases: ["sodium", "electrolyte"], grade: .some, outcome: "long, sweaty sessions",
                  studied: "Sodium to match what you sweat",
                  note: "Helps when you sweat heavily for over an hour. For a normal session, food covers it."),
        Reference(name: "Iron", grade: .some, outcome: "only if a test shows you're low",
                  studied: "As your doctor prescribes",
                  note: "Don't take it without a test: too much iron does harm."),
        Reference(name: "Magnesium glycinate", aliases: ["magnesium"], grade: .weak, outcome: "sleep",
                  studied: "200 to 400 mg in the evening",
                  note: "Fixes a low level. For sleep in people who aren't low, the evidence is thin."),
        Reference(name: "Zinc", grade: .weak, outcome: "only if you're low",
                  studied: "15 to 25 mg a day",
                  note: "Fixes a deficiency. Extra doesn't raise testosterone or strength when your level is fine."),
        Reference(name: "L-theanine", aliases: ["theanine", "l theanine"], grade: .weak, outcome: "calm focus",
                  studied: "100 to 200 mg",
                  note: "Often paired with caffeine to take the edge off. The studies are small."),
        Reference(name: "Citrulline", aliases: ["citrulline malate", "l-citrulline"], grade: .weak, outcome: "reps and pump",
                  studied: "6 to 8 g before training",
                  note: "Mixed results: some studies show a few more reps, many show nothing."),
        Reference(name: "Multivitamin", aliases: ["multi"], grade: .weak, outcome: "filling gaps in your diet",
                  studied: "One a day",
                  note: "A safety net for a narrow diet. It doesn't add strength or muscle."),
        Reference(name: "Collagen", grade: .weak, outcome: "tendons and joints",
                  studied: "10 to 15 g with vitamin C",
                  note: "Early research, mostly small studies, usually taken before rehab or loading work."),
    ]

    /// The reference for a name as you typed it, ignoring case and spaces.
    static func reference(_ name: String) -> Reference? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return library.first { $0.name.lowercased() == key || $0.aliases.contains(key) }
    }

    static func of(_ name: String) -> (grade: Grade, outcome: String)? {
        guard let r = reference(name) else { return nil }
        return (r.grade, r.outcome)
    }
}

/// A supplement's evidence grade as a small steel tag: STRONG, SOME or
/// WEAK (weak in muted ink). VoiceOver reads the outcome with it.
struct EvidenceChip: View {
    let name: String

    var body: some View {
        if let e = Evidence.of(name) {
            StateTag(text: e.grade.rawValue, ink: e.grade == .weak ? Sprint.muted : Color.white)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Evidence \(e.grade.rawValue.lowercased()) for \(e.outcome)")
        }
    }
}

// MARK: - Labs in lifting terms

extension Mock {
    /// What a marker means for someone who lifts, where training or the
    /// stack moves it.
    static func liftingContext(_ id: String) -> String? {
        switch id {
        case "ck": return "CK leaks from muscle after hard training. This draw was the morning after squats, so a high number is expected. Ask your doctor whether to retest after three rest days."
        case "cre": return "Creatine from your stack, and extra muscle, both raise creatinine without your kidneys working harder. Tell your doctor you take it before they read this."
        case "tes": return "Lower after short nights and long cuts. Yours climbed across three panels."
        case "fer": return "Iron stores. Hard training and long cuts can pull it down over months."
        case "vd": return "You take D3 daily, and it shows: up across three panels."
        default: return nil
        }
    }
}
