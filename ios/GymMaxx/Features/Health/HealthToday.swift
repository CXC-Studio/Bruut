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

// MARK: - Today's call card

/// Today's call as the hero, the way a recovery app leads: the score big in
/// its ring and centred, the word and what it does to the workout under it,
/// then the four readings that made the call. The long why folds away.
struct VerdictCard: View {
    let call: HealthCall
    @State private var ring: Double = Motion.uiTesting ? 1 : 0
    @State private var showsWhy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tint = call.verdict.tint
        VStack(spacing: Space.g4) {
            VStack(spacing: Space.g3) {
                ZStack {
                    Circle().stroke(Sprint.s2, lineWidth: 12)
                    Circle().trim(from: 0, to: ring * Double(call.readiness) / 100)
                        .stroke(tint, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        RollNumber(call.readiness, from: 0, font: .numeral(60))
                        Text("Readiness")
                            .font(.caption2.weight(.bold)).tracking(0.6).textCase(.uppercase)
                            .foregroundStyle(Sprint.muted)
                    }
                }
                .frame(width: 168, height: 168)
                .task {
                    guard ring == 0 else { return }
                    if reduceMotion { ring = 1; return }
                    withAnimation(Motion.reveal) { ring = 1 }
                }

                VStack(spacing: Space.g1) {
                    HStack(spacing: Space.g2) {
                        Image(systemName: call.verdict.symbol).font(.system(size: 26, weight: .bold))
                        Text(call.verdict.word).font(.display(40, .heavy)).textCase(.uppercase)
                    }
                    .foregroundStyle(tint)
                    Text(call.plan).tTitle().multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, Space.g2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Readiness \(call.readiness), \(call.verdict.word). \(call.plan)")
            .accessibilityIdentifier("verdict")

            if !call.readings.isEmpty {
                HStack(spacing: 0) {
                    ForEach(Array(call.readings.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { Rectangle().fill(Sprint.line).frame(width: 1, height: 44) }
                        DriverColumn(reading: r)
                    }
                }
                .padding(.vertical, Space.g3)
                .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
            }

            VStack(spacing: Space.g2) {
                Button {
                    Motion.perform(Motion.settle, reduceMotion: reduceMotion) { showsWhy.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(showsWhy ? "Hide why" : "Why this call")
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .heavy))
                            .rotationEffect(.degrees(showsWhy ? 180 : 0))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.coral)
                    .frame(minHeight: 32)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("verdictWhy")
                if showsWhy {
                    Text(call.reason).tSub().multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Text("Guidance from your sleep, HRV and resting heart rate trends. Not a diagnosis.")
                    .tCap().multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                Sprint.s1
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }
}

/// One reading in the hero's row: the short name, the number, and where it
/// sits against your normal.
private struct DriverColumn: View {
    let reading: Reading

    private var short: String {
        switch reading.name {
        case "Resting heart rate": "Rest HR"
        case "Breathing rate": "Breath"
        default: reading.name
        }
    }

    private var status: (String, Color) {
        if reading.expected != nil { return ("Expected", Sprint.muted) }
        if reading.value < reading.normal.lowerBound { return ("Low", Sprint.amber) }
        if reading.value > reading.normal.upperBound { return ("High", Sprint.amber) }
        return ("Normal", Sprint.green)
    }

    var body: some View {
        VStack(spacing: 3) {
            Text(short)
                .font(.caption2.weight(.bold)).tracking(0.4).textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(reading.display).bigNumber(22)
                .foregroundStyle(reading.counts ? Sprint.amber : .white)
            HStack(spacing: 4) {
                Circle().fill(status.1).frame(width: 6, height: 6)
                Text(status.0).font(.caption2.weight(.semibold)).foregroundStyle(status.1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.name) \(reading.display) \(reading.unit), \(status.0)")
    }
}

/// What today's call does to the workout, lift by lift, and which muscles
/// are ready. Its own card now, so the call reads first.
struct TodayPlanCard: View {
    let call: HealthCall

    private var lifts: [Lift] { Array(Mock.lifts.prefix(3)) }
    private var change: String {
        call.verdict == .backOff ? "Swapped" : call.verdict == .hold ? "One set lighter" : "As written"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .center) {
                Text(Mock.workoutName)
                    .font(.caption2.weight(.bold)).tracking(0.6).textCase(.uppercase)
                    .foregroundStyle(Sprint.muted)
                Spacer()
                Text(change)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(call.verdict == .ready ? Sprint.green : call.verdict.tint)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background((call.verdict == .ready ? Sprint.green : call.verdict.tint).opacity(0.14) as Color, in: .capsule)
            }
            VStack(spacing: 0) {
                ForEach(Array(lifts.enumerated()), id: \.element.id) { i, l in
                    HStack(spacing: Space.g3) {
                        LiftThumb(name: l.name, glyph: l.glyph, size: 36)
                        Text(l.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(line(l)).font(.subheadline.weight(.bold)).monospacedDigit()
                            .foregroundStyle(call.verdict == .ready ? Color.white : call.verdict.tint)
                    }
                    .padding(.vertical, Space.g2)
                    .overlay(alignment: .bottom) {
                        if i < lifts.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1).padding(.leading, 46) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            HStack(alignment: .top, spacing: Space.g2) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(Sprint.green)
                    .padding(.top, 2)
                Text("Chest and triceps are fresh. Quads are still recovering from Thursday.").tSub()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .panel()
        .accessibilityIdentifier("todayPlan")
    }

    private func line(_ l: Lift) -> String {
        switch call.verdict {
        case .ready: "\(l.sets) × \(l.reps) · \(l.today)"
        case .hold: "\(max(1, l.sets - 1)) × \(l.reps) · \(l.today)"
        case .backOff: "3 × 3 · \(ProgramMath.round(Double(l.today) * 0.6))"
        }
    }
}

/// One question, one row of answers. Sore legs explain what changes.
struct LegsCheckCard: View {
    @AppStorage("legsFeel") private var legs = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("How do your legs feel?").tTitle()
            HStack(spacing: Space.g2) {
                ForEach(["Fresh", "OK", "Sore"], id: \.self) { f in
                    Button {
                        Feel.selection()
                        Motion.perform(Motion.settle, reduceMotion: reduceMotion) { legs = legs == f ? "" : f }
                    } label: {
                        Text(f).font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(legs == f ? Sprint.coralInk : .white)
                            .background(legs == f ? Sprint.coral : Sprint.s2, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(legs == f ? .isSelected : [])
                }
            }
            if legs == "Sore" {
                Text("Today is upper body, so the plan stands. Your step goal is already eased for recovery.").tSub()
                    .transition(.blurReplace)
            }
        }
        .panel()
        .accessibilityIdentifier("legsCheck")
    }
}

// MARK: - Readings against your normal

struct ReadingsPanel: View {
    let readings: [Reading]
    var note = "Bruut changes your plan only when two readings agree. One odd night is just a night."

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Against your normal").tM()
                Spacer()
                Text("Last 30 days").tCap()
            }
            ForEach(readings) { r in ReadingRow(reading: r) }
            Text(note).tCap()
        }
        .panel()
        .accessibilityIdentifier("readings")
    }
}

struct ReadingRow: View {
    let reading: Reading

    private var tint: Color {
        if reading.expected != nil { return Sprint.muted }
        return reading.off ? Sprint.amber : Sprint.green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(reading.name).tTitle()
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading.display).nM().foregroundStyle(reading.counts ? Sprint.amber : .white)
                    UnitText(reading.unit)
                }
            }
            GeometryReader { g in
                let w = g.size.width
                let span = reading.scale.upperBound - reading.scale.lowerBound
                let x: (Double) -> CGFloat = { v in
                    CGFloat((min(max(v, reading.scale.lowerBound), reading.scale.upperBound) - reading.scale.lowerBound) / span) * w
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(Sprint.s2).frame(height: 6)
                    Capsule().fill(Sprint.green.opacity(0.28))
                        .frame(width: x(reading.normal.upperBound) - x(reading.normal.lowerBound), height: 6)
                        .offset(x: x(reading.normal.lowerBound))
                    Circle().fill(tint)
                        .overlay(Circle().stroke(Sprint.s1, lineWidth: 2))
                        .frame(width: 12, height: 12)
                        .offset(x: x(reading.value) - 6)
                }
                .frame(height: 12)
            }
            .frame(height: 12)
            Text(reading.expected ?? "Your normal \(reading.normalText)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(reading.expected != nil ? Sprint.muted : Sprint.faint)
        }
        .padding(.vertical, Space.g1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.name) \(reading.display) \(reading.unit). Your normal \(reading.normalText). \(reading.expected ?? (reading.off ? "Outside your normal" : "Inside your normal"))")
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
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sleep score").tM()
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    RollNumber(score, font: .numeral(30))
                    Text(band).tCap()
                }
            }
            ForEach(parts.indices, id: \.self) { i in
                let p = parts[i]
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(p.0).font(.subheadline)
                        Spacer()
                        Text("\(p.1) of \(p.2)").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    Bar(value: Double(p.1) / Double(p.2), height: 4)
                }
                .accessibilityElement(children: .combine)
            }
            Text(legs ? "Tonight you need 8:20, up 25 minutes after yesterday's squats." : "Tonight you need 7:55. Lights out by 10:50 for a 6:45 alarm.")
                .font(.subheadline.weight(.semibold))
            Text("This week averaged \(hm(avg)). Judge the week, not one night.").tSub()
        }
        .panel()
        .accessibilityIdentifier("sleepScore")
    }

    private func hm(_ h: Double) -> String {
        let m = Int((h * 60).rounded())
        return "\(m / 60):\(String(format: "%02d", m % 60))"
    }
}

// MARK: - Trend weight

/// The 7-day trend as the headline, the scale small, the weekly rate
/// against your cut band, and whether strength held.
struct TrendWeightCard: View {
    private let band: ClosedRange<Double> = 0.5...1.0

    var body: some View {
        let w = Mock.weighIns
        let trendNow = avg(w.suffix(4))
        let trendThen = avg(w.prefix(4))
        let days = Double((w.count - 4) * 2)
        let rate = days > 0 ? (trendThen - trendNow) / days * 7 : 0
        let fell = trendThen - trendNow
        let bench = Mock.lifts.first { $0.id == "bench" }
        let onPace = band.contains((rate * 10).rounded() / 10)
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("Trend weight").tCap()
            HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                Text(String(format: "%.1f", trendNow)).nL()
                Text("lb").tTitle().foregroundStyle(Sprint.muted)
                Spacer()
                Text(String(format: "Scale %.1f this morning", w.last ?? 0)).tCap()
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(onPace ? "On pace" : rate < band.lowerBound ? "Slower than planned" : "Faster than planned")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(onPace ? Sprint.green : Sprint.amber)
                    Spacer()
                    Text(String(format: "%.1f lb a week", rate)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                GeometryReader { g in
                    let x: (Double) -> CGFloat = { CGFloat(min(max($0, 0), 1.5) / 1.5) * g.size.width }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Sprint.s2).frame(height: 6)
                        Capsule().fill(Sprint.green.opacity(0.28))
                            .frame(width: x(band.upperBound) - x(band.lowerBound), height: 6)
                            .offset(x: x(band.lowerBound))
                        Circle().fill(onPace ? Sprint.green : Sprint.amber)
                            .overlay(Circle().stroke(Sprint.s1, lineWidth: 2))
                            .frame(width: 12, height: 12)
                            .offset(x: x(rate) - 6)
                    }
                    .frame(height: 12)
                }
                .frame(height: 12)
                Text("Your cut band is 0.5 to 1.0 lb a week, the pace that keeps strength.").tCap()
            }
            if let bench {
                HStack(spacing: Space.g2) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .black))
                        .frame(width: 22, height: 22)
                        .foregroundStyle(Sprint.green)
                        .background(Sprint.green.opacity(0.16), in: .circle)
                    Text(String(format: "Strength held. Bench est. max is %d while trend weight fell %.1f lb.", bench.e1rm, fell))
                        .font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .panel()
        .accessibilityIdentifier("trendWeight")
    }

    private func avg<C: Collection>(_ c: C) -> Double where C.Element == Double {
        c.isEmpty ? 0 : c.reduce(0, +) / Double(c.count)
    }
}

// MARK: - Deload, only when three things agree

struct HealthDeloadCard: View {
    var plan: () -> Void
    var snooze: () -> Void

    private let checks = [
        ("Training load", "1.4× your 4-week normal"),
        ("HRV trend", "Down 9 days running"),
        ("Squat est. max", "Flat for 3 weeks"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            Text("All three agree").tCap()
            Text("Time for a deload week").tL()
            VStack(spacing: 0) {
                ForEach(Array(checks.enumerated()), id: \.offset) { i, c in
                    Row(divider: i < checks.count - 1) {
                        HStack(spacing: Space.g2) {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .black))
                                .frame(width: 22, height: 22)
                                .foregroundStyle(Sprint.coralInk)
                                .background(Sprint.coral, in: .circle)
                            Text(c.0).tTitle()
                        }
                    } trailing: {
                        Text(c.1).font(.subheadline).foregroundStyle(Sprint.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Bruut only suggests a deload when load, recovery and strength all point the same way. One bad week isn't enough.").tSub()
            HStack(spacing: Space.g2) {
                Button("Snooze", action: snooze).buttonStyle(.sprint(.secondary, .medium))
                Button("Plan deload week", action: plan).buttonStyle(.sprint(.tint, .medium))
                    .accessibilityIdentifier("planDeload")
            }
        }
        .panel()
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

struct EvidenceChip: View {
    let name: String

    var body: some View {
        if let e = Evidence.of(name) {
            let tint: Color = e.grade == .strong ? Sprint.green : e.grade == .some ? Sprint.amber : Sprint.muted
            HStack(spacing: 4) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i < (e.grade == .strong ? 3 : e.grade == .some ? 2 : 1) ? tint : Sprint.s3)
                            .frame(width: 3, height: 9)
                    }
                }
                Text("\(e.grade.rawValue) · \(e.outcome)").font(.caption.weight(.semibold)).foregroundStyle(tint)
            }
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
